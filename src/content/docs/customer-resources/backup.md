---
title: 'Pryv.io Backup'
description: How an operator backs up and restores a Pryv.io platform with the built-in bin/backup.js tool, including encrypted, incremental and raw-dump options.
---


This guide describes how the **operator** backs up a Pryv.io platform and restores from a backup — the disaster-recovery / migration story. For the **subject-facing** backup tools (what to point a data subject at when they file a DSAR / portability request), see [Subject Account Backup](/customer-resources/subject-account-backup/).

> **Since v2 (2026)** Pryv.io ships a built-in backup/restore tool, `bin/backup.js`. Prefer it over raw database dumps — it understands Pryv.io's data model, backs up per user, supports incremental runs, can verify integrity on restore, and can **encrypt its output on demand** so no plaintext personal/health data touches the backup media. For any backup that leaves the host (off-site, outsourced, or third-party storage) you should [encrypt it](#encrypting-the-backup). Raw database/filesystem dumps are still documented below as a disaster-recovery alternative for operators who need them (offline DB snapshots, block-level volume backups, etc.).

## Recommended: `bin/backup.js`

Run from the `open-pryv.io` repository root. The tool uses the same config files as the running core, so point `NODE_ENV` and `--config` at the same override you use in production.

### Full backup

```bash
NODE_ENV=production node bin/backup.js --output /backups/pryv-$(date +%Y%m%d)
```

The backup is a directory containing gzipped chunk files and a `manifest.json`. Default chunk size is 50 MB compressed — tune with `--max-chunk-size`.

A backup directory holds the backup only. Since 2.0.0-rc.86 a backup refuses to start in a directory that already holds other files (the leftovers of an interrupted full backup: remove them or use a new directory), and refuses to complete a run when a file appeared in its directory while it was written.

For any backup that leaves the host, add encryption — the recommended form encrypts to a recipient public key so the backup host holds no decryption secret:

```bash
NODE_ENV=production node bin/backup.js --output /backups/pryv-$(date +%Y%m%d) --recipient-pubkey recipient.pub.pem
```

See [Encrypting the backup](#encrypting-the-backup) for the key setup and the passphrase alternative.

### Incremental backup

Point `--output` at an existing backup directory and add `--incremental`. The tool exports, per user, only what changed since the previous run, and writes it **next to** the earlier runs, never over them:

```bash
node bin/backup.js --output /backups/pryv-rolling --incremental
```

If the directory does not yet contain a backup, the tool takes a full backup instead.

A backup directory is a **chain**: the full backup at its root, then one `incrementals/<runId>/` directory per incremental run, each with its own `manifest.json` (and its own `encryption.json` when encrypted). The cleartext `chain.json` at the root lists the runs in order. No run ever rewrites a file of an earlier run.

- **Window.** An incremental run exports what changed since the previous run *started* (with a one-minute overlap that restore merges away), so nothing changed during the previous run is missed. Deletions count as changes: a deleted stream, access, webhook or event is carried as a deletion record.
- **Consistency.** A run is consistent as of its start; changes and deletions made while a run is in progress are captured by the next run.
- **Deleted accounts.** A run of the whole core (no `--user`) lists every account that exists. An account that a later whole-core run no longer lists was deleted, and is not restored (see [Restore](#restore)).
- **Same key model.** Continue an encrypted chain with the same passphrase or the same recipient public key (the private key is not needed on the backup host). The passphrase is checked against the previous run before anything is written; a different key model is refused: start a new chain in a new directory.
- **Inspect.** `node bin/backup.js --inspect <dir>` lists the runs (id, type, scope, snapshot time, user count, encryption, deleted accounts) and prints one verdict: `OK`, `DAMAGED`, `INCOMPLETE` or `UNKNOWN`. It reads the directory only.

> **Before 2.0.0-rc.51, `--incremental` overwrote the full backup.** It wrote the delta into the same files as the full backup and its restore reported success with the earlier data gone. A directory that ever received `--incremental` from an earlier version is damaged and cannot be repaired: it has no `chain.json` and its `manifest.json` says `"backupType": "incremental"` (`--inspect` prints `DAMAGED`; for an encrypted directory pass the same secret as for a restore). Restore refuses it (`--allow-incomplete` restores the delta anyway). Take a new full backup into a new directory and continue from there. Full backups written by earlier versions are not affected: they restore unchanged and can start a chain.

### Backup a single user

```bash
node bin/backup.js --output /backups/alice --user <userId>
```

### Encrypting the backup

Backups can be **encrypted on demand** so that no plaintext personal/health data ever touches the destination disk — the bytes written to the backup media are ciphertext only. This is **opt-in**: without the flags below, the backup is plaintext as described above.

There are two key models. Encryption composes with everything else (`--incremental`, `--max-chunk-size`, `--user`, `--no-compress`).

**Recipient public key (recommended).** A fresh random data key encrypts the backup and is itself wrapped with a recipient **RSA public key**. The machine producing the backup never holds a secret that can decrypt its own output — only the holder of the matching private key can restore it. This is the strongest posture when the backup is shipped to outsourced or third-party storage.

```bash
# one-time: generate a recipient keypair, keep the private key offline/secure
openssl genpkey -algorithm RSA -pkeyopt rsa_keygen_bits:3072 -out recipient.key.pem
openssl pkey -in recipient.key.pem -pubout -out recipient.pub.pem

# backup, encrypting to the public key
node bin/backup.js --output /backups/pryv-$(date +%Y%m%d) --recipient-pubkey recipient.pub.pem
```

**Signing (recommended with a recipient public key, since 2.0.0-rc.86).** With a recipient public key alone, whoever holds that public key and can write to the backup destination could replace a run. Sign each run with an Ed25519 key so the restore can tell:

```bash
# one-time: generate a signing keypair
openssl genpkey -algorithm ed25519 -out backup-signing.key.pem
openssl pkey -in backup-signing.key.pem -pubout -out backup-signing.pub.pem

# backup, encrypted and signed
node bin/backup.js --output /backups/pryv-rolling --incremental --recipient-pubkey recipient.pub.pem --signing-key backup-signing.key.pem
```

Keep the private signing key on the backup host and the public key with the restore secret, and pass it at restore (`--signing-pubkey`): every run must then be signed by that key, or the restore is refused. The backup prints a warning when a run is not signed, and a restore of a signed backup without `--signing-pubkey` warns that the signatures are not verified. Signing starts with a full backup: a chain that was started unsigned cannot be signed later; take a new full backup into a new directory.

**Passphrase.** Simpler, but the same machine can decrypt its own backups. The data key is derived from a passphrase; pass it with `--passphrase-file <path>` (first line of the file), or the `PRYV_BACKUP_PASSPHRASE` environment variable. `--encrypt-passphrase` also works but shows the passphrase in the process list and the shell history.

```bash
node bin/backup.js --output /backups/pryv-$(date +%Y%m%d) --passphrase-file /etc/pryv/backup-passphrase
```

Since 2.0.0-rc.86, new passphrase-encrypted backups use a stronger key derivation: about 134 MiB of memory once per run. Existing backups are unaffected.

An encrypted backup carries a small cleartext `encryption.json` at its root (crypto headers and the wrapped key only, never user data) plus a self-contained `decrypt-backup.mjs` and `RESTORE-README.md`, so the key holder can decrypt it with only Node.js installed, even on a machine without Pryv.io. Every run of a chain carries its own `encryption.json` and, since 2.0.0-rc.51, its own copy of the script and README: **use the newest run's script**: run from the backup directory, `node incrementals/<runId>/decrypt-backup.mjs` decrypts the whole chain (given a run directory, the script climbs to the chain's root). A full backup taken before 2.0.0-rc.51 keeps an older script at its root that does not know incremental runs.

The script of a run written by open-pryv.io 2.0.0-rc.103 or later reports an incremental run whose `encryption.json` is missing (or a run `chain.json` lists whose directory is gone) as damaged, naming the run, instead of leaving it out of the decrypted copy and exiting `0`. A run directory copied out of its chain, to any location, is decrypted alone; every file is still bound to the run and chain named by the run's manifest, which the decryption authenticates, so a file of another run is refused. With `--ignore-damaged`, a run decrypted alone whose manifest does not decrypt is decrypted with a notice that its run identity is not verified.

> **Disaster recovery:** if the key (or passphrase) is lost, the backup is unrecoverable — that is the point. Manage the recipient private key / passphrase like any other root secret, and keep it separate from the backup media.

### Restore

Into an **empty** install (recommended):

```bash
node bin/backup.js --restore /backups/pryv-20260414
```

Into an install that already has conflicting users, pick one:

- `--overwrite` — clear the target user's data first and reimport.
- `--skip-conflicts` — leave conflicting users alone; only import the rest.

With `audit.onUserDelete: keep`, from 2.0.0-rc.91, `--overwrite` does not clear the account's audit trail: see [The audit trail of a restored account](#the-audit-trail-of-a-restored-account).

From open-pryv.io 2.0.0-rc.101 a restore stops when the backup holds events and the storage engine cannot import them, instead of restoring the account without its events and saying nothing. The PostgreSQL and SQLite engines import them.

From open-pryv.io 2.0.0-rc.103 a restore is checked before anything is cleared or written. Every account to restore is read from the backup first: an id repeated in a collection, two live accesses with one token or with one name, type and device name, an account-data entry repeated and, without `--overwrite`, a row the core already holds under one of the backup's ids refuse the **whole** restore, naming each account and the ids; nothing is cleared or written (with `--overwrite`, the account on the core stays as it was). Before, the import refused it once the account had been cleared, so `--overwrite` left that account empty and a whole-core restore stopped at it. The likely case is an account backed up from SQLite with two live accesses sharing one name, type and device name (an earlier release could store such a pair through `accesses.update`): on the core the backup comes from, rename or delete one access of the pair, back the account up again and restore that backup. A row repeated in a backup means the backup is damaged: restore another one. A failure while an account is written (a database error, a full disk) still clears what was written: an account restored with `--overwrite` is then left empty, to restore again once the cause is fixed.

From the same release, the key-values that data stores keep per account are restored as they were across storage engines (a SQLite backup restored on PostgreSQL, or the reverse); backups written by earlier releases are still read right.

On a running core, from 2.0.0-rc.92, the restore tells the API workers to drop their cached streams and accesses of every account it wrote, so reads see the restored data at once (output line "Caches: the running core's workers were told ..."). When it cannot reach them it prints a warning: restart the API, or the workers may use the former streams and accesses for up to `caching:accessMaxAgeSeconds`. Earlier releases send nothing: restore an account while it is idle, or restart the API after the restore.

Restore auto-detects an encrypted backup (from its `encryption.json`) and asks for the matching secret:

- `--private-key recipient.key.pem` (plus `--private-key-passphrase` if the key file is itself passphrase-protected) for a backup made with `--recipient-pubkey`.
- `--passphrase-file <path>` (or `PRYV_BACKUP_PASSPHRASE`, or `--decrypt-passphrase`) for a backup made with a passphrase.
- `--signing-pubkey backup-signing.pub.pem` for a signed backup (see [Signing](#encrypting-the-backup)).

Since 2.0.0-rc.86 every file of a run is listed in the run's manifest with its size and hash: a run whose files were added, removed, changed or cut short is refused, and an account's files are checked before anything of the account is written. A file the backup did not write, found in a run's directory, is also refused; files that operating systems and storage appliances create by themselves (`.DS_Store`, `._*`, `Thumbs.db`, `desktop.ini`, `.nfs*`, `lost+found`, `@eaDir`, `.snapshot`, `.zfs`, ...) are ignored with a notice. `node bin/backup.js --inspect --verify-files <dir>` (with the backup's secret) reads and checks every file without restoring: run it after a backup, or before relying on one. A backup written before 2.0.0-rc.86 is restored without that check (its runs are reported as "file list not verified").

> **Upgrading and going back.** A backup written by 2.0.0-rc.86 or later is restored with that release or later. After going back to an earlier release, start a new chain in a new directory: a run that an earlier release appends to a chain of 2.0.0-rc.86 or later is refused at restore (`--through-run` stops before it).

Restoring a chain applies the full backup, then every incremental run in order: the newest version of a stream, access, event or attachment replaces the older one, deletions included. Accounts deleted along the chain are not restored; the restore report names them.

- `--through-run <runId>` restores the chain up to that run (the state as of that run; `--inspect` lists the run ids). It is also the way to restore an account as of the last run that held it.
- A run missing from the chain refuses the restore, naming the run and the `--through-run` that stops before it.

Since 2.0.0-rc.89, a restore does not bring back an account that was erased after the backup was taken: it checks the [erasure ledger](#proof-of-erasure-the-erasure-ledger) and lists such accounts under "Erased after this backup". `--restore-erased` restores them anyway. Two new exit codes: `3` (nothing restored, every account was erased after the backup) and `4` (restored with `--restore-erased`, but an erasure record could not be marked restored).

**A core restored on a multi-core platform** from a backup older than its accounts' delegation relationships (or that lost its token protection key) refuses the credentials of those relationships. From open-pryv.io 2.0.0-rc.107 the other cores read that refusal as "the delegate no longer holds the relationship" and retire the relationships whose delegate lives on the restored core, at the next token request or list check, which cannot be undone. Before the other cores' accounts reach the restored core again, run `node bin/admin.js delegation audit-delegates` (report only) on the other cores: see [Delegation relationships](/customer-resources/administrators/#delegation-relationships-delegation-audit-delegates).

Useful restore flags:

- `--verify-integrity` — after restore, verify event/access integrity hashes and roll back any user whose hashes don't match.
- `--user <userId>` — restore just one user.
- `--delete-on-success` / `--move-on-success <path>`: housekeep the backup directory after a successful restore. From open-pryv.io 2.0.0-rc.103 the backup is kept unless the restore fully succeeded: every account of the run restored with its unique values, aliases and external ids, the backup's DNS records and retained managed data restored, erasure records marked, and the verification green when `--verify-integrity` was asked. When it is kept, the output says why.

From open-pryv.io 2.0.0-rc.103, `bin/backup.js` stops with exit code 1 and its usage on stderr, before doing anything, on an unknown option (it exited 0, so a mistyped option in a cron job read as a successful backup) and on a `--user` given without its value (last, or followed by another option), which used to back up or restore every account of the core.

#### The audit trail of a restored account

From open-pryv.io 2.0.0-rc.91, with the audit active:

- **Each account the restore brings back and keeps gets an `account.restored` record** in its own audit trail, after the records the backup held: the date of the backup's data for that account (`backupDate`, UTC), `target` (`new`, or `existing` with `--overwrite` of an account of the core) and, with `--restore-erased`, `afterErasure` (`completed`, or `unfinished` for a stopped erasure the restore withdrew). An account rolled back by `--verify-integrity`, or emptied by the cleanup of a failed restore, gets none; with `--user` and a remapped id, the record is under the id restored to. A restore stopped by a failure keeps the accounts restored before it, and writes their records. Accounts loaded from a v1 migration archive get the record too. A record that cannot be written does not fail the restore nor change its exit code. See the [audit logs guide](/guides/audit-logs/#the-restore-of-the-account).
- **With `audit.onUserDelete: keep`, the restore keeps the audit trail it finds.** `--overwrite`, the roll-back of `--verify-integrity` and the cleanup of a failed restore no longer remove the account's trail: the records written since the backup stay (for an erased account: its last calls, the auto-deletion sweep's record and `account.deleted`), and the backup's records the trail lacks are added. When the account had no trail on the core before the restore (a new core, a remapped id, an account erased under `erase`) and the roll-back or the cleanup removes the account, the trail the restore created is removed with it. A roll-back of an account that had a trail before the restore leaves in it the records the restore added from the backup. With `erase` (the default) nothing changes: an overwrite replaces the trail with the backup's.
- **A restore under another user id onto the id of an erased account is refused** without `--restore-erased`: the erasure ledger is read by the id restored to as well as by the backed-up id, so a backup is not merged into the kept trail of the erased account that held that id. With `--restore-erased` the restore goes on and that id's erasure record is marked `restoredAt`.
- **The import of audit records skips the records already there** on SQLite as on PostgreSQL. A restore onto an existing trail used to stop importing the backup's audit records, on SQLite, at the first one already there (a warning, the rest not imported).

#### The audit chain on restore

From open-pryv.io 2.0.0-rc.108, with the [audit chain](/customer-resources/audit-setup/#the-audit-chain-tamper-evidence) on (the default):

- **The chain tables are not in the backup.** A backup run records, per account, a summary of its chain at backup time (`auditChain: { headSeq, headHash, lastCheckpoint }`) in the run's manifest, covered by the run's signature when backups are signed. Backups without it restore as before.
- **A restore links what it imports.** Each imported audit record is chained with origin `restore`, in batches (500 records, and a batch stops once it has held the trail's lock for 250 ms, so the account's live records go between batches and stay chained). Records already in the trail are skipped and left as they are. On a trail kept by `audit.onUserDelete: keep` the chain continues; on a new trail it starts there.
- **`account.restored` says what the restore did to the chain** (`record.auditChain`: `imported`, `linked`, `firstSeq`, `lastSeq`, `failed` when the audit import stopped on an error, and `source`, the backup's summary). A count that is not known is left out, never 0. `linked` below `imported` means imported records are outside the chain: the restore warns. Then the restore writes a `restore` checkpoint of the trail's head (signed when the restoring process has the key, below).
- **Restored records are history the core did not witness.** They are protected from the restore onward: a signed `restore` checkpoint says these records were there after the restore, not that they are what was first recorded. `node bin/audit-chain.js verify` lists where they are in each trail (the read API shows no position nor origin).
- **`source` is the backup's claim**, copied after a shape check and verified by nobody: the chain tables are not backed up, so it cannot be checked against what was imported.
- **Under `audit.onUserDelete: erase` (the default), an overwrite restore**, or a restore after an erasure, removes the trail, its chain and its checkpoints, and starts a new chain at position 1, signed when the restoring process has the key. `verify` with the public keys passes; with the anchor copy (`--anchors`), the earlier anchor lines of that trail fail for good (`anchor-mismatch`), explained by the `account.restored` record. Note its time and the backup it came from with your anchors, for the auditor, and never edit the anchors file.
- **Run `bin/backup.js --restore` with the core's configuration**, checkpoint key and anchor settings included: without the key the `restore` checkpoint is unsigned (the warning `unsigned-checkpoint`). The restore waits for the anchor copy of its checkpoints before it exits, and prints a `WARNING` with the count of lines that could not be written; then run `node bin/audit-chain.js checkpoint --reanchor`.
- **A failure of the chain step never fails the restore.** A batch whose chain step failed is written outside the chain (never lost): on a trail that already had a chain these records are reported as `unchained-row` (a failure, to be explained); on a new trail whose first batches fell back, the chain that starts later counts them as records before the chain (information only). `linked` tells which happened.

From the release after open-pryv.io 2.0.0-rc.108, with a [retention of the accounts' trails](/customer-resources/audit-setup/#retention-of-the-accounts-trails) set on a core:

- **A backup holds the records present when it was taken.** One taken before a cut still holds what the cut removed: the retention of your backups is yours, and a retention on the core does not reach them. Keep backups as long as your retention policy asks.
- **A backup older than a cut, restored into a trail that was kept:** the records the cut removed are imported again as `restore` records and leave again by the retention, at the latest `retentionDays + 7` days after the restore (plus one daily pass per 20,000 records, or one run of `bin/admin.js audit prune-users`). Restored records are chained after the trail's own, so each waits for the records chained before it: one can stay up to one retention period longer than its own age says. The prune anchors and the records of the cuts stay in the trail; the chain stays whole.
- **The order of a backup.** `bin/backup.js` lists an account's audit records in the order they are stored (on SQLite the order they were written; on PostgreSQL the same, or a few runs of it once the space of removed records was reused), and a restore imports them in that order. A backup reordered by another tool, restored on SQLite, gives a trail whose daily removal waits for the disk inside the API process: cut it with `prune-users --user <id>`.

### What's in the backup

`bin/backup.js` exports, per user:

- account info (system-stream events, emails, etc.)
- streams and events (including integrity hashes)
- accesses
- attachments (file blobs)
- high-frequency series
- audit records (if audit is active); not the tables of the [audit chain](#the-audit-chain-on-restore), of which each account's manifest entry carries a summary from 2.0.0-rc.108
- the account's aliases (those of its `randomAlias` accesses and its former usernames), reserved again on restore; high-frequency series still kept under a former username are exported too and restored under the username (see [aliases and username changes](/customer-resources/aliases-and-username-changes/#backup-and-restore))

Each run's `manifest.json` lists every file of the run with its size and hash; a signed run also has a `manifest.sig`.

A backup of the whole core (no `--user`) also exports, from the platform database:

- the unique and indexed account-field rows of **every core of the platform**, as they are stored: with `platform.piiMode: hashed` (the default), usernames and unique values are keyed hashes; indexed values are as given;
- the [external-id](/customer-resources/external-ids/) namespaces, with their salts;
- the [erasure ledger](#proof-of-erasure-the-erasure-ledger) (since 2.0.0-rc.89);
- the runtime [DNS records](#dns-records-in-the-backup) (since 2.0.0-rc.99).

These keyed hashes depend on the platform pepper: a backup taken before a [pepper rotation](/customer-resources/auth-sso/#pepper-rotation) holds the platform rows (and, for a single account, its sign-in bindings) under the old pepper. Take a new backup after a rotation.

A restore writes the rows of the accounts it restores and leaves those of the others as they are; it adds the missing external-id namespaces and keeps a live one whose salt differs (reported); the ledger is merged, nothing is removed from it. A backup of a single account (`--user`) carries no platform rows: its restore derives them from the account.

It does **not** export: sessions and password-reset tokens (the `--include-ephemeral` option never exported them; from open-pryv.io 2.0.0-rc.101 it is ignored with a warning, and a later release will refuse it), the rest of the platform database (certificates and ACME account, DNS records before 2.0.0-rc.99, mail templates, the [platform configuration](/customer-resources/platform-configuration/) held in the store (`node bin/platform-config.js export` writes it as JSON; from 2.0.0-rc.109 its [secrets](/customer-resources/platform-configuration/#secrets-in-the-platform-store) stay sealed in it, and open again only on a platform with the same `auth.keyRoot` and, for a core's own secrets, the same `core.secretsKey`: keep those keys with the export), the list of cores, invitation tokens, OAuth clients, observability settings: see [What to back up](#what-to-back-up)), user-level webhooks' ephemeral queue, or your YAML configuration files.

### DNS records in the backup

From 2.0.0-rc.99, each backup run of the whole core (no `--user`) carries the runtime DNS records of the platform store: every record written with `bin/dns-records.js`, `/reg/records` or the portal, and the bare domain's row `@` ([DNS configuration](/customer-resources/dns-config/#runtime-records-platformdb)). ACME challenge records (`_acme-challenge`, `_acme-challenge.<name>`) are left out: they only live for one certificate order. The records set in a core's files (`dns.staticEntries`, `dns.records.root`) are in your configuration files, not in the backup.

A restore of the whole backup (no `--user`) follows these rules:

| The record in the backup | What the restore does |
|---|---|
| is not in the platform store | writes it. The bare domain's row is written with the time of the restore, which is its SOA serial, so that the serial never goes back |
| is in the platform store with the same value | leaves it |
| is in the platform store with another value | keeps the live value and lists the name. If the backup's value is the right one, write it with `node bin/dns-records.js load <file>` |
| is one the DNS server would not serve, or has a name an account now holds | skips it and lists the name with the reason |

The report has one line for it, then the names:

```
DNS records of the platform: 4 restored, 2 already present, 1 present with another value (kept; bin/dns-records.js load replaces them), 0 skipped
```

Nothing is removed from the store, and the running cores serve the restored records within 30 seconds. A restore with `--user` writes no DNS record: they belong to the platform, not to an account.

> **Backups taken before 2.0.0-rc.99 hold no DNS records.** A platform store rebuilt from one gets none of them back, and each core then answers for the bare domain with its own files. Keep an export next to such backups (`node bin/dns-records.js export dns-records.yaml`, put back with `node bin/dns-records.js load dns-records.yaml`), or take a new whole-core backup once the core runs 2.0.0-rc.99.

**Names in clear.** DNS record names and values are stored in clear in the platform store, and in the backup unless you encrypt it, also with `platform.piiMode: hashed`: they are names of your infrastructure (`www`, `@`), not account data. Only usernames and account values are hashed. Earlier notes of the server said that DNS names were hashed too, and that runtime DNS records had to be written again after a change of `platform.piiHmacKey`: both were wrong. Rotating that key (`bin/platform-pii-rotate.js`) leaves the DNS records as they are, and there is nothing to write again.

## Erased accounts on disk and in the database

From 2.0.0-rc.90, work still running for an account while it is erased (a long request, a cross-account dispatch) can no longer store data for it. Two guards do this; both matter when you back up, restore or clean up a core.

### SQLite: the `erased.json` marker

With the SQLite storage and `audit.onUserDelete: keep`, an erasure leaves the account's directory under `data/users/` with its `audit-*` files and one marker file, `erased.json` (content `{"v":1,"erasedAt":<ms>}`, no username), and nothing else. While the marker is there, no new file is created in that directory: late work for the erased account is refused instead of opening new, empty databases next to the kept audit. The marker is on disk, so every process of the core reads it, and it survives restarts.

- **Do not delete `erased.json` to "clean up" a kept directory.** It is what keeps the directory to its audit files; removing it lets late work create empty databases there again.
- **A restore clears it.** `bin/backup.js --restore` (whole core or `--user`, with or without `--overwrite`) removes the marker of each account it brings back before writing its data; you do nothing by hand.
- Directories kept by erasures before this release carry no marker: empty databases found next to their audit files hold no row and may be removed.

### PostgreSQL: no row for an id the users index does not hold

The database refuses a new row for a user id that the users index does not hold (SQLSTATE `PU001`) in `events`, `streams`, `accesses`, `profile`, `webhooks`, `account_fields`, `passwords` and `store_key_values`. The erasure removes an account's index entry before its data, and an insert in flight holds that entry until it commits, so once the entry is gone no new row is stored for the account in those tables. The guard is installed at boot (function `refuse_unindexed_user()`, one `BEFORE INSERT` trigger per table; a trigger found disabled is enabled again with a warning) and by a migration. Rows already stored are not checked. A request refused this way answers `404` `unknown-resource` ("Unknown user"), and the server logs the refusal at warn with the table: outside an erasure, it points at a write under a wrong user id.

- **`bin/backup.js`** writes an account's index entry before its data and is not affected.
- **A full `pg_restore`** (schema and data) creates the triggers after the data and is not affected.
- **A data-only `pg_restore`** into an existing schema loads tables in an order that puts rows before their `users_index` entries: set `pryv.unindexed_writes = 'allow'` in that session, which any role may do, for example through the environment: `PGOPTIONS='-c pryv.unindexed_writes=allow' pg_restore ...` (see [Restore raw dumps](#restore-raw-dumps)). `--disable-triggers` works too, but needs a superuser in general (the core itself runs as a [role without superuser](/customer-resources/pryv.io-setup/#the-postgresql-role-least-privilege)).

**Upgrading.** All processes of a core must run this release: a process of an earlier release writes a registration's personal access before the account's index entry, which the database now refuses (registration with a session fails). During the upgrade, do not let a process of the earlier release serve registrations once a process of this release has started on the database.

**Rolling back.** The earlier release does not remove the guard. Before going back to it, with every process stopped, remove it:

```sql
DROP TRIGGER IF EXISTS refuse_unindexed_user ON events;
DROP TRIGGER IF EXISTS refuse_unindexed_user ON streams;
DROP TRIGGER IF EXISTS refuse_unindexed_user ON accesses;
DROP TRIGGER IF EXISTS refuse_unindexed_user ON profile;
DROP TRIGGER IF EXISTS refuse_unindexed_user ON webhooks;
DROP TRIGGER IF EXISTS refuse_unindexed_user ON account_fields;
DROP TRIGGER IF EXISTS refuse_unindexed_user ON passwords;
DROP TRIGGER IF EXISTS refuse_unindexed_user ON store_key_values;
DROP FUNCTION IF EXISTS refuse_unindexed_user();
```

Starting this release again installs it again.

## Proof of erasure: the erasure ledger

Since 2.0.0-rc.89, every account erasure leaves one durable record, kept after the account is gone, so that you can show later that an account was erased and when, and so that a restore does not bring an erased account back unnoticed. It is on by default.

### What a record holds, and what it does not

The record is written in the platform database (replicated to every core) as the last step of the erasure, once all the account's data is gone. It holds:

- `userIdHash` and `usernameHash`: keyed hashes (HMAC-SHA256) of the user id and of the username (lowercased), and `keyId`, which names the key they were made with;
- `startedAt` and `deletedAt`: when the erasure started and ended (milliseconds since the epoch);
- `trigger`: what decided it, `holder` (`DELETE /users/:username` with the account's personal token), `admin` (the same call with the admin key), `date`, `inactivity` or `transfer-fallback` ([account auto-deletion](/customer-resources/account-auto-deletion/); `transfer-fallback` from the release after 2.0.0-rc.89), `unfinished-registration` (`bin/reconcile-user-cores.js --registrations`, from 2.0.0-rc.90), `creation-undone` (an account a delegate created, rolled back in the same request or undone by the delegate, from 2.0.0-rc.104), `ledger-replay` (`bin/erasures.js --replay`, below), or `unknown` (an unfinished erasure started by an earlier version, completed by this one);
- `coreId`, the core that erased the account, `stepsCompleted` (from 2.0.0-rc.91 it lists one more step, `recordAccountDeleted`, before `deleteUserFiles`, whether or not an [`account.deleted` audit record](/guides/audit-logs/#the-deletion-of-the-account) was written), `auditMode` (the `audit.onUserDelete` mode applied), `attempts` and `serverVersion`;
- `restoredAt`, only when the account was restored since with `--restore-erased`;
- `firstDeletedAt` and `firstTrigger`, only on a record replaced by `bin/erasures.js --replay`: the date and trigger of the first erasure.

It holds **no** username, email, address, access id or account content. Nothing is written for an account transfer or `DELETE /system/users/:username?onlyReg=true`: neither erases an account. Up to 2.0.0-rc.103 nothing was written either for the rollback or the undo of a delegated account creation; from 2.0.0-rc.104 it is recorded with the trigger `creation-undone`, so a restore from a backup taken before it refuses that account unless `--restore-erased`. A later erasure of the same id replaces its record: as a new record after a restore marked it restored; otherwise (an account a storage restore brought back, erased again by `--replay`) keeping the first erasure's date and trigger in `firstDeletedAt` / `firstTrigger`.

A record that cannot be written fails the erasure: the data is already gone, the call answers an error, and the account auto-deletion sweep completes the erasure (this last step only) at its next pass once the erasure has been idle 15 minutes (passes run every 6 hours by default), as for any erasure that stops halfway. An erasure never looks finished without its record. Each record is also logged once (`account erased`, with `userIdHash`, `trigger` and `coreId`), so a log shipper keeps a second copy.

### Reading the ledger

With the admin key, on any core: [List erasures](/reference-system/#list-erasures) (`GET /system/admin/erasures`) and [Look up an erasure](/reference-system/#look-up-an-erasure) (`POST /system/admin/erasures/lookup`, by user id or username). Or on a core's host:

```bash
node bin/erasures.js --list [--since <ms | ISO date>] [--limit <n>]
node bin/erasures.js --check <userId | username>
```

`--check` answers whether an account of this id, or of this name in any case, was erased, and when. The name is the one the account held when erased: its aliases are not matched. A name used again by a later account only tells you that "an account of this name was erased at T". The tool never prints a username it was not given. Multi-core joiners pass their host config with `--config <file>`, as for `bin/master.js`.

The lookup also answers `keyId` (the key it matched with) and `otherKeyRecords`, the number of records written under another key, which no id or name can match: when it is not 0, `erased: false` is not a proof (see [the key](#configuration) below). `--check` warns with that count.

**Forwarding the ledger to your own register.** Poll [List erasures](/reference-system/#list-erasures) with `since`, and make your windows overlap: the order is by erasure date, and a record can arrive after later ones were listed (merged from a backup, written by a core whose clock lags, an erasure completed by a later sweep pass). For example, set `since` to your last poll minus a day and drop the `userIdHash` + `deletedAt` pairs you already hold.

### Restores

- **`bin/backup.js --restore` refuses an account erased after the backup was taken**: the ledger records its erasure and no restore since, or an erasure of it started on this core after the backup and stopped unfinished (earlier releases withdrew such an erasure on a plain restore). An account that still exists on the core gets the usual refusal first (use `--overwrite` or `--skip-conflicts`). A whole restore lists the erased accounts under "Erased after this backup" and restores the others; it exits with code `3` when it restored nothing else. A `--user` restore of one fails, naming the override. In a chain, each account is dated by the newest run that holds it.
- **A restore that cannot read the ledger** (its key cannot be built: no `hmacKey`, no `auth.keyRoot` and no `auth.adminAccessKey`, or an invalid `hmacKey`) is refused, unless `--restore-erased`.
- **`--restore-erased`** (with `--restore`, for one `--user` or for the whole backup) restores such an account anyway and marks its record `restoredAt`; for an erasure that never completed, its record is written, already marked restored. The mark is set once `--verify-integrity`, if given, kept the account: an account rolled back stays recorded as erased. The record is kept: the trail of the erasure is never deleted. **When a record cannot be marked**, the restore lists the account and exits with code `4`: `bin/erasures.js --replay` would erase that account, so run the restore again once the ledger is reachable.
- **The platform backup carries the ledger**, and a restore merges it into the live one (a record missing is written, a newer erasure is kept, nothing is removed), so a platform database rebuilt from a backup keeps the proof of the erasures made before it.
- **A restore of the storage itself** (a volume snapshot, a `pg_dump`, the raw dumps below) does not go through this check. After such a restore, run on each core so restored:

  ```bash
  node bin/erasures.js --replay          # dry run: lists the ids
  node bin/erasures.js --replay --apply  # erases them again
  ```

  It looks up every account of the core's users index in the ledger, lists by id those recorded as erased and not restored since, and with `--apply` erases them again, with the trigger `ledger-replay` (the record keeps the first erasure's date and trigger). Check the list before `--apply`: an account restored by a restore that could not mark its record (exit code `4`) is in it.

### Configuration

The same values on every core (platform-wide):

```yaml
accountErasure:
  ledger:
    enabled: true        # false: no record written (no proof, no restore check)
    retentionDays: 1825  # 5 years; 0 keeps the records forever
    hmacKey: ''          # base64 of 32 bytes; empty: derived from auth.keyRoot, else auth.adminAccessKey
```

- **Retention is the shortest one set on any core.** Every core's account auto-deletion sweep purges the shared ledger with its own `retentionDays`, so one core set to 30 days removes the records of all. Set the same value everywhere, and keep it at least as long as your longest backup retention: a record purged while a backup taken before its erasure still exists lets that backup bring the account back unnoticed. A value under 365 gets a warning at boot. A regime with a longer documentation period (for example six years under HIPAA) needs a higher value or `0`.
- **The key.** When `hmacKey` is empty, the key is derived from the [key root](/customer-resources/administrators/#the-key-root-and-rotating-the-admin-key) (`auth.keyRoot` from 2.0.0-rc.108, else `auth.adminAccessKey`). Every core must use the same key. **A key change disarms the ledger for the records written before it**, unless you keep the old key: those records stay listed (each carries its `keyId`) but are no longer matched by an id or a name, so the lookup does not find them, a restore no longer refuses those accounts, and `bin/erasures.js --replay` no longer finds them. Up to 2.0.0-rc.107, with the key derived, rotating `auth.adminAccessKey` was such a change. From 2.0.0-rc.108, set `auth.keyRoot` to the current admin key value before rotating the admin key: the derived ledger key stays the same (a core whose key root changed refuses to start). Setting `hmacKey` where the key was derived is a key change too (it is one of the steps that take the stored data off a key root that may be exposed); `bin/check-config.js` hints when the key is derived. The restore, the lookup, `--check` and `--replay` warn with the count of records under another key. Like other secrets, `hmacKey` is set in the YAML configuration only. Destroying the key makes the records anonymous: it is the end-of-life act for the ledger.

### Data protection

While the key exists, the two hashes are pseudonymous personal data: whoever holds the key can test a known id or name. The record is kept for the proof of erasure (accountability), minimised (no content) and time-limited (`retentionDays`), and readable with the admin key only. Add one line for it to your record of processing activities: purpose "proof of account erasure and refusal to restore an erased account", data "keyed hashes of user id and username, dates, trigger, core", retention `retentionDays`.


## Alternative: raw database + filesystem dumps

Use this path when you need full block-level or native-DB snapshots — for example when integrating with an existing backup solution, or when planning a bit-identical disaster-recovery restore.

### What to back up

1. **Base storage database** — PostgreSQL — holds events, streams, accesses. (If using the SQLite base-storage engine instead, its per-user files live under `data/users/`, covered by step 2.)
2. **Per-user filesystem data** — the `data/users/` tree holds SQLite DBs (audit, user index, per-user account) and attachment files. See [INSTALL — Data directories](https://github.com/pryv/open-pryv.io/blob/master/INSTALL.md#data-directories).
3. **Series engine data** — if using InfluxDB for HFS, back up InfluxDB. If using PostgreSQL for HFS, it is already covered by step 1.
4. **Previews** (`data/previews/`) — optional; previews can be regenerated from attachments.
5. **Platform DB** (`data/rqlite-data/`) — rqlite Raft log and snapshot. In single-core mode a snapshot is enough; in multi-core mode this is rebuilt from peer state when a core is reinstalled, so snapshotting is optional.
6. **Your override YAML(s)**: the override-config file(s) passed to `bin/master.js`. They hold the keys that open the platform store's sealed [secrets](/customer-resources/platform-configuration/#secrets-in-the-platform-store) (from 2.0.0-rc.109): `auth.keyRoot`, and each core's own `core.secretsKey` (also in its `bootstrap-config.yml` for a joined core). Keep them apart from the data dumps, as any secret.

Stop the core (or the specific user's activity) before dumping to avoid half-written events between step 1 and step 2.

### Dump PostgreSQL

```bash
pg_dump -U postgres -Fc pryv_db > /backups/pryv-$(date +%Y%m%d).dump
```

**InfluxDB** (only if used):

```bash
influxd backup -portable /backups/pryv-influx-$(date +%Y%m%d)
```

Back up `data/users/` alongside the DB dump with any filesystem tool (`rsync`, `tar`, volume snapshot, etc.).

### Restore raw dumps

Restore into an install of the **same core version** with an empty database and empty `data/users/`:

```bash
# PostgreSQL
createdb -U postgres pryv_db
pg_restore -U postgres -d pryv_db /backups/pryv-20260414.dump

# InfluxDB (if used)
influxd restore -portable /backups/pryv-influx-20260414
```

Then restore the `data/users/` tree in place, start the core, and check the [healthchecks](/customer-resources/healthchecks/).

A full `pg_restore` as above is not affected by the [PostgreSQL guard on erased accounts](#postgresql-no-row-for-an-id-the-users-index-does-not-hold). A data-only restore (`--data-only`) into a schema that already exists is: run it in a session that has `pryv.unindexed_writes = 'allow'` (`PGOPTIONS='-c pryv.unindexed_writes=allow' pg_restore --data-only ...`), or, as a superuser, add `--disable-triggers`. The `erased.json` markers in a restored `data/users/` tree are kept as they were dumped: leave them in place.


## Important notice on consistency

Backups taken while the core is running can be **inconsistent** — events written between the DB dump and the filesystem snapshot may reference attachments that weren't yet copied (or vice versa), and new users registered mid-backup won't have all their data captured.

To guarantee consistency:

- Prefer `bin/backup.js`, which reads each user's data in a single pass.
- For raw dumps, stop the core before dumping, or use the host's snapshot feature (LVM, ZFS, cloud volume snapshot) to capture both the DB and the filesystem at the same instant.
- Document and test your restore procedure at least once per year — an untested backup is not a backup.
