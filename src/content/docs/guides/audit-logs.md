---
title: 'Audit logs'
description: "A developer guide to Pryv.io audit logs: what they are, why they matter for compliance, and how to retrieve and filter them to track data activity, and what the audit chain shows of a later change to them."
---


In this guide we address developers that wish to use audit logs on Pryv.io to capture changes to a system and keep records of the interactions that were made with the data.  
It describes what Audit Logs are, why to use them and how they were designed on Pryv.io. It goes through a possible use case to explain how auditing works with Pryv.io.

## Table of content

1. [Introduction](#introduction)
2. [Audit Logs](#audit-logs)
  1. [What are Audit Logs?](#what-are-audit-logs)
  2. [Accesses the server writes](#accesses-the-server-writes)
  3. [The creation of the account](#the-creation-of-the-account)
  4. [The deletion of the account](#the-deletion-of-the-account)
  5. [The restore of the account](#the-restore-of-the-account)
  6. [The retention of the trail](#the-retention-of-the-trail)
  7. [Who is allowed to audit what?](#who-is-allowed-to-audit-what) 
  8. [How to filter audit queries?](#how-to-filter-audit-queries)
  9. [How to retrieve Audit Logs in Pryv.io](#how-to-retrieve-audit-logs-in-pryvio)
3. [Tamper evidence: the audit chain](#tamper-evidence-the-audit-chain)
4. [Why using Audit Logs on Pryv.io](#why-using-audit-logs-on-pryvio)

## Introduction

In regards to new requirements on data privacy, you need to be able by now to track all activities related to the personal data you hold on your servers. This includes tracking of consents, data accesses, data retrievals, but also tracking of data changes.

Audit logs are considered to be the best way of demonstrating compliance – and “demonstrating compliance” is a key point of new privacy regulations. Keeping logs of processes made on personal data is not only a best practice, but a must for you to achieve compliance.
To see which regulation requirements audit logs help you meet (GDPR, HIPAA, Swiss nLPD and others), see the [Pryv compliance matrix](https://pryv.github.io/compliance-matrix/).

Audit capabilities on Pryv.io now enable you to keep track of data in your system and to generate audit logs.

## Audit logs

### What are audit logs?

Let’s take a quick overview of what exactly are `Audit logs`.

An audit log shows “who” did “what” activity and “how” the system behaved. It comes in the form of a document that records chronologically all the interactions that were made with the personal data stored on the servers : what resources were accessed, the destination and source addresses, a timestamp and the user login information.

When using Pryv.io, it enables you to keep track of details about the actions performed by clients against Pryv.io accounts through the Pryv.io API. 

You can take a look on what an `Audit log` looks like on Pryv.io :

```json
{
  "id": ":_audit:ckqujnth400081eow07wcbfr7",
  "streamIds": [
    ":_audit:access-ck6j78uj600011ss2neygkpub",
    ":_audit:action-events.get"
  ],
  "time": 1625726631.928,
  "type": "audit-log/pryv-api",
  "content": {
    "source": {
      "name": "http",
      "ip": "85.5.225.68"
    },
    "action": "events.get",
    "query": {
      "toTime": "9900000000",
      "fromTime": "0",
      "limit": "100",
      "sortAscending": "false",
      "state": "all"
    }
  },
  "created": 1625726631.928,
  "createdBy": "system",
  "modified": 1625726631.928,
  "modifiedBy": "system",
}
```

As you may have recognized, it is an event of type `audit-log/pryv-api`. You can find its defails [here](/event-types/#audit-log).

Audit logs are available through the [Events API](/reference/#get-events). However they are read only, thus cannot be modified through the API. What shows a change made to the stored records by other means is the [audit chain](#tamper-evidence-the-audit-chain).

### Accesses the server writes

From 2.0.0-rc.90, every creation, change of permissions or expiry, and deletion of an **app** or **shared** access leaves a record that names the access in the trail of its account:

- the `accesses.create`, `accesses.update` or `accesses.delete` record when an API client did it. The last two carry `content.record.accessId`, and `related`, the accesses deleted with it;
- an `oauth.*` event with `accessId` when it is the issuance of an OAuth session;
- otherwise an `accesses.created`, `accesses.changed` or `accesses.deleted` record written by the server, of type `audit-log/access`:

```json
{
  "streamIds": [":_audit:access-cmr7f2k1x0001pdrt5a8d3h9q", ":_audit:action-accesses.deleted"],
  "type": "audit-log/access",
  "content": {
    "action": "accesses.deleted",
    "source": { "name": "oauth2" },
    "record": {
      "accessId": "cmr7f2k1x0001pdrt5a8d3h9q",
      "accessType": "app",
      "kind": "oauth-grant",
      "cause": "refresh-token-reuse",
      "related": ["cmr7f2k1x0002pdrt7c1e6m4v"]
    }
  }
}
```

| Field | Meaning |
|---|---|
| `source.name` | the part of the server: `oauth2`, `cmc`, `delegation`, `account`, `operator-cli`. No `ip`: no client connection made the write |
| `record.accessId`, `accessType`, `kind` | the access, and what it is for when the server knows |
| `record.cause` | why, for example `consent-subject-changed`, `grant-changed`, `client-revocation`, `refresh-token-reuse`, `address-alias-deleted`, `client-purged`, `plugin` |
| `record.by` | the access of this account that asked for it, when one is known |
| `record.related` | the accesses deleted with it; each is also on its own `access-` stream of the record |
| `record.changed` | `permissions`, `expires` |
| `record.grantId` | the grant whose change caused it |

The `access-` stream of these records names the access that was written, not one that made a call. For a write of the cross-account messaging or delegation plugin, the access that asked is the one on the record of the triggering call, at the same second. Not recorded this way: personal accesses (the sign-in is their record), an access that ends by its own expiry, a session removed because its authorization code was never exchanged, and one-off upgrade tools.

### The creation of the account

From open-pryv.io 2.0.0-rc.90, an account created on a core has a record of its creation as the first record of its own trail. The call that creates an account (a registration, `system.createUser`) is audited without a user, so before this release the trail of a new account started with its first later call. The server writes an `account.created` record of type `audit-log/account` once the account exists, for a registration (`POST /users`, `/reg/users`, the legacy `/reg/user`), `system.createUser` and `delegations.createAccount`:

```json
{
  "streamIds": [":_audit:access-cmr7f2k1x0001pdrt5a8d3h9q", ":_audit:action-account.created"],
  "type": "audit-log/account",
  "content": {
    "action": "account.created",
    "source": { "name": "registration", "ip": "85.5.225.68" },
    "record": { "accessId": "cmr7f2k1x0001pdrt5a8d3h9q", "accessType": "personal" }
  }
}
```

| Field | Meaning |
|---|---|
| `source.name` | how the account was created: `registration`, `system` or `delegation` |
| `source.ip` | the client address, for a registration only (the account holder's own, as on the later call records of the trail); left out when unknown. An administrator's or a delegate's address is never recorded |
| `record.accessId`, `accessType` | the personal access made with the account; the record is also on that access's `access-` stream, so the history of the first personal access starts with its creation. Empty when no personal access was made (`delegations.createAccount`, `system.createUser` without `appId`) |

The record holds ids and fixed words only: no username, address, password, token, app id, invitation or custom field. A registration forwarded to another core is recorded on the core that creates the account, with the client address the receiving core saw. A refused registration leaves no record. A record that cannot be written does not fail the creation; it is counted as a [lost audit record](/customer-resources/audit-setup/#records-that-could-not-be-written). Accounts created earlier have no such record. The type `audit-log/account` is listed in the event-type catalogue from data-types 1.4.0.

### The deletion of the account

From open-pryv.io 2.0.0-rc.91, when the trail of an account is kept after its erasure (`audit.onUserDelete: keep`, see [Audit setup](/customer-resources/audit-setup/#deleted-and-restored-accounts)), the server writes an `account.deleted` record of type `audit-log/account` in that trail before it removes any of the account's data. It does so whatever erases the account: its holder or an administrator (`DELETE /users/:username`), the [auto-deletion](/customer-resources/account-auto-deletion/) sweep, the completion of an unfinished erasure, `bin/erasures.js --replay`, the repair of an unfinished registration (`bin/reconcile-user-cores.js --registrations`), or the roll-back of an account whose creation failed. With `audit.onUserDelete: erase` (the default) nothing is written: the trail goes with the account.

A deletion by the holder:

```json
{
  "streamIds": [":_audit:access-cmr7f2k1x0001pdrt5a8d3h9q", ":_audit:action-account.deleted"],
  "type": "audit-log/account",
  "content": {
    "action": "account.deleted",
    "source": { "name": "holder", "ip": "85.5.225.68" },
    "record": { "trigger": "holder", "accessId": "cmr7f2k1x0001pdrt5a8d3h9q", "accessType": "personal" }
  }
}
```

A deletion by the auto-deletion sweep: `"source": { "name": "auto-deletion" }`, `"record": { "trigger": "date" }`, on the `action-account.deleted` stream only.

| Field | Meaning |
|---|---|
| `source.name` | who erased the account: `holder`, `admin`, `auto-deletion`, `ledger-replay` or `system`; `unknown` for an erasure recorded without its cause |
| `source.ip` | the client address, for a deletion by the holder only (the holder's own, as on the call records of the trail); left out when unknown. An administrator's address is never recorded |
| `record.trigger` | the word the [erasure ledger](/customer-resources/backup/#proof-of-erasure-the-erasure-ledger) keeps for this erasure: `holder`, `admin`, `date`, `inactivity`, `transfer-fallback`, `ledger-replay`, `unfinished-registration`, `creation-undone` (from 2.0.0-rc.104: a delegated account creation rolled back or undone; `source.name` is `system`), `system` or `unknown` |
| `record.accessId`, `accessType` | for a deletion by the holder, the personal access that asked; the record is also on that access's `access-` stream |

The record holds ids and fixed words only: no username, address of the account, token or text. The sweep's own record of the erasure (`account.autoDeletion.erase`, type `audit-log/account-auto-deletion`) is still written, just before it; from the same release it no longer holds the username. An erasure is never stopped by its record: one that cannot be written, or whose write has no answer within 10 seconds, is counted as a [lost audit record](/customer-resources/audit-setup/#records-that-could-not-be-written) and the erasure goes on. It is the last record the server writes on purpose, not a seal: the trail of an erased account stays open under `keep`, so the record of a call that was in flight during the erasure can follow it. Under `keep`, the roll-back of an account whose creation failed (a delegated account) leaves a trail reading `account.created` then `account.deleted`, for an account that was never usable (from 2.0.0-rc.104 its `record.trigger` is `creation-undone`, `system` before). Accounts erased earlier have no such record.

### The restore of the account

From open-pryv.io 2.0.0-rc.91, `bin/backup.js --restore` writes an `account.restored` record of type `audit-log/account` in the trail of each account it restores and keeps, after the records the backup held. An account rolled back by `--verify-integrity` gets none. Accounts loaded from a v1 migration archive get the record too: they are restored from a backup.

```json
{
  "streamIds": [":_audit:action-account.restored"],
  "type": "audit-log/account",
  "content": {
    "action": "account.restored",
    "source": { "name": "backup" },
    "record": { "backupDate": "2026-04-14", "target": "new", "afterErasure": "completed" }
  }
}
```

| Field | Meaning |
|---|---|
| `source.name` | `backup` |
| `record.backupDate` | the date (UTC, `YYYY-MM-DD`) of the backup's data for that account (in a chain, the newest run that holds it); left out when the backup does not say |
| `record.target` | `new`, or `existing` when the restore replaced an account of the core (`--overwrite`) |
| `record.afterErasure` | `completed` when the account had been erased after the backup and was restored with `--restore-erased`, `unfinished` when the restore withdrew an erasure that had stopped; absent otherwise |
| `record.auditChain` | from open-pryv.io 2.0.0-rc.108, with the [audit chain](#tamper-evidence-the-audit-chain) on: what the restore did to the chain, `imported` and `linked` (the audit records imported, and how many of them are in the chain), `firstSeq` and `lastSeq` (the first and last position they were linked at), `failed: true` when the audit import stopped on an error, and `source`, the backup's own summary of the chain (`headSeq`, `headHash`, `lastCheckpoint`), verified by nobody. A count that is not known is left out |

Nothing else: no username, backup path, run id or operator. The record is written under the id the account is restored under. With `audit.onUserDelete: keep`, a restore keeps the trail it finds (see [Backup and restore](/customer-resources/backup/#restore)), so the kept trail of an erased account, once restored, reads `account.deleted`, then `account.restored`. A record that cannot be written does not fail the restore. A subject's own restore through the API ([Subject Account Backup](/customer-resources/subject-account-backup/)) is a series of calls, each audited as a call: it writes no `account.restored`.

### The retention of the trail

An account's trail is kept by default. From the release after open-pryv.io 2.0.0-rc.108 the operator of a core may set a retention for the accounts' trails ([Retention of the accounts' trails](/customer-resources/audit-setup/#retention-of-the-accounts-trails)): the records older than that are then removed, oldest first, and each removal first writes an `account.auditPruned` record of type `audit-log/account` in the trail it cuts. So a trail may start later than the account, with the records of its cuts.

```json
{
  "streamIds": [":_audit:action-account.auditPruned"],
  "type": "audit-log/account",
  "content": {
    "action": "account.auditPruned",
    "source": { "name": "system" },
    "record": {
      "diff": { "retentionDays": 2190 },
      "result": { "cutoffTime": 1576000000, "removed": 1200, "unchained": 0, "first": { "time": 1570000000, "id": "..." }, "last": { "time": 1575990000, "id": "..." }, "capped": false, "trigger": "pass", "anchor": { "...": "..." } }
    }
  }
}
```

| Field | Meaning |
|---|---|
| `record.diff.retentionDays` | the retention applied, in days; `before` (seconds) too for a removal run by hand |
| `record.result.cutoffTime` | the records older than this time (seconds) were the ones to remove |
| `record.result.removed` | how many records went; `unchained`: how many of them were outside the [audit chain](#tamper-evidence-the-audit-chain) |
| `record.result.first`, `record.result.last` | the time and id of the oldest and the newest record removed |
| `record.result.capped` | `true` when the removal stopped at its limit and a later one goes on |
| `record.result.trigger` | `pass` (the core's daily pass) or `cli` (an operator's run by hand) |
| `record.result.anchor` | with the audit chain on, the prune anchor at the cut: the checkpoint from which the rest of the trail is verified |

It holds ids, times, counts, a hash and a signature: no username, address or text. The removed records are gone from the core; nothing in the trail says what they held. When everything else of an idle trail is gone, the record of the last cut ages and is cut in turn, which writes a new one: such a record is not activity on the account.

### Who is allowed to audit what?

The logs you are allowed to query depend on the access you are using.

#### Personal token

Whe using a **personal** token, you can query actions performed by any other access. You can also create **app** and **shared** accesses to audit any other access, by adding [permissions](/reference/#access) to the audited access id, such as:

```json
{
  "streamId": ":_audit:access-MY_AUDITED_ACCESS_ID",
  "level": "read"
}
```

#### App and shared tokens

When using an **app** or **shared** token, you can only query actions performed by the access you are using, and the permissions you were explicitely given on others.

### How to filter audit queries?

You can filter the sort of logs you wish to [query](/reference/#get-events) by **action** and **access id**. Each audit log gets 2 streamIds in the form of:

1. `:_audit:action-{method-id}`, see [API method ids](/reference/#method-ids).
2. `:_audit:access-{access-id}`, the id of the access that performed the action.

### How to retrieve Audit Logs in Pryv.io?

#### Build streamId

You can obtain the streamId related to the access you wish to audit by prefixing `:_audit:access-` to the access id such as:  

`:_audit:access-ckv85dn1a00011io99u37iflu`.

#### Streams parameter

In order to obtain audit events, you must specify the audit stream(s) in the [streams parameter of the events.get API method](/reference/#get-events). You can fetch any audit log by providing `:_audit:` or a specific one by providing an access or method id.

#### Paging

From open-pryv.io 2.0.0-rc.104, a call naming audit streams and streams of another store returns one list sorted by time, with `skip` and `limit` applied to it (see the [`streams` parameter](/reference/#methods-events-events-get)). Every call you make appends a record to the trail, so descending pages over `:_audit:` streams shift between calls: page with a pinned `toTime`, or ascending.

## Tamper evidence: the audit chain

From open-pryv.io 2.0.0-rc.108, each record stored in the audit storage, in an account's trail and in each core's [platform trail](/customer-resources/admin-audit/), is linked to the record before it by a SHA-256 hash over every stored field of the record, its position in the trail and the hash before it, written in the same transaction as the record. It is on by default. A core configured with a key also signs **checkpoints** of each trail (its head, signed with an Ed25519 key), and can copy each signed checkpoint outside its store, to an **anchor** (a file or a command, for example a write-once bucket). The read API is unchanged: records carry no position and no hash; the check is made offline, on a copy of the store. Setting it up: [The audit chain](/customer-resources/audit-setup/#the-audit-chain-tamper-evidence). The complete reference, with every finding and what to do about it, is the open-pryv.io page [docs/audit-chain.md](https://github.com/pryv/open-pryv.io/blob/master/docs/audit-chain.md).

### What the chain shows

- **An edit, a deletion, an insertion, a reordering or a hiding of stored records** made by anyone who does not also recompute the chain after it: SQL run on the audit tables, a bug, a restore gone wrong. The check names the class of change and its position.
- **A rewrite of the chain itself** (records changed and every hash after them recomputed) below a signed checkpoint, by someone who does not hold the checkpoint key: the stored checkpoint no longer matches the chain, and a forged signature does not verify.
- **A rewrite that also removed or replaced the stored checkpoints, and a cut of the most recent records:** only against the anchor copy, and only when that copy is out of the attacker's reach.
- **Records of one account's trail grafted into another:** the start of each chain and the checkpoint signatures are bound to the trail's id.

### What it does not show

- **No secret enters a hash.** Whoever can write the store can recompute the whole chain from any position, remove the last records and move the head back, rebuild a trail with a new start, or drop the chain's tables (the trail then reads as not chained, a warning). Without checkpoints, a passing check proves only that no change was made that did not also rewrite everything after it.
- **Signed checkpoints without the anchor copy.** A check with the public keys that passes does not exclude a rewrite that also deleted or replaced the stored checkpoints: it gives warnings at most, and nothing at all once the core has signed the rewritten chain again within the checkpoint period.
- **The anchor is optional, and the signed layer is only as strong as where its copy lives.** A copy on the same volume, or writable by the same administrator, protects nothing against that administrator. Someone holding both the store and the checkpoint key can rewrite and sign again; only an anchor copy out of their reach shows it.
- **The most recent records**, since the last signed checkpoint (at most 1000 records or one hour while the trail is written to; an idle trail's tail stays unsigned until its next record or the next run of the `checkpoint` command), are protected by the hash chain only.
- **Records written before the chain started** (history before the upgrade) are counted, not protected: one more than counted is found, one fewer is not (the report only shows a lower count), nor one removed and one inserted.
- **Records suppressed before they are written** (a patched server) are out of its reach. Records stored by a process that does not chain are listed as records outside the chain: a failure once the trail has a chain, or with `--chain-since` (below).
- **Clocks are not checked.** A record's `time` is data like any other field; the order is carried by the links.
- **What a retention removed is gone:** a prune anchor proves that the range verified when it was cut and how many records went, not what they said.
- **Restored records** (origin `restore`) are history the core did not witness: a signed checkpoint after a restore says these records were there after the restore, not that they are what was first recorded. The check lists where they are in each trail.

### Checking a trail offline

The auditor runs the open-pryv.io command `bin/audit-chain.js verify`, on a copy of the audit store:

```
node bin/audit-chain.js verify --config verify.yml \
  --pubkey core-key-2026.pub --pubkey core-key-2027.pub \
  --anchors anchors.jsonl --chain-since 2026-12-20T00:00:00Z --json > report.json
```

- **On a copy, read-only.** `verify` opens the store read-only and creates or changes nothing; verify a copy all the same (SQLite: the audit files with their `-wal` and `-shm` files, in a writable directory; PostgreSQL: a role holding `SELECT` on `audit_events`, `audit_chain`, `audit_chain_head` and `audit_checkpoints` is enough, and the role's or the server's statement timeout applies). The configuration names only the audit storage: no users index nor platform store is needed.
- **`--pubkey`** (repeatable): every public key the core ever signed with. Never a private key.
- **`--anchors`**: the anchor copy, read line by line (a very large one is verified per `--user`, or split by period).
- **`--chain-since`**: the time, with its zone, from which every process of the platform chained (the upgrade). Any record outside the chain with a later time, or with none, is then a failure. It reads the record's own `time`, which whoever can write the store chooses: it finds the records of a process that did not chain, not a record inserted with an earlier time into a trail that has no chain.
- **`--user <id>`** (repeatable): these trails only (the platform trail is `platform-trail`). **`--json`**: the report as JSON.
- **`--no-account-cuts`** (from the release after 2.0.0-rc.108), for a platform whose policy is to keep the accounts' trails: a prune anchor stored on an account's trail is a failure (`unexpected-cut`) and that trail is verified from its first position.
- **A trail cut by a retention** (the platform trail's, or from the release after 2.0.0-rc.108 an account's) is verified from its latest prune anchor (with keys given, the latest one they signed): `verified from the prune anchor at seq N`, and in the summary `trails verified from a prune anchor`. **Give the keys:** without `--pubkey`, a deletion of an account's oldest records dressed as a cut (a planted unsigned anchor and its record) reads as the warning `unsigned-cut`, where releases up to 2.0.0-rc.108 read a failure. On a core without a checkpoint key every true cut reads `unsigned-cut` too: there a cut and a deletion dressed as one cannot be told apart. A warning leaves the exit code of a pass, so the auditor of a core that keeps its accounts' trails verifies with `--no-account-cuts`, `--pubkey` and `--anchors`, or treats any `unsigned-cut` on an account's trail as a finding. A verifier of an earlier release reads an account's trail cut by a later one as `seq-gap`: verify a store with the release that wrote it, or a newer one.
- **The result.** Exit 0: nothing failed; 1: a failure was found; 2: nothing failed but the run is incomplete, or it could not run. `PASS` needs at least one chained trail verified and none failed; `NOTHING VERIFIED` (exit 0) means no trail is chained, never a pass; a trail with no chain reads `NOT CHAINED: n rows, none protected`.
- **Failures** (each to be treated as an incident or explained): `row-mismatch` (a record changed), `row-missing` (a record deleted), `link-broken`, `seq-gap` (records and chain rows deleted), `genesis-mismatch`, `genesis-unverifiable`, `head-mismatch` (a cut tail, the head moved), `restart`, `unchained-row` (records outside the chain that cannot be excused), `checkpoint-mismatch`, `checkpoint-bad-signature`, `anchor-mismatch`, `unexpected-cut` (with `--no-account-cuts` only). **Warnings:** `no-chain`, `row-hidden`, `unsigned-cut`, `unsigned-checkpoint`, `unknown-key`, `no-checkpoint`, `tail-unsigned`, `below-cut`, `anchored-trail-absent` (an erased account: match it with the [erasure ledger](/customer-resources/backup/#proof-of-erasure-the-erasure-ledger)). **Information** changes no result: the records before the chain, the restored records and where they are (`restoreRanges`), the checkpoints and anchor lines checked.
- **Findings that stay, explained once by the operator:** a `restart` (a signed checkpoint taken before it still proves the records up to its position), `genesis-unverifiable`, a trail whose chained records were removed without a prune anchor (by hand, by SQL, by a script, or on the platform trail by a build that predates prune anchors; no release does this: a `seq-gap`, and an account's trail in that state is never cut by the retention again), a prune anchor no key given vouches for, and the earlier anchor lines of a trail after an overwrite restore (`anchor-mismatch`, explained by the `account.restored` record).

## Why using Audit Logs on Pryv.io

In addition to providing proof of compliance and operational integrity, audit logs can help you monitor activity on your servers :

- by tracking access to data : **who** accessed **what** and **when**. You can track all accesses to data and check that only the authorized users have read the data.
It can be used to see whether a user account has been hacked, or whether user account privileges were escalated to access specific files or directories with sensitive information.

- by tracking data changes. One of the principles of GDPR being “integrity”, you have to be able to reconstruct the lifecycle of any data flowing in your system. This means keeping the data correct and logging any modification.

- by logging GDPR-specific activities, e.g. when a data subject invokes his rights. Each request can be securely logged so that you can prove to authorities the exact sequence of events relating to the particular data subject.

- by logging consent and the accompanying context (date, time, IP address, etc). The consent withdrawal must also be logged, so that the whole history of the consent of the data subject is transparent. This way you will be able to prove to regulators wh

![Why using Audit Logs](/assets/images/Audit_log_why.png)