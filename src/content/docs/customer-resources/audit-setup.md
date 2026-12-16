---
title: 'Pryv.io audit configuration'
description: "How to configure the Pryv.io v2 audit feature through the unified config: outputs, filtering rules, syslog templating, performance tuning and the audit chain (tamper evidence: keys, checkpoints, anchor)."
---


This document describes how to configure the Audit feature for your Pryv.io platform.

> **Since v2 (2026)** audit is configured entirely through the unified config (`override-config.yml` merged on top of `config/default-config.yml` at startup) under the `audit:` block. There is no longer a `platform.yml` file or admin-panel GUI — one config file, applied on core restart, is the surface for filters, syslog options and templates alike.

## Outputs

Audit data can be written to any or both of the following:

- in a dedicated **storage** where it will be indexed for [querying through the Events API](/guides/audit-logs/) (engine-pluggable; default `auditStorage` engine is SQLite)
- in the host machine's **syslog** to which you can setup your own listeners

The audit record of a call is written after the call has taken effect, on every transport (HTTP, batch calls, socket.io). If that write fails (for example the audit database is unreachable), the call keeps its answer and the core logs the failure at `error` level with its stack: `Failed to audit a batched call` for a call inside a batch, `result onEnd callback failed` for a single HTTP call, `[socket.io audit]` for socket.io. From 2.0.0-rc.90 two more lines come from the audit itself: `Failed to send an audit record to syslog` and `No audit storage: audit records are not stored` (once per worker). Alert on these lines: they are the record of an audit row that could not be written.

Some calls are made by the core itself, for a flow: a delivery to an account of the same core, the one-time secret of a credential hand-off or of a third-party sign-in, the writes of an OAuth consent. From 2.0.0-rc.90 they leave the same record as over HTTP, success or refusal, with the flow in `source.name` (`local-delivery`, `credential-handoff`, `sso`, `oauth2`) and no `source.ip`: no client connection made them. The lookups the core makes for itself during these flows are not recorded.

The core also creates, changes and deletes accesses by itself, without an `accesses.*` call: a consent grant and its withdrawal, the collapse of an OAuth chain, sessions narrowed when their grant changes, a grant withdrawn with its address alias, an operator's `purge-grants`. From 2.0.0-rc.90 each such write of an app or shared access leaves a record of type `audit-log/access`, action `accesses.created`, `accesses.changed` (permissions or expiry) or `accesses.deleted`, described in the [audit logs guide](/guides/audit-logs/#accesses-the-server-writes). **A filter that lists methods one by one does not include these actions until you add them; `accesses.all` does.** A filter entry that matches no method is reported at boot and by `bin/check-config.js`.

From open-pryv.io 2.0.0-rc.90 the creation of an account (a registration, `system.createUser`, `delegations.createAccount`) leaves an `account.created` record of type `audit-log/account` as the first record of the new account's own trail, described in the [audit logs guide](/guides/audit-logs/#the-creation-of-the-account). **A filter that lists methods one by one does not include `account.created` until you add it; `account.all` and `all` do.** The breach-scope report lists the record without counting it as a call of the access; the audit summary counts it as a write.

From open-pryv.io 2.0.0-rc.91 the deletion and the restore of an account are recorded in its own trail too, as `account.deleted` (only where the trail is kept after the erasure) and `account.restored`, of the same type: see [Deleted and restored accounts](#deleted-and-restored-accounts). **A filter that lists methods one by one does not include `account.deleted` and `account.restored` until you add them; `account.all` and `all` do.**

From open-pryv.io 2.0.0-rc.92 each core also stores the records of the administration acts it serves (setup, administrator sessions, roles, configuration changes, account administration) in its own **platform trail**, in the same audit storage: see [Administration audit trail](/customer-resources/admin-audit/). From open-pryv.io 2.0.0-rc.99 that trail can be given a retention, per core (`audit.platformTrail.retentionDays`, kept by default; see [Retention](/customer-resources/admin-audit/#retention-auditplatformtrailretentiondays)), and exported with `node bin/admin.js audit export` (see [Export it](/customer-resources/admin-audit/#export-it)). Up to 2.0.0-rc.108 no other audit trail has a retention: an account's own trail is kept until the account is erased (and after, under `audit.onUserDelete: keep`). From the release after 2.0.0-rc.108 the accounts' trails can be given one too, per core, kept by default: see [Retention of the accounts' trails](#retention-of-the-accounts-trails).

From open-pryv.io 2.0.0-rc.108 the records stored in the audit storage are linked to one another by a hash chain, on by default, so that a later change to them can be found offline: see [The audit chain](#the-audit-chain-tamper-evidence).

### Records that could not be written

From 2.0.0-rc.90 the core also counts them, so that you can alert without reading logs:

- `GET /system/audit-status` (admin key) answers the number of records the core could not write since it started, by kind and by cause ([reference](/reference-admin/#audit-status)). Poll every core: each one counts its own. Take the answer only when `scope` is `core`: `process`, on a core started with `bin/master.js`, means that the master did not answer in time and that only one worker was counted; ask again. The count starts again when the core restarts; `since` says when.
- With [telemetry](/customer-resources/observability/) enabled, the metric `audit.records.lost` carries the same events per reporting interval.

| Cause | What happened |
|---|---|
| `storage-write-failed` | the audit storage refused or failed the write |
| `storage-unavailable` | no audit storage is available |
| `invalid-record` | the record could not be built, or is not valid |
| `syslog-failed` | the record was not handed to syslog; it is in the audit storage when its method is stored there too |

Expect zero, and alert on anything above. The counts carry no account, method or message. The `error` log lines carry the failure itself; they do not name the record for every cause. A lost record is not written again later.

Not counted: a process stopped between answering a call and writing its record; a write that never ends (a storage that hangs), except the records an erasure writes (`account.deleted`, the sweep's `account.autoDeletion.erase`, from 2.0.0-rc.91), which count as lost after 10 seconds without an answer; a syslog delivery error reported after the call (logged as `audit syslog dropped`); what a command-line tool could not write. A restart sets the count of the status back to zero: after an audit storage outage, read the log as well.

With `audit.onUserDelete: erase` (the default), a record refused because its account was erased while the call was running is not a lost record: the erasure exists to remove it. It is logged at `warn` (`Audit record not written`). With the audit storage on PostgreSQL and the base storage on SQLite, a record written in the last moment before the account is marked erased may stay; the server warns about this pairing at boot.

### Deleted and restored accounts

`audit.onUserDelete` decides what happens to an account's trail when the account is erased: `erase` (the default) removes it with the account, `keep` keeps it, readable by user id, for a retention duty that outlives the account. From open-pryv.io 2.0.0-rc.91:

- **Under `keep`, the kept trail ends with a record of the deletion**, `account.deleted`, written before any of the account's data is removed, whatever erases the account (its holder, an administrator, the auto-deletion sweep, `bin/erasures.js --replay`, the repair of an unfinished registration, the roll-back of a failed creation). It names who (`source.name`) and the erasure ledger's `trigger`; for a deletion by the holder, the client address and the personal access that asked; never an administrator's address. Under `erase` nothing is written, to the storage or to syslog. A record that cannot be written within 10 seconds is counted as lost and the erasure goes on.
- **A restored account has a record of its restore**, `account.restored`, written by `bin/backup.js --restore` for each account it restores and keeps, with the backup's date, whether it replaced an account of the core (`--overwrite`) and whether it brought back an erased account (`--restore-erased`). It is written whatever `audit.onUserDelete` says: the account is live again.
- **Under `keep`, a restore keeps the trail it finds.** A restore with `--overwrite`, the roll-back of a restore by `--verify-integrity` and the cleanup of a restore that failed no longer remove the account's trail: the records written since the backup (an erasure's `account.deleted` among them) stay, and the backup's records the trail lacks are added. A restored kept trail therefore reads `account.deleted`, then `account.restored`. When the account had no trail on the core before the restore (a new core, a remapped id, an account erased under `erase`) and the roll-back or the cleanup removes the account, the trail the restore created goes with it. Under `erase`, an overwrite replaces the trail with the backup's, as before.
- **The sweep's `account.autoDeletion.erase` record no longer holds the username.** It is written only under `keep`, where it outlives the account; the sweep's log lines still name the account.

Both records, their fields and examples are in the [audit logs guide](/guides/audit-logs/#the-deletion-of-the-account). The breach-scope report lists them without counting them as calls (a holder's deletion under the personal access that asked); the audit summary counts `account.deleted` as a write and `account.restored` as other.


## The audit chain: tamper evidence

From open-pryv.io 2.0.0-rc.108, every record written to the audit storage, in an account's trail and in the core's [platform trail](/customer-resources/admin-audit/), is linked to the record before it: a SHA-256 hash over every stored field of the record, its position in the trail (`seq`, from 1) and the hash of the record before it, written in the same transaction as the record, on SQLite and on PostgreSQL. The chain lives in tables beside the records (`audit_chain`, `audit_chain_head`, `audit_checkpoints`); the records themselves and the audit read API are unchanged. Syslog output is not chained. **It is on by default** (`audit.chain.active: true`).

Two optional layers go on top of the hash chain:

- **Signed checkpoints.** With a key file, the core signs the head of a trail with an Ed25519 key once 1000 records were chained since the last checkpoint, or one hour passed with a record chained since then.
- **The anchor.** Each signed checkpoint can also be copied outside the store, to a file and/or a command of your choice.

The offline tool `node bin/audit-chain.js verify` checks a copy of the store against all three. **What each layer proves, in short:**

- The hash chain alone finds a change made to the stored records (an edit, a deletion, an insertion, a reordering, a record hidden) by anyone who does not also recompute the chain after it: SQL run on the audit tables, a bug, a restore gone wrong. No secret enters a hash: **whoever can write the store can recompute the chain**, cut its tail or drop its tables.
- Signed checkpoints make such a rewrite fail below the last checkpoint, for whoever does not hold the key.
- Only the anchor copy, kept out of that person's reach, finds a rewrite that also removed or replaced the stored checkpoints, and a removed tail. A copy on the same volume, or writable by the same administrator, protects nothing against that administrator.
- The most recent records (since the last signed checkpoint) are protected by the hash chain only, and records written before the chain started are counted, not protected.

The full statement of what the chain proves and does not prove, and the auditor's side, are in the [audit logs guide](/guides/audit-logs/#tamper-evidence-the-audit-chain). The complete reference, with every finding of `verify` and what to do about it, is the open-pryv.io page [docs/audit-chain.md](https://github.com/pryv/open-pryv.io/blob/master/docs/audit-chain.md).

### Configuration

```yaml
audit:
  chain:
    active: true                # the default
    checkpoint:
      everyRows: 1000
      everySeconds: 3600
      privateKeyFile: /etc/pryv/audit-chain-key.pem   # null (the default): hash-only, nothing signed
      keyId: sha256:<hex printed by keygen>
      anchorFile: /mnt/audit-anchors/anchors.jsonl
      anchorCommand: null       # or a list: ['/usr/local/bin/pryv-audit-anchor']
```

| Key | Scope | Default | Meaning |
|---|---|---|---|
| `audit.chain.active` | platform-wide | `true` | chain every stored audit record |
| `audit.chain.checkpoint.everyRows` | platform-wide | `1000` | a checkpoint after this many chained records of a trail (1 to 100 000 000) |
| `audit.chain.checkpoint.everySeconds` | platform-wide | `3600` | or after this many seconds with a record chained since the last one (1 to 31 622 400) |
| `audit.chain.checkpoint.privateKeyFile` | per core | `null` | the Ed25519 private key (PEM); `null`: the chain runs hash-only, no checkpoint is signed |
| `audit.chain.checkpoint.keyId` | per core | `null` | when set, the key id the key file must have (`sha256:<hex>`): the boot refuses another key |
| `audit.chain.checkpoint.anchorFile` | per core | `null` | a file each signed checkpoint is appended to (one JSON line) |
| `audit.chain.checkpoint.anchorCommand` | per core | `null` | a command each signed checkpoint is written to (standard input), as a list: program, then arguments; no shell |

- **In the configuration files only.** The [platform configuration](/customer-resources/platform-configuration/#what-stays-in-the-files-and-why) cannot change any of these keys, so that an administration session cannot weaken the evidence of its own acts.
- **Platform-wide keys** must be the same on every core of a platform, so that one statement of what the chain proves holds for the whole platform. **Per-core keys** are each host's own paths, key and command: each core may sign with its own key (the verifier takes several public keys).
- **Checks.** The boot and `bin/check-config.js` refuse a period out of range, a key file that cannot be read or is not an Ed25519 private key (its content is never printed), a `keyId` that is not the key's, and `keyId`, `anchorFile` or `anchorCommand` without a key file (only signed checkpoints are anchored). They warn when the key file can be read or written by other users than its owner, or sits in a directory others can write, and when the directory of `anchorFile` does not exist.
- **The boot logs one line:** `Audit chain: on, hash-only (no checkpoint key)`, `Audit chain: on, checkpoints signed by sha256:<hex>` or `Audit chain: off`.

**A failure of the chain never loses a record and never fails a call.** When the chain step fails (the trail's lock not obtained in time, 5 seconds per record on PostgreSQL, queue wait included; a damaged or missing chain table; on PostgreSQL, 1000 writes of one trail already waiting in one process), the record is written once outside the chain and an ERROR is logged (at most once a minute, with the count since the process started); `verify` then reports that record (`unchained-row`). When the head of a trail is missing while chain rows exist, or its next position is already taken, the core writes a `restart` row and goes on; `verify` reports it. The trail chains again by itself from the next record. Such a record is not a [lost record](#records-that-could-not-be-written): it is stored, outside the chain.

**Cost**, measured on a laptop: about 200 bytes of storage per audit record; about 0.4 to 0.5 ms more per stored record on PostgreSQL, about 0.05 ms on SQLite; a signed checkpoint, when one is due, about 0.4 ms on PostgreSQL. The first chained write of a trail that already holds records counts them (about 19 ms on PostgreSQL and 0.5 ms on SQLite for 200 000 records).

### The checkpoint key

```
node bin/audit-chain.js keygen --out /etc/pryv/audit-chain-key.pem
```

writes a new Ed25519 private key (mode 600; an existing file is never replaced), prints its public key on standard output and its key id on standard error.

- Keep the key file **off the database volume**, readable by the core's OS user only, in a directory only that user can write: whoever can replace the file signs with a key no auditor knows.
- Set `audit.chain.checkpoint.keyId` to the printed key id (recommended): the core then refuses to start with any other key file.
- The key is not derived from any other secret of the core and is not in backups. A lost key is not a lost chain: the next key signs from then on.
- **Rotation:** write a new key, point `privateKeyFile` (and `keyId`) at it, restart. Checkpoints already stored keep the old key's signature.
- **Keep every public key the core ever signed with, and give them all to the auditor.** A verifier given only the new key does not count the old checkpoints as signed (`unknown-key`), and on a trail cut by a retention it cannot start from a prune anchor signed by a key it was not given (a `seq-gap` it would otherwise read as a deletion). The auditor needs the public keys only, never a private key.

### The anchor

Each signed checkpoint is written as one JSON line:

```
{"v":1,"userId":"...","seq":1234,"rowHash":"<64 hex>","timeMs":1765000000000,"reason":"periodic","keyId":"sha256:<hex>","signature":"<base64>"}
```

appended to `anchorFile` and/or written to the standard input of `anchorCommand` (run once per line). `reason` is `periodic`, `manual` (the `checkpoint` command), `restore` or `prune`. Read the lines as JSON, without relying on the order of the keys.

- **Where the copy lives decides what it is worth.** Keep it on another host or on a write-once store (for example S3 Object Lock in compliance mode, through the command: a recipe is in [the open-pryv.io page](https://github.com/pryv/open-pryv.io/blob/master/docs/audit-chain.md#recipe-s3-object-lock-through-the-command)).
- **It never blocks or fails a write.** Lines wait in a queue of at most 1000 per destination; one command runs at a time and is killed after 10 seconds; a failed line, or one dropped because the queue is full, is counted and logged as an ERROR (at most once a minute).
- **The copy can therefore have holes.** After the anchor was unreachable, run `node bin/audit-chain.js checkpoint --reanchor`, which sends every signed checkpoint stored for the trails again (the copy then holds duplicates, which `verify` accepts). A restore of many accounts with a slow command may fill the queue too: `bin/backup.js --restore` waits for the anchor before it exits and prints a `WARNING` with the count of lines that could not be written; the remedy is the same.
- **The command:** give the program as an absolute path. It is started without a shell, with the server's whole environment, and its output is discarded. It must take its credentials from its own environment or files, **never from its arguments** (they sit in the configuration file), and exit 0 once the line is stored.
- **Never edit the anchors file.** A line that does not match is a finding (`anchor-mismatch`), not something to correct.

### Idle trails: the checkpoint command

The core signs a trail only when a record is written to it, so the last records of a trail nobody writes to stay unsigned. `checkpoint` signs the head of every trail that has records chained since its last checkpoint (reason `manual`) and anchors it as the core does. Run it from cron, as the server's OS user, for example every hour:

```
0 * * * * docker exec --user node <container> node bin/audit-chain.js checkpoint
```

On a native install: `cd <install dir> && node bin/audit-chain.js checkpoint --config <your config file>`, as the server's user. It opens the whole storage layer as `bin/admin.js` does, so it needs the core's configuration and its platform store; with SQLite it refuses a trail file that belongs to another OS user. `--user <id>` (repeatable) signs some trails only; `--reanchor` also sends the stored signed checkpoints to the anchor again. Exit 0: done; 1: a trail could not be signed or an anchor line failed; 2: the run could not start (no key configured, a bad configuration, an unknown trail).

### Upgrading, rolling back, turning it off

- **Upgrade every process of a core together, and every core of the platform.** A process of an earlier release writes records outside the chain; once a trail has a chain, `verify` reports each of them as a failure (`unchained-row`), never as a pass.
- **Records written before the upgrade** are "before the chain": the first chained record of each trail counts them, and `verify` reports them as information. Give the auditor the time the last process of the platform was upgraded (for `verify --chain-since`).
- **Rolling back** to a release without the chain: its records are outside the chain, and after upgrading again they are `unchained-row` in every trail that was chained; the chain continues from its head. With a [platform-trail retention](/customer-resources/admin-audit/#retention-with-the-audit-chain) set, such a release's retention removes records and leaves their chain rows: after upgrading again each is `row-missing` (a failure) for good, and the retention stops at the first of them. Set `audit.platformTrail.retentionDays` to `null` before rolling back, and set it back after upgrading again; otherwise explain those findings once.
- **Rolling back** to a release without the [accounts' retention](#retention-of-the-accounts-trails) (2.0.0-rc.108 or earlier): it does not cut the accounts' trails, and its `verify` reads an account's trail cut by a later release as `seq-gap`. Verify a store with the release that wrote it, or a newer one.
- **Turning it off:** `audit.chain.active: false` in every process, then a restart. In a trail that was chained, each record written while it was off is `unchained-row`; a trail never chained reads `no-chain` (a warning). Turned on again, the chain continues from its head; the records of the off period stay findings, to be explained. A retention does not cut a chained trail while the chain is off: each attempt writes its record outside the chain (one more `unchained-row`) and removes nothing. Set the retentions to `null` while the chain is off.
- What a retention and a restore do to the chain: [Retention with the audit chain](/customer-resources/admin-audit/#retention-with-the-audit-chain) (the platform trail), [Retention of the accounts' trails](#retention-of-the-accounts-trails) and [The audit chain on restore](/customer-resources/backup/#the-audit-chain-on-restore).

## Retention of the accounts' trails

From the release after open-pryv.io 2.0.0-rc.108. Each account's own trail (the record of who did what to its data) is kept by default, as before; nothing is removed on an upgrade. A retention is set per core, in the configuration files only (never through the [platform configuration](/customer-resources/platform-configuration/), so that an administration session cannot shorten the record of its own acts):

```yaml
audit:
  accountTrails:
    retentionDays: null   # default: kept. Else a whole number of days from 30 to 36500
```

- **Checks.** The boot and `bin/check-config.js` refuse any other value (`0` included: `null` is the only way to say "keep"). They warn under 365 days, when nothing could be removed (audit off, or `audit.storage.filter` not keeping `account.auditPruned`, the record each removal writes first), and when `audit.onUserDelete` is `keep`: the kept trails of erased accounts are cut too, so "keep" then means "kept `retentionDays` after each record". The boot logs `Audit retention: account trails cut at N days`.
- **Which period.** A long retention serves accountability (HIPAA 164.312(b) and 164.316(b)(2), whose six years are commonly applied to audit records; the accounting of disclosures of 164.528, which reaches back six years; ISO 27001 A.8.15); a short one serves storage limitation (GDPR Art.5(1)(e)). The choice is the controller's, written in its retention policy: **2190** days (six years) for a HIPAA-regulated core or when unsure. A core that serves an accounting of disclosures from the audit trail cannot answer for a period it has removed.
- **The pass.** After the platform trail's pass (after each [account auto-deletion sweep](/customer-resources/account-auto-deletion/)), once a day per core, every account trail whose oldest record is older than the retention plus 7 days is cut down to the retention: a record leaves 0 to 7 days after it reached the retention. Each cut first writes `account.auditPruned` in the account's own trail (no record, no removal; the account holder reads it with the rest of the trail, see the [audit logs guide](/guides/audit-logs/#the-retention-of-the-trail)), with the audit chain a prune anchor at the cut, then removes the oldest records. At most 20,000 records per trail and per pass and 5 minutes of work per sweep. A pass that removed something writes `admin.accountTrails.pruned` in the [platform trail](/customer-resources/admin-audit/) (counts only, no account id).
- **The first backlog, by hand.** The pass is sized for the records of a day. Remove what is due first with `node bin/admin.js audit prune-users --days <n> --dry-run`, then `--yes`, as the server's OS user (`docker exec --user node <container> ...`): `--user <id>` for some accounts only; cuts of at most 100,000 records, each recorded in its account's trail first; never later than the retention allows (none set: 30 days ago at the latest), never while the daily pass runs; it stops after `--max-minutes` (default and at most 50): run it again. `--dry-run` counts by time and says "at most". Exit 0: done or nothing due; 1: a trail refused, failed or not opened; 2: not started. Measured on a laptop: about 18,000 records a second on PostgreSQL, 21,000 on SQLite.
- **A trail whose records were removed by other means is never cut.** Records of a chained trail removed without a prune anchor (by hand, by SQL, or by a script calling the audit storage's removal methods without the seq ceiling) are a `seq-gap` for good at `verify`, and the retention refuses such a trail on every core, with or without a checkpoint key: nothing is removed from it, it keeps growing, and the pass logs one ERROR per pass with their count and the first ten ids. A script of your own that removes old audit records must pass the ceiling `0` as third argument to both calls (`pruneRange(before, max, 0)`, `pruneThrough(boundary, limit, 0)`); once the key is set, stop it.
- **Restored records** are chained after the trail's own, with their old times, and wait for the records chained before them: a restored record leaves at the latest `retentionDays + 7` days after the restore (plus one pass per 20,000 records), so it can stay up to one retention period longer than its own age says.
- **What it gives up.** The removed records are gone from the core; a prune anchor proves that the range verified when it was cut and how many went, not what they said. Backups keep what they held: a retention on the core does not reach them. On a core without a checkpoint key every cut reads `unsigned-cut`: it vouches for nothing against someone who can write the store. Whoever can edit a core's configuration files can shorten the retention: the trace is the record of each cut (it states `retentionDays`), the boot log line and the floor of 30 days. Stored checkpoints are never removed: their times, up to one an hour while an account is written to, outlive the records. An idle trail ends as one record: the record of its last cut, cut in turn every `retentionDays + 7` days, which is not activity on the account.
- **The auditor.** `verify` reads an account's trail from its latest prune anchor. Give it the public keys: without `--pubkey`, a deletion of an account's oldest records dressed as a cut reads as a warning (`unsigned-cut`) only. A core whose policy is to keep its accounts' trails is verified with `--no-account-cuts` (any cut a failure, `unexpected-cut`), `--pubkey` and `--anchors`. See [Checking a trail offline](/guides/audit-logs/#checking-a-trail-offline).
- **Disk space on SQLite.** The audit files keep their size after a removal (the freed space is reused, so they stop growing). To give the space back, rewrite a file with SQLite's `VACUUM` **with the core stopped** (required for a file of 1 GB or more): during a `VACUUM` every audit write to that account waits, and one that waits more than about 9 seconds is stored outside the chain, more than about 18 seconds lost. The procedure, the commands and the measures are in the open-pryv.io page [docs/audit-chain.md](https://github.com/pryv/open-pryv.io/blob/master/docs/audit-chain.md#sqlite-disk-space-and-trails-stored-out-of-time-order). On SQLite an account restored from a backup reordered by another tool (records stored far from their time order) makes a removal step wait for the disk inside the API process: cut such a trail with `prune-users --user <id>`. A backup made by `bin/backup.js` is not this case.
- **PostgreSQL.** Keep autovacuum on for the audit tables; after a bulk load made with it off, run `ANALYZE audit_events, audit_chain;`.


## Filtering

For both outputs, you define which API method is logged by filtering per [method-id](/reference/#method-ids). The two filter blocks share the same shape; they live under `audit.storage.filter` and `audit.syslog.filter` in `override-config.yml`.

```yaml
audit:
  active: true
  storage:
    filter:
      methods:
        include: ['accesses.create', 'events.all']
        exclude: ['events.get']
  syslog:
    filter:
      methods:
        include: ['all']
        exclude: []
```


## Rules

### You must specify at least one of them

At least one of `include` / `exclude` must contain a valid value.

### You can aggregate per resource

The Pryv.io [API method ids](/reference/#method-ids) are built in the format `{resource}.{verb}`, for example: `events.get`.
Audit filters accept aggregation of all methods for a particular resource using `all` for the verb, for example: `events.all`.

The resource must be a whole name: `accesses.all`, `events.all`. From open-pryv.io 2.0.0-rc.90 an entry whose resource is only the start of a name (`a.all`, `event.all`) or a method without a resource (`callBatch.all`) refuses the boot, as an entry naming no resource (`something.all`) already did; earlier releases accepted it with a boot warning, and it selected nothing.


## Examples

### log everything

```yaml
audit:
  storage:
    filter:
      methods:
        include: ['all']
        exclude: []
```

### log nothing

```yaml
audit:
  storage:
    filter:
      methods:
        include: []
        exclude: ['all']
```

### log a few API methods

```yaml
audit:
  storage:
    filter:
      methods:
        include: ['accesses.create', 'accesses.delete']
        exclude: []
```

### log everything, but a few

```yaml
audit:
  storage:
    filter:
      methods:
        include: ['all']
        exclude: ['events.get']
```

### log all events methods, but get

```yaml
audit:
  storage:
    filter:
      methods:
        include: ['events.all']
        exclude: ['events.get']
```


## Syslog

**Introductory notes about syslog:**

*The syslog protocol uses a socket to transmit messages. For Linux, this socket is a `SOCK_STREAM` UNIX socket identified by the name `/dev/log`. The syslog daemon on Ubuntu is `rsyslogd`; its configuration files are located in `/etc/rsyslog.conf` and `/etc/rsyslog.d/`. In particular, the default logging rules can be found in `/etc/rsyslog.d/50-default.conf`. These rules typically tell to which actual log files the socket messages will be piped (e.g. `/var/log/syslog`), according to the message type (see the [Syslog wiki](https://en.wikipedia.org/wiki/Syslog) for more details about Facility and Severity levels).*

When activated, Pryv.io writes to the host machine's syslog. This is useful to enable security logging for actions such as blocking an IP address after too many forbidden requests using tools like [fail2ban](https://www.fail2ban.org/wiki/index.php/Main_Page).

Syslog options are configured under `audit.syslog.options`:

```yaml
audit:
  syslog:
    options:
      host: localhost
      #port: 514
      protocol: unix
      #path: /dev/log         # defaults to /dev/log on Linux
      localhost: ''
      app_name: pryv-audit
```

A Pryv.io audit log will look like this in the syslog:

```
Oct 26 14:58:46 co1-pryv-li pryv-audit[57]: ck6j759f000011ps2octzo1ds audit-log/pryv-api createdBy:system ["access-ck6j78uj600011ss2neygkpub","action-events.get"] {"source":{"name":"http","ip":"85.5.192.175"},"action":"events.get","query":{"toTime":"9900000000","fromTime":"-9900000000","limit":"1","sortAscending":"true","state":"all"}}
```

### Templating

Templates live under `audit.syslog.formats.<key>`. The `default` key is the fallback template applied to every audit event whose type has no dedicated entry:

```yaml
audit:
  syslog:
    formats:
      default:
        template: "{userid} {type} createdBy:{createdBy} {streamIds} {content}"
        level: notice
```

Available placeholders: `{userid}`, `{type}`, `{createdBy}`, `{streamIds}`, `{content}`. `level` is one of `notice`, `warning`, `error`, `critical`, `alert`, `emerg`.

Audit event types emitted by the core:

- `audit-log/pryv-api` — successful API call
- `audit-log/pryv-api-error` — errored API call
- `audit-log/oauth`, `audit-log/sso`, `audit-log/mfa`, `audit-log/external-id`, `audit-log/account-auto-deletion`: events of these parts of the server
- `audit-log/access`: an access the server itself created, changed or deleted (from 2.0.0-rc.90)
- `audit-log/account`: the creation of the account (`account.created`, from open-pryv.io 2.0.0-rc.90), its deletion (`account.deleted`) and its restore (`account.restored`), from 2.0.0-rc.91

You can define a dedicated template for either (the map key matches the part after `audit-log/`, e.g. `pryv-api-error`).

### Plugin format

Instead of a template string, a format entry can point at an external JavaScript plugin that returns `{ level, message }` (or `null` to skip):

```yaml
audit:
  syslog:
    formats:
      pryv-api-error:
        plugin: 'plugins/audit-error-formatter.js'
```

Paths are resolved relative to the core root.


## Support

You can get in touch with Pryv's support at [Open Pryv - Issues and questions](https://github.com/pryv/open-pryv.io/issues).


## Performance

Both syslog and storage logging require additional processing — we recommend activating logging only for the methods that require it.


## v1 → v2 config mapping

For operators migrating from v1:

| v1 `platform.yml` variable | v2 key in `override-config.yml` |
|---|---|
| `AUDIT_STORAGE_FILTER` | `audit.storage.filter` |
| `AUDIT_SYSLOG_FILTER` | `audit.syslog.filter` |
| `AUDIT_SYSLOG_FORMAT` | `audit.syslog.formats.default` |

In v1 the filter payload was a JSON-encoded string edited through the admin panel's *Audit settings* tab; in v2 it is plain YAML under the unified config file.


## v1 procedure (legacy)

In v1 the audit pipeline was split across two extra Docker containers in front of and behind the cores:

* **`pryv/router`** sat between NGINX and the cores (`upstream core_server { server core_router:1337; }`), tagged each request with the resolved username, and fanned writes out to `--core-audit core:3000 --core-audit core:3001`. Logging level was set with `ROUTER_LOG=info`.
* **`pryv/audit`** ran as a separate process on `:5000`, configured through `core/audit/conf/audit.json` (`core.url`, `dataFolder=/app/data`, `http.port=5000`, `logs.{prefix,console,file}`).
* **rsyslog** wrote per-username files at `/var/log/pryv/audit/%programname%/%$.username%/audit.log`, rotated monthly with `rotate 12 missingok notifempty`.
* The list of audited methods, the syslog format and the storage filter were edited through the **admin panel** *Audit settings* tab and stored as JSON-encoded strings in `config-leader/conf/platform.yml` under `AUDIT_STORAGE_FILTER`, `AUDIT_SYSLOG_FILTER` and `AUDIT_SYSLOG_FORMAT`.

None of those processes or paths exist in v2 — the audit subsystem is in-process inside the core binary, configured via the `audit.*` keys covered above. The mapping table in the previous section translates each v1 variable to its v2 key.
