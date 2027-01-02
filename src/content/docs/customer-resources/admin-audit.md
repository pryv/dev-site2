---
title: 'Administration audit trail'
description: "The platform trail of Pryv.io: what each core records of the administration acts, who acted and on what, how to read it (GET /system/admin/audit, bin/admin.js audit tail), what it holds by default, how long it is kept (audit.platformTrail.retentionDays), how to export it (bin/admin.js audit export) and how to remove old records by hand (bin/admin.js audit prune)."
---


Each core records the administration acts it serves in its own **platform trail**: who acted, with which grant, on what, and whether the act was done or refused. The trail is read with [`GET /system/admin/audit`](/reference-admin/#read-the-platform-trail) or, on the core's shell, with `node bin/admin.js audit tail`.

The platform trail comes with open-pryv.io 2.0.0-rc.92. Before it, the administration acts (setup, sessions, claim codes, roles, from 2.0.0-rc.91) reached the audit syslog channel only.

## What it holds

The platform trail is stored in the core's audit storage (the same storage as the accounts' own trails, see [audit setup](/customer-resources/audit-setup/)), under the reserved id `platform-trail`. It holds the audit records of the calls **without an account of this core** whose method id starts with `system.`: the account, core and status methods of `/system`, setup, administrator sessions, roles and claim codes, the platform configuration, the OAuth review, and from 2.0.0-rc.93 the invitation tokens, the observability settings and the DNS records (how many tokens, the fields written, the name and kinds of a record: never a token, an OTLP header nor a record value), and from 2.0.0-rc.99 the [restart of a core's workers](/customer-resources/platform-configuration/#restarting-the-workers-of-a-core) (`system.coreWorkers.restart`, the core id), and from 2.0.0-rc.106 a [core opened or closed to new accounts](/customer-resources/platform-configuration/#closing-a-core-to-new-accounts) (`system.cores.setAvailability`, the core id, `available` and `closed` before and after), and from 2.0.0-rc.107 the writes of a core's [per-core rows](/customer-resources/platform-configuration/#per-core-rows-values-of-one-core) (`system.coreConfig.set`, `system.coreConfig.delete`, `system.coreConfig.seed`: the key, the core id as `target.coreId`, the values before and after, a fingerprint for a sensitive value), and from 2.0.0-rc.108 `force: true` in the record of a removal of a platform row or a core's row asked with `force=true` ([Removing the row of a value the boot requires](/customer-resources/platform-configuration/#removing-the-row-of-a-value-the-boot-requires); a removal not forced has no such field), and from 2.0.0-rc.109 the writes and removals of a [secret](/customer-resources/platform-configuration/#secrets-in-the-platform-store) of either kind of row with `secret: true` and `before` / `after` as `{ set, fingerprint }` (never a value, a length or a destination), plus `clearSecrets` (the credentials a change of their destination removed) and `notClearedSecrets` (those whose removal failed) on the write of a destination key. Also recorded as administration acts:

- the acts of `bin/admin.js` (`admin.cli.role.granted`, `admin.cli.role.deleted`, `admin.cli.sessions.revoked`, `admin.cli.claimCode.created`, `admin.cli.setupCode.replaced`, `admin.cli.setup.finished`, and from 2.0.0-rc.117 `admin.cli.token.revoked`);
- from 2.0.0-rc.117, the [script tokens](/customer-resources/administrators/#script-tokens): the mint (`system.adminTokens.create`: target `{ tokenId, userId }` with the holder's account id, `diff` `{ tokenName, permissions, expiresAt }`) and the revocation (`system.adminTokens.delete`), never the secret nor its hash (the list, `system.adminTokens.list`, is a read and is not recorded); and `admin.token.refused`, a known token refused at use (target `{ tokenId, methodId }`, the route's method id; `result` `{ status: 404, reason }`, `reason` one of `route`, `permission`, `holder`, `core-policy`, `expired`, `revoked`, `ttl-cap`, `origin`, `setup-pending`), at most one record per token and reason per minute in each API process, the next one with `result.suppressed` (how many were left out), also on a core that takes no token; a value naming no token is a log line only. An audit filter that lists method ids one by one must add these ids to keep them;
- from 2.0.0-rc.101, each lowering or removal of the erasure ledger's retention in the platform store by `bin/platform-config.js --shorten-ledger-retention` (`admin.cli.platformConfig.ledgerRetentionShortened`: the key, the values before and after, `shortening: true`, subject `cli` with the OS user); the tool does nothing when it cannot write this record. See [the erasure ledger's retention](/customer-resources/platform-configuration/#the-erasure-ledgers-retention-only-lengthens);
- from 2.0.0-rc.106, each `hostings` hierarchy written by `bin/platform-config.js --allow-orphans` that left a core's hosting or an active administrator grant's scope out (`admin.cli.platformConfig.orphansAllowed`: the cores and grants left out, 20 of each at most with their totals, subject `cli` with the OS user); the tool does nothing when it cannot write this record. See [The hostings hierarchy](/customer-resources/platform-configuration/#the-hostings-hierarchy);
- from 2.0.0-rc.107, each write of a core's per-core rows by `bin/platform-config.js` on that core's shell: `core set` and `import --with-core-rows` (`admin.cli.coreConfig.set`), `core unset` (`admin.cli.coreConfig.unset`; from 2.0.0-rc.108 with `force: true` when run with `--force`), with `target: { coreId, key }` and the values before and after, and `core prune` (`admin.cli.coreConfig.prune`: the core id and how many rows were removed), subject `cli` with the OS user. When the tool cannot write the record, up to 2.0.0-rc.112 the row was written anyway and the tool exited with code 3; from 2.0.0-rc.113 the write is refused, nothing written (exit code 1), unless `--force` (exit code 3, the record missing), and the same holds for the secret writes, the re-keys and the OpenID Connect signing-key acts of the tool (see [Run it as the server's user](/customer-resources/platform-configuration/#run-it-as-the-servers-user)). See [Per-core rows: from a core's shell](/customer-resources/platform-configuration/#from-a-cores-shell);
- from 2.0.0-rc.109, each write or removal of a secret by `bin/platform-config.js` (`set --secret`, `core set --secret`, and the other commands that write or remove a secret: `admin.cli.platformConfig.set` and `.unset` for a platform row, `admin.cli.coreConfig.set` and `.unset` for a row of this core), by fingerprint, with `secret: true`, subject `cli` with the OS user. See [Secrets from a core's shell](/customer-resources/platform-configuration/#secrets-from-a-cores-shell);
- from 2.0.0-rc.110, each run of `bin/platform-config.js secrets rekey` (`admin.cli.platformConfig.rekey`) and `core secrets rekey` (`admin.cli.coreConfig.rekey`, with `target.coreId`) that sealed something again: `rekey: true`, each key with its fingerprint before and after, the rows left, the telemetry headers' outcome, and `failed` when a store error stopped the run; never a key nor a value. See [Sealing the secrets again after a change of key](/customer-resources/platform-configuration/#sealing-the-secrets-again-after-a-change-of-key). The API writes of the same release are recorded under their method ids: `system.ssoProviders.set` and `.delete` (a core's sign-in providers, by fingerprint), `system.observability.setHeaders` and `.clearHeaders` (the OTLP headers as `{ set, count, fingerprint }`, and the endpoint they are bound to);
- from 2.0.0-rc.100, each run of `bin/admin.js cmc audit-peers` (`admin.cli.cmc.peersAudited`: counts per verdict, and the account id with `--username`; never a user name, a counterparty nor a host);
- from 2.0.0-rc.107, each run of `bin/admin.js delegation audit-delegates` (`admin.cli.delegation.delegatesAudited`: counts, and the account id with `--username`); the tool refuses to run when it cannot write this record. See [Delegation relationships](/customer-resources/administrators/#delegation-relationships-delegation-audit-delegates);
- from the open-pryv.io release after 2.0.0-rc.115, each run of `bin/admin.js users list` (`admin.cli.users.listed`: the fields asked for, the output format and the number of accounts listed; never a user name nor an email), written before the list is printed; the tool refuses to run, and prints nothing, when it cannot write this record. See [The account list for scripts](/customer-resources/administrators/#the-account-list-for-scripts-users-list);
- the admin-key writes under `/reg`: `system.reg.servers.rename` (both core ids, the number of accounts and external ids moved), `system.reg.invitations.create` (how many, never a token nor its description), `system.reg.records.set` and `system.reg.records.delete` (the name and the kinds of record, not their values);
- an account erased with the admin key (`DELETE /users/{username}`, method `auth.delete`), done calls only.

Each act is recorded whether it was done or refused; a refused act keeps its subject and target. Among the reads, those of account data and of what an operator answers for are recorded: the accounts list (`system.listUsers`), an account's usage (`system.getUserInfo`) and an access (`system.getAccess`), both also written in the read account's own trail (`account.readByAdmin`) when it is on this core, the erasure ledger reads, the effective configuration, and the admin-key reads `GET /reg/admin/users/{username}` (`system.reg.users.get`, also in the account's own trail) and `GET /reg/admin/servers/{name}/users` (`system.reg.servers.users.list`), and from 2.0.0-rc.101 `GET /reg/admin/invitations` (`system.reg.invitations.list`: how many were listed, never a token). The other reads (status routes, setup status and checks, the role lists, the session read, the platform configuration (from 2.0.0-rc.99 also its history, and a write sent with `validateOnly`, which writes nothing; from 2.0.0-rc.107 likewise a core's per-core rows), the state of a workers restart, certificates, mail templates, the invitation list of `/system/admin/invitations`, the observability and DNS record lists, the OAuth review reads) are not recorded, nor was the trail read itself before 2.0.0-rc.96 (see [Reads of the trail](#reads-of-the-trail)). Refused administrator session and claim-code requests, which any account's personal token can make, are not stored under the default filter (name `system.adminSession.create` or `system.roles.claim` in it to keep them).

Besides the platform trail, an act of an administrator session is recorded in the administrator's own trail (`admin.act`) when that account is on this core, and a grant or a revocation in the grantee's (`admin.role.granted`, `admin.role.revoked`). From 2.0.0-rc.117 the holder of a script token gets `admin.token.created` and `admin.token.revoked` in its own trail, and `admin.act` with the token id for each use, when that account is on this core.

## A record

A record of the platform trail is an audit event (see the [audit logs guide](/guides/audit-logs/)) whose `content.record` says:

- **`subject`**: who acted. `{ via, userId?, sessionId?, role?, scope?, localGrant? }`, where `via` is `admin-key`, `session`, `setup`, `cli` (`osUser` for the shell tool) or, from 2.0.0-rc.117, `admin-token` (a [script token](/customer-resources/administrators/#script-tokens): with `tokenId` and `tokenName`, the holder as `userId`, and the grant's `role` and `scope`; audit access id `admin-token`); `userId` the administrator's account id; `sessionId` 16 characters identifying the session (never the token); `role` and `scope` the grant that gave the route's permission on this core; `localGrant: true` when it is one of this core's [local grants](/customer-resources/admin-roles/#local-policy).
- **`target`**: what the act names (an account, an access, a namespace, a core, a client...).
- **`diff`**: names and digests only. Never a request body, an address, a token or a secret value; a mail template body is recorded by its length and SHA-256. A grant, a revocation, a claim code (role, scope and lifetime, never the code), a claim and the first administrator name the account, the role and the scope.
- **`result`**, when the act has one.

**No username in clear.** An account is named by its id (when it is an account of this core) and by `usernameHash`, the keyed hash of its username under the erasure ledger's key (`accountErasure.ledger.hmacKey`, else derived from the [key root](/customer-resources/administrators/#the-key-root-and-rotating-the-admin-key), `auth.keyRoot` from 2.0.0-rc.108, else `auth.adminAccessKey`; without any of them, by its id only). This holds in `target`, in `diff`, in the recorded query (the `search` of the accounts list becomes `searchHash`) and in the delegation stamp. Next to each keyed hash, `hashKeyId` names the key that made it, so records made before and after a key change are told apart. Set `accountErasure.ledger.hmacKey` explicitly to keep the hashes stable across an admin key rotation.

Whatever selected a record, the stored copy holds no error message in clear: `content.message` is dropped (it may quote the input); `content.id` says what was refused, and a refused handler route keeps its `HTTP <status>`. Syslog keeps the record as before. A public call opted in (below) keeps the caller's IP address.

## Which calls it keeps: `audit.platformTrail.filter`

```yaml
audit:
  platformTrail:
    filter:
      methods:
        include: ['admin-acts']
        exclude: []
```

The filter has the semantics of the other [audit filters](/customer-resources/audit-setup/#filtering) and applies together with `audit.storage.filter`. The default, `admin-acts`, keeps the administration acts above, without the refused setup-code tries (`system.setup.createSession` refusals). Public traffic without an account (`auth.register`, `auth.emailChallenge*`, the `oauth.*` events without a user, `sso.refused`, `mfa.recover`) stays in syslog only unless named, for example `include: ['admin-acts', 'auth.register']`, or `['all']` for every call without an account. Naming `system.setup.createSession` keeps its refusals; naming `auth.delete` keeps the deletions by the holder and the refused ones too. A refused `POST /system/admin/cores/ack` (anyone can call it) is logged, never stored. Boot and `bin/check-config.js` refuse a malformed filter and warn about names that select nothing.

## Reading it

**Over HTTP**, with `audit:read` (roles `owner` and `auditor`), or the admin key in scope `full`: [`GET /system/admin/audit`](/reference-admin/#read-the-platform-trail).

- Filters: `fromTime` and `toTime` (seconds, `toTime` inclusive), `methodId`, `subject` (an account id, `admin-key`, `setup`, `cli`, or from 2.0.0-rc.117 `admin-token`: the uses of script tokens), `target` (a value the act names: an account id, a username hash, a namespace...), `targetUsername` (the acts on the account of that username, matched by the keyed hash of the name; 503 when the core has no key to hash it).
- **`targetUsername` needs `users:read` too** (from 2.0.0-rc.93): an administrator session without `users:read` on this core gets `403 forbidden` (`data.permission: "users:read"`) and searches by the account id with `target` instead. The stock roles that hold `audit:read` (`owner`, `auditor`) also hold `users:read`: the rule bites where a [local policy](/customer-resources/admin-roles/#local-policy) withholds it (`requireLocalScope`). Request logs leave the `targetUsername` and `search` values out, and the account name in the path of the administration reads and acts on an account (from 2.0.0-rc.93).
- Most recent first. `limit` (default 100, at most 1000), `skip` (at most 10000: read further by narrowing `toTime`). `skip` and `limit` count matching records; `hasMore` says whether more may follow.
- With a `subject` or `target` filter, at most 20 000 records are read per page. When that stops the read before the page is full, the answer carries `scanLimitReached: true` and `scannedToTime`, the time of the last record read: continue with `toTime` set to it and `skip: 0`, and drop by `id` the records already read (records sharing that time come again).
- Each core answers for its own trail: read every core (`GET /system/admin/cores` lists them).
- 503 when audit is off on that core or its audit storage does not keep the trail.

**On a core's shell**, also while the API is down: `node bin/admin.js audit tail [--method <id>] [--account <userId> | --username <name|->] [--since 90m|12h|30d|<ISO date>] [--limit <n>]` prints the last records (20 by default, at most 1000), oldest first, one line each: time, method id, done or refused (with the error id), who (via, account id, role and scope) and the target. `--username <name>` (from 2.0.0-rc.92) keeps the acts on the account of that name; from 2.0.0-rc.93, `--account <userId>` does the same by the account id, and `--username -` reads the name from the standard input, so that it stays out of the shell history.

**To look for the acts on one account**, give its id (an account of this core) or its username hash as `target`, or its name as `targetUsername` (with `users:read`); on the shell, `--account` or `--username -`.

### Reads of the trail

From open-pryv.io 2.0.0-rc.96, reads of the platform trail are recorded in that trail, as `system.audit.read`: the first read (`GET /system/admin/audit`) of an administrator session (or of the admin key, or the setup session) with a given filter set (`methodId`, `subject`, `target`, `targetUsername`) in an hour on that core; paging and refreshing add nothing. The record holds who read (as every administration record) and the filters, never the results nor a time range: the hour's window covers every range read with the same filters. A filter naming an account is recorded by the account id when it is an account of this core (also as the record's `target`, so `?methodId=system.audit.read&target=<id>` lists who read about it), any other `target` value by its keyed hash (`targetHash`), a `targetUsername` by its keyed hash (`usernameHash`, `hashKeyId`), never in clear. A refused read is not recorded.

## How long it is kept

By default the platform trail is kept until you remove it. It holds, by default, the administration acts only (setup, sessions, roles and claim codes, configuration changes, account administration, OAuth reviews and the admin-key writes under `/reg`): one record per act, so its size follows the administration activity of the platform, not the accounts' traffic. Opting public calls in through `audit.platformTrail.filter` makes it grow with that traffic.

The trail outlives the accounts it names: it is outside their erasure (an account appears in it by id and keyed username hash only). It is not part of an account backup, and a restore refuses `platform-trail` as an account id (in the backup or as the id an account is remapped to).

### Retention: `audit.platformTrail.retentionDays`

From open-pryv.io 2.0.0-rc.99, each core can remove the records of its platform trail older than a period you set:

```yaml
audit:
  platformTrail:
    retentionDays: null   # default: kept. Else a whole number of days from 30 to 36500
```

- **Per core, in the configuration files only.** The key is not part of the [platform configuration](/customer-resources/platform-configuration/): `/system/admin/platform-config` refuses it, so that an administrator session cannot shorten the record of its own acts. Set it on each core; cores under different rules may keep different periods.
- **`null` is the only way to say "keep".** The boot and `bin/check-config.js` refuse `0`, a value under 30 or over 36500, a fraction and a text. They warn when the period is under 365 days, and when the trail keeps public calls (a filter naming anything besides `admin-acts`) with no retention.
- **Which period.** The one your security policy and your regulators ask for. Without a stricter rule: **2190** days (six years) for a HIPAA-regulated core, or when you do not know yet; **1095** days otherwise; under 365 days, write down why. The same period applies to every record of the trail (there is no shorter period for opted-in public calls). State it where you document your other retention periods (records of processing, privacy notice).

**The pass.** With a retention, the pass that follows each [account auto-deletion sweep](/customer-resources/account-auto-deletion/) (one API worker per core) removes, at most once a day per core, the records older than the period, oldest first. At most 50,000 records go per pass; a larger backlog (the first pass after setting a retention on a long trail) goes over the following sweeps. Accounts' own audit trails are not affected: from 2.0.0-rc.109 they have a retention of their own ([Retention of the accounts' trails](/customer-resources/audit-setup/#retention-of-the-accounts-trails)), whose pass follows this one. The pass is off when the key is `null`, when audit is off on the core, or when its audit storage does not keep the trail.

**The record of the removal.** Before removing anything, the pass writes one record in the trail itself, `admin.platformTrail.pruned`:

- `subject`: `{ via: "system" }` (the pass) or `{ via: "cli", osUser }` (a [removal by hand](#remove-by-hand));
- `target`: `{ trail: "platform-trail" }`;
- `diff`: `{ retentionDays }`, the period applied (`null`: none), with `before` (seconds) for a removal by hand and `pruneOnlyExported: true` when the [export watermark](#remove-only-what-was-exported) is on;
- `result`: `cutoffTime` (seconds), `removed` (how many), `first` and `last` (time and id of the oldest and the newest record removed), `capped` (`true` when the pass stopped at its limit and the next one goes on), `exportRef` (the newest recorded export whose range holds all the removed records: record id, SHA-256, range, count; `null` when no single export does), `exportedUntil` (with the export watermark: where the recorded exports stop), `trigger` (`pass` or `cli`) and `anchor`: from open-pryv.io 2.0.0-rc.108, with the [audit chain](/customer-resources/audit-setup/#the-audit-chain-tamper-evidence) on, the prune anchor at the cut (see [Retention with the audit chain](#retention-with-the-audit-chain)); `null` when the chain is off, as in earlier releases.

With `audit.syslog.active`, that record also reaches the audit syslog channel, out of reach of the cut. When the record cannot be written (audit storage failure, or audit filters that would not keep `admin.platformTrail.pruned`), **nothing is removed** and the core's log says why. A pass with nothing to remove writes nothing. The record names the period and the range, so a reader of the trail can always tell that older records existed and why they are gone. The records themselves go nowhere: export what you must keep first, or turn on the export watermark below.

With SQLite audit storage, the trail's file does not shrink after a removal (its free pages are reused): run `VACUUM` on it with the core stopped if the space matters.

### Retention with the audit chain

From open-pryv.io 2.0.0-rc.108 the platform trail is chained like every audit trail ([the audit chain](/customer-resources/audit-setup/#the-audit-chain-tamper-evidence), on by default). Removing its oldest records then removes the start of its chain, so each removal leaves a **prune anchor**: a checkpoint of the chain at the cut, from which `node bin/audit-chain.js verify` starts the platform trail's chain. Signed, the anchor vouches for the cut to whoever holds the core's public key; unsigned (a hash-only core) it does not (`unsigned-cut`):

- **The cut is a position in the chain, not a time.** The pass picks the records old enough, oldest first, then removes only those chained up to the highest position below which every chained record is old enough, plus the old records outside the chain. No chained record is ever kept below a cut: a record with an old time chained after a newer one waits until the cut reaches it, so a pass may remove fewer records than the retention alone would.
- **What goes is checked before anything is signed.** Every record from the previous anchor up to the cut is checked against its hash and its link, and every stored checkpoint of the range. A record left at or below the previous anchor (the rest of a removal stopped before its end, or whatever someone who planted an anchor put there) goes too: it is checked against its own hash only, since nothing links it to what was removed before (`verify` reports such rows as `below-cut`). Then the pass writes the prune anchor (signed with the core's checkpoint key; unsigned on a hash-only core, which `verify` reports as the warning `unsigned-cut`), puts it in the record of the removal (`result.anchor`, with `from`, below), stores it, signs the head of the trail at once when it has a key, and only then removes. With a key configured, no signed head means no removal.
- **A failure of that check removes nothing.** The pass writes no record and no anchor; it logs an ERROR naming the position and the class of the first failure (`prune refused: <class>; N refused since start`), at every sweep, until the finding is dealt with; `bin/admin.js audit prune` prints the class and the position on standard error and exits 1. What the check does not cover, the links below the previous anchor and that anchor itself, stays for `verify` to report. Run `node bin/audit-chain.js verify --user platform-trail` on a copy of the store to read it.
- **A record dated in the future, or a chain row whose record is gone,** holds the retention back from that position: the log says so (INFO for a future date, which passes with time; WARN for a missing record, a `row-missing` finding to deal with as an incident).
- **`result.anchor.from`** says what the anchor vouches for below it: `genesis` or `prune-anchor` when the chain was whole, `gap` when it was not (positions missing, a `restart` inside the range, a genesis whose start values were lost, or the record of the previous anchor not found). Earlier anchors the pruning process could not verify with its own key (signed by an earlier key, or written before signing was turned on) are listed in `result.anchor.unverified`: `verify` given the public keys then needs each of them signed by a key it was given, else it reports a gap there (`seq-gap`) for good. **Give the auditor every public key the core ever signed with.**
- **`bin/admin.js audit prune --dry-run` counts by time only** and says "at most": the run itself may remove fewer.
- There is no selective deletion of audit records. Up to 2.0.0-rc.108 the accounts' own trails are never pruned; from the release after it they may be, by [their own retention](/customer-resources/audit-setup/#retention-of-the-accounts-trails), through the same code (an account's trail with chained records missing is then refused, where the platform trail is cut `from: gap`).

A signed prune anchor tells whoever holds the core's public key where the cut was made; like any checkpoint stored in the database, it can be removed or replaced by whoever can write the store, and only a copy kept outside the store (the [anchor](/customer-resources/audit-setup/#the-anchor)) shows that. The same holds for a rewrite of the removed range that also removed its stored checkpoints: the pass checks the range as `verify` would, no more, so it signs over such a rewrite and removes it from the store; only the anchor copy then shows it (`anchor-mismatch`). Details: [Retention with the chain](https://github.com/pryv/open-pryv.io/blob/master/docs/audit-chain.md#retention-with-the-chain) in open-pryv.io.

### Remove only what was exported

`audit.platformTrail.pruneOnlyExported` (from open-pryv.io 2.0.0-rc.99, per core, in the configuration files only, `false` by default) ties every removal to the exports recorded in the trail, for "archive six years, keep one year online":

```yaml
audit:
  platformTrail:
    retentionDays: 365
    pruneOnlyExported: true
```

- A removal then goes no further than the range the recorded exports (`admin.cli.trail.exported`) cover **without a gap from the oldest record**, and never past the retention. Consecutive exports join; a missing month stops the removals at its start until an export of it is recorded. With no such export nothing is removed, and the core's log says how many records wait.
- **Make the first export without `--since`**: it then holds everything before its `--until`. A first export that starts later than the oldest record covers nothing, and holds everything back.
- When the export records cannot be read, nothing is removed.
- The boot and `bin/check-config.js` refuse anything but `true` or `false`, and warn when it is on with no retention (the pass then removes nothing) or when the audit filters drop `admin.cli.trail.exported`.
- It shows that an export was made and recorded, not that the file is still kept or readable: that stays yours.

### Remove by hand

With no retention set, or to drain a backlog without waiting for the next pass (from open-pryv.io 2.0.0-rc.99):

```
node bin/admin.js audit prune --before <when> --dry-run
node bin/admin.js audit prune --before <when> --yes
```

- Removes the records of this core's platform trail strictly older than `<when>`, under the rules of the daily pass: oldest first, at most 50,000 per run (the command says when more are due), the record of the removal written and read back before anything goes (`trigger: "cli"`, with the OS user), the export watermark honoured.
- `<when>` is a duration (`400d`), a date (`2025-01-01`, read as 00:00 UTC) or an ISO 8601 date-time with its zone (`2025-01-01T00:00:00Z`). Anything else is refused: a date-time without a zone, trailing text, a day the month does not have.
- It is refused when `<when>` is later than the retention allows (with `retentionDays: null`: later than 30 days ago), when the record of the removal cannot be written or would not be kept, and while another removal of the core runs (the daily pass or another `audit prune`; after a run that was stopped, for at most one hour).
- `--dry-run` prints the cut, the count, the first and last record and what the watermark holds back, and writes nothing. With the audit chain on, the count is "at most": the run removes only up to the [cut in the chain](#retention-with-the-audit-chain). One of `--dry-run` and `--yes` is required. Run it as the server's user, as the export.

**A deletion path that exists with no key set.** The command applies the configuration it is started with: whoever can run it as the server's user can lower a configured retention down to the 30-day floor, or turn the watermark off, for that run. What holds whatever the files say: never a record younger than 30 days, only the oldest ones, and never without the record of the removal written first (with the `retentionDays` and `pruneOnlyExported` of that run). Restrict shell access as the server's user, watch for `admin.platformTrail.pruned` records with `trigger: "cli"`, and forward the audit syslog channel off the host if the record of a removal must survive a later one.

### Export it

**On a core's shell** (from open-pryv.io 2.0.0-rc.99), also while the API is down:

```
node bin/admin.js audit export --out <file> [--since <when>] [--until <when>]
```

- Writes the platform trail of this core, or a time range of it, as **JSON Lines**: one record per line, oldest first (records sharing a time by id), each the audit event as stored, keys in a fixed order, so that the same records give the same bytes on either audit engine. None of the paging limits of the route apply.
- `--since` is included and `--until` excluded (default: now); both take a duration (`90m`, `12h`, `30d`), a date (00:00 UTC) or an ISO 8601 date-time with its zone, read strictly as for `audit prune` (so does `audit tail --since`, from 2.0.0-rc.99). Consecutive exports therefore tile without overlap, for example a monthly cron job: `node bin/admin.js audit export --out /backups/trail-2026-11.jsonl --since 2026-11-01T00:00:00Z --until 2026-12-01T00:00:00Z`.
- **`<file>.manifest.json`** beside it holds the format (`pryv-platform-trail-export/1`), the core id, the server version, the range, the count, the first and last record, the **SHA-256** of the file, and the `hashKeyId` values found (which key made the username hashes). `signature`, `keyId` and `chain` are reserved (`null`). The command also prints the digest.
- Both files are mode 0600, written under a temporary name and renamed when complete, the manifest last: a manifest on disk means a complete export. An existing file is never overwritten.
- **The export is recorded in the trail** (`admin.cli.trail.exported`, subject `cli` with the OS user; `result`: the range, the count, the first and last record and the SHA-256; never the file path). An export whose record cannot be written is refused before anything is written. With syslog on, the digest is witnessed there too.
- Run it as the server's user: with SQLite audit storage, a trail file of another OS user is refused, as for `audit tail` (in a container: `docker exec --user node <container> node bin/admin.js audit export ...`). With SQLite audit storage and no trail file yet, it prints that nothing was exported and writes no file (nor a record). It is refused when audit is off on the core or its audit storage does not keep the trail.

Run the export at a shorter period than the retention, so that every record reaches the archive before the pass removes it; the server checks that an export was made before it prunes only with [`pruneOnlyExported`](#remove-only-what-was-exported). To make the archive tamper-evident, sign the manifest with your own tool (minisign, gpg, cosign) and keep both files on write-once storage. **The archive is personal data too** (administrators' and accounts' ids, keyed username hashes, the IP addresses of opted-in public calls): keep it under the same retention policy as the trail; pruning the trail while keeping every export forever does not limit storage.

**Over HTTP**, read `GET /system/admin/audit` page by page on each core (by time windows with `fromTime` and `toTime`). With `audit.syslog.active`, each record also reaches the audit syslog channel, where your own log retention applies.

**Upgrade note:** the administration acts, which reached syslog only, are now also stored: the audit storage grows with the administration traffic.
