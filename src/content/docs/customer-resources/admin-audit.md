---
title: 'Administration audit trail'
description: "The platform trail of Pryv.io: what each core records of the administration acts, who acted and on what, how to read it (GET /system/admin/audit, bin/admin.js audit tail), what it holds by default, how long it is kept (audit.platformTrail.retentionDays) and how to export it (bin/admin.js audit export)."
---


Each core records the administration acts it serves in its own **platform trail**: who acted, with which grant, on what, and whether the act was done or refused. The trail is read with [`GET /system/admin/audit`](/reference-admin/#read-the-platform-trail) or, on the core's shell, with `node bin/admin.js audit tail`.

The platform trail comes with open-pryv.io 2.0.0-rc.92. Before it, the administration acts (setup, sessions, claim codes, roles, from 2.0.0-rc.91) reached the audit syslog channel only.

## What it holds

The platform trail is stored in the core's audit storage (the same storage as the accounts' own trails, see [audit setup](/customer-resources/audit-setup/)), under the reserved id `platform-trail`. It holds the audit records of the calls **without an account of this core** whose method id starts with `system.`: the account, core and status methods of `/system`, setup, administrator sessions, roles and claim codes, the platform configuration, the OAuth review, and from 2.0.0-rc.93 the invitation tokens, the observability settings and the DNS records (how many tokens, the fields written, the name and kinds of a record: never a token, an OTLP header nor a record value). Also recorded as administration acts:

- the acts of `bin/admin.js` (`admin.cli.role.granted`, `admin.cli.role.deleted`, `admin.cli.sessions.revoked`, `admin.cli.claimCode.created`, `admin.cli.setupCode.replaced`, `admin.cli.setup.finished`);
- the admin-key writes under `/reg`: `system.reg.servers.rename` (both core ids, the number of accounts and external ids moved), `system.reg.invitations.create` (how many, never a token nor its description), `system.reg.records.set` and `system.reg.records.delete` (the name and the kinds of record, not their values);
- an account erased with the admin key (`DELETE /users/{username}`, method `auth.delete`), done calls only.

Each act is recorded whether it was done or refused; a refused act keeps its subject and target. Among the reads, those of account data and of what an operator answers for are recorded: the accounts list (`system.listUsers`), an account's usage (`system.getUserInfo`) and an access (`system.getAccess`), both also written in the read account's own trail (`account.readByAdmin`) when it is on this core, the erasure ledger reads, the effective configuration, and the admin-key reads `GET /reg/admin/users/{username}` (`system.reg.users.get`, also in the account's own trail) and `GET /reg/admin/servers/{name}/users` (`system.reg.servers.users.list`). The other reads (status routes, setup status and checks, the role lists, the session read, the platform configuration, certificates, mail templates, the invitation, observability and DNS record lists, the OAuth review reads) are not recorded, nor was the trail read itself before 2.0.0-rc.96 (see [Reads of the trail](#reads-of-the-trail)). Refused administrator session and claim-code requests, which any account's personal token can make, are not stored under the default filter (name `system.adminSession.create` or `system.roles.claim` in it to keep them).

Besides the platform trail, an act of an administrator session is recorded in the administrator's own trail (`admin.act`) when that account is on this core, and a grant or a revocation in the grantee's (`admin.role.granted`, `admin.role.revoked`).

## A record

A record of the platform trail is an audit event (see the [audit logs guide](/guides/audit-logs/)) whose `content.record` says:

- **`subject`**: who acted. `{ via, userId?, sessionId?, role?, scope?, localGrant? }`, where `via` is `admin-key`, `session`, `setup` or `cli` (`osUser` for the shell tool); `userId` the administrator's account id; `sessionId` 16 characters identifying the session (never the token); `role` and `scope` the grant that gave the route's permission on this core; `localGrant: true` when it is one of this core's [local grants](/customer-resources/admin-roles/#local-policy).
- **`target`**: what the act names (an account, an access, a namespace, a core, a client...).
- **`diff`**: names and digests only. Never a request body, an address, a token or a secret value; a mail template body is recorded by its length and SHA-256. A grant, a revocation, a claim code (role, scope and lifetime, never the code), a claim and the first administrator name the account, the role and the scope.
- **`result`**, when the act has one.

**No username in clear.** An account is named by its id (when it is an account of this core) and by `usernameHash`, the keyed hash of its username under the erasure ledger's key (`accountErasure.ledger.hmacKey`, else derived from `auth.adminAccessKey`; without either key, by its id only). This holds in `target`, in `diff`, in the recorded query (the `search` of the accounts list becomes `searchHash`) and in the delegation stamp. Next to each keyed hash, `hashKeyId` names the key that made it, so records made before and after a key change are told apart. Set `accountErasure.ledger.hmacKey` explicitly to keep the hashes stable across an admin key rotation.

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

- Filters: `fromTime` and `toTime` (seconds, `toTime` inclusive), `methodId`, `subject` (an account id, `admin-key`, `setup` or `cli`), `target` (a value the act names: an account id, a username hash, a namespace...), `targetUsername` (the acts on the account of that username, matched by the keyed hash of the name; 503 when the core has no key to hash it).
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

**The pass.** With a retention, the pass that follows each [account auto-deletion sweep](/customer-resources/account-auto-deletion/) (one API worker per core) removes, at most once a day per core, the records older than the period, oldest first. At most 50,000 records go per pass; a larger backlog (the first pass after setting a retention on a long trail) goes over the following sweeps. Accounts' own audit trails are not affected. The pass is off when the key is `null`, when audit is off on the core, or when its audit storage does not keep the trail.

**The record of the removal.** Before removing anything, the pass writes one record in the trail itself, `admin.platformTrail.pruned`:

- `subject`: `{ via: "system" }`;
- `target`: `{ trail: "platform-trail" }`;
- `diff`: `{ retentionDays }`, the period applied;
- `result`: `cutoffTime` (seconds), `removed` (how many), `first` and `last` (time and id of the oldest and the newest record removed), `capped` (`true` when the pass stopped at its limit and the next one goes on), `exportRef` and `anchor` (reserved, `null`).

With `audit.syslog.active`, that record also reaches the audit syslog channel, out of reach of the cut. When the record cannot be written (audit storage failure, or audit filters that would not keep `admin.platformTrail.pruned`), **nothing is removed** and the core's log says why. A pass with nothing to remove writes nothing. The record names the period and the range, so a reader of the trail can always tell that older records existed and why they are gone. The records themselves go nowhere: export what you must keep first.

With SQLite audit storage, the trail's file does not shrink after a removal (its free pages are reused): run `VACUUM` on it with the core stopped if the space matters.

### Export it

**On a core's shell** (from open-pryv.io 2.0.0-rc.99), also while the API is down:

```
node bin/admin.js audit export --out <file> [--since <when>] [--until <when>]
```

- Writes the platform trail of this core, or a time range of it, as **JSON Lines**: one record per line, oldest first (records sharing a time by id), each the audit event as stored, keys in a fixed order, so that the same records give the same bytes on either audit engine. None of the paging limits of the route apply.
- `--since` is included and `--until` excluded (default: now); both take the forms of `audit tail` (`90m`, `12h`, `30d`, an ISO date). Consecutive exports therefore tile without overlap, for example a monthly cron job: `node bin/admin.js audit export --out /backups/trail-2026-11.jsonl --since 2026-11-01T00:00:00Z --until 2026-12-01T00:00:00Z`.
- **`<file>.manifest.json`** beside it holds the format (`pryv-platform-trail-export/1`), the core id, the server version, the range, the count, the first and last record, the **SHA-256** of the file, and the `hashKeyId` values found (which key made the username hashes). `signature`, `keyId` and `chain` are reserved (`null`). The command also prints the digest.
- Both files are mode 0600, written under a temporary name and renamed when complete, the manifest last: a manifest on disk means a complete export. An existing file is never overwritten.
- **The export is recorded in the trail** (`admin.cli.trail.exported`, subject `cli` with the OS user; `result`: the range, the count, the first and last record and the SHA-256; never the file path). An export whose record cannot be written is refused before anything is written. With syslog on, the digest is witnessed there too.
- Run it as the server's user: with SQLite audit storage, a trail file of another OS user is refused, as for `audit tail` (in a container: `docker exec --user node <container> node bin/admin.js audit export ...`). With SQLite audit storage and no trail file yet, it prints that nothing was exported and writes no file (nor a record). It is refused when audit is off on the core or its audit storage does not keep the trail.

Run the export at a shorter period than the retention, so that every record reaches the archive before the pass removes it; the server does not check that an export was made before it prunes. To make the archive tamper-evident, sign the manifest with your own tool (minisign, gpg, cosign) and keep both files on write-once storage. **The archive is personal data too** (administrators' and accounts' ids, keyed username hashes, the IP addresses of opted-in public calls): keep it under the same retention policy as the trail; pruning the trail while keeping every export forever does not limit storage.

**Over HTTP**, read `GET /system/admin/audit` page by page on each core (by time windows with `fromTime` and `toTime`). With `audit.syslog.active`, each record also reaches the audit syslog channel, where your own log retention applies.

**Upgrade note:** the administration acts, which reached syslog only, are now also stored: the audit storage grows with the administration traffic.
