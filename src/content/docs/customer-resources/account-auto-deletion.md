---
title: 'Account auto-deletion'
description: How a Pryv.io platform deletes accounts, or hands them over to a beneficiary, at a date their holder chose or after a period without use, with reminder mails, a minimum notice, an optional suspension before the erasure and an optional operator preset. Settings, safeguards, mail templates and what the holder sees.
---

An account can be deleted automatically, at a date its holder chose, or after a period without use. The period is either the holder's choice or a preset of the platform. Reminder mails go out before the deletion, and no account is deleted without notice. From open-pryv.io 2.0.0-rc.106 a platform may also suspend an account at its deadline and erase it only after a grace period (off by default, see [Suspension before erasure](#suspension-before-erasure)).

**Default: nothing is deleted.** A platform has no preset out of the box, so an account is only ever scheduled for deletion because its holder asked for it, and only where the platform allows its holders to delete their own account (see [Self-deletion](#self-deletion-user-accountdelete)).

Holders set their schedule with [`account.setAutoDeletion`](/reference/#methods-account-account-setAutoDeletion) and read it with [`account.getAutoDeletion`](/reference/#methods-account-account-getAutoDeletion), typically from the account app (`service.account`). Clients detect the feature through `features.autoDeletion` in [service info](/reference/#service-info).

## How it works

### Triggers

A schedule has exactly one trigger:

- **`date`**: delete at a fixed instant the holder chose. Using the account does not move it.
- **`inactivity`**: delete when the account has not been used for a number of days.

### What counts as use

Use is the latest use of the account's **personal** accesses:

- a sign-in, and every call made with the token it issues, or with a personal token of the holder;
- every call made by a [delegate](/guides/account-delegation/) of the account with their own token (a caregiver managing it counts as use).

**App accesses do not count by default**: an app the holder connected, an OAuth session or an app a delegate granted can sync in the background for years without anyone using the account. Set `account.autoDeletion.inactivity.countAppUse: true` to count their calls as use too. `account.getAutoDeletion` reports their latest use (`lastActivity.app`) either way.

**Shared accesses never count**: a doctor reading shared data, or an integration writing into a shared stream, does not keep an account alive. Neither do failed sign-ins, public methods, webhook deliveries, nor attachment downloads (which are not tracked).

The platform keeps the latest use it has seen, so deleting an access does not make an account look unused for longer.

Inactivity is measured from the access usage tracking (`accessTracking.isActive`, on by default). With tracking off, the `inactivity` trigger is not offered on that core and an inactivity preset refuses to boot; the `date` trigger still works.

### Operator preset

`account.autoDeletion.inactivity.defaultDays` sets a preset: delete accounts unused for that many days. A holder may change it or opt out, unless you forbid it (`userOverride`, `allowUserOptOut`).

- **It applies only to plain accounts with an email address.** Accounts without an address (no reminder could reach them), group accounts (accounts with members) and accounts under a delegation are not covered by a preset. Their holders can still set a schedule themselves.
- **It applies only on a core that sends mail.** Without mail the preset never applies, and the core logs a warning at boot.
- **Its clock starts the first time it applies to an account.** Turning a preset on for a platform with accounts unused for years does not delete them at the next pass: each one gets the full reminder schedule first. Lowering the preset (from 365 to 90 days, say) restarts the clock of the accounts it covers; raising it does not.
- **It is per core.** Configuration is one file per core: for a platform-wide preset, set the same values on every core.
- **It is your storage-limitation rule.** When you set `defaultDays`, your privacy notice must say so: the period, and what counts as use of an account.

A schedule the holder chose takes precedence over the preset; `mode: "default"` brings the account back to it.

### Reminders and minimum notice

Reminders are mailed to the account's primary email address `reminders.leadDays` before the deletion (by default 60, 30, 7 and 1 day before), and copied to each of its other addresses whose ownership was proved (a mailed link or code, or the operator); pending or only asserted addresses, an address another account holds and a transfer's beneficiary get no copy. The primary address carries the notice: a copy goes out only once the primary's reminder did, and a copy not sent is logged, not retried. A reminder whose lead is not shorter than the period is dropped (a 45-day period gets the 30, 7 and 1-day ones). They link to the account app, to change or cancel the schedule, and to its data page, to download the data before the deletion.

- **In `inactivity` mode, signing in postpones the deletion.** Any use moves the deadline, and the reminder schedule starts again. There is no "keep my account" link in the mails: signing in does that.
- **Each reminder is sent once per deadline.** A deadline that moves by less than a day (the normal jitter of an account in use) keeps the schedule.
- **After downtime, only the most imminent overdue reminder is sent**, never a burst.
- **Minimum notice.** No account is deleted less than `reminders.minNoticeDays` (default 7) after the first notice actually sent to it; the deletion waits. The confirmation mail of a holder's setting counts as the first notice. A mail that cannot be delivered is retried at the next pass, and the deletion waits for it. From open-pryv.io 2.0.0-rc.114, a reminder refused for good (the mail server rejects the recipient with a 5xx, or another account holds the address) backs off: it is tried again after two pass intervals, then four, doubling up to 7 days, and at once after a change of the address or of the setting, or a use of the account. A deferral (4xx) and a failed transport are still tried at every pass. Deletion timing is unchanged.

An account that cannot receive mail is handled explicitly: a holder setting a schedule on it must acknowledge that no reminder will come (`acknowledgeNoReminders`). If the address is removed later, a schedule set without that acknowledgement is held (`blocked: { reason: "no-email" }`) until an address is set again.

### The deletion sweep

Each core runs one sweep, in one of its API workers, every `sweepIntervalMs` (default every 6 hours). No cluster coordination is needed: an account lives on one core. For each account with a schedule, a pass:

1. computes the latest use and the deadline, and sends the reminders that are due;
2. when the account is due, reads its latest use again (a sign-in may have just happened);
3. runs the same checks as a direct account deletion. When one refuses (for example, the account controls a delegated account that has no email address of its own; from open-pryv.io 2.0.0-rc.99, an address still awaiting verification counts as none), the schedule is held (`blocked`), the holder is mailed once, and the check is retried at each pass without further mail;
4. deletes the account exactly as a direct deletion does: its data, attachments, high-frequency series and accesses, its delegations and cross-account relationships (the counterparties are notified), and its audit log according to `audit.onUserDelete`. What an erasure leaves on disk, and how late work for an erased account is refused, is described under [erased accounts](/customer-resources/backup/#erased-accounts-on-disk-and-in-the-database). With a [grace period](#suspension-before-erasure) (from 2.0.0-rc.106), a `delete` schedule suspends the account at this step instead, and the erasure comes at the end of the grace.

Safeguards:

- **`dryRun: true`** makes the sweep log the reminders it would send and the accounts it would delete, and do neither. Run it first when you set a preset on a platform with dormant accounts, to see the numbers. From 2.0.0-rc.106 it also logs the accounts it would suspend, and erases no suspended account.
- **`maxDeletionsPerPass`** (default 20) caps the deletions of one pass; the rest wait for the next. It limits the damage of a configuration mistake. From 2.0.0-rc.106 it also caps the suspensions a pass starts (the same number, counted apart).
- A pass still running when the next is due is not doubled.
- An erasure interrupted halfway (a crash, a failed step) is completed at the next pass.
- **Each pass is logged** (from open-pryv.io 2.0.0-rc.114), an idle one too: `auto-deletion sweep: pass started, N account(s) listed, ...`, then `auto-deletion sweep: pass ended in N ms, N account(s) listed, N looked at, N skipped, N under erasure; ...` followed by the counts of the pass (reminders sent, refused, held back after a refusal, accounts erased, newly blocked, left for the next pass, failures). The duration is the measure of a pass. Before, the summary was logged only when a pass did something.
- **Accounts with nothing due are skipped** (from 2.0.0-rc.114): a pass reads the schedules in batches and skips an account whose first reminder (else its deadline) is still to come under the policy in effect; a use of the account only moves that instant later. Suspended or blocked accounts, transfers and schedules under another policy are always looked at. The first pass after a start of the core is a full one (every account with a schedule, the start line says `full pass`), and so is the next one after a change of the auto-deletion settings (`sweepIntervalMs` and `maxDeletionsPerPass` excepted), of the mail capability, of `accessTracking.isActive` or of `user-account.delete`, or after a full pass that ended with a failure or left an account to the next pass. What is sent, suspended and erased is unchanged.
- Each deletion is logged at warning level before it starts and once it is done (username, trigger, whether the policy was the holder's or the platform's, deadline, when the notices were sent; never an email address). With `audit.onUserDelete: keep`, an audit record of the deletion is kept as well (`account.autoDeletion.erase`; from 2.0.0-rc.91 it no longer holds the username, and is followed by the [`account.deleted` record](/guides/audit-logs/#the-deletion-of-the-account) every erasure writes under `keep`). Since 2.0.0-rc.89, every deletion also leaves a durable record without personal content (the trigger `date` or `inactivity` included, and `transfer-fallback` from the release after 2.0.0-rc.89), kept after the account is gone: see [the erasure ledger](/customer-resources/backup/#proof-of-erasure-the-erasure-ledger).

By default there is no grace period after the deadline: the 1-day last notice, the minimum notice, the per-pass cap and the dry run are the safeguards. A holder who comes back before the deadline only needs to sign in. From 2.0.0-rc.106 you can set a grace period: see [Suspension before erasure](#suspension-before-erasure).

From 2.0.0-rc.90, a pass never acts on a schedule changed while it checks the account: it reads the holder's setting, the schedule and the transfer again right before it erases, opens or ends a claim window, and a last time once the erasure is recorded as in progress. A change made meanwhile (the holder moving their date, a support reset, a claim) leaves the account to the next pass.

### Suspension before erasure

From open-pryv.io 2.0.0-rc.106, a core can suspend an account at its deadline and erase it only after a grace period, so a holder who missed the reminders can still get the account back. It is opt-in: `account.autoDeletion.suspension.graceDays` is `0` by default, and accounts are then erased at their deadline as described above. Set it per core (0 to 365 days) in the files, or for the whole platform in the [platform store](/customer-resources/platform-configuration/#data-policy-what-is-kept-uploads-webhooks-and-the-account-policy) (owner only; the `gitops` lockdown profile lists it as read-only). 30 days is a sensible value. **State it in your privacy notice:** the data of a suspended account is kept that many days longer than the deadline its holder was told.

**When an account is suspended.** With a grace above 0, a due `delete` schedule (a date the holder chose, a period without use, your preset) goes through the same checks as an erasure (the latest use read again, the deletion guards, the last look at the schedule) and the sweep then suspends the account instead of erasing it. The erasure date (`eraseAt`) is fixed at that moment, `graceDays` later: changing the setting afterwards does not move it for accounts already suspended. A deletion guard objecting at the deadline holds the schedule as before (`blocked`, the account is not suspended). `maxDeletionsPerPass` caps the suspensions of a pass as well (counted apart from the erasures), and `dryRun: true` only logs the accounts it would suspend. Each suspension is logged at warning level and recorded in the account's own audit trail (`account.autoDeletion.suspend`). Transfers are never suspended: their claim window and fallback are unchanged, and a `delete` fallback erases the account without a suspension. [Service info](/reference/#service-info) advertises the grace as `features.autoDeletion.suspensionGraceDays` when it is above 0.

**What a suspended account answers.** Every call made with one of its accesses (personal, delegate, app, shared, OAuth session, attachment read token) is refused with `403 account-suspended`, over every transport (HTTP, batch calls, socket.io, high-frequency series, event previews, deliveries made inside the core). Personal accesses get the erasure date in `data.eraseAt`. An unknown token or an expired session keeps its own answer. The holder can still:

- sign in (`auth.login`, with its second factor or a third-party sign-in) and sign out (`auth.logout`);
- read the schedule ([`account.getAutoDeletion`](/reference/#methods-account-account-getAutoDeletion), which answers `suspended`, `suspendedAt` and `eraseAt`) and reactivate the account ([`account.reactivate`](/reference/#methods-account-account-reactivate)), on their own HTTP routes only, never in a batch call nor over socket.io;
- use the public methods (password reset, email verification).

Everything else is refused until the account is reactivated: changing the schedule (`account.setAutoDeletion`), downloading the data (reactivate first, then download), the second-factor methods that need a personal token, the administrator and setup portal sign-in, the hand-off of an app access request. None of the calls a suspended account still answers counts as use of the account, except `account.reactivate` itself: **signing in alone does not reactivate it.**

Other accounts can still end what links them to it, write-only and without reading anything of it: a [cross-account messaging](/guides/cross-account-messaging/) relationship delivering a notice into its `:_cmc:inbox` (`consent/revoke-cmc` or `consent/back-channel-cmc`; any other event is refused), such a relationship deleting the access it holds (`accesses.delete`), and the [delegation](/guides/account-delegation/) calls that end a relationship or an invite (release, undoing a creation, the detach notice, refusing an invite, completing an acceptance). So a counterparty's revocation or another account's deletion still tears its links with a suspended account down. The delegation calls that would answer a token, a status or a control endpoint stay refused. Webhooks are not stopped: a locked account does not change, so they have nothing to report.

**OAuth.** The sessions of a suspended account are not refreshed (`invalid_grant`; the refresh token is kept and works again once the account is reactivated) nor exchanged (`invalid_grant`), an authorization code issued before the suspension mints nothing (`invalid_grant`; the holder consents again once reactivated), [introspection](/customer-resources/auth-oauth2/) answers `{ "active": false }`, and the consent pages refuse its sign-in.

**How soon the lock applies.** At once in the process that suspended the account; in the core's other processes within one cache-bust message (at most `caching.accessMaxAgeSeconds` if that message is lost). Open socket.io connections are dropped at their next check (`oauth.clientRevokeCheckSeconds`), and a high-frequency series read within its cache lifetime.

**Reactivation.** The holder signs in and calls `account.reactivate` (the account app does it); no password is asked, since it only moves the erasure later. An `inactivity` schedule starts again from now, with its full reminders. A date the holder chose has passed: that setting is removed (the answer says `reactivated.dateCleared: true`) and your policy (your preset, or none) applies afresh. A [delegate](/guides/account-delegation/) may reactivate an `inactivity` schedule (the account's use would have kept it alive), not a date the holder chose (`auto-deletion-delegate-refused`). The holder is mailed the confirmation (`account-deletion-scheduled`, with `REACTIVATED`, and `DATE_CLEARED` when the date was removed). An erasure already started cannot be stopped (`invalid-operation`, `data.reason: "erasure-in-progress"`). A successful reactivation counts as use of the account. The call answers after about half a second (more when an erasure record exists; it checks that no pass of the sweep wrote the suspension back meanwhile): an app shows it as pending.

**At the end of the grace** the sweep erases the account through the same checks as any erasure (the per-pass cap, the deletion guards, the last look at the schedule, the dry run). A deletion guard objecting then holds the erasure: the account stays suspended, the holder gets the on-hold mail once (it says the account stays locked until reactivated) and the guard is asked again at every pass. The sweep's record of the erasure gains `suspendedAt`.

**Lifted without the holder:**

- you reset the schedule with [Stop a pending deletion](#stopping-a-pending-deletion-support) (its answer gains `was.suspended`);
- you change or remove the policy that set it (your preset, for example): at its next pass the sweep restarts the schedule under the policy in force and mails the holder. A preset also stops applying to an account when the core can no longer mail it: its suspension is lifted then too, and the confirmation of that lift is logged as not sent;
- the account was used after its suspension (its personal or delegate accesses, or its app accesses with `inactivity.countAppUse`). A use within 300 seconds of the suspension, or `platform.configPollSeconds` when larger (the time the lock takes to reach every process), does not count. While the lock is in force no such use can happen, so a use means the lock was off (below) and the holder active: the sweep lifts the suspension and never erases the account. This rule needs the access usage tracking (`accessTracking.isActive`, on by default): with tracking off, no use is seen, and only a reactivation or a reset lifts a suspension.

Each lift by the sweep is recorded in the account's audit trail (`account.autoDeletion.reactivateByPolicy`, with `reason` `policy` or `use`); `account.reactivate` is audited like any call.

**Turning the lock off, and on again.** The lock is in force only while the feature is on and the grace above 0. Set `graceDays` back to 0, or `enabled: false`, and suspended accounts are unlocked: every access of them works again, other parties' included. With the grace back at 0, the sweep lifts the suspension of an account used meanwhile and erases one left unused at its stored date; with the feature off, nothing is erased until it is on again. **Before switching the feature on again, or raising the grace from 0,** run a pass with `dryRun: true` and [reset](#stopping-a-pending-deletion-support) the accounts you want to keep: a suspended account left unused whose stored date has passed is erased at the first pass. With access usage tracking off (`accessTracking.isActive: false`), the sweep cannot see that an account was used while it was unlocked, so every suspended account whose stored date has passed is erased then: the dry run and the resets are the only safeguard.

**Mails.** The holder is mailed at the suspension and, with a grace of 2 days or more, once more the day before the erasure (`FINAL_NOTICE`), with the template `account-suspended`, copied to the account's other proved addresses as the reminders are. Its switch is `services.email.sendAccountSuspended` (on by default). These mails are best effort: switched off or failing, the account is still suspended and erased on its date (it had its reminders); a send refused or failed is retried at the next passes and never moves the erasure date. With a grace above 0, the confirmation and the reminders say that the account is suspended at the deadline and erased later unless reactivated. See [Mails](#mails).

**Restoring a backup** brings an account's schedule back without its suspension: the restored account is not locked, and the sweep judges it again at its next pass (it is suspended again, with a fresh grace, if it is due).

**Before you set a grace,** on a platform whose templates are in the platform store, set the new and changed templates (`account-suspended`, and `account-deletion-scheduled`, `account-deletion-reminder` and `account-deletion-blocked` again) with `bin/mail.js templates set` (see [Mails](#mails)), or `seed` on an empty store. **Rolling back:** a release without this feature ignores the suspension and erases a suspended account at its next pass. Before downgrading, set `account.autoDeletion.dryRun: true`, or reset the suspended accounts.

### Stopping a pending deletion (support)

For a holder who cannot sign in in time (in hospital, travelling), call [Stop a pending deletion](/reference-system/#stop-a-pending-deletion) (`POST /system/admin/auto-deletion/clear`, admin key, from 2.0.0-rc.90) on the core that hosts the account, with the `username` and a `reason`:

- **By default the schedule restarts**: its clock starts again from now, as a sign-in would, with its full period and reminders. Your preset or the holder's own period still applies. A holder's own **date** has no clock: it is refused.
- **`removeSetting: true` removes the holder's own schedule** (a date or a period); your preset, if any, then applies from now. The holder's schedule is their own erasure request: remove it only on their verified request. A `never` setting is never removed.
- A transfer claim window nobody has claimed yet is cancelled, as a use of the account would; once the claimant controls the account the transfer is completed and the call answers `409`. An erasure already started cannot be stopped.
- A [suspended](#suspension-before-erasure) account (from 2.0.0-rc.106) is unlocked by the reset, under the same rules (a holder's own date needs `removeSetting: true`); the answer says `was.suspended: true`.

The holder is mailed the change with your `reason` as written (keep it factual, plain text, without anyone else's data), and the account's own audit trail records it. **Set the `account-deletion-scheduled` template again first** on a platform seeded before that release: the earlier template does not show the reason and ends with the advice to change the password.

## Configuration

The block lives in the per-core `account` section of `override-config.yml`. Values shown are the defaults.

```yaml
account:
  autoDeletion:
    enabled: true
    dryRun: false
    inactivity:
      defaultDays: null
      minDays: 90
      maxDays: 3650
      countAppUse: false
    userOverride: true
    allowUserOptOut: true
    date:
      minLeadDays: 14
    reminders:
      leadDays: [60, 30, 7, 1]
      minNoticeDays: 7
    sweepIntervalMs: 21600000
    maxDeletionsPerPass: 20
    suspension:
      graceDays: 0
```

| Key | Default | Meaning |
|---|---|---|
| `enabled` | `true` | `false` hides the feature (`features.autoDeletion` is absent, both methods answer `unavailable-method`) and stops the sweep: nothing is deleted. |
| `dryRun` | `false` | `true`: the sweep logs what it would send and delete, and does neither. |
| `inactivity.defaultDays` | `null` | The operator preset, in days. `null`: no preset, accounts are never deleted unless their holder asks. |
| `inactivity.minDays` / `maxDays` | `90` / `3650` | The periods a holder may choose. |
| `inactivity.countAppUse` | `false` | `true`: calls made with app accesses count as use of the account too (see [What counts as use](#what-counts-as-use)). |
| `userOverride` | `true` | A holder may choose a date or a period (and so change the preset). `false`: holders can only follow the platform's policy or, if allowed, opt out. With no preset either, the feature does nothing. |
| `allowUserOptOut` | `true` | A holder may set `never` while the preset covers the account. `false` enforces the preset as a retention rule. |
| `date.minLeadDays` | `14` | How far from now, in days, a chosen date must at least be. |
| `reminders.leadDays` | `[60, 30, 7, 1]` | Days before the deletion the reminders are sent; positive whole numbers, strictly decreasing. |
| `reminders.minNoticeDays` | `7` | Minimum days between the first notice and the deletion; at least 1, and not more than `date.minLeadDays`. |
| `sweepIntervalMs` | `21600000` (6 h) | How often the sweep runs; at least `60000` (1 min). |
| `maxDeletionsPerPass` | `20` | Deletions per pass at most, and from 2.0.0-rc.106 suspensions per pass at most (counted apart); `0` = no limit. |
| `suspension.graceDays` | `0` | From 2.0.0-rc.106: days a `delete` schedule keeps the account suspended between its deadline and its erasure, 0 to 365. `0`: erased at the deadline. See [Suspension before erasure](#suspension-before-erasure). |
| `transfer.claimWindowDays` | `90` | How long a beneficiary has to claim an account once its transfer starts (see [Transfer to a beneficiary](#transfer-to-a-beneficiary)). |
| `transfer.identitySecretsKey` | `null` | Key (base64, 32 bytes; YAML only, like other secrets) encrypting the beneficiaries' names and dates of birth and deriving the claim and decline links. `null`: derived from `auth.keyRoot` (from 2.0.0-rc.108), else from `auth.adminAccessKey`. |

**Rotating the key.** With `identitySecretsKey: null`, the key follows the [key root](/customer-resources/administrators/#the-key-root-and-rotating-the-admin-key): set `auth.keyRoot` (to the current admin key value) before rotating `auth.adminAccessKey`, and the stored names, dates of birth and mailed links are not affected. Up to 2.0.0-rc.107, rotating the admin key made the stored names and dates of birth unreadable and the claim and decline links already mailed invalid; from 2.0.0-rc.108 a core whose key root changed refuses to start instead. Setting or changing a dedicated `identitySecretsKey` has that effect once (stored identities read as absent, mailed links stop working until the next re-send): it is the remedy when the key root may be exposed.

**Boot checks** (also run offline by `node bin/check-config.js <your-config.yml>`): `minDays <= defaultDays <= maxDays`, valid `leadDays`, `minNoticeDays` between 1 and `minLeadDays`, `suspension.graceDays` a whole number from 0 to 365. A preset with `accessTracking.isActive: false` refuses to boot (inactivity could not be measured). A preset on a core without mail, or without `service.account` (the account app the mails link to), boots with a warning.

### Self-deletion (`user-account.delete`)

A holder can schedule the deletion of their account only where they could delete it directly: `user-account.delete` must list `personalToken`. The shipped default lists `adminToken` only; there, `features.autoDeletion.actions` is empty and holders cannot set a date or a period (`auto-deletion-action-not-allowed`), though they can still set `never`. An operator preset is your own act and is not bound by this setting.

```yaml
user-account:
  delete:
    - 'adminToken'
    - 'personalToken'   # lets holders delete their account, and schedule its deletion
```

### What holders cannot do

- **A delegate cannot set it.** A [delegate](/guides/account-delegation/) can read the schedule but not change it: only the account's own sign-in can, as for detaching a delegate.
- **Arming or shortening needs the password.** Setting a schedule, or bringing the deletion nearer, requires the account password, counted like a sign-in attempt. Clearing it or moving it later does not.
- **Choosing who gets the account needs the password.** Setting or changing a transfer (the beneficiary, the fallback, the notice, a name or a date of birth) requires it too, and so does turning a transfer into a deletion.

## Transfer to a beneficiary

Instead of a deletion, a holder may choose `action: transfer`: at the date, or after the period without use, the account is handed over to a beneficiary, who becomes its **controller** through [account delegation](/guides/account-delegation/) and manages it from their own account. The holder's sign-in is left as it is. A platform preset always deletes; a transfer is always the holder's own choice.

**Offered where it can work:** account delegation on (`delegation.active`), mail configured, and `service.account` set (the claim and decline pages are pages of the account app). `features.autoDeletion.actions` then lists `transfer`. Where holders may not delete their account (`user-account.delete`), a transfer is still offered, with `keep` as the only fallback.

**What the holder gives:**

- the beneficiary's **email address** (required): the beneficiary is reached by mail only;
- optionally their **name** and **date of birth**: used only if the email cannot reach the beneficiary, by you, the operator, to check the identity of a person who asks for the account. They are stored encrypted in their own account field, never returned by the API (not even to the holder), and erased, with every earlier version, when the transfer completes, is cancelled, declined or lapses, when the beneficiary changes, and with the account. The account app shows the holder this notice next to the two fields. **No reading method is shipped yet:** nothing can read them for now. When one is, the notice promises that every reading is logged and reported to the holder's address, and that you read them only after the transfer started;
- when to tell the beneficiary: **at setup** (`atSetup`: mailed at once, with a link to decline) or only **when the transfer starts** (`atTrigger`);
- the **fallback** if nobody claims it: `delete` (only where the holder may delete the account) or `keep`.

**When it is due,** the sweep opens a **claim window** of `transfer.claimWindowDays` days instead of erasing: the beneficiary is mailed a claim link (sent again 30 and 60 days later, the same link), and the holder is told. The reminders before it say "will be transferred to". In `inactivity` mode, a use of the account before anyone claims it (the holder's, or a delegate's) cancels the transfer, up to the moment the fallback would apply: both are mailed and the clock starts again. In `date` mode the holder cancels it in the account app; a new date or period not yet due also closes an open window. Transfers are offered only with the claim mail on, and telling the beneficiary at setup only with the beneficiary-named mail on.

**The claim.** The link opens the account app's claim page. The beneficiary signs in to their own account on the platform (any core), or creates one, and accepts: the page calls [`account.transferClaim`](/reference/#methods-account-account-transferClaim) on the holder's core, which binds the transfer to that account and sends it a delegation invite on the holder's behalf; the page accepts the invite on the beneficiary's core and claims again, which completes the transfer. The holder's auto-deletion setting is then cleared (a new schedule needs the holder's own sign-in) and both are mailed. Possession of the link is the proof of being the beneficiary; the name and date of birth are never asked. The first account to claim is the only one that can; a claim with a wrong link counts on the address's budget of failed secrets (`auth.passwordAttempts.perIp`) and is reported to the holder in the app; it refuses nothing else, so nobody who merely knows the username can lock the beneficiary out. A beneficiary who claimed may still decline until they accept the delegation invite (after that the transfer is completed), and refusing the invite counts as declining. A holder who uses the account (inactivity) before the claimant accepted also cancels the transfer; after a decline the schedule goes on as a deletion, never as a transfer to the same person. The holder's core accepts a transfer's delegation invite only while that transfer is still claimed by the invited account: an invite left over from a transfer that was cancelled, declined or lapsed is refused (`410`) and withdrawn from both accounts' delegate lists.

**At the end of the window without a claim,** the fallback applies: `keep` leaves the account (the holder's setting becomes `never`, or your preset where opting out is not allowed, with its full reminder schedule from that day); `delete` erases it as a scheduled deletion would, through the same checks (deletion guards, self-deletion, `maxDeletionsPerPass`), recorded with the trigger `transfer-fallback`. A beneficiary who declines makes the fallback apply at once (before the deadline: the schedule becomes a deletion, or `never`).

**Data protection.** The beneficiary's address, and their name and date of birth when given, are personal data of someone who did not give them to you; the beneficiary mails tell them who named them and on what terms. Whether a notice only when the transfer starts (`atTrigger`) is enough for your jurisdiction is a question for your data protection officer.

## Mails

| Mail | Sent when | Template | Switch |
|---|---|---|---|
| **Confirmation** | the holder changes the setting, clearing included, or the support resets it; it names the deadline, or says nothing is scheduled | `account-deletion-scheduled` | `services.email.sendAccountDeletionScheduled` |
| **Reminder** | at each `reminders.leadDays` before the deletion | `account-deletion-reminder` | `services.email.sendAccountDeletionReminder` |
| **Deletion held** | a check refused the deletion (sent once) | `account-deletion-blocked` | `services.email.sendAccountDeletionBlocked` |
| **Suspension** | from 2.0.0-rc.106, with a [grace period](#suspension-before-erasure): the account is suspended, and (grace of 2 days or more) the day before its erasure | `account-suspended` | `services.email.sendAccountSuspended` |
| **Beneficiary named** | to the beneficiary, when named with `atSetup` (with a decline link) | `account-transfer-named` | `services.email.sendAccountTransferNamed` |
| **Claim link** | to the beneficiary, when the claim window opens, and again 30 and 60 days later | `account-transfer-claim` | `services.email.sendAccountTransferClaim` |
| **Transfer started** | to the holder, when the claim window opens | `account-transfer-started` | `services.email.sendAccountTransferStarted` |
| **Transfer cancelled** | to the holder and the beneficiary: the account was used, the holder changed it, or the beneficiary declined | `account-transfer-cancelled` | `services.email.sendAccountTransferCancelled` |
| **Transfer lapsed** | to the holder, when the window ends without a claim and the account is kept | `account-transfer-lapsed` | `services.email.sendAccountTransferLapsed` |
| **Transfer completed** | to the holder and the beneficiary | `account-transfer-completed` | `services.email.sendAccountTransferCompleted` |

Keep the beneficiary named and claim link mails on wherever transfers are offered: without them a transfer cannot reach its beneficiary.

All are on by default (up to 2.0.0-rc.90 the switches were sub-keys of `services.email.enabled`, e.g. `services.email.enabled.accountDeletionReminder`; see [Upgrading](/customer-resources/emails-setup/)), go to the account's primary address (reminders and suspension mails are also copied to its other proved addresses, see above) in its language (else `services.email.defaultLang`), and are skipped when the account has no address or the core sends no mail. A failed confirmation never fails the holder's change; with the confirmation switched off, the first reminder is the first notice. The template names can be changed with `services.email.accountDeletionScheduledTemplate`, `accountDeletionReminderTemplate`, `accountDeletionBlockedTemplate` and (from 2.0.0-rc.106) `accountSuspendedTemplate`.

The templates get these variables:

| Variable | Value |
|---|---|
| `USERNAME` | the account's username |
| `DEADLINE` | date and time of the deletion (UTC), `''` when none is scheduled |
| `DAYS_LEFT` | days left before the deletion |
| `TRIGGER` | `date`, `inactivity`, or `none` (nothing scheduled) |
| `SCHEDULED`, `TRIGGER_DATE`, `TRIGGER_INACTIVITY` | `'true'` or `''`, for conditionals in the template |
| `INACTIVITY_DAYS` | the period, with the `inactivity` trigger |
| `ACTION` | `delete` or `transfer` |
| `ACCOUNT_APP_URL` | `service.account` |
| `EXPORT_URL` | the account app's data page, to download the data before the deletion |
| `ACTION_TRANSFER` | `'true'` for a transfer, else `''` |
| `BENEFICIARY` | the beneficiary's name if the holder gave one, else their address (in the beneficiary's own mails: always the address) |
| `BENEFICIARY_EMAIL`, `BENEFICIARY_NAME` | the two separately (`BENEFICIARY_NAME` is never sent to the beneficiary) |
| `FALLBACK_DELETE`, `FALLBACK_KEEP`, `IDENTITY_GIVEN`, `NOTIFY_AT_SETUP` | `'true'` or `''` |
| `BY_OPERATOR`, `OPERATOR_REASON` | in the confirmation: `'true'` and the support's reason when the support reset the schedule, else `''` |
| `SUSPENSION`, `GRACE_DAYS`, `ERASE_DATE` | from 2.0.0-rc.106, in the confirmation and the reminders: `'true'`, the grace in days and the date and time of the erasure (UTC) when a `delete` schedule suspends the account at the deadline (a grace above 0), else `''` |
| `REACTIVATED`, `DATE_CLEARED` | from 2.0.0-rc.106, in the confirmation: `'true'` when it confirms a reactivation, and when that reactivation removed the holder's past date; else `''` |
| `SUSPENDED` | from 2.0.0-rc.106, in the deletion-held mail: `'true'` when the account is suspended (the erasure at the end of the grace is held), else `''` |

The suspension mail (`account-suspended`, from 2.0.0-rc.106) gets the variables of the reminders (`USERNAME`, `DEADLINE`, `TRIGGER` and its flags, `INACTIVITY_DAYS`, `POLICY_OPERATOR`: `'true'` when your preset set the schedule, `ACCOUNT_APP_URL`, ...), with `SUSPENSION` always `'true'`, `ERASE_DATE` (date and time of the erasure, UTC), `DAYS_LEFT` (days left before the erasure), `GRACE_DAYS` and `FINAL_NOTICE` (`'true'` in the notice sent the day before the erasure). The bundled one tells the holder to sign in to the account app and reactivate the account, and to reactivate it first to download its data.

The transfer mails also get `OPERATOR_NAME` (`service.name`), `TO_BENEFICIARY` (`'true'` in the beneficiary's copy), `CLAIM_LINK` and `DECLINE_LINK` (pages of the account app, `''` when not usable), `WINDOW_END` and `WINDOW_DAYS`, `CLAIMANT` (the account that claimed it), and `REASON` (`declined`, `owner-activity`, `delegate-activity`, `owner-change`, and `operator` for a support reset, from the release after 2.0.0-rc.89) with one flag each (`REASON_DECLINED`, ...; `operator` has none: the bundled template uses its generic "cancelled" line).

**Existing platforms must add the templates.** The bundled templates (en, fr) are seeded only into an empty PlatformDB, on a platform's first boot. A platform seeded before this feature adds them with `bin/mail.js templates set` (or the admin API), per language and part; the bundled sources are in `components/mail/templates/` of open-pryv.io:

```sh
node bin/mail.js templates set account-deletion-scheduled en subject --file components/mail/templates/account-deletion-scheduled/en/subject.pug
node bin/mail.js templates set account-deletion-scheduled en html --file components/mail/templates/account-deletion-scheduled/en/html.pug
# same for fr, and for account-deletion-reminder and account-deletion-blocked;
# with transfers: the six account-transfer-* templates, and again
# account-deletion-scheduled and account-deletion-reminder (they now say "transferred to");
# from 2.0.0-rc.106: account-suspended, and again account-deletion-scheduled,
# account-deletion-reminder and account-deletion-blocked (suspension and reactivation)
```

See [Managing templates](/customer-resources/emails-setup/#managing-templates--binmailjs-cli-) for the CLI and the admin API.
