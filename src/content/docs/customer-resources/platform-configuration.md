---
title: 'Platform configuration'
description: "Which Pryv.io settings live in each core's files and which can be held once for the whole platform in the platform store: the override rule, the keys (the data policy, the services settings, the sign-in policy with each core's own minimum, the hostings hierarchy, the proxied hosted sites and the adapter routes included), the per-core rows that hold the values of one core, the boot cache each core keeps of them and starting a core on it while the platform store does not answer, the secrets the store holds sealed (a core's mail credential, the SMS provider's endpoints, a core's third-party sign-in providers, the telemetry headers bound to their endpoint, core.secretsKey, sealing them again after a change of key), what stays in the files and why, the API and bin/platform-config.js, how a change spreads, restarting the workers of a core, closing a core to new accounts, the history and how to revert a change, and lockdown with its ready-made profiles."
---


A Pryv.io core reads its configuration from its files and environment (`config/default-config.yml`, the override file, a host or bootstrap file, `pryv_*` environment variables). From open-pryv.io 2.0.0-rc.92 (the service information; the OAuth registration policy, the portal keys, `ifRev` and per-core pins from 2.0.0-rc.93; the sign-in pages, the allow-lists and the portal's address from 2.0.0-rc.100; the data policy from 2.0.0-rc.101; the mail, certificate, OAuth, cross-account messaging, delegation, shared secrets and setup settings from 2.0.0-rc.103; the sign-in policy from 2.0.0-rc.104; the hostings hierarchy from 2.0.0-rc.106), a few **platform-wide** settings can also be held once, for every core, in the **platform store**, and edited through the API (and so the administration portal) or from a core's shell. From 2.0.0-rc.107 the platform store also holds values of **one core**, its [per-core rows](#per-core-rows-values-of-one-core). From 2.0.0-rc.108 each core keeps a [boot cache](#the-boot-cache) of the values it applied, so that the keys read before the store answers ([the integrity switches](#integrity-switches-and-account-limits), the log levels) can have a row, and the processes a core restarts while the store does not answer keep its configuration (from 2.0.0-rc.113 a whole core can [start on it while the store does not answer](#starting-while-the-platform-store-does-not-answer)); the store can then also add [proxied hosted sites and adapter routes](#hosted-sites-and-adapter-routes) to every core. From 2.0.0-rc.109 the store can hold some credentials, **sealed and never shown back**: a core's mail transport credential and the SMS provider's endpoints ([Secrets in the platform store](#secrets-in-the-platform-store)), with the [second factor by SMS](#second-factor-by-sms); from 2.0.0-rc.110 also a core's [third-party sign-in providers](#third-party-sign-in-providers-of-a-core) and the [telemetry headers](#telemetry-headers-bound-to-their-endpoint), with tools to [seal the secrets again after a change of key](#sealing-the-secrets-again-after-a-change-of-key). Each core can **lock down** what the API may change on it.

To see what a core actually runs with, and where each value comes from, read its [effective configuration](/reference-system/#get-the-effective-configuration).

## What lives where

| Where | What | Changed by |
|---|---|---|
| each core's files and environment | everything, as before; a key with no value in the platform store reads them exactly as before | editing the files, then a restart |
| the platform store (replicated to every core) | the keys listed [below](#keys-the-platform-store-holds), once a value is written there | `/system/admin/platform-config`, `bin/platform-config.js` |
| the platform store, as rows of one core (from 2.0.0-rc.107) | the [per-core keys](#per-core-rows-values-of-one-core), read by that core only, once a value is written there | `/system/admin/core-config/{coreId}` on that core, `bin/platform-config.js core` on its shell |
| each core's boot cache (from 2.0.0-rc.108), a file beside its data | a copy of the store values the core applied, read by its processes when they start, before the store answers | written by the core's master after each load; `bin/platform-config.js cache` on its shell ([the boot cache](#the-boot-cache)) |
| each core's own file, never in the store | per-core settings and the settings that govern administration itself: `admin.lockdown`, `admin.localPolicy`, `platform.configStore`, `auth.adminAccessKeyScope`, secrets (from 2.0.0-rc.109 a core's mail credential and the SMS provider's endpoints can be [sealed in the store](#secrets-in-the-platform-store), from 2.0.0-rc.110 also a core's sign-in providers and the telemetry headers; the keys that open the store, a database or other secrets never are), topology (`dnsLess`; `portal.site` and `portal.url` up to 2.0.0-rc.99), hosted sites (from 2.0.0-rc.108 a row can [add proxied sites](#hosted-sites-and-adapter-routes); static sites and the sites of the files stay there), the upstream and limits of each adapter route, data stores; the record of the administrators' own acts and the proof of erasures (`audit.*`, `accountErasure.ledger.enabled`), `webhooks.allowedPrivateHosts`, and what the storages read when they start (`integrity.algorithm`, `storages.contentIndexes`; `integrity.isActive.*` up to 2.0.0-rc.107): see [What stays in the files](#what-stays-in-the-files-and-why); from 2.0.0-rc.103 also the mail transport (from 2.0.0-rc.109 its destination and credential can be [rows of one core](#the-per-core-keys)), each core's certificate settings and the services keys listed in [Services settings that stay in the files](#services-settings-that-stay-in-the-files) | editing the files, then a restart |

Which lines of a core's files still do something, and which can go: [Slimming a core's files](#slimming-a-cores-files). From 2.0.0-rc.115 the install wizard can write only the floor of the file and leave the rest to the portal: [Configuration without files](/customer-resources/configuration-without-files/).

**An upgrade writes nothing to the store and changes no value.** A key moves to the store only by an explicit write, and goes back to the files when its row is deleted.

## The override rule

A key with a value in the platform store reads that value **on every core**: it replaces the value of the files and the environment of each core (including an environment variable). From 2.0.0-rc.104 the [sign-in policy](#sign-in-policy-and-a-cores-own-minimum) keys are the exception: a core keeps its own value when the store value is laxer. Deleting the value gives each core its local value back. A core whose local value is hidden by a store value logs `[platform-config-override]` at start, and the list route shows it as `localOverride`.

A store value is checked against the key's schema when it is written; a row that does not match the schema (written by hand, or by a newer release) is ignored, and that core keeps its local value.

**The local values stay required** (up to 2.0.0-rc.107). A core checks `service.name`, `service.home`, `service.support`, `service.terms` and `service.eventTypes` at boot, before it reads the platform store. Keep them in the configuration file (or in the service information URL) even when the store holds them.

**From 2.0.0-rc.108, values the boot requires can come from the store.** `service.name`, `home`, `support`, `terms`, `eventTypes`, `auth.trustedApps` and the password-reset and verification pages (`auth.passwordResetPageURL`, `auth.emailVerificationPageURL`): a core whose files do not hold one boots on the value of its [boot cache](#the-boot-cache), or waits for the store's load and stops then, with the boot check's own message, if the store holds none either. Never under `platform.configStore.ignore` nor for a key the core pins to its files: there the files must hold it, as before. A value the boot cache gave is checked again once the store answered, so a row removed while the core was down stops that boot the same way. `bin/check-config.js` notes such a key ("not in the files: must come from this core's boot cache or the platform store at boot") instead of reporting a problem. **Keep these lines in the files** of a core that may be rolled back to an earlier release, or whose cache may be cleared while the store does not answer: an earlier release reads neither the cache nor the store at that point. Removing the row of one of these keys is refused unless forced: see [Removing the row of a value the boot requires](#removing-the-row-of-a-value-the-boot-requires).

## Keys the platform store holds

From 2.0.0-rc.92, the service information shown in `/service/info`:

| Key | Value | Applies | Write needs |
|---|---|---|---|
| `service.name` | 1 to 100 characters, no control character | at once | `config:write` |
| `service.home` | http or https URL | at once | `config:write` |
| `service.support` | http or https URL | at once | `config:write` |
| `service.terms` | http or https URL | at once | `config:write` |
| `service.eventTypes` | https URL | `/service/info` at once, event validation when each core's [workers restart](#restarting-the-workers-of-a-core) | `config:write`, step-up for a session |
| `service.assets.definitions` | https URL | at once | `config:write`, step-up for a session |

The URLs carry no credentials, quotes, angle brackets, backslashes or spaces, and are at most 2048 characters. `service.assets.definitions` (what every app's sign-in button and the auth pages load) and `service.eventTypes` (the catalogue every core validates events with) reach the whole platform: https only, and a write by an administrator session needs a recent second factor ([step-up](/customer-resources/administrators/#administrator-sessions)). The admin key and the shell tool write them without one.

**`service.eventTypes`:** if the catalogue cannot be loaded from the store's URL when a core's workers start (or the URL points to a private, loopback or link-local host), that core uses its own local value and logs `[platform-config-fallback]`.

**Deployments with `serviceInfoUrl`:** when the service information it serves holds `assets.definitions`, that value is now the one served (before, the built-in default `https://pryv.github.io/assets-pryv.me/index.json` hid it). Check that the URL it gives answers before upgrading.

From 2.0.0-rc.93, the OAuth registration policy and what the administration portal shows, all applied at once (read at each use):

| Key | Value | Write needs |
|---|---|---|
| `oauth.clientRegistration.mode` | `curated` or `delegated` | `config:write` and `oauthClients:write` from grants at scope `platform` (an owner), step-up for a session |
| `oauth.clientRegistration.whoMayRegister` | `validatedPublishers` or `anyAccount` | the same |
| `oauth.clientRegistration.levels.<level>.consent` | `allow`, `testers` or `refuse` (`<level>`: `nonValidated`, `publisherValidated`, `appValidated`) | the same |
| `oauth.clientRegistration.levels.<level>.scopeTemplate` | a scope, 1 to 2000 characters | the same |
| `oauth.clientRegistration.levels.<level>.maxGrants` | 1 to 100 000 | the same |
| `portal.spaces` | a non-empty list of `admin`, `developer` | `config:write` |
| `portal.modules.disabled`, `portal.modules.order` | module ids, at most 100 | `config:write` |

From 2.0.0-rc.97, `managedStorage.userAccess.permissions` (applied at once; `config:write` and `managedStorage:write` from grants at scope `platform`, step-up for a session): see [Managed storage](/customer-resources/managed-storage/#the-user-policy).

From 2.0.0-rc.99 the list marks some keys `ownerOnly`: writing or deleting one also needs the permission `config:security`, which only the role `owner` holds. No key of 2.0.0-rc.99 is marked; from 2.0.0-rc.100 the keys that decide where users sign in and who may administer the platform are (below), and from 2.0.0-rc.101 the keys of the [data policy](#data-policy-what-is-kept-uploads-webhooks-and-the-account-policy) that decide what is kept of the data, what is deleted and whether account use is recorded, and from 2.0.0-rc.103 the [services settings](#services-mail-certificates-oauth-messaging-delegation-shared-secrets-setup) that decide where the one-time secrets of mails go, whether and how certificates are issued, how long tokens work, whose identity is trusted and who may claim the platform, and from 2.0.0-rc.104 every key of the [sign-in policy](#sign-in-policy-and-a-cores-own-minimum).

### Sign-in pages, allow-lists and the portal's address

From 2.0.0-rc.100 these settings can be held once for the whole platform, from the portal or `bin/platform-config.js`, and apply at once on every core (no restart, `appliesAt: live`). Nothing changes until a value is written: the files are read as before.

| Key | Value | Write needs |
|---|---|---|
| `service.account` | http or https URL of the account app | `config:write`, `config:security`, step-up |
| `auth.passwordResetPageURL` | http or https URL | the same |
| `auth.emailVerificationPageURL` | http or https URL | the same |
| `access.defaultAuthUrl` | http or https URL | the same |
| `access.trustedAuthUrls` | up to 100 http or https URLs | the same |
| `access.returnOrigins` | the grammar of [`access.returnOrigins`](/customer-resources/pryv.io-setup/#restrict-where-access-requests-return-optional), at most 20000 characters; the empty string is "none" | the same |
| `access.logoHosts` | up to 100 hosts (`host`, or `host:port` for another port than 443) | the same |
| `oauth.consentUrl` | http or https URL, ASCII only (percent-encoded); the empty string is "none" (the authorization flow off) | the same, and `oauthClients:write` |
| `oauth.logoHosts` | up to 100 hosts, as `access.logoHosts` | the same, and `oauthClients:write` |
| `portal.site` | the name of a hosted site; the empty string is "none" | `config:write`, `config:security`, step-up; the lockout guard |
| `portal.url` | http or https address of a portal hosted outside the platform, no credentials, query nor fragment; the empty string is "none" | the same |
| `portal.cors.allowedOrigins` | up to 50 origins (`https://host[:port]`, lower case, no path) | the same |
| `portal.customCapabilities` | up to 50 names `x-<name>` | `config:write` |

An address no browser opens (a port out of range, a control character, credentials) is refused. A value the startup checks of the key's area refuse is refused at the write (`400 platform-config-cross-check`): a page URL as the boot checks it, `access.returnOrigins` as its grammar, `oauth.consentUrl` on a core without `oauth.stateKey` in its files, the portal keys as the boot checks them.

**A stored value a core cannot apply is not loaded on that core**: it keeps its own value, and its list shows why (`notApplied`). This covers a `portal.site` the core does not list in its `hostedSites`, `portal.site` and `portal.url` both set, an `oauth.consentUrl` on a core without its own `oauth.stateKey`, and any value the startup checks of the key's area refuse on that core. A row never makes a core's configuration invalid. A core that must keep its own value pins the key ([`platform.configStore.localOnly`](#pinning-keys-to-a-cores-files-platformconfigstore)).

**The lockout guard.** A write (also with `validateOnly`) or a deletion of `portal.site`, `portal.url` or `portal.cors.allowedOrigins` after which the core that answers would no longer accept the request's own `Origin` is refused: `409 would-lock-out`, `data: { key, origin }`. Add the origin to `portal.cors.allowedOrigins` first, or open the portal from an address that stays accepted. The admin key, a request without `Origin` and a page of the core's own origin are not concerned. The guard speaks for the core that answers: another core accepts by its own files and rows.

**Taking a value over from a core's files.** [`POST /system/admin/platform-config/seed`](/reference-admin/#seed-the-platform-configuration-from-a-cores-files) with `{ "keys": [...] }` (`config:write`, always a recent second factor) copies the local values of the core that answers into the store, for the keys that have no row yet, under the refusals of a write of each key (lockdown, permissions, `ownerOnly`, pin; nothing is written when one key is refused). The checks across keys and the lockout guard are not run: what this core reads does not change, but what the other cores read can. A key whose local value is null or empty, is the default the release ships (as a row it would replace what another core's files set), or does not match the schema is skipped. The answer is `{ written, skipped: [{ key, reason }], entries, rev }`; the seed is recorded in the [platform trail](/customer-resources/admin-audit/) as `system.platformConfig.seed`, with the values. Take over from the core whose files hold the values you want for the whole platform.

**Classification.** `access.defaultAuthUrl`, `access.trustedAuthUrls` and `access.logoHosts` are platform-wide in the [effective configuration](/reference-system/#get-the-effective-configuration) from this release (`access.returnOrigins` already was): its `platform` digest changes once, and cores whose files differ on them now show as different.

**Upgrading.** A core of an earlier release ignores these rows. With the `gitops` [lockdown profile](#profiles), copy the profile of this release again: it lists the new keys (on a rollback, remove them, an earlier release does not know them).

The registration policy keys are of capability `oauthClients`: a write needs `oauthClients:write` besides `config:write`, both from grants at scope `platform` (a grant at a region gives `oauthClients:write` for that region's clients only, which does not count here), and a recent second factor; without it, `403 forbidden` with `data.permission`. `oauth.clientRegistration.mode: delegated` held in the store does not apply on a core without an OAuth extension: that core stays `curated` and lists the value as not applied. From 2.0.0-rc.96 a stored `levels.<level>.scopeTemplate` that a core's OAuth extension refuses is not loaded on that core either, which keeps its files' template: the list shows the row with `source: local` and `notApplied` (the grammar's refusal), and the core logs `[platform-config-not-applicable]` once (before, every client of the level was then refused at `/oauth2/authorize` with `invalid_scope`); a core without an OAuth extension loads it as before. What a policy means: [OAuth control levels](/customer-resources/oauth-app-review/#per-level-policies). The registration limits, the developer terms and the audiences offered to developers (`oauth.clientRegistration.limits`, `oauth.developerTerms`, `oauth.clientRegistration.audiences`) stay in the configuration files up to 2.0.0-rc.102; from 2.0.0-rc.103 the store can hold them too ([OAuth](#oauth-lifetimes-developer-space-and-client-metadata-documents)).

### Data policy: what is kept, uploads, webhooks and the account policy

From 2.0.0-rc.101 these settings can be held once for the whole platform, from the portal or `bin/platform-config.js`. **Nothing changes until a value is written**: each core reads its files as before. There is one key per setting (one leaf of the files), so a row replaces that one setting and leaves the others of its block to the files.

**Who may write them.** "Owner" below means `config:write` and `config:security` (role `owner`) with a recent second factor ([step-up](/customer-resources/administrators/#administrator-sessions)): the keys that decide what is kept of the data, what is deleted, and whether account use is recorded. "Step-up" means `config:write` with a recent second factor. A key of capability `managedStorage` also needs `managedStorage:write` from a grant at scope `platform`. The second factor is asked of administrator sessions only: the admin key and the shell tool write without one.

| Key | Value | Applies | Write needs |
|---|---|---|---|
| `versioning.forceKeepHistory` | `true` or `false` | at once, at the next update or deletion | owner |
| `versioning.deletionMode` | `keep-nothing`, `keep-authors` or `keep-everything` | at once, at the next deletion | owner |
| `versioning.deletionRecords.retentionDays` (from open-pryv.io 2.0.0-rc.115) | 0 (forever) to 36 500 days; [only lengthens](#the-event-deletion-records-retention-only-lengthens) | at once, at the next pass of its purge | owner |
| `uploads.maxSizeMb` | 1 to 1024 | `restart` | `config:write` |
| `uploads.maxFiles` | 1 to 100 | `restart` | `config:write` |
| `webhooks.minIntervalMs` | 1000 to 86 400 000 | at once, for the webhooks created after the change | `config:write` |
| `webhooks.maxRetries` | 0 to 100 | at once, for the webhooks created after the change | `config:write` |
| `webhooks.maxPerAccess` | 0 to 10 000 | at once | `config:write` |
| `webhooks.maxPerUser` | 0 to 100 000 | at once | `config:write` |
| `webhooks.maxScopes` | 0 to 1000 | at once | `config:write` |
| `webhooks.requestTimeoutMs` | 1000 to 120 000 | at once, the next call | `config:write` |
| `accessTracking.isActive` | `true` or `false` | `restart` (the sign-in recording and the auto-deletion triggers follow the row at once) | owner |
| `user-account.delete` | a list of `adminToken`, `personalToken` (each once) | at once | owner |
| `updates.ignoreProtectedFields` | `true` or `false` | at once | `config:write` |
| `auth.usernameChangeLimit` | 0 to 100 | at once | owner |
| `account.maxEmails` | 1 to 20 | at once | `config:write` |
| `account.emailVerification.tokenMaxAgeMs` | 60 000 ms to 30 days | at once | `config:write` |
| `account.emailVerification.codeMaxAttempts` | 1 to 20 | at once | `config:write` |
| `account.emailVerification.codeFailuresPerDay` | 1 to 100 | at once | `config:write` |
| `account.emailVerification.registrationCodeMaxAgeMs` | 60 000 ms to 1 day | at once | `config:write` |
| `account.emailVerification.registrationCodeMaxAttempts` | 1 to 20 | at once | `config:write` |
| `account.emailVerification.registrationCodeDailyLimit` | 1 to 1000 | at once | `config:write` |
| `account.emailVerification.registrationCodeFailuresPerDay` | 1 to 1000 | at once | `config:write` |
| `account.emailVerification.registrationProofMaxAgeMs` | 60 000 ms to 1 day | at once | `config:write` |
| `account.emailVerification.requireAtRegistration` | `true` or `false` | at once | step-up |
| `account.emailVerification.resendCooldownMs` | 10 000 ms to 1 day | at once | step-up |
| `account.emailVerification.registrationCodeResendCooldownMs` | 10 000 ms to 1 day | at once | step-up |
| `account.emailVerification.registrationCodesPerIpPerHour` | 1 to 10 000 | at once | step-up |
| `account.emailVerification.addressesPerAccountPerDay` | 1 to 1000 | at once | step-up |
| `account.storageUsed.intervalHours` | 0 (off) to 8760 | `restart` | `config:write` |
| `account.autoDeletion.enabled`, `dryRun`, `inactivity.countAppUse`, `userOverride`, `allowUserOptOut` | `true` or `false` | at once, at the next pass of the sweep | owner |
| `account.autoDeletion.inactivity.defaultDays`, `inactivity.minDays`, `inactivity.maxDays`, `date.minLeadDays`, `reminders.minNoticeDays`, `transfer.claimWindowDays` | 1 to 36 500 days | at once | owner |
| `account.autoDeletion.reminders.leadDays` | 1 to 20 numbers of days (1 to 36 500), in decreasing order | at once | owner |
| `account.autoDeletion.maxDeletionsPerPass` | 0 to 100 000 | at once | owner |
| `account.autoDeletion.sweepIntervalMs` | 60 000 ms to 7 days | `restart` | owner |
| `account.autoDeletion.suspension.graceDays` (from 2.0.0-rc.106) | 0 to 365 days | at once | owner |
| `managedStorage.onUserDelete` | `keep` or `erase` | at once | owner, `managedStorage:write` |
| `managedStorage.retentionDays` | 1 to 36 500 days | at once | owner, `managedStorage:write` |
| `accountErasure.ledger.retentionDays` | 0 (forever) to 36 500 days; [only lengthens](#the-erasure-ledgers-retention-only-lengthens) | at once, at the next pass of the sweep | owner |

What each setting does is described with its feature: [account auto-deletion](/customer-resources/account-auto-deletion/), [managed storage](/customer-resources/managed-storage/), [webhooks](/guides/webhooks/), [email verification](/guides/email-verification/), and the comments of `config/default-config.yml`.

- **"No preset" and "kept until purged"** are the removal of the row: `account.autoDeletion.inactivity.defaultDays` and `managedStorage.retentionDays` take a number of days in the store, and their `null` stays a value of the files.
- **`restart`**: the core's workers read the value when they start; [restart them](#restarting-the-workers-of-a-core) on each core listed in `restartPending`. Behaviour change from 2.0.0-rc.101: the JSON body parser of the API workers is built at their first request instead of when the worker starts, so `uploads.maxSizeMb` from the store also bounds JSON bodies once the workers have restarted (the limit itself is unchanged).
- **`account.storageUsed.intervalHours`**: the storage-size job recomputes each account's `storageUsed` once per interval. From open-pryv.io 2.0.0-rc.114 a restart no longer reruns it: the end of each complete pass is recorded per core in the platform store for one interval, a start within it runs no pass and logs when the next one runs (`storage-size job: the last complete pass of this core ended at ...`). Each pass logs `storage-size pass started, N account(s) listed` and ends with `storage-size pass: N of N account(s) updated ... in N ms`, counting the accounts gone, under erasure or whose data is not written yet (left to the next pass). A pass where every account failed is not recorded, so the next start runs one. Where the platform store keeps no expiring entries, a pass runs after each start as before. `bin/nightly` still runs one.
- **`versioning.*`** is read by the local and managed stores at each update and deletion (it was read once, when the worker started): a stored value applies to the next change, with no restart.
- **Webhooks:** a webhooks service run on its own (`webhooks.inProcess: false`) reads its files only.
- **A row cannot turn off the limits of the unauthenticated mail paths** (`registrationCodesPerIpPerHour`, `addressesPerAccountPerDay`, `resendCooldownMs`, `registrationCodeResendCooldownMs`): in the store they take at least 1, and the two cool-downs at least 10 000 ms. A 0 is refused at the write (`400 invalid-parameters-format`), and a row of 0 put straight into the store is not loaded. The files can still set 0; a core under another rule pins the key (`platform.configStore.localOnly`).
- **Checks of the area**, at the write and at each load: reminders not in decreasing order, a preset outside the periods a user may choose, an inactivity preset with access tracking off (whichever key changes), `requireAtRegistration: true` on a core that cannot send mail. A write is refused (`400 platform-config-cross-check`); a row written through another core is not loaded on a core where it fails (`notApplied`), which keeps its own value.

#### The erasure ledger's retention only lengthens

Every core purges the shared [erasure ledger](/customer-resources/administrators/#erasing-an-account) with its own retention, so the shortest value in force anywhere removes the proof of erasures for the whole platform. `accountErasure.ledger.retentionDays` in the store therefore only lengthens the retention:

- **A write that lowers the row in force, or the deletion of that row, is refused**: `409 platform-config-lengthen-only`, with `data.key` and `data.current` (the row's value), also for a check with `validateOnly`. No parameter of the API, nor the portal, lifts it. `bin/platform-config.js` refuses it too (`set`, `unset`, `import`, `revert`; `--force` does not lift it), except with `--shorten-ledger-retention` (below). 0 is forever, so going from 0 to a number of days is a lowering. Raising the value, or writing 0, is accepted. A [seed](#sign-in-pages-allow-lists-and-the-portals-address) writes only where no row is, so it never replaces the row in force. A row that does not match the schema is not in force: it can be replaced or deleted.
- **At load, a row applies on a core only when it keeps the records at least as long as that core's own value** (its files, or the default of 1825 days): 0 applies everywhere, and a core whose files say 0 applies only 0. Elsewhere the core keeps its own value and lists the row as `notApplied`. So a row written while none was in force, or put straight into the store, never shortens a core's own retention.
- **To shorten the retention held in the store**, from a core's shell (the same trust as editing its files), as the operating-system user the server runs as:

  ```bash
  node bin/platform-config.js set accountErasure.ledger.retentionDays <days> --shorten-ledger-retention
  node bin/platform-config.js unset accountErasure.ledger.retentionDays --shorten-ledger-retention
  ```

  The flag goes with `set` or `unset` of this key only (anything else is refused). Each such write is recorded in the [platform trail](/customer-resources/admin-audit/) of that core as `admin.cli.platformConfig.ledgerRetentionShortened`, with the key, the values before and after, `shortening: true` and the operating-system user; when the tool cannot write that record, nothing is done. The next pass of the sweep then purges the erasure records past the shorter retention. A core whose own files keep the records longer still applies its own value (the load rule above).
- **To shorten it in the files** instead, set the new value in each core's files; while a longer row is in the store, also pin the key on each core (`platform.configStore.localOnly: [accountErasure.ledger.retentionDays]`), since the row outranks the files.
- Keep the records at least as long as your longest backup retention: a restore of an older backup is checked against them.

#### The event deletion records' retention only lengthens

From open-pryv.io 2.0.0-rc.115. With `versioning.deletionRecords.retentionDays` above 0, the event deletion records (what [events.get](/reference/#get-events) with `modifiedSince` and `includeDeletions` returns in `eventDeletions`) deleted more than that many days ago are removed, with the event's earlier versions and the files a record still has attached (`versioning.deletionMode: keep-everything` keeps them). A pass runs once a day on each core, in the worker that runs the account auto-deletion sweep, after a sweep pass, and logs `[event-deletions-purge] removed N event deletion record(s) older than D day(s) ...` when it removed something. The default 0 keeps the records until the account is deleted, as before.

- **Turning it on or shortening it is a line of each core's files.** A value there that is not a whole number of days from 0 to 36 500 refuses the boot.
- **A row of the store only keeps the records at least as long as the core's own value**, 0 being forever: it may lengthen the retention or turn the purge off. It is read at each pass. A write that would shorten it on the core it goes through is refused, `409 platform-config-lengthen-only`; `bin/platform-config.js set` refuses it too unless `--force`. A core whose files keep the records longer does not load such a row.
- **Only the local store is purged**: the [managed store](/customer-resources/managed-storage/) keeps its own deletion records. Accounts under erasure are left to the erasure.
- **Sync clients.** A client syncing with a `modifiedSince` older than the retention no longer learns of the deletions past it, and must read its data again in full. The id of a removed record is free again: an offline client that retries an old `events.create` with its own id re-creates the event (while the record is kept, `409`).
- **Backups and audit.** A backup restored after a pass brings the records it holds back, and the next pass removes them again. The audit trail of the deletions is untouched: it records the `events.delete` call, not the record.

#### What stays in the files, and why

These keys are classified platform-wide but are never held in the store. A `PUT` of one answers `404 unknown-resource`, and a row put straight into the store is not loaded.

| Keys | Why |
|---|---|
| `audit.*` (`audit.active`, `audit.onUserDelete`, the platform trail's retention and `pruneOnlyExported`; from 2.0.0-rc.108 the [audit chain](/customer-resources/audit-setup/#the-audit-chain-tamper-evidence)'s `audit.chain.active`, `audit.chain.checkpoint.everyRows` and `.everySeconds`) and `accountErasure.ledger.enabled` | they govern the record of the administrators' own acts, its tamper evidence and the proof of erasures: an administration session must not be able to weaken them on every core |
| `webhooks.allowedPrivateHosts` | it opens a core's private network (instance metadata included) to the calls the core makes, and each core's network differs |
| `integrity.algorithm` and `storages.contentIndexes` (and `integrity.isActive.*` up to 2.0.0-rc.107, a [platform key](#integrity-switches-and-account-limits) from 2.0.0-rc.108) | read when the storages start, before the platform store answers; a change of `integrity.algorithm` also changes how every stored checksum is computed; each process reconciles the content indexes when it starts the storages and drops those its list does not declare, so a list that differs from process to process would drop and rebuild indexes |

Set them on every core, in its own files.

The audit chain's other keys (`audit.chain.checkpoint.privateKeyFile`, `keyId`, `anchorFile`, `anchorCommand`: each core's checkpoint key and anchor) are per-core settings of the files: no row of the store, platform or per core, can set them.

**Upgrading to 2.0.0-rc.101.** A core of an earlier release ignores the rows of these keys. With the `gitops` [lockdown profile](#profiles), copy the profile of this release again: it lists the new keys as read-only (on a rollback, remove them, an earlier release does not know them).

### Services: mail, certificates, OAuth, messaging, delegation, shared secrets, setup

From 2.0.0-rc.103 the settings of the services below can be held once for the whole platform, from the portal or `bin/platform-config.js`. **Nothing changes until a value is written**: each core reads its files as before. There is one key per setting (one leaf of the files), except `oauth.developerTerms`, whose `url` and `version` go together in one value.

**Who may write them.** As for the [data policy](#data-policy-what-is-kept-uploads-webhooks-and-the-account-policy): "owner" means `config:write` and `config:security` (role `owner`) with a recent second factor ([step-up](/customer-resources/administrators/#administrator-sessions)); "step-up" means `config:write` with a recent second factor. Every owner-only key also asks a recent second factor. The OAuth keys are of capability `oauthClients`: they also need `oauthClients:write` from a grant at scope `platform`. The second factor is asked of administrator sessions only: the admin key and the shell tool write without one. Every write and deletion is recorded in the [platform trail](/customer-resources/admin-audit/) with the values before and after.

**When they apply.** Every key applies at once (`appliesAt: live`, within `platform.configPollSeconds` on the other cores), except `services.email.from.*` and the member access lifetimes of cross-account messaging (`appliesAt: restart`: [restart the workers](#restarting-the-workers-of-a-core) of each core listed in `restartPending`). No key needs a restart of the service on the host: the Let's Encrypt keys are applied by the master process itself ([below](#lets-encrypt)).

#### Mail

| Key | Value | Applies | Write needs |
|---|---|---|---|
| `services.email.enabled` | `true` or `false` | at once | step-up |
| `services.email.sendWelcome`, `sendResetPassword`, `sendVerifyEmail`, `sendMfaChange`, `sendExternalIdReleased`, `sendAccountDeletionScheduled`, `sendAccountDeletionReminder`, `sendAccountDeletionBlocked`, `sendAccountSuspended` (from 2.0.0-rc.106), `sendAccountTransferNamed`, `sendAccountTransferClaim`, `sendAccountTransferStarted`, `sendAccountTransferCancelled`, `sendAccountTransferLapsed`, `sendAccountTransferCompleted`, `sendOauthReviewDecision` | `true` or `false` | at once | step-up |
| `services.email.maxPerHour` | 1 to 100 000 | at once | step-up |
| `services.email.welcomeTemplate`, `resetPasswordTemplate`, `verifyEmailTemplate`, `emailChallengeTemplate`, `mfaChangeTemplate`, `externalIdReleasedTemplate`, `accountDeletionScheduledTemplate`, `accountDeletionReminderTemplate`, `accountDeletionBlockedTemplate`, `accountSuspendedTemplate` (from 2.0.0-rc.106), `accountTransferNamedTemplate`, `accountTransferClaimTemplate`, `accountTransferStartedTemplate`, `accountTransferCancelledTemplate`, `accountTransferLapsedTemplate`, `accountTransferCompletedTemplate`, `oauthReviewDecisionTemplate` | a template name: 1 to 100 letters, digits, `_` and `-`, starting with a letter or a digit | at once | owner |
| `services.email.templateLinkHosts` | up to 100 host names (no scheme, `/`, `@` nor `:`) | at once | owner |
| `services.email.from.name` | up to 200 characters, no control character, `<`, `>` nor `"` | `restart` | owner |
| `services.email.from.address` | an address `local@domain`, up to 254 characters | `restart` | owner |

- **A switch is checked like at boot.** A write that would turn on a mail whose page this core lacks (`auth.passwordResetPageURL` for the password reset, `auth.emailVerificationPageURL` for the address verification), or turn mail off while the [registration gate](/guides/email-verification/) or [account auto-deletion](/customer-resources/account-auto-deletion/) needs it, is refused: `400 platform-config-cross-check`. A row written through another core is not loaded on a core where it fails (`notApplied`).
- **`maxPerHour` takes at least 1 in the store**: a row cannot turn the hourly breaker off. The files can still set 0.
- **Template names, `templateLinkHosts` and the sender are owner only**: they decide where the one-time secrets the mails carry are sent. `templateLinkHosts` is checked with the rules of the boot ([other hosts](/customer-resources/emails-setup/#other-hosts-servicesemailtemplatelinkhosts)).
- **`from.*`** is given to the mail component of each worker at its first send: restart the workers for a new sender to be used. From 2.0.0-rc.109 the sender is live: a worker starts its mail component again at its next mail when the sender or the SMTP settings changed (the list still marks these keys `appliesAt: restart`, so a core may be listed in `restartPending` after a change: for the sender, no restart is needed).
- **The transport and its credential** (from 2.0.0-rc.109): `services.email.smtp.host`, `.port`, `.secure`, `services.email.url` and the credentials `services.email.smtp.auth` and `services.email.key` are [rows of one core](#the-per-core-keys), owner only with a second factor; the credentials are stored sealed: see [Secrets in the platform store](#secrets-in-the-platform-store).
- How each mail and its switch work: [Email configuration](/customer-resources/emails-setup/).

#### Let's Encrypt

| Key | Value | Applies | Write needs |
|---|---|---|---|
| `letsEncrypt.enabled` | `true` or `false`; the files are a floor (below) | at the master's next check of the store | owner |
| `letsEncrypt.staging` | `true` or `false` | the same | owner |
| `letsEncrypt.email` | the contact address of the ACME account, up to 254 characters | the same | step-up |
| `letsEncrypt.renewBeforeDays` | 7 to 60 (the files may set less) | the same | step-up |

- **No restart.** The master process of each core starts, stops or rebuilds its certificate orchestrator when one of these keys changes, at its next check of the store (at once on the core the write went through). A rebuild or a stop waits, up to 5 minutes, for an issuance in progress before it releases the http-01 listener on port 80. A start that fails is logged and tried again at the next change of these keys, or at a restart of the service.
- **The files are a floor for `enabled`.** A row `true` does not apply on a core whose files hold no usable `letsEncrypt.atRestKey` (base64 of 32 bytes). A row `false` does not apply on a core whose files say `true`: that core keeps renewing its certificates, each of its processes logs `[platform-config-not-applicable]` once for the row, and its list shows the row as `notApplied`, with why, and the files' value as `effective` (`source: local`). The other cores load the row.
- **`enabled: true` issues nothing unless one core's files set `letsEncrypt.certRenewer: true`**: only that core talks to the CA; the others write to disk the certificate it stores. See [built-in auto-renewal](/customer-resources/ssl-certificate/#strategy-a--built-in-auto-renewal-recommended).
- **One CA account per ACME directory.** The account is kept per directory: the Let's Encrypt staging and production directories each have their own, both kept, so flipping `staging` back and forth needs no clean-up and never orders with the other directory's account. An account stored by an earlier release stays with the directory its URL belongs to (production when that cannot be told and staging is off). A change of `email` updates the contact of the account at the CA (an ACME account update, no new account) when the orchestrator restarts on the `certRenewer` core; before 2.0.0-rc.103 the contact given at creation stayed. A refused update is logged and the account is still used.
- **`staging`:** `true` replaces trusted certificates with untrusted ones (browsers refuse them) at their next renewal; `false` keeps a staging certificate until its renewal window: force a renewal ([`POST /system/admin/certs/force-renew`](/reference-admin/#force-certificate-renewal)) to replace it at once.
- **Before turning certificates on**, check that the CAA records of the domain allow `letsencrypt.org` ([the certificate guard](/customer-resources/dns-config/#the-certificate-guard)): turning `enabled` on under such a CAA is not refused, and the issuance then fails (logged).
- **A core that must never issue certificates** (a PaaS or a proxy terminates TLS) pins the key: `platform.configStore.localOnly: [letsEncrypt.enabled]` ([pinning](#pinning-keys-to-a-cores-files-platformconfigstore)). A [lockdown](#lockdown) of `certs` does not lock these keys; `platformConfig.readonly` refuses their writes through that core only.
- **Rolling back:** an earlier release ignores these rows and keeps reading the account it stored.

#### OAuth: lifetimes, developer space and client metadata documents

Each key needs `oauthClients:write` from a grant at scope `platform` and a recent second factor; "owner" adds `config:security`. All apply at once: a lifetime to the tokens issued after the change, a metadata client's template to the rows fetched after it.

| Key | Value | Write needs |
|---|---|---|
| `oauth.accessTokenTTL` | 60 to 86 400 seconds | owner |
| `oauth.refreshTokenTTL` | 3600 seconds to 365 days | owner |
| `oauth.refreshReuseGraceSeconds` | 0 to 60 | step-up |
| `oauth.refreshRetireGraceSeconds` | 0 to 3600 | step-up |
| `oauth.idTokenTTL` | 60 to 3600 seconds | step-up |
| `oauth.developerTerms` | `{ "url": <https URL>, "version": <1 to 100 characters> }`, both required; no terms: remove the row | step-up |
| `oauth.clientRegistration.limits.appsPerAccount`, `oauth.clientRegistration.limits.creationsPerDay` | 1 to 1000 | step-up |
| `oauth.clientRegistration.audiences` | up to 100 https URLs | owner |
| `oauth.clientMetadataDocuments.mode` | `off`, `allowList` or `any` | owner |
| `oauth.clientMetadataDocuments.allowedHosts`, `deniedHosts` | up to 100 hosts, lower case (`host`, `host:port`, `*.` for one more label) | owner |
| `oauth.clientMetadataDocuments.cacheSeconds` (1 s to 30 days), `staleGraceSeconds` (0 to 30 days), `negativeCacheSeconds` (0 to 1 day), `fetchTimeoutMs` (1 to 60 000), `maxDocumentBytes` (256 to 1 MiB), `fetchesPerMinute`, `newClientsPerMinute` (1 to 100 000), `unconsentedRowSeconds` (600 s to 30 days) | as given | owner |
| `oauth.clientMetadataDocuments.authMethods` | `none`, `private_key_jwt` | owner |
| `oauth.clientMetadataDocuments.client.launchTypes` (up to 20 names), `client.subjectType` (`pairwise` or `public`), `client.maxEntries` (1 to 1000), `client.offlineAccessAllowed`, `client.accessTokenTTL` (60 to 86 400 s), `client.refreshTokenTTL`, `client.refreshTokenAbsoluteTTL` (3600 s to 365 days), `client.regions` (up to 100 names) | as given | owner |

- The developer settings (terms, limits, audiences) and the metadata documents block, merged with this core's other values, are checked as at boot: a value the check refuses is refused at the write (`400 platform-config-cross-check`).
- `oauth.clientMetadataDocuments.client.scope` and `client.allowedAudiences` stay in the files (below).
- From 2.0.0-rc.111 the OpenID Connect signing keys (`oauth.signingKeys`) and the OAuth extension's options (`oauth.extensionOptions`) are sealed platform rows: see [OpenID Connect signing keys](#openid-connect-signing-keys-one-set-per-platform) and [The OAuth extension's options](#the-oauth-extensions-options).
- What they do: [Token lifetimes and refresh](/customer-resources/auth-oauth2/#token-lifetimes-and-refresh), [What developers may register](/customer-resources/oauth-review/#what-developers-may-register).

#### Cross-account messaging, delegation, shared secrets, setup

| Key | Value | Applies | Write needs |
|---|---|---|---|
| `cmc.trustedPeers` | up to 100 `{ "host", "api" }` ([pinned peers](/guides/cross-account-messaging/#for-platform-operators-cmctrustedpeers); `api` `http` only with this core's `cluster.allowInsecurePeerUrl`) | at once | owner |
| `cmc.allowedPeerHosts` | up to 1000 `host` or `host:port`; no restriction: remove the row | at once | owner |
| `cmc.memberAccess.ratePerMinute`, `mintBurst`, `askRatePerMinute`, `askBurst`, `chatRatePerMinute`, `chatBurst` | 1 to 100 000 | at once | `config:write` |
| `cmc.memberAccess.defaultTtl` | 60 seconds to 30 days | `restart` | `config:write` |
| `cmc.memberAccess.minTtl` | 1 second to 1 day, not above the `maxTtl` in force | `restart` | step-up |
| `cmc.memberAccess.maxTtl` | 60 seconds to 30 days | `restart` | step-up |
| `cmc.memberAccess.allowNameOnly` | `true` or `false` | `restart` | step-up |
| `delegation.maxPendingInvitesReceived`, `delegation.maxPendingInvitesSent` | 1 to 500 | at once | `config:write` |
| `delegation.accountCreation.maxPerDay` | 1 to 1000 | at once | step-up |
| `delegation.accountCreation.followRegistrationPolicy` | `true` or `false` | at once | owner |
| `sharedSecrets.enabled` | `true` or `false` | at once | owner |
| `sharedSecrets.maxSizeBytes` | 256 to 65 536 | at once | `config:write` |
| `sharedSecrets.maxTtl` | 60 seconds to 365 days | at once | step-up |
| `setup.codeTtlHours` | 1 to 720 | at once | owner |
| `setup.registrationWhilePending` | `closed` or `open` | at once | owner |

- **Checks of the area**, at the write (`400 platform-config-cross-check`) and at each load (a row a core's check refuses is not loaded there, `notApplied`): the peers as at boot; a `minTtl` above the `maxTtl` in force; the delegation limits as the workers check them at start; `sharedSecrets.enabled: false` on a core whose files turn SSO on (`sso.enabled`), as the SSO callback hands the session token through a shared secret only; the administration settings for `setup.*`.
- **What they do:** [Cross-account messaging](/guides/cross-account-messaging/), [delegation limits](/guides/account-delegation/#limits), [SSO](/customer-resources/auth-sso/) for shared secrets, [platform setup](/customer-resources/administrators/).

#### Services settings that stay in the files

A `PUT` of one of these keys answers `404 unknown-resource`, and a row put straight into the store is not loaded. Set them on every core, in its own files.

| Keys | Why |
|---|---|
| `services.email.method`, `url`, `key`, `smtp.*`, `mergeLanguage` | the mail transport and its credentials differ per core: a row would switch every core to a transport its files may not configure. From 2.0.0-rc.109, `smtp.host`, `smtp.port`, `smtp.secure`, `smtp.auth`, `url` and `key` take a [row of one core](#the-per-core-keys) (never a platform row); `method`, `mergeLanguage` and the other `smtp.*` settings stay here |
| `services.email.defaultLang`, `templatesRootDir` | the language is read at a worker's first send and by the master at start; the templates folder is local to each core |
| `letsEncrypt.atRestKey`, `atRestKeyPrevious` (from 2.0.0-rc.114), `certRenewer`, `tlsDir`, `onRotateScript`, `directoryUrl` | secrets, and each core's own certificate settings (one core renews) |
| `oauth.issuer`, `perUserIssuer` | the discovery document keeps the value read when the routes mount, before the store, while grants read it at each request; a change ends refresh chains |
| `oauth.refreshTokenAbsoluteTTL` | it also bounds how long revoked clients and keys are remembered: lowering it could make one work again |
| `oauth.dpop.*`, `clientRevokeCheckSeconds` | read once by the HFS worker and the socket server: a row would apply to part of the requests only |
| `oauth.extensionHookTimeoutMs`, `clientMetadataDocuments.client.scope` | read or checked when the routes mount, before the store |
| `oauth.clientMetadataDocuments.client.allowedAudiences`, `audienceBoundSessions` | per core (the audiences may name each core's own address); from 2.0.0-rc.107 a [per-core row](#per-core-rows-values-of-one-core) may turn `audienceBoundSessions` on for one core |
| `oauth.grantTypesSupported` | advertised only |
| `oauth.stateKey`; `setup.codeHash`, `setup.printCode` | secrets and per-core settings (`oauth.signingKeys` and `oauth.extensionOptions` were here until 2.0.0-rc.110: from 2.0.0-rc.111 they are [secrets in the platform store](#openid-connect-signing-keys-one-set-per-platform)) |
| `cmc.allowedPrivateHosts` | it opens a core's private network to the calls the core makes, as `webhooks.allowedPrivateHosts` |
| `cmc.retryLoop.*`, `cmc.memberAccess.maxInFlightPerMembership`, `sweepIntervalMs` | each core's scheduling of its loops |
| `delegation.active` | it wires the guards of the delegation namespace when the workers start: a row would leave a core half switched until a restart |

**Upgrading to 2.0.0-rc.103.** A core of an earlier release ignores the rows of these keys. With the `gitops` [lockdown profile](#profiles), copy the profile of this release again: it lists the new keys as read-only, and a core on that profile without the new copy lets the API write them. On a rollback, remove them from the profile: a core refuses a `readonly` key its release does not know.

### Sign-in policy and a core's own minimum

From 2.0.0-rc.104 the sign-in policy can be held once for the whole platform, from the portal, the API or `bin/platform-config.js`: the password rules, the failed-password limits, the session lifetimes, the trusted applications, the administrator sessions and the second-factor policy. **Nothing changes until a value is written**: each core reads its files as before. Unlike the other keys, a store value of these keys **does not lower a core below the value its own operator set**: a regulated core keeps its stricter rule ([below](#a-cores-own-minimum)).

**Who may write them.** Every key of this section is owner only: `config:write` and `config:security` (role `owner`), with a recent second factor ([step-up](/customer-resources/administrators/#administrator-sessions)) for an administrator session. The admin key and the shell tool write without one. The values are shown in clear, and every write and deletion is recorded in the [platform trail](/customer-resources/admin-audit/) with the values before and after, and in the [history](#history-and-reverting-a-change).

**When they apply.** At once (`appliesAt: live`, within `platform.configPollSeconds` on the other cores), read at use:

- the password rules at the next password check (a new minimum length applies to the next password change, not to the sign-in with the current password); a password older than `auth.passwordAgeMaxDays` is refused at the next sign-in, and the password-reset mail is the way back;
- `auth.sessionMaxAge` by every worker that extends a session (API, HFS, previews): a session is shortened at its next use (its expiry is then the time of use plus the new lifetime); a session not used keeps the expiry it had;
- `admin.session.ttlMinutes` for the administrator sessions opened or renewed after the change;
- the limiters, the second-factor switches and the trusted applications at the next call.

**Write these keys once every core runs 2.0.0-rc.104 or later**: a core of an earlier release ignores them and keeps its files, so during a rolling upgrade the policy differs between cores.

| Key | Value in the store | Stricter is |
|---|---|---|
| `auth.passwordComplexityMinLength` | 0 to 64 | higher |
| `auth.passwordComplexityMinCharCategories` | 0 to 4 | higher |
| `auth.passwordPreventReuseHistoryLength` | 0 to 50 | higher |
| `auth.passwordAgeMinDays` | 0 to 365, below `passwordAgeMaxDays` when that is not 0 | higher |
| `auth.passwordAgeMaxDays` | 0 (no expiry), or 30 to 3650 days; above 0 only where the password-reset mail and its page are on | lower; 0 is the laxest |
| `auth.passwordAttempts.freeFailures` | 0 to 5 | lower |
| `auth.passwordAttempts.baseSeconds` | 2 to 300 | higher |
| `auth.passwordAttempts.maxSeconds` | 300 to 86 400 | higher |
| `auth.passwordAttempts.windowSeconds` | 900 to 86 400 | higher |
| `auth.passwordAttempts.perIp.maxFailures` | 3 to 30 | lower; 0 (off, in the files) is the laxest |
| `auth.passwordAttempts.perIp.windowSeconds` | 900 to 86 400 | higher |
| `auth.sessionMaxAge` | 300 000 ms (5 minutes) to 365 days, in milliseconds | lower |
| `auth.passwordResetRequestMaxAge` | 300 000 ms (5 minutes) to 7 days, in milliseconds | lower |
| `auth.trustedApps` | one string of `<appId>@<origin>` entries, as in the files, up to 20 000 characters ([below](#trusted-applications-authtrustedapps)) | no order: it replaces |
| `admin.session.ttlMinutes` | 5 to 1440 | lower |
| `admin.session.stepUpMinutes` | 1 to 60 | lower |
| `admin.session.requireMfa` | `true` only | `true` |
| `services.mfa.active` | `true` only | `true` |
| `services.mfa.methods.totp.active` | `true` only | `true` |
| `services.mfa.allowLoginWhenMethodInactive` | `false` only | `false` |
| `services.mfa.attempts.perSession` | 1 to 5 | lower |
| `services.mfa.attempts.perAccountWindowSeconds` | 900 to 86 400 | higher |
| `services.mfa.attempts.backoff.freeFailures` | 0 to 3 | lower |
| `services.mfa.attempts.backoff.baseSeconds` | 2 to 300 | higher |
| `services.mfa.attempts.backoff.maxSeconds` | 300 to 86 400 | higher |

What each setting does: [MFA](/customer-resources/mfa/), [Rate limiting](/customer-resources/rate-limiting/), [Administrator sessions](/customer-resources/administrators/#administrator-sessions), and the comments of `config/default-config.yml`.

#### A core's own minimum

Every key of the table but `auth.trustedApps` has an order: which of two values is stricter.

- **A store value laxer than the value a core's operator set is not applied on that core**, which keeps its own value; a store value at least as strict applies there. The operator's value is any layer but the platform store and the defaults the release ships: the core's files, its environment, its command line, and the values a bootstrap bundle wrote into a joining core's files. Example: a core whose file says `auth.passwordComplexityMinLength: 12` keeps 12 when the platform value is 8, and applies a platform value of 14. A core whose files say nothing applies 8.
- **The defaults the release ships are no minimum**: a core that does not set a key in its files takes the store value, laxer than the default or not (within the bounds of the table).
- **A core's value is compared as the core reads it**: a number written as text (`'12'`) is that number, `'true'` / `'false'` the boolean, a lifetime that is not a positive number (0 included) the default the core uses (14 days for `auth.sessionMaxAge`, 1 hour for `auth.passwordResetRequestMaxAge`). A value that still cannot be compared keeps every store value of the key out on that core (listed as not applied, "file value not comparable"). Write the values of your files as numbers.
- **The minimum is per key.** A core that tunes a failed-attempt limiter (`auth.passwordAttempts`, `services.mfa.attempts`) writes every key of the block in its files: a store value of a key it left out applies there.
- **To set a regulated core's minimum**, write the value in that core's own files (for example `override-config.yml`) and restart the core:

  ```yaml
  auth:
    passwordComplexityMinLength: 12
    passwordAgeMaxDays: 180
  ```

- **To loosen a core**, change or remove the line in its files. A store value cannot do it.

**What the list answers.** For these keys each entry also carries `floor` (`{ stricter: 'higher' | 'lower' | true | false }`, with `zeroIsOff: true` where 0 is the laxest), `localFloor` (`{ value }`: this core's own value, whether or not the store holds one) and, when the store value is not applied here for this core's own value, `clampedBy` (`{ local }`) beside `notApplied` (why), with `source: local` and `effective` the core's own value. The core logs `[platform-config-floor]` once per store value it does not apply. A minimum is seen from its own core only: read the list on each core (the portal does).

**A write is never refused because the core written through holds a stricter value**: the value is for the other cores, and the answer's `entry` shows `clampedBy` for this core. A dry run (`validateOnly: true`) answers `wouldApplyHere` and, when it is `false`, `notApplied` and `clampedBy`.

**Slimming the files.** The [files report](#slimming-a-cores-files) reports a line of these keys (but `auth.trustedApps`) `floor`, never `removable`: it is the core's minimum, and removing it drops that minimum, even when it equals the default or the store value.

#### What a store value cannot say

So that no combination of store values weakens a platform below what it ships, the store refuses:

- **a limiter laxer than the default the release ships** (the bounds of the table: `freeFailures` 5 at most, `baseSeconds` 2 and `maxSeconds` 300 at least, the windows 900 seconds at least, `perIp.maxFailures` 3 to 30; second factor: `perSession` 1 to 5, `backoff.freeFailures` 3 at most). A limiter cannot be switched off from the store;
- **the second factor off**: `services.mfa.active`, `services.mfa.methods.totp.active` and `admin.session.requireMfa` accept `true` only, `services.mfa.allowLoginWhenMethodInactive` `false` only. A store value can turn the second factor on for every core, never off: turning it off is a line in each core's files, plus the removal of the row;
- **passwords expiring within 30 days**, and an expiry (`auth.passwordAgeMaxDays` above 0) while the password-reset mail or its page is off on the core written through (`400 platform-config-cross-check`): an expired password could not be replaced;
- **a trusted-apps entry that trusts every origin** (`<appId>@*`, `*@*`) or, for the obvious cases, every host under a top-level domain, a public second level or a well-known hosting domain (`*@https://*.com`, `a@https://*.co.uk`, `a@https://*.me.uk`, `a@https://*.github.io`, `*.vercel.app`, `*.pages.dev` and the like). It is a short list, not a public-suffix list: name a domain of your own.

These values are refused at the write (`400 invalid-parameters-format`, or `400 platform-config-cross-check` for the checks across keys), skipped by a [seed](#sign-in-pages-allow-lists-and-the-portals-address) (a file value laxer than the default is not copied) and not loaded when such a row is put straight into the store. A core's files may still say so, for that core only. A core that throttles at the edge (a proxy that limits sign-ins) and sets a limiter to 0 in its files pins the key (`platform.configStore.localOnly`), since a store value is stricter than 0 and would apply there.

#### Trusted applications: `auth.trustedApps`

- **The store value replaces each core's list, whole.** It is one string of comma-separated `<appId>@<origin>` entries, the form of the files; every entry must parse, and it holds one entry at least. There is no merge with a core's own list.
- **A core that keeps its own list pins the key**: `platform.configStore.localOnly: [auth.trustedApps]` in its files ([pinning](#pinning-keys-to-a-cores-files-platformconfigstore)). An origin the store value adds is then not trusted on that core: an administrator whose account lives on a pinned core signs in there, so a new portal address must also be added to that core's file.
- **The line stays in each core's file**: the boot requires it before the store answers, and the core reads it again when the store value is removed.
- **Warnings** (not refusals), in the answer of a write, a dry run or a seed: the sign-in pages of the core written through (`service.account`, `access.defaultAuthUrl`, `auth.passwordResetPageURL`) whose origin no entry trusts ("users of `<origin>` could no longer sign in"), and one for each wildcard entry accepted ("the entry of `<appId>` trusts every host under `<domain>`": check that each such host is yours). The removal of the value warns that each core goes back to the list of its own files.

#### Lockout guards

Two more cases answer `409 would-lock-out`, at the write, the dry run and the seed:

- **The portal would lose its own trust.** A value of `auth.trustedApps` that no longer trusts the portal (app id `pryv-platform-portal`) from the origin of the request, written by an administrator or setup session, is refused (`data: { key, origin, appId }`): keep an entry for it (an entry `*@<origin>` counts), then repeat. It is checked on the value written, not on what this core reads, since the administrator's next sign-in may be on another core. The removal of the value is checked against this core's own files; a seed against the list it would copy.
- **Administrators would need a second factor the session did not pass.** A write or seed of `admin.session.requireMfa` or `services.mfa.active` by an administrator session whose sign-in did not pass a second factor is refused (`data: { key, secondFactor: false }`), whatever the core written through requires: sign in again with your second factor (set one up in the account app first), then repeat. [`GET /system/admin/session`](/reference-admin/#read-the-administrator-session) answers `secondFactor`, so a client can tell before it writes. One exception: such a session may write `services.mfa.active: true` through its home core when the second factor is off there (no sign-in there could pass one, and the value is what lets the administrator enrol); the answer then carries a `warnings` entry (enrol a second factor in the account app before your next sign-in). The removal of these rows is not refused. A setup session is not concerned.

Neither guard applies to the admin key or to `bin/platform-config.js`. They keep administrators from locking themselves out; they are no barrier against an owner session in other hands: the owner permission, the second factor, the audit and the history are the controls.

**A policy valid but too strict for you** (a minimum length you cannot meet at your next password change, for example) is not guarded. The ways out, from a core's shell: `node bin/platform-config.js unset <key>` (each core reads its files again), `node bin/platform-config.js revert <rev>` ([history](#history-and-reverting-a-change)), or `platform.configStore.ignore: true` in that core's files.

#### Sign-in settings that stay in the files

| Keys | Why |
|---|---|
| `services.mfa.mode` | the legacy SMS-only selector; removing it is a per-core migration |
| `services.mfa.methods.totp.digits`, `periodSeconds` | a change breaks every enrolled authenticator |
| `services.mfa.methods.totp.issuer`, `driftSteps`, `services.mfa.sessions.*` | given once to the second-factor service of each worker |
| `services.mfa.defaultMethod` and the SMS settings | with the SMS provider settings, which may carry credentials; from 2.0.0-rc.109 they are keys of the store: [Second factor by SMS](#second-factor-by-sms) (the legacy `services.mfa.sms.*` stays here) |
| `auth.adminAccessKeyScope`, `admin.localPolicy`, `admin.lockdown` | they govern administration itself, per core |

**Upgrading to 2.0.0-rc.104.** With the `gitops` [lockdown profile](#profiles), copy the profile of this release again: it lists the 25 keys as read-only. On a rollback, remove them from the profile: a core refuses a `readonly` key its release does not know.

### The hostings hierarchy

From 2.0.0-rc.106 the `hostings` hierarchy (regions, then zones, then hostings) can be held once for the whole platform. It is what [`GET /reg/hostings`](/reference-system/#get-hostings) lists, what a registration's `hosting` names, and what the `region:`, `zone:` and `hosting:` [scopes of administrator grants](/customer-resources/admin-roles/#scopes) and the regions of OAuth clients and publishers are matched against.

| Key | Value | Applies | Write needs |
|---|---|---|---|
| `hostings` | `{ regions: { <region>: { zones: { <zone>: { hostings: { <hosting>: {...} } } } } } }` | at once | `config:write`, `config:security`, step-up |

- **One row for the whole hierarchy.** The stored value **replaces** the `hostings` value of every core's files whole; it is never merged with it: a region, zone or hosting the row leaves out is gone, even where a core's files list it. Deleting the row gives each core its files' value back.
- **The value.** 1 to 32 regions, 0 to 32 zones per region and 0 to 32 hostings per zone; each key 1 to 64 characters of `A-Z a-z 0-9 . _ -`, starting with a letter or a digit. A region or a zone may carry `name` and `localizedName`, a hosting `name`, `description`, `localizedDescription` and `url`; texts of 1 to 200 characters, localized texts by language code (`en`, `fr-CH`, at most 20). `available` and `availableCore` are accepted and ignored: `/reg/hostings` computes them from the cores at each read. A zone key listed in two regions, or a hosting key in two zones, is refused (`400 invalid-parameters-format`), as boot refuses it in the files.
- **`core.hosting` is each core's own setting.** The row only says which hostings exist and how they group; where a core sits is set in its files or, from 2.0.0-rc.107, by a [per-core row](#corehosting-where-a-core-sits) of that core.
- **Owner only.** Whoever writes the hierarchy decides what each scoped administrator grant covers, so a write or a deletion needs `config:security` (the `owner` role) and a recent second factor.

**The in-use guard.** A write (also with `validateOnly`), the deletion of the row or a [seed](#sign-in-pages-allow-lists-and-the-portals-address) after which a core's hosting (`core.hosting`, `default` when unset) or the scope of an active administrator grant would no longer be in the hierarchy is refused: `409 platform-config-in-use`, with the cores (`{ id, hosting }`) and the grants (`{ userId, role, scope }`) it would leave out, 20 of each at most, and their totals. How it is judged:

- **The first row** (the store holds none yet, whether by a write or a seed) must list every core's hosting, `default` included, whatever the files of the core that serves the call say: it becomes every core's hierarchy.
- **A later write** is judged on the hierarchy the core that serves it reads: a core already outside it does not block other changes.
- **The deletion of the row** is judged on the files of the core that serves it (the hierarchy it would read again).
- **OAuth clients and publishers** restricted to a region the new hierarchy drops are not refused: the answer's `warnings` counts them. No core of that region serves such a client any more, and only a reviewer at scope `platform` reaches it: change its regions.

To take a hosting out: move its cores first (change their `core.hosting` and restart them), revoke or change the grants scoped to it, then write the new hierarchy. From a core's shell, `bin/platform-config.js` refuses the same writes unless [`--allow-orphans`](#editing-from-a-cores-shell-binplatform-configjs), which records the cores and grants left out in that core's platform trail.

The command-line tools that read the hierarchy (`bin/admin.js roles list` and `roles grant`, the regions of `bin/oauth-client.js`) read the row too. `bin/check-config.js` notes that a store row may replace the `hostings` of the files it checks.

**Upgrading to 2.0.0-rc.106.** Write the row only once every core runs this release: a core of an earlier release ignores it and keeps its files' hierarchy, so its grants, OAuth regions and `/reg/hostings` would differ. With the `gitops` [lockdown profile](#profiles), copy the profile of this release again: it lists `hostings` as read-only. On a rollback, remove it from the profile.

### Integrity switches and account limits

From 2.0.0-rc.108. Nothing changes until a value is written: each core reads its files as before.

| Key | Value | Applies | Write needs |
|---|---|---|---|
| `integrity.isActive.events`, `integrity.isActive.attachments` | `true` only | at the next [restart of the workers](#restarting-the-workers-of-a-core) (`restart`), through the [boot cache](#the-boot-cache) | owner |
| `integrity.isActive.accesses` | `true` only | at the next restart of the service on the host (`host-restart`), through the boot cache | owner |
| `limits.account.maxEvents` | 0 (off, as shipped) to 1 000 000 000 | at once | step-up |
| `limits.account.maxAttachmentBytes` | 0 (off, as shipped) to 10^15 | at once | step-up |
| `limits.account.maxAccesses` | 0 (off, as shipped) to 10 000 000 | at once | step-up |
| `limits.fields.maxClientDataBytes` | 1024 to 100 000 000 | at once | step-up |
| `limits.fields.maxDescriptionBytes` | 256 to 100 000 000 | at once | step-up |
| `limits.accesses.maxPermissions` | 10 to 100 000 | at once | step-up |
| `limits.events.maxAttachments` | 1 to 10 000 | at once | step-up |
| `limits.events.maxContentBytes` | 1024 to 10 000 000 000 | at once | step-up |

"Owner" and "step-up" as in the [data policy](#data-policy-what-is-kept-uploads-webhooks-and-the-account-policy).

- **The integrity switches are read before the platform store answers** (`early: true` in the list): each process computes and checks the integrity hashes from the moment it starts the storages. A row reaches them through the core's boot cache, at their next start; a core without a boot cache (`platform.configStore.cacheFile: false`) lists the row as `notApplied` and keeps its files. A row can only turn a check on: turning one off stays a file line. The shipped value is `true` for the three: a row matters only on a core whose files set `false`.
- **The field limits cannot turn a limit off nor make ordinary writes fail** (their minimums). The account quotas take 0, off, as shipped.
- **A quota of events or attachment bytes is not applied on a core that cannot count it**: its data store does not count them, or it runs a data store of its own (`custom.dataStores` with `id: local, override: true`, whose quota stays in its files); the list says so (`notApplied`). On a core started while the store does not answer, the cached quotas apply once its data store has started.
- `integrity.algorithm` and `storages.contentIndexes` stay in the files: see [What stays in the files](#what-stays-in-the-files-and-why).
- **Upgrading:** a core of an earlier release ignores these rows. With the `gitops` [lockdown profile](#profiles), copy the profile of this release again (it lists them read-only); a core of an earlier release refuses to start with a lockdown naming them: remove them before a rollback.

### Hosted sites and adapter routes

From 2.0.0-rc.108 the platform store can add proxied [hosted sites](/customer-resources/portal-serving/) and the names and paths of [adapter routes](/customer-resources/adapter-routes/) to every core. Nothing changes until a value is written: each core serves the sites and routes of its files as before.

| Key | Value | Applies | Write needs |
|---|---|---|---|
| `hostedSites` | `{ <name>: { proxy, headers?, frameAncestors?, hsts?, forwardQuery? } }`, 1 to 20 sites | at the next [restart of the workers](#restarting-the-workers-of-a-core) (`restart`) | owner |
| `adapterRoutes` | `{ <name>: { paths: [...] } }`, 1 to 50 routes, at most 10 paths each | at the next restart of the workers (`restart`) | owner |

"Owner" as in the [data policy](#data-policy-what-is-kept-uploads-webhooks-and-the-account-policy): `config:write` and `config:security` with a recent second factor. A site serves pages under the platform's name (in dnsLess, on the API's own origin), and a route sends a path of every host to a sidecar.

- **One row each, merged by name with each core's files.** A core keeps the sites and routes of its files, and the row adds to them. Removing the row gives each core its files' sites and routes back, after a restart of its workers. A core that must keep its own only pins the key (`platform.configStore.localOnly: [hostedSites]`).
- **Names:** DNS labels (1 to 63 lower-case letters, digits and inner hyphens). A site may not take a name the distribution answers itself (`reg`, `access`, `mfa`, `lsc`); a route may not be named `adapter`.

**A `hostedSites` row is narrower than the files:**

- **Proxied sites only**, no `static` (a folder is one core's disk): `proxy` is an `https://` URL without credentials, query nor fragment, to a public host name. Refused: an IP address, a name of one label, a name under `localhost`, `local`, `internal`, `intranet`, `lan`, `home.arpa`, `localdomain`, `corp`, `private`, `test`, `invalid`, `example` or `onion`. The workers connect to it through the same guard as a platform-store [event types source](#keys-the-platform-store-holds): a name that resolves to a private, loopback or link-local address is refused at connection, and the site answers `502`.
- **`headers`** limited to `cache-control`, `content-security-policy`, `cross-origin-embedder-policy`, `cross-origin-opener-policy`, `cross-origin-resource-policy`, `permissions-policy` and `x-robots-tag`, each a single-line value of at most 4096 characters. A `content-security-policy` is sent as one more policy, so it narrows what the page may do, never widens it; it may carry `report-uri` / `report-to`: the browsers of the site's visitors then send their violation reports where the row says. The headers that would turn a protection off (`strict-transport-security`, `x-content-type-options`, `referrer-policy`), open the site to other origins (`access-control-*`) or change the answer (`content-type`, `location`, `link`) stay lines of the files.
- **`frameAncestors`**: `'self'`, `'none'` (alone), or `https://` origins in lower case without path nor wildcard, at most 20. **`hsts`**: `auto` or `always`, never `never`. **`forwardQuery`** as in the files.

**A row only adds sites.** On a core whose files hold a site under one of the row's names (static or proxy), the **whole row** is not applied: one name in conflict keeps every site of the row off that core, and the list says why (`notApplied`). A write through that core is refused, `400 platform-config-cross-check`: change that site in the files of the cores that hold it, or give the row's site another name. The same holds where the row's sites cannot be served (no `dns.domain` nor dnsLess, a name of that core, an API route in dnsLess).

**A name already in use: `409 hosted-site-name-in-use`.** A write, or a check with `validateOnly`, naming a site whose name an account (or one of its aliases) holds, a core id, a name a core answers itself (a `dns.staticEntries` name, its OAuth issuer label) or a [DNS record](/customer-resources/dns-config/) of the platform store is refused, with `data.names`: each `{ name, heldBy }`, `heldBy` one of `account`, `core`, `dns-name`. Nothing is written. Pick another site name, or rename the account first. `bin/platform-config.js set` and `import` refuse it too; their `--force` writes it anyway.

**A row site never stops a boot.** A site of an applied row that a core's boot checks refuse (an account or a core id holding its name, for instance an account created between the write and the restart) is left out on that core: the other sites are served, the boot goes on, the boot log and the list (`notApplied`) name the site, and that core does not advertise the name (the account keeps its host).

**The names are known before the workers restart.** After its next load of the store (within `platform.configPollSeconds`), the master of each core lists the site names the row adds on its core-info row (`sites`): the embedded DNS answers them, and every core reserves them as usernames.

**An `adapterRoutes` row holds the names and `paths` only**, each path as in the files (`/adapter/<name>/` or `/.well-known/<label>/adapter/<name>/`, ending with `/`). `upstream`, `maxBodyBytes` and `idleTimeoutMs` stay in each core's files: the sidecar is an address of the core's own network. A route the row names whose upstream a core's files do not give is not served on that core (a boot warning), and a row none of whose routes has an upstream there is not applied there (`notApplied`).

From a core's shell:

```bash
node bin/platform-config.js set hostedSites '{"portal":{"proxy":"https://pryv.github.io/app-web-platform-portal/"}}'
node bin/platform-config.js set adapterRoutes '{"calendar":{"paths":["/adapter/calendar/"]}}'
```

then [restart the workers](#restarting-the-workers-of-a-core) of each core listed in `restartPending`.

**Upgrading:** a core of an earlier release ignores these rows and serves its files' sites and routes: write them once every core runs this release. With the `gitops` [lockdown profile](#profiles), copy the profile of this release again: it lists both keys read-only. On a rollback, remove them from the profile.

### Second factor by SMS

From 2.0.0-rc.109 the settings of the [second factor by SMS](/customer-resources/mfa/) can be held once for the whole platform. Nothing changes until a value is written: each core reads its files as before. Every key is owner only with a recent second factor ("owner" as in the [data policy](#data-policy-what-is-kept-uploads-webhooks-and-the-account-policy)) and applies at once (`live`): the SMS method of each worker is built again when its settings change.

| Key | Value | A core's own value |
|---|---|---|
| `services.mfa.defaultMethod` | `totp` or `sms` | replaced (pin it to keep it) |
| `services.mfa.methods.sms.active` | `true` or `false` | replaced (pin it to keep it) |
| `services.mfa.methods.sms.mode` | `single` or `challenge-verify` | replaced (pin it to keep it) |
| `services.mfa.methods.sms.contentKeys` | up to 20 names (`phone`, `method`, `password` and `code` refused) | replaced (pin it to keep it) |
| `services.mfa.methods.sms.codeLength` | 6 to 10 | a higher value of the files stays |
| `services.mfa.methods.sms.codeTtlSeconds` | 30 to 3600 | a lower value of the files stays |
| `services.mfa.methods.sms.sendLimits.minIntervalSeconds` | 1 to 3600 | a higher value of the files stays |
| `services.mfa.methods.sms.sendLimits.perUserPerHour`, `.perCorePerHour`, `.perDestinationPerDay` | 1 to 1000, 1 to 1 000 000, 1 to 1000 (0, off, stays a line of the files) | a lower value of the files stays |
| `services.mfa.methods.sms.endpoints` | the endpoints, a **secret** (below) | replaced; a row of one core replaces the platform row there |

- **A core's own stricter value stays** for the keys with an order, as for the [sign-in policy](#a-cores-own-minimum): the row is then `notApplied` there (`clampedBy`), and a write is never refused for it. The keys without an order replace the files' value; a core that keeps its own pins the key (`platform.configStore.localOnly`).
- **Checked as at boot.** A value after which the second factor settings of the core written through would not start (an unknown default method, SMS on without the endpoints of its mode, a reserved content key, a malformed `verify.success`) is refused, `400 platform-config-cross-check`; a row a core's check refuses is not loaded there (`notApplied`).
- **The endpoints are a secret.** `services.mfa.methods.sms.endpoints` (`{ single }` or `{ challenge, verify }`: per endpoint `url`, `method` `POST` or `GET`, `body` a text template, `headers` up to 30, and `verify.success`) carries the provider's credentials in its URLs and headers: the row is stored sealed and never shown back, and replaces the files' endpoints whole. Each URL is `https://`, or `http://` to `localhost`, `127.0.0.1` or `[::1]` only, without credentials in it; an object `body` stays a line of the files. A platform row is opened by every core; a region with its own provider writes a row of its cores (a per-core row of this platform key), sealed under each one's own key. See [Secrets in the platform store](#secrets-in-the-platform-store).
- **Stay in the files:** the legacy `services.mfa.sms.*` and `services.mfa.mode`. With no row and no file value for `methods.sms.endpoints`, the legacy endpoints are read as before.
- **Upgrading:** a core of an earlier release ignores these rows and uses its files. With the `gitops` [lockdown profile](#profiles), copy the profile of this release again: it lists them read-only. On a rollback, remove them from the profile.

## Per-core rows: values of one core

From open-pryv.io 2.0.0-rc.107 the platform store also holds values of **one core**: a **per-core row** of a key is read by that core only, and written through that core only. The settings that differ from core to core (where it sits in the hostings hierarchy, its limits, its processes, its DNS server, the mail sender of a region) can so leave each core's files without becoming platform-wide. Nothing is written at upgrade: until a row exists, each core reads its files as before.

**Which value a core reads**, highest first:

| Layer | Note |
|---|---|
| this core's own files, when it pins the key (`platform.configStore.localOnly`) or ignores the store (`ignore: true`) | a [pin](#pinning-keys-to-a-cores-files-platformconfigstore) covers both kinds of rows |
| this core's per-core row | |
| the platform row, for a key that has one | |
| this core's files and environment | |

Each row is judged on its own at each load: the schema, then the key's checks on this core's configuration with the platform rows applied, then the key's own rule on this core. A per-core row this core does not apply leaves the platform row in force, else the files, and the list says why (`notApplied`).

**Two kinds of keys accept a per-core row:**

- the **per-core keys** (`family: core` in the list), below. They have no platform row: a write of one through `/system/admin/platform-config` answers `404 unknown-resource`, and a platform row of one put straight into the store is not loaded;
- the platform keys marked `perCore: true`: in 2.0.0-rc.107 `services.email.from.name` and `services.email.from.address`, so that a region that sends from its own address sets it on its cores. The per-core row has the key's schema and guards (`ownerOnly`, a recent second factor, `appliesAt: restart`). From 2.0.0-rc.109 also `services.mfa.methods.sms.endpoints`, for a region with its own SMS provider (a [secret](#secrets-in-the-platform-store), sealed under that core's `core.secretsKey`).

A per-core row of any other key is not loaded ("not a per-core key of this release").

### The per-core keys

`coreConfig:write` is needed for each write; "step-up": a session also needs a recent second factor; "owner": the key is `ownerOnly`, a write also needs `coreConfig:security`. `appliesAt`: [When a change applies](#when-a-change-applies).

| Key | Value | `appliesAt` | Also needs |
|---|---|---|---|
| `core.hosting` | a hosting of the `hostings` hierarchy | `live` | [see below](#corehosting-where-a-core-sits) |
| `caching.isActive` | boolean | `restart` | |
| `caching.accessMaxAgeSeconds` | 1 to 300 | `restart` | |
| `limits.batch.maxTotalItems` | 1 to 1 000 000 | `live` | |
| `limits.requests.maxInflightPerUser`, `.maxInflightPerAccess` | 1 to 10 000 | `live` | |
| `limits.json.maxDepth` | 8 to 1000 | `live` | |
| `limits.json.maxObjectKeys` | 100 to 1 000 000 | `live` | |
| `limits.streams.maxDepth`, `.maxPerAccount` | 1 to 1000, 1 to 1 000 000 | `live` | |
| `limits.audit.maxConcurrentReadsPerAccess`, `.maxReadWaitMs` | 1 to 100, 1000 to 600 000 ms | `live` | |
| `limits.routing.unknownNamesPerClientPerMinute` | 1 to 100 000 | `live` | |
| `socketIO.maxConnectionsPerAccess`, `.maxConnectionsPerUser`, `.maxInflightCallsPerConnection`, `.maxScopesPerConnection` | 1 to 100 000 | `live` | |
| `socketIO.maxMessageBytes` | 1024 to 100 000 000 | `restart` | |
| `access.maxLiveRequestsPerIp` | 1 to 100 000 | `live` | |
| `access.unopenedRequestTtl` | 30 to 86 400 seconds | `live` | |
| `access.openedOnlyByAuthPage` | `true` only | `live` | step-up |
| `access.requesterDisplay` | `off` only | `live` | step-up |
| `accesses.maxAliasesPerAccount` | 1 to 100 000 | `live` | |
| `accesses.childClip` (from 2.0.0-rc.112) | `enforce` only | `live` | step-up |
| `accesses.deletionRecords.retentionDays` | 0 to 36 500 days, never shorter than this core's own value (below) | `host-restart` | owner, step-up |
| `dns.defaultTTL` | 30 to 86 400 seconds | `host-restart` | |
| `dns.responseRateLimit.perSecond`, `.missesPerSecond`, `.slip` | 1 to 100 000, 1 to 1 000 000, 0 to 10 | `host-restart` | step-up |
| `cluster.apiWorkers`, `cluster.hfsWorkers` | 1 to 64, 0 to 16 | `host-restart` | step-up |
| `cluster.previewsWorker` | boolean | `host-restart` | step-up |
| `cluster.userCoreCache.positiveTtlMs`, `.negativeTtlMs` | 0 to 600 000 ms | `live` | |
| `http.trustedProxies` | at most 50 entries of 1 to 100 characters | `restart` | owner, step-up |
| `http.responseIdleTimeoutMs` | 1000 to 3 600 000 ms | `restart` | |
| `storages.platform.integrityCheckIntervalMs` | 60 000 to 86 400 000 ms | `host-restart` | |
| `auth.passwordCheckConcurrency`, `auth.passwordCheckQueue` | 1 to 64, 0 to 10 000 | `restart` | step-up |
| `eventFiles.previewsMaxInputPixels`, `.previewsRenderConcurrency` | 1 000 000 to 1 000 000 000, 1 to 16 | `host-restart` | |
| `oauth.audienceBoundSessions` | `true` only | `live` | owner, step-up |
| `logs.console.level`, `logs.file.level` (from 2.0.0-rc.108) | `warn`, `info` or `debug` (`error` stays a file line, below) | `restart`, through the [boot cache](#the-boot-cache) (the master's own logs at a restart of the service) | step-up |
| `services.email.smtp.host` (from 2.0.0-rc.109) | a host name or a bracketed IP address, up to 255 characters | `live` | owner, step-up |
| `services.email.smtp.port`, `services.email.smtp.secure` (the same) | 1 to 65 535; `true` or `false` | `live` | owner, step-up |
| `services.email.url` (the same) | the mail service's URL: `https://`, or `http://` to `localhost`, `127.0.0.1` or `[::1]`, without credentials, up to 2048 characters | `live` | owner, step-up |
| `services.email.smtp.auth` (the same) | **secret** `{ "user", "pass" }`, one object; bound to `smtp.host`, `smtp.port` and `smtp.secure` | `live` | owner, step-up |
| `services.email.key` (the same) | **secret**, a text of 1 to 1024 characters; bound to `services.email.url` | `live` | owner, step-up |
| `sso.enabled` (from 2.0.0-rc.110) | boolean | `restart`, through the [boot cache](#the-boot-cache) | owner, step-up |
| `sso.landingPageURL`, `sso.callbackBaseURL` (the same) | an `https://` URL, or empty; the landing page without a fragment | `restart`, through the boot cache | owner, step-up |
| `sso.providers` (the same) | **secret**, at most 10 providers keyed by id, each `{ "issuer", "clientId", "clientSecret", "label" }` (label optional); replaces the files' providers whole | `restart`, through the boot cache | owner, step-up |

- **A row cannot turn a protection off.** The limits, the DNS rate limits and `auth.passwordCheckConcurrency` start at 1, and `storages.platform.integrityCheckIntervalMs` at one minute: 0, which turns them off, stays a file line. `access.openedOnlyByAuthPage`, `access.requesterDisplay`, `oauth.audienceBoundSessions` and `accesses.childClip` ([limiting shared accesses to their managing access](/customer-resources/administrators/#limiting-shared-accesses-to-their-managing-access)) accept their strict value only: a row closes them on a core, opening them again stays a file line. `limits.json.*` start at 8 and 100 because they bound the parameters of the administration calls too: a lower row would leave the core's rows writable from its shell only.
- **`http.trustedProxies`:** an entry the boot refuses, or a list that trusts every client, is refused. The API and HFS workers take a change when they restart; the previews worker when the service restarts.
- **`cluster.*`:** a restart of the workers keeps their number; the API workers dispatch previews as the master decided at its start. Restart the service on the host.
- **`eventFiles.previews*`:** read by the previews worker, which a restart of the workers does not replace: `host-restart`.
- **`logs.*.level`** (from 2.0.0-rc.108): read when each process sets up its logger, before the platform store answers (`early: true` in the list): a row reaches the processes through the core's boot cache, at their next start, and is `notApplied` on a core without a boot cache. The `LOGS` environment variable still overrides the console level. The other `logs` keys stay in the files. **A row never hides warnings:** it holds `warn`, `info` or `debug`; `error` stays a line of the files. A write of `error` answers `400 invalid-parameters-format` with the reason in the message (`The value of "logs.console.level" is refused: a row may not hide warnings (it holds one of warn, info, debug); set "error" in the configuration files.`), also with `validateOnly` and from `bin/platform-config.js core set` (exit code 1); a stored or cached `error` row is not applied, and the [files report](#slimming-a-cores-files) lists an `error` line as `floor`.
- **The access deletion records' retention only lengthens.** The master's daily purge removes an access deletion record for good (an audit page then names the removed access by its id only). A row of `accesses.deletionRecords.retentionDays` keeps the records at least as long as this core's own value (its files; 0, forever, the shipped value, is the longest): with the shipped 0 a row may only hold 0. A shorter value is refused, `409 platform-config-lengthen-only` with `data.local` (this core's value), also with `validateOnly` and by `bin/platform-config.js core set` and `import --with-core-rows`; such a row put into the store anyway is not applied. Removing the row is accepted (the files' value again). To keep the records shorter, change the core's files.

- **The mail transport** (from 2.0.0-rc.109): a core's SMTP host, port and TLS switch, the mail service's URL, and their credentials. The destination keys are owner only with a second factor even while no credential is stored: they decide where the credential of the files, or a stored one, is sent. The credentials are [secrets](#secrets-in-the-platform-store), each bound to its destination: changing a destination under a stored credential answers `409 platform-config-secret-bound` unless `clearSecrets` ([a credential is bound to where it is sent](#a-credential-is-bound-to-where-it-is-sent)). `services.email.method`, `mergeLanguage` and the other `smtp.*` settings stay in the files. In the portal: the mail delivery of each core.
- **Third-party sign-in** (from 2.0.0-rc.110): `sso.enabled`, the landing page, the callback base and the providers of a core, read when its workers mount the sign-in routes (`early: true`): a row applies at the next start of the workers, through the boot cache, and is `notApplied` on a core without one. `sso.stateKey` stays a line of each core's files. See [Third-party sign-in providers of a core](#third-party-sign-in-providers-of-a-core).

Kept in each core's files in 2.0.0-rc.107: the log levels (a row from 2.0.0-rc.108, `error` excepted), the audit filters, the PostgreSQL pool and timeouts, `sso.*` (from 2.0.0-rc.110 a row, `sso.stateKey` excepted, above) and `services.email.smtp.*` (with their secrets; from 2.0.0-rc.109 their destination and credential take a row, above), `eventFiles.previewsCacheMaxAge`, and `oauth.audienceBoundSessions: false`.

### `core.hosting`: where a core sits

A core's hosting decides which `hosting:`, `zone:` and `region:` [grants](/customer-resources/admin-roles/#scopes) cover it. Its row is therefore not given by a grant scoped to the core: writing it, removing it or seeding it needs `config:security` from a grant at scope `platform` (a platform `owner`) and a recent second factor, whatever else the caller holds. An owner scoped to the core is refused (`403 forbidden`, `data.permission: 'config:security'`). The admin key in scope `full` writes it too.

- **A hosting of the hierarchy.** The value must name a hosting of the [hierarchy](#the-hostings-hierarchy) the core reads (its files' or the platform row): else `409 core-hosting-unknown`, with `data.hostings`, the hostings known. With no hierarchy at all only the removal of the row is accepted.
- **Applied at once.** The grants follow at the next load, and the core's master writes the core's entry in the platform store again with the new hosting: [`GET /system/admin/cores`](/reference-admin/#list-cores), [`/reg/hostings`](/reference-system/#get-hostings) and the in-use guard of the hierarchy see it.
- **Through the core concerned**, which must be up to apply it; a core that is down keeps its files' value until it is edited.

### Who may write a per-core row

| Act | Needs |
|---|---|
| read (list, get, history) | `config:read` |
| write, remove, seed | `coreConfig:write` (roles `owner` and `operator`); the seed always with a recent second factor |
| a key marked `ownerOnly` | also `coreConfig:security` (role `owner`) |
| `core.hosting` | `config:security` from a grant at scope `platform`, and a recent second factor |
| the row of a key this release does not know | `coreConfig:write`, `coreConfig:security` and a recent second factor (a later release may mark it owner-only) |

Neither permission is a platform-wide write: a grant scoped to the core, its hosting, its zone or its region, or a [local grant](/customer-resources/admin-roles/#local-policy), gives it on that core. A core keeps it from replicated grants with `admin.localPolicy.requireLocalScope: [coreConfig:write]`. See [Roles, scopes and local policy](/customer-resources/admin-roles/#permissions).

**The mail sender of one core.** The per-core rows of `services.email.from.name` and `services.email.from.address` are `ownerOnly`: they need `coreConfig:security`, which an `owner` grant scoped to the core gives. Such an owner can so set the From name and address of the mails its core sends, where the platform row needs `config:security` at scope `platform`. This is a deliberate choice: an owner scoped to a core already erases accounts there. Keep them pinned to the files (`platform.configStore.localOnly`) on a core where that is not wanted. The [lockdown](#lockdown) of their own capability, `config`, refuses their per-core rows too.

### Editing the rows of a core over HTTP

Send each call **to the core concerned**, at its own address: a `{coreId}` other than the core that answers is refused, `409 core-config-wrong-core` with `data.coreId` the id of the core that answered, and nothing is read nor written.

| Route | Permission |
|---|---|
| [`GET /system/admin/core-config/{coreId}`](/reference-admin/#list-a-cores-configuration-rows) | `config:read` |
| [`GET /system/admin/core-config/{coreId}/history`](/reference-admin/#list-the-history-of-a-cores-configuration-rows) | `config:read` |
| [`GET /system/admin/core-config/{coreId}/{key}`](/reference-admin/#get-a-cores-configuration-row) | `config:read` |
| [`PUT /system/admin/core-config/{coreId}/{key}`](/reference-admin/#set-a-cores-configuration-row) `{ "value": ... }` | `coreConfig:write` |
| [`DELETE /system/admin/core-config/{coreId}/{key}`](/reference-admin/#delete-a-cores-configuration-row) | `coreConfig:write` |
| [`POST /system/admin/core-config/{coreId}/seed`](/reference-admin/#seed-a-cores-configuration-rows-from-its-files) `{ "keys": [...] }` | `coreConfig:write`, step-up |

```bash
curl -X PUT -H 'Authorization: AdminSession <token>' -H 'Content-Type: application/json' \
  "https://core-a.example.com/system/admin/core-config/core-a/limits.batch.maxTotalItems" \
  -d '{ "value": 5000 }'
```

The rules of the platform rows apply: `ifRev` (the platform revision is shared by both kinds of rows), `validateOnly` in the body, `400 platform-config-cross-check`, `403 platform-config-pinned`, a write of the value the row already holds changes nothing, the last 100 changes of each core are kept. The list of a core answers each key a row of that core may hold, with `family`, `source` (`core-db`: this core's row; `platform-db`: the platform row; `local`), the platform row it falls back to (`platformRow`), and `restartPending` and `hostRestartPending` for this core; from 2.0.0-rc.108 also `early` per key and the state of this core's [boot cache](#the-boot-cache) (`bootCache`).

**A core id the store cannot name** (from 2.0.0-rc.108): on a core whose `core.id` does not match `^[A-Za-z0-9._-]{1,128}$` (the core ids of the platform store's keys), the per-core configuration methods (list, get, history, set, validate, delete, seed) answer `400 invalid-operation` with `data: { setting: 'core.id', pattern }`: per-core rows do not apply on that core, and cannot be read or written through it. The core warns `[platform-config-core-id]` at start; the platform rows still apply there, and the platform list answers without this core's rows. The boot's checks already refuse such an id: this concerns a process started without them. Before, these methods answered `500`.

The platform list ([`GET /system/admin/platform-config`](/reference-admin/#list-the-platform-configuration)) marks a key that accepts a per-core row `perCore: true`, adds `coreOverride` (`{ value }`) when the row of the core answering hides the platform row, and counts the changes of each core's rows in `restartPending` and `hostRestartPending`.

Each write, removal and seed is recorded in the [platform trail](/customer-resources/admin-audit/) of the core, with the key, the core id (`target.coreId`) and the values before and after; from 2.0.0-rc.108 a removal asked with `force=true` also has `force: true` ([below](#removing-the-row-of-a-value-the-boot-requires)).

### From a core's shell

```
node bin/platform-config.js core list
node bin/platform-config.js core get <key>
node bin/platform-config.js core set <key> <value>
node bin/platform-config.js core unset <key>
node bin/platform-config.js core history
node bin/platform-config.js core prune <coreId>
node bin/platform-config.js import <file> --with-core-rows
```

`core list`, `get`, `set`, `unset` and `history` act on the rows of **the core whose shell runs the tool**. `core set` refuses what the API refuses (the key's checks on this core's configuration, a `core.hosting` outside the hierarchy this core reads, a retention of the access deletion records shorter than this core's) unless `--force`; a retention row written with `--force` is still not applied. `core prune <coreId>` removes the rows, history and restart record of a core that left the platform; it refuses this core and a core still registered. `export` adds the rows of every core (`cores: { <coreId>: { key: value } }`); `import` writes none of them unless `--with-core-rows`, and then only the rows of the core it runs on, after the checks of `core set` (run it on each core). As for the platform rows, the shell is the operator's proof: no second factor, no lockdown. Each `core set`, `core unset` and `core prune` is recorded in the core's platform trail (`admin.cli.coreConfig.set`, `.unset`, `.prune`). From 2.0.0-rc.113, when the tool cannot write that record, the write is refused and nothing is written (exit code 1); `--force` writes it anyway and says the record is missing (exit code 3); `core prune` takes no `--force`. Up to 2.0.0-rc.112 the row was written anyway and the tool exited with code 3. See [Run it as the server's user](#run-it-as-the-servers-user).

### Backups, upgrade and rollback

- **Backups:** the configuration rows of the platform store, platform rows and per-core rows alike, are not in the platform backup of `bin/backup.js`. Keep a `node bin/platform-config.js export` with your backups; to restore, `import` it, with `--with-core-rows` on each core.
- **Upgrading:** nothing is written at upgrade. A core of an earlier release never reads a per-core row and answers `404` to the routes. A permission exists only on the cores of the release that defines it: a session holds `coreConfig:write` on the cores of 2.0.0-rc.107 or later only.
- **Lockdown naming `coreConfig`:** a core of an earlier release refuses to start with it. Add `coreConfig` to `admin.lockdown` (the `gitops` profile of this release does) only once every core runs this release, and remove it before a rollback.
- **Rolling back** to an earlier release: the per-core rows stay in the store, unread; the core runs on its files. Keep the file lines of the keys you moved until no rollback is planned.

## Pinning keys to a core's files: `platform.configStore`

From 2.0.0-rc.93 a core can refuse what the store holds, in its own configuration file (never in the store):

```yaml
platform:
  configStore:
    ignore: false                         # true: this core applies no stored value
    localOnly: [oauth.clientRegistration] # keys, or key prefixes, this core takes from its files
    # cacheFile: /app/data/platform-config-cache.json   # from 2.0.0-rc.108: the boot cache (absolute path, or false)
    # secrets: false                      # from 2.0.0-rc.109: no secret from the store on this core
    # startWithoutStore: false            # from 2.0.0-rc.113: never start on the boot cache while the store does not answer
```

- `ignore: true` is the escape hatch for a harmful stored value: the core reads its files only. From 2.0.0-rc.108 it also removes the core's [boot cache](#the-boot-cache) at the master's start, so a harmful row removed while the switch was on cannot come back from the cache.
- `localOnly` pins keys, for example `oauth.clientRegistration` on a core under a stricter regulation, or `auth.trustedApps` on a core that keeps its own list of trusted applications (for the other sign-in policy keys a core keeps its own stricter value without a pin, see [A core's own minimum](#a-cores-own-minimum); it pins one to keep a laxer value than the store's, such as a limiter at 0 or the second factor off). A write of a pinned key through that core answers `403 platform-config-pinned`; write it through another core. Removing the row stays possible through any core, the pinning one included: it gives no added power, and the pin still protects what that core reads. A removal sends the other cores back to their own files, which may be laxer than the removed value.
- `secrets: false` (from 2.0.0-rc.109; default `true`): the core applies no [secret](#secrets-in-the-platform-store) row (`notApplied`, reason `secrets-off`: it keeps its files' value), refuses a secret written through it (`403 platform-config-secrets-off`) and caches none. For a core under a rule "no third-party credential outside this host's files". A value other than `true` or `false` is reported as a problem and keeps the secrets out. A release before this one ignores the line.
- `startWithoutStore: false` (from 2.0.0-rc.113; default `true`): the master of this core never starts on its boot cache while the platform store does not answer; it waits for the store, then stops. See [Starting while the platform store does not answer](#starting-while-the-platform-store-does-not-answer).
- The list route of a core answers its switch (`configStore`: `ignore`, `localOnly`, and from 2.0.0-rc.109 `secrets`), and per key `pinnedLocal` and, for a stored value it does not apply, `notApplied` (why).

## The boot cache

From open-pryv.io 2.0.0-rc.108 the master process of each core keeps a copy of the platform store values the core applied, platform rows and its own per-core rows, in a file: its **boot cache**. Every process of the core (master, API and HFS workers, previews worker) reads it when it starts, before the platform store answers, and drops it from memory once the store has answered. It serves two purposes:

- **The keys read before the store answers** can take a row: the [integrity switches](#integrity-switches-and-account-limits) and the [log levels](#the-per-core-keys) (`early: true` in the lists). Such a row applies at the next start of the processes that read it.
- **A process restarted while the platform store does not answer** (a worker restarted by its master, see [restarting the workers of a core](#restarting-the-workers-of-a-core), and from 2.0.0-rc.113 the master itself, see [Starting while the platform store does not answer](#starting-while-the-platform-store-does-not-answer)) runs on the configuration the core last applied, instead of its files alone, and logs one warning: `[platform-config-cache] the platform store did not answer: running on the configuration cached at revision N`, with the file's age. It keeps it until the store answers. There is **no maximum age**: however old the file, it holds the last configuration this core applied. Up to 2.0.0-rc.112 a full start of a core needed the platform store (the master waited for the store, then stopped), and a worker restarted while the store did not answer failed in the start of its storages; both start from 2.0.0-rc.113.

**What the file is.** JSON, written by the master with mode 600 (to a temporary file of a random name, then renamed; a leftover temporary file is removed at the master's next start), holding the core id, the release, the store revision, when it was written and the values. Never a key marked sensitive, and never a secret in clear: from 2.0.0-rc.109 a [secret](#secrets-in-the-platform-store) is cached as its sealed value, exactly as the store holds it, and each process opens it with this core's own key when it starts (its destination checked against the cached values and the files), so a core restarted while the store does not answer keeps its mail and SMS credentials; a core with `platform.configStore.secrets: false` caches none. It is signed with an HMAC keyed from `auth.adminAccessKey` and the core id (from 2.0.0-rc.109: from the [key root](/customer-resources/administrators/#the-key-root-and-rotating-the-admin-key), `auth.keyRoot`, else `auth.adminAccessKey`, and the core id): the signature detects an edited, truncated or copied file. **It is not a security boundary**: whoever holds that key can write a file the core accepts, and whoever can write as the service's user can change the core's files anyway.

**Where it lives.** By default `platform-config-cache.json` beside the user data root, in the parent folder of `storages.engines.sqlite.path` (`var-pryv/` on a checkout). Keep it with the data volume. To put it elsewhere, or to turn it off, set `platform.configStore.cacheFile` in the core's own files:

| `platform.configStore.cacheFile` | Effect |
|---|---|
| unset | the default file above |
| an absolute path | that file (a relative path is a boot problem: the core does not start) |
| `false` | no boot cache: the keys read before the store answers take no row on this core (listed as `notApplied`), a worker restarted while the store does not answer starts on the files, and the core never starts without the store |

**When it is written.** After each load of the store: after the boot load, before any worker is forked; before a [restart of the workers](#restarting-the-workers-of-a-core); after each later reload. Unchanged content is not written again. Nothing is written at upgrade: the first file appears at the first load of a store that holds a row. Up to 2.0.0-rc.112, a store that holds no row nor revision (restored or reset) removed the file at the next load; from 2.0.0-rc.113 the file is written with no value, at revision 0, so that a core of a platform whose store holds no configuration row can start without the store too.

**Each value is judged again at each start**, as a row is at load: the key's schema, the pins of `platform.configStore`, the floor against the files as they are now, the key's local check. A file line tightened since wins, and the cache never gives a value a row could not.

**A cached value never stops a boot.** When a boot check refuses the configuration while the cache gives values, the cached keys under the refused path are left out, then the whole cache if needed, before the boot fails on the files' own problems; the core logs `[platform-config-cache-dropped]`. A master started while the store does not answer writes the file again without what its boot checks left out, before it forks, so every process of the core runs the same values. A file that is not usable is ignored with one warning, `[platform-config-cache-invalid]`, and the processes start on their files: a symbolic link or not a regular file, owned by another user, writable by other users, larger than 4 MB, not a cache file of this release, written for another core, or whose signature does not match (edited, truncated, written by another core or platform, or the admin key changed since).

**Changing `auth.adminAccessKey`.** The file signed with the previous key is ignored until the next load of the store rewrites it (normally at the first start after the change, once the store answers). A core started meanwhile while the store does not answer runs on its files: it then needs the lines the boot requires (below). From 2.0.0-rc.109, with `auth.keyRoot` set, a change of the admin key keeps the file valid.

**Upgrading to 2.0.0-rc.109.** At the first start after the upgrade, the file written by the earlier release is ignored once, with one warning (`[platform-config-cache-invalid]`, "its mac is keyed from auth.adminAccessKey by an earlier release"), and written again at the first load of the store. A core restarted while the store does not answer before that load runs on its files: keep the lines the boot requires until each core has loaded the store once. A rollback to 2.0.0-rc.108 ignores the new file the same way, once.

**Values the boot requires.** From this release a core whose files do not hold `service.*`, `auth.trustedApps` or the password-reset and verification pages takes them from its boot cache, else from the store's load (see [the override rule](#the-override-rule)). A value the cache gave is checked again once the store answered.

**A key read early that changed while the core was down.** The master starts on the cached value, then loads the new one: it logs `[platform-config-early]` and the core is listed in `hostRestartPending`: restart the service on its host once more. When the master cannot write the file, it logs an error (`[platform-config-cache] the boot cache could not be written ...`) and its workers stay listed in `restartPending`.

**Containers.** In the Docker image, a boot warning says when the cache's folder is on the container's own filesystem (not a mounted volume): the file is then lost at each re-creation of the container, and the core starts on its files until the store answers. Mount the data folder, or point `platform.configStore.cacheFile` at a mounted volume. `PRYV_EPHEMERAL_DATA_OK=true` silences it for a throwaway container.

**Never copy it to another core**: it is refused there (written for another core). It is not in the backup of `bin/backup.js` either, and need not be: it is rebuilt at the next load.

**From a core's shell**, as the operating-system user the service runs as:

```
node bin/platform-config.js cache show
node bin/platform-config.js cache clear
```

- `cache show` prints the file's path, revision, age and release, then each value with its family (`platform` or `this core`); a key this release does not know is listed without its value, and from 2.0.0-rc.109 a secret by its fingerprint (whether it opens here). It works while the store is down (it does not start the storages). Run as another user than the file's owner, it says so and does not judge the file.
- `cache clear` removes the file: the processes started next take their files' values until the store answers, and the master writes a new file at its next load. It names the values the boot requires that this core's files do not hold: a start while the store does not answer fails until it does.
- `unset` and `core unset` also remove the key from this core's cache (signed again), so that a start while the store is down does not bring it back; when the file cannot be changed (for example it belongs to another user), they say so.
- `platform.configStore.ignore: true` removes the file at the master's start.

**Over HTTP**, [`GET /system/admin/core-config/{coreId}`](/reference-admin/#list-a-cores-configuration-rows) answers `bootCache`, without any value: `enabled`, `present`, `rev`, `writtenAt`, `problem` (why the file there is not used), and what the process answering did at its start: `usedAtBoot`, `bootRev`, `dropped`. Once the store answers, the boot revisions the core records (for `restartPending` and `hostRestartPending`) are the cache's revision, 0 when entries of the cache were left out.

**Rolling back** to 2.0.0-rc.107: the earlier release ignores the file (it stays, unread) and the rows of the keys of this release (the core runs on its files). Keep the lines the boot requires in the files of a core you may roll back.

### Starting while the platform store does not answer

From open-pryv.io 2.0.0-rc.113, with the rqlite platform engine, a core whose master starts while the platform store does not answer (no leader, the other cores out of reach, or an external rqlited that does not answer) can start on its boot cache. The master first waits for the store for `storages.engines.rqlite.readyTimeoutMs` (30 s by default), so such a start takes that long first. It then starts on the cache when all of these hold:

- the file is usable (every check of [the boot cache](#the-boot-cache) above);
- it is signed under `auth.keyRoot`, not `auth.keyRootPrevious`: the first start under a new key root needs the store;
- it holds the mark `checked` of a start of this same release whose [key root](/customer-resources/administrators/#the-key-root-and-rotating-the-admin-key) was checked against the store, with the same key settings: `auth.keyRoot`, `auth.keyRootPrevious`, `auth.accessTokensKey`, the keys of the TOTP secrets, of the transfer identities and of the erasure ledger, and `core.id`.

Otherwise the start needs the store, as before, and the readiness error says why: `this core cannot start without the platform store: <reason>`. The master writes the mark once a start whose key-root check matched has completed, and removes it when the key-root check refuses a start; an earlier release ignores it. **Each core therefore needs one start with the store before it can start without it**: after the upgrade to 2.0.0-rc.113, after a change of a key setting (a restart during a [change of the key root](/customer-resources/administrators/#changing-the-key-root) included), and after a rollback. Out of scope: the PostgreSQL platform engine (its store is the base storage's database), and a spawned rqlited that holds no Raft state (a core that never joined), that joins, or that exits at start, which stays fatal.

**What such a start skips.** It logs `[key-root] KEY ROOT NOT CHECKED`, repeated every hour with the time since the key root was last checked, and the `key-root` check of the setup checks (`GET /system/setup/checks`) shows `blocking`. It skips the schema migrations, the token conversion (rows still stored in clear refuse the start), the OAuth row conversions, the setup step, the mail template seed and the DNS bootstrap (the last checked start of this release ran them). Its workers serve no hosted site nor adapter route until they are restarted (their name checks need the store), and calls that need the store fail as during any outage. Until the check, the master writes nothing to the store: its registration and core-info updates wait for the verdict.

**While the key root is not checked:**

- every OAuth session and every DPoP-bound access is refused with `503`: the workers never read the revoked clients and keys, so they refuse rather than accept a revoked one. Personal, app and shared accesses are served. (From the same release, any process that never read the revoked OAuth clients, the revoked DPoP keys or a client's status refuses those tokens until a read succeeds; up to 2.0.0-rc.112 it accepted the tokens of a revoked or suspended client. A process that read them once keeps the last known set during a later outage, as before.)
- on a multi-core platform, where each account call first reads the account's placement in the platform store, a worker serves the accounts of this core's own users index, addressed by their username, without that read (one `[check-user-core]` warning per worker), until the store first answers that worker; any other name, and an alias, answers `503` meanwhile.

**The check.** The key root is checked every 5 seconds and at the first load of the store's configuration. There is no limit on the time spent unchecked.

- **It matches:** the core completes what it deferred (its registration, the site and route checks, the DNS bootstrap), then restarts its workers once.
- **It does not match:** the core logs `FATAL: key root: the key root of this core is not the one this platform's data was written under. ... This core had started while the platform store did not answer and served <time> without the check. Stopping.`, removes the mark, stops in order and exits with code 1. The service manager's next start meets the store and is refused, as any core whose root is not the platform's.
- **The store answers but the root cannot be compared** (a key-root row this release does not read): the core goes on as a start with the store would, and no mark is written (nor by such a start with the store up).
- **The check fails without a verdict** (credentials refused by the store, for example): it is tried again with a growing pause and logged at error level at least every hour. An external rqlited whose URL is wrong also gives a core that starts and stays unchecked (the URL is not one of the key settings): the hourly warning says so.

**A core brought back from an older copy.** On a multi-core platform, never start a core whose database or data directory was restored from an older copy while the platform store does not answer: set `platform.configStore.startWithoutStore: false` on it first, or start it with the store. Accounts removed from that core since the copy, whose names another core holds now, would be served from the old copy, with the accesses of that copy, until the store answers. After a period unchecked on a multi-core platform, run `node bin/reconcile-user-cores.js --dry-run` on the core and read its conflicts (names of its users index that the platform routes to another core).

**The switch: `platform.configStore.startWithoutStore`** (per core, in the core's own files; default `true`). `false` keeps the former start: the master waits for the store, then stops, and a service manager with a restart policy starts it again until the store answers. A value that is not a boolean stops the boot. It governs the master's start only: a worker process restarted while the store does not answer starts without it on every core. From the same release such a worker does start (up to 2.0.0-rc.112 it failed in the start of the storages, then in the platform's registration): its registration is deferred and retried every 5 seconds, it serves no hosted site nor adapter route, and the master restarts the workers once the store answers.

The boot cache's protection is the file-system permissions of the data directory together with the key root: whoever can write the file as the service's user can also read the core's configuration files.

## Secrets in the platform store

From open-pryv.io 2.0.0-rc.109 the platform store can hold some credentials instead of each core's files. They are stored **sealed**, written by an owner with a recent second factor, and **never shown back**: no route, list, history, export or log gives their value, a fingerprint instead. Nothing is written at upgrade: until an administrator writes one, each core reads its files as before.

| Key | Held as | Bound to (its destination) |
|---|---|---|
| `services.email.smtp.auth` (`{ "user", "pass" }`) | a [row of one core](#the-per-core-keys) | `services.email.smtp.host`, `.port`, `.secure` |
| `services.email.key` | a row of one core | `services.email.url` |
| `services.mfa.methods.sms.endpoints` | a platform row, and a row of one core that replaces it there | itself: its URLs and headers are sealed together |
| `sso.providers` (from 2.0.0-rc.110) | a row of one core ([below](#third-party-sign-in-providers-of-a-core)) | itself: each provider's issuer and client secret are sealed together |
| the telemetry (OTLP) headers (the same) | a row of their own, not a configuration key ([below](#telemetry-headers-bound-to-their-endpoint)) | the stored telemetry endpoint, sealed with them |
| `oauth.signingKeys` (from 2.0.0-rc.111) | a platform row, written by the core's rotation acts only ([below](#openid-connect-signing-keys-one-set-per-platform)) | itself |
| `oauth.extensionOptions` (from 2.0.0-rc.111) | a platform row ([below](#the-oauth-extensions-options)) | itself |

What never enters the store, whatever the key: what opens or reaches the store (the rqlite credentials and TLS files, `platform.piiHmacKey`), the database and object-store credentials, the key roots (`auth.keyRoot`, `auth.adminAccessKey`, `core.secretsKey`), the at-rest and ledger keys, the core-to-core and file-token keys, each core's state keys, and the settings that run code or name a path. A write of one answers `404 unknown-resource`.

### How a secret is stored

- **Sealed.** The row holds the value encrypted (AES-256-GCM), with the row it belongs to (key, core, time it was written) in the authenticated data, and padded so that its length does not show. A sealed value moved to another key, another core or another row does not open.
- **Two keys.** A secret of the whole platform is sealed under a key derived from the key root ([`auth.keyRoot`](/customer-resources/administrators/#the-key-root-and-rotating-the-admin-key)): every core of the platform opens it. It is written only while `auth.keyRoot` is set on the core written through (a platform still deriving its keys from the admin key, which is also sent as a credential, answers `409 platform-config-key-root-unset`). A secret of one core is sealed under that core's own [`core.secretsKey`](#coresecretskey-the-key-of-a-cores-own-secrets): the other cores replicate a value they cannot open (`409 core-secrets-key-missing` on a core without the key).
- **The fingerprint.** 8 hex characters, computed with the sealing key: equal on every core that holds that key, of no use to a reader of the store alone. Compare a row's `fingerprint` with the `local.fingerprint` (the value of this core's files) of the same answer: a fingerprint of the [effective configuration](/reference-system/#get-the-effective-configuration) is computed with another key and does not compare, and a core's own fingerprints change with its `core.secretsKey`.
- **Entering the same value again seals it again** (new time, new revision, same fingerprint; the audit record says `changed: false`): it is the way to repair a row reported `secret-key` or `secret-damaged`.

### Writing and reading one

- **Who.** Owner only: `config:security` for a platform row, `coreConfig:security` for a row of one core (an `owner` grant scoped to the core is enough, as for the [mail sender](#who-may-write-a-per-core-row)), and a recent second factor. The admin key in scope `full` and the setup session hold them. The `operator` role cannot write a secret nor its destination.
- **How.** In the portal (a secret field: set, replace or remove; never prefilled), with the existing routes ([`PUT /system/admin/platform-config/{key}`](/reference-admin/#set-a-platform-configuration-key), [`PUT /system/admin/core-config/{coreId}/{key}`](/reference-admin/#set-a-cores-configuration-row) and their `DELETE`), or from a core's shell ([below](#secrets-from-a-cores-shell)). Prefer the portal or the shell: a value typed in a `curl` command stays in the shell's history. The answer of a write adds `secret: true`, `set`, `fingerprint`, `updatedAt` and `updatedBy`, never the value; a refused value names the places refused (`data.paths`), never the value.
- **What the lists answer** for a secret key: `secret: true`, `set` (a row exists), `fingerprint`, `opensHere` (this core holds the key that opens it), `notApplied` with `notAppliedReason`, `effective` (`{ set, fingerprint, source }`: what this core uses), `local` (`{ set, fingerprint }`, when this core's files hold one) and `boundTo` (the destination keys). Never `value`. From 2.0.0-rc.112, `local` (and `effective`, when no row applies) shows a value only when this core's own files, environment or command line set one that is not empty (`[]`, `{}`, `null` and `''` are none): the default a release ships (`oauth.signingKeys: []`, `oauth.extensionOptions: {}`, the empty SMS endpoints, `services.email.smtp.auth`, `sso.providers`) is not a value of this core's files, and `seed --with-secrets` skips an empty value the same way (up to 2.0.0-rc.111 such a default was shown with a fingerprint, and the portal offered to copy it from the core's shell). What a core applies is unchanged.
- **The history** keeps fingerprints only; a secret is never reverted from it (enter it again). **The API seed** never copies a secret out of a core's files (skipped, with the reason); the shell can (`seed --with-secrets`).
- **The platform trail** records each write and removal with `secret: true`, `before` and `after` as `{ set, fingerprint }` and `changed`; never a value, a length or a destination (the destination keys have their own records, with their values). See [Administration audit trail](/customer-resources/admin-audit/).

**A row not applied** on a core leaves that core on its files' value for the key (if any), reports why, and never fails its boot:

| `notAppliedReason` | Means | What to do |
|---|---|---|
| `secret-key` | this core has no key to open it (`auth.keyRoot` or `core.secretsKey` not set), or the row was sealed under another key (a row imported from another platform, a changed `core.secretsKey`) | set the key, or enter the secret again through this core |
| `secret-damaged` | the sealed value does not open, does not belong to its row, or its opened value is refused by the key's schema | enter the secret again |
| `secret-destination` | this core's destination is not the one the credential was entered for (below) | enter the credential for the new destination |
| `secrets-off` | this core sets `platform.configStore.secrets: false` | none, or remove the line |

### A credential is bound to where it is sent

A credential is sealed with its destination as the store gives it when the credential is written (this core's files, the platform rows and this core's rows): the SMTP host, port and TLS switch for `services.email.smtp.auth`, the mail service's URL for `services.email.key`. A core whose destination is another one does not apply it (`secret-destination`): a stored password is never sent to a host it was not entered for. That core keeps its files' credential for the key, if it has one, sent to its effective destination.

- **Changing a destination** under a stored credential, with a `PUT` or a `DELETE` of `services.email.smtp.host`, `.port`, `.secure` or `services.email.url` that changes this core's effective value, answers `409 platform-config-secret-bound`, with `data: { key, secrets }` (the credentials bound to it). Repeat with `clearSecrets: true` (in the body of the `PUT`, in the query of the `DELETE`): the bound credentials are removed in the same call (`clearedSecrets` in the answer, `clearSecrets` in the audit record; a removal that failed is answered `notClearedSecrets`, recorded the same way, and its row stays unapplied), then set the credential for the new destination. A dry run (`validateOnly`) answers `wouldClearSecrets`. The answered `rev` is the revision after the whole call, removals included. The portal's mail delivery form does these steps in order, then offers a test mail.
- **A destination changed in a core's files** under a stored credential stops that credential there (`secret-destination`) until it is entered again.
- **The destination keys are owner only** with a second factor, even while no credential is stored: a row of `smtp.host` would otherwise send the credential of a core's files to a host chosen by a lesser role.
- **The platform rows are guarded the same way** (from 2.0.0-rc.110): a `PUT` or `DELETE` of [`/system/admin/platform-config/{key}`](/reference-admin/#set-a-platform-configuration-key) of a destination key under a stored credential answers `409 platform-config-secret-bound` unless `clearSecrets: true` (in the body, or `?clearSecrets=true` on a removal), which removes the platform credential row and the answering core's own row of it in the same call (`clearedSecrets`, `notClearedSecrets`). The rows of **other cores** bound to that destination are never removed by such a call: they are answered as `leftSecrets: [{ coreId, key }]` (also in the 409's `data` and with `validateOnly`) and read `secret-destination` on their core; remove them through each core if they should go. A write that changes or removes the platform row of the destination is guarded even when the answering core keeps its own destination (its own row of it). A row of one core that moves, on that core only, the destination of a platform credential is not refused: it answers `wouldNotApplySecrets` (that core stops applying the platform credential; the others keep it). No platform key is bound to a destination in this release: the guard is there for a later one.

### Which value a core uses

- **A row replaces the files' value** on every core that applies it; a secret has no order, so no core keeps its own "stricter" value. A core that keeps its own credential pins the key (`platform.configStore.localOnly`): the list shows `pinnedLocal` and the files' fingerprint. A credential rotated in the portal does not reach a pinned core.
- **`platform.configStore.secrets: false`**, in a core's own files: the core takes no secret from the store at all (see [pinning](#pinning-keys-to-a-cores-files-platformconfigstore)).
- **Applied at once.** A worker starts its mail component again at its next mail when the SMTP settings or the sender changed, once the sends in progress on it ended (at most 30 s: a send still running then is cut and reported as a failed mail; the sends that arrive meanwhile wait). A removed SMTP host closes the mail component of each worker at its next mail: nothing is sent with the former host or credential. The SMS method is built again when its settings change. A changed credential is used by the next mail or SMS.
- **The boot cache** holds the sealed value, opened by each process at its start: a worker restarted while the store does not answer keeps its credentials ([the boot cache](#the-boot-cache)).

### `core.secretsKey`: the key of a core's own secrets

A per-core secret of each core's configuration files (never in the store, never in a bootstrap bundle), a random value of at least 32 characters used as is:

```yaml
core:
  secretsKey: <a random value of at least 32 characters>
```

- **New cores** get one: the install wizard (`bin/init.js`) generates it with the other secrets, and the join of a core (`--bootstrap`) generates it into `bootstrap-config.yml` (kept when a core joins again; left out when the operator's own file sets one).
- **An existing core** runs as before without it; only its own secrets cannot be written (`409 core-secrets-key-missing`). Add a line (for example the output of `openssl rand -base64 48`) and restart the core.
- **The boot refuses** a value shorter than 32 characters, a placeholder, or one equal to `auth.keyRoot` or `auth.adminAccessKey`; `bin/check-config.js` checks the same and notes when it is unset.
- **One per core: never copy it** with a configuration file when adding or rebuilding a core. Two cores with the same key open each other's secrets. Each core publishes whether it has one and a check value of it (never the key): [`GET /system/admin/cores`](/reference-admin/#list-cores) answers `secretsKey` for each core and, to the holders of `config:security`, `secretsKeySharedWith` (the other cores holding the same key); such a core warns at its start, and `secrets status` names the other core.
- **Back it up** with the core's other secrets, next to the platform configuration export: lost, the core's own secrets are reported `secret-key` and must be entered again (they are third-party credentials, re-entered from their provider).
- **Changing it** (from 2.0.0-rc.110): keep the former value in a file only its owner may read, put the new one in the core's files, restart the core, then run `node bin/platform-config.js core secrets rekey --old-key-file <file>` on its shell ([Sealing the secrets again after a change of key](#sealing-the-secrets-again-after-a-change-of-key)). Up to 2.0.0-rc.109, enter the core's secrets again.

### Third-party sign-in providers of a core

From 2.0.0-rc.110 a core's [third-party sign-in](/customer-resources/auth-sso/) settings can be [rows of that core](#the-per-core-keys) instead of lines of its files: `sso.enabled`, `sso.landingPageURL`, `sso.callbackBaseURL`, and the providers, `sso.providers`, a secret sealed under the core's `core.secretsKey` (each provider's issuer and client secret sealed together). `sso.stateKey`, the key of the state cookie, stays a line of each core's files.

- **Owner only, with a recent second factor**: `coreConfig:write` and `coreConfig:security` (an `owner` grant scoped to the core is enough).
- **Applied at the next start of the core's workers** ([restart them](#restarting-the-workers-of-a-core); the core is listed in `restartPending`): the sign-in routes are mounted when a worker starts, and the rows reach it through the core's [boot cache](#the-boot-cache) (a core without a boot cache lists them as `notApplied`).
- **Refused where the boot would refuse them**, at the write (`400 platform-config-cross-check`) and at each load (a row the checks refuse is not applied there): SSO with the embedded DNS, with shared secrets off, without `sso.stateKey` in the core's files, or with providers but no landing page.
- **The row replaces the files' providers whole**: once it exists, the core offers the stored providers only. A core that keeps its own pins the keys (`platform.configStore.localOnly`).
- **One provider at a time**, so that changing a label does not ask for every client secret again (the portal uses these routes from its 0.15.0):

| Route | Permission |
|---|---|
| [`GET /system/admin/sso/{coreId}/providers`](/reference-admin/#list-a-cores-sign-in-providers) | `config:read` |
| [`PUT /system/admin/sso/{coreId}/providers/{id}`](/reference-admin/#set-a-cores-sign-in-provider) `{ "issuer", "clientId", "label", "clientSecret", "ifRev" }` | `coreConfig:write`, `coreConfig:security`, step-up |
| [`DELETE /system/admin/sso/{coreId}/providers/{id}`](/reference-admin/#delete-a-cores-sign-in-provider) | `coreConfig:write`, `coreConfig:security`, step-up |

Sent to the core concerned, as every route of a core's rows (`409 core-config-wrong-core` elsewhere). The `GET` answers the stored providers (id, issuer, client id, label, and the client secret by fingerprint, never its value), the providers the core runs now (`effective`, with their source), `enabled`, `restartPending`, and **the callback URL of each provider** (`callbackUrls`): `<sso.callbackBaseURL>/auth/sso/<id>/callback`, else from the `https` origin of `service.api`. Register it, verbatim, at the provider.

- **The client secret may be left out only to change a provider whose issuer stays**: the stored one is kept. A new provider, or a new issuer, without its client secret answers `409 sso-provider-secret-bound`: a client secret is never sent to an issuer it was not entered for.
- **A stored row this core cannot open** (another `core.secretsKey`, damaged) is never changed partly: `409 platform-config-secret-unreadable`, with `data.reason` (`secret-key` or `secret-damaged`). Set the whole value again (`node bin/platform-config.js core set --secret sso.providers`, or the generic `PUT` of the row), or fix the core's `core.secretsKey`.
- **`warnings`**: a `PUT` or `DELETE` that leaves providers of the core's files out of the row answers them (by id): they will no longer be offered after the next start of the workers. Removing the last provider removes the row: the files' providers apply again.
- **Recorded** in the core's platform trail (`system.ssoProviders.set`, `system.ssoProviders.delete`) with the provider id, whether the issuer and the secret changed, and the row by fingerprint before and after.

**Moving a core's file providers into the store:** on its shell, `node bin/platform-config.js seed --with-secrets --keys sso.providers,sso.enabled,sso.landingPageURL,sso.callbackBaseURL`, restart the core, check a sign-in, then remove the file lines one release later (a rollback reads the lines, not the rows).

### Telemetry headers bound to their endpoint

The [telemetry](/customer-resources/observability/) backend's headers (its credential) have a row of their own in the platform store, sealed under a key derived from the key root. From 2.0.0-rc.110 they are **sealed with the stored endpoint they were entered for**: a core whose endpoint in effect (its files', else the stored one) is another one sends none of them and warns once ("the stored headers were entered for another endpoint"). A credential entered for one backend never reaches another.

- **Set from the portal (0.15.0) or the API**: [`PUT /system/admin/observability/headers`](/reference-admin/#set-the-otlp-headers) `{ "headers": { ... } }` (the whole map, 1 to 16 headers) and [`DELETE`](/reference-admin/#remove-the-otlp-headers), with `observability:write`, `config:security` at scope `platform` (an owner) and a recent second factor. Write-only: [`GET /system/admin/observability`](/reference-admin/#get-the-observability-settings) answers `headers: { set, count, fingerprint, bound, endpointMatches, opensHere, origin }`, never a name nor a value. Refused without a stored endpoint (`409 observability-endpoint-unset`: set the endpoint first), without `auth.keyRoot` (`409 platform-config-key-root-unset`), or when the answering core's files set headers (`409 observability-headers-local`).
- **Or from a core's shell**: `node bin/observability.js set-header <name> <value>` writes the bound form, keeping the stored headers only when they were entered for the stored endpoint (or are unbound while no endpoint is stored) and dropping the others, printing how many. After `set-endpoint` to another backend, set again each header that backend needs. `set-endpoint` says when stored headers were entered for another endpoint, or are unbound. With no endpoint stored, `set-header` writes them unbound, with a warning.
- **`bin/observability.js show` prints a count and a fingerprint**, whether they are bound and whether their endpoint is the one in effect on that core: never a header name (it printed the names before this release).
- **Mixed releases: set the headers from the portal or the API only once every core runs this release.** A core of an earlier release cannot open the new form: it logs that it failed to decrypt them and sends no header. After a rollback, run `set-header` from the rolled-back core (it writes the former form, which newer cores still read, unbound).
- **Headers stored by an earlier release** still apply, unbound: set them again (portal or `set-header`) to bind them.
- Each core sends them from its next restart, as before.

### OpenID Connect signing keys: one set per platform

From open-pryv.io 2.0.0-rc.111 the [OpenID Connect](/customer-resources/auth-oauth2/) signing keys can be **one sealed row for the whole platform**, `oauth.signingKeys`, generated and rotated by the core. The row is read at each use (discovery, JWK Set, signing, the `openid` gate) and **replaces the list of the files on every core that applies it, without a restart**: every core then publishes the same JWK Set and signs with the same first key, which a relying party needs whenever the core that answers the JWK Set is not the one that signed (a shared `oauth.issuer` in front of several cores, or a per-user issuer whose account moved).

- **The first stored key turns OpenID Connect on on every core that applies the row** (the `openid` scope accepted, the discovery document and the JWK Set served). A platform without signing keys is unchanged until one is generated. A core that keeps its own file keys pins the key (`platform.configStore.localOnly: [oauth.signingKeys]`); a pin with an empty list keeps OpenID Connect off there.
- **No route takes or returns a private key.** A key is generated on a core (RSA-3072) and sealed under the key root before it is written; the views give the `kid` and the RFC 7638 thumbprint. The generic `PUT /system/admin/platform-config/oauth.signingKeys` is refused (`409 oauth-signing-keys-use-acts`, `data.acts`; its `validateOnly` dry run still answers, with a warning); its `DELETE` stays (its audit record carries the kids and thumbprints removed). A key that exists already is stored from a core's shell only: `signing-keys adopt` (that core's file keys), or `node bin/platform-config.js set --secret oauth.signingKeys` (the whole list; the platform trail records the kids and thumbprints before and after).
- **Who:** `config:write`, then `config:security` and `oauthClients:write` from a grant at scope `platform` (an owner), a recent second factor; the lockdown of `oauthClients` and of the key refuses the acts. Reading the state needs `config:read`.

The rotation, from the [administration API](/reference-admin/#openid-connect-signing-keys) or a core's shell (`node bin/platform-config.js signing-keys ...`, which works while the API is down); a wizard in the platform portal comes with a later portal release (0.15.0, served by this release, has none):

| Act | API | Does |
|---|---|---|
| status | [`GET /system/admin/oauth/signing-keys`](/reference-admin/#get-the-signing-keys) | the stored keys (kid, thumbprint, which signs, times), the keys this core uses and where from, whether it applies the row, the waits, each core's release, whether it reads the row and loaded the current revision, `keyRootChangeDeclared` |
| generate | [`POST .../generate { force?, ifRev? }`](/reference-admin/#generate-a-signing-key) | a new key appended, published, not signing (the only key signs at once); at most 4 keys (`oauth-signing-keys-full`) |
| promote | [`POST .../promote { kid, force?, ifRev? }`](/reference-admin/#promote-a-signing-key) | the key moved first: it signs; the former one stays published |
| retire | [`POST .../retire { kid, force?, ifRev? }`](/reference-admin/#retire-a-signing-key) | a key that does not sign removed; the last one only forced (OpenID Connect off where the row applies, the files' keys again elsewhere) |
| adopt | shell only: `signing-keys adopt [--force]` | this core's file keys appended, a known kid or key skipped; a key left out because the row is full warns and exits 2 |

**The core enforces the waits.** A promote is refused (`409 oauth-signing-key-not-published`, `data.secondsLeft`, `data.cores`) less than 300 s plus two polls of the platform store (`platform.configPollSeconds`) after the key was generated, or while a core has not loaded the current revision. A retire is refused (`409 oauth-signing-key-in-use`) less than `oauth.idTokenTTL` plus two polls plus a minute after the key stopped signing, or while a core has not loaded the current revision; a key that never signed retires at once. Generate and promote are refused while a core runs a release that does not read the row (`409 oauth-signing-keys-cores-behind`: it would publish a JWK Set without the stored keys), and the first generate while this core's files hold keys (`409 oauth-signing-keys-files-not-adopted`: adopt them first). `force: true` (`--force`) lifts all of these but the full row (a compromised key: retire it now), and is recorded in the audit and the platform trail. A row this core cannot open is never changed partly (`409 platform-config-secret-unreadable`). **While a [change of the key root](/customer-resources/administrators/#changing-the-key-root) is declared, every act (adopt included) is refused** (`409 platform-config-key-root-change-declared`) unless forced, as any write of a platform secret; the forced act is warned and recorded (`keyRootChangeDeclared`).

**Moving file keys into the store:** run `node bin/platform-config.js signing-keys adopt` on the shell of each core whose files hold keys, one after the other, within `oauth.idTokenTTL` (a core not adopted yet signs with the stored first key while the id_tokens it signed itself are no longer published; or pin the key on it until its turn); then generate, promote and retire the adopted keys; remove the file lines one release later. A platform with no key has nothing to move: the first generate turns OpenID Connect on.

**Upgrade and rollback.** Upgrade every core before the first generate (refused otherwise, `oauth-signing-keys-cores-behind`). A core rolled back to an earlier release ignores the row and uses its file keys again (OpenID Connect off on it without any), and its id_tokens are not in the other cores' JWK Set: pin the key on it first. The core-info row of each core lists `features: ['platform-signing-keys']`. Recorded under the audit methods `system.oauthSigningKeys.get`, `.generate`, `.promote`, `.retire` and the platform-trail acts `admin.cli.oauthSigningKeys.generate`, `.promote`, `.retire`, `.adopt` (kids and thumbprints only). Without a row, or on a core that pins the key, the files' list is rotated by hand in three restarts, as before (upstream: [docs/oauth2.md, `signingKeys`](https://github.com/pryv/open-pryv.io/blob/master/docs/oauth2.md#signingkeys-idtokenttl-openid-connect)).

### The OAuth extension's options

From open-pryv.io 2.0.0-rc.111 `oauth.extensionOptions`, handed as is to the [OAuth extension](/customer-resources/auth-oauth2/) of registry clients, can be a sealed platform row too: owner only, a recent second factor, write-only (`config:security` and `oauthClients:write` at scope `platform`). Plain JSON, at most 16 KiB serialised and 8 levels deep, no member named `__proto__`, `constructor` or `prototype`, no member name holding `:` (the configuration's path separator).

- **The row replaces the files' options whole at the next start of the workers** (read when the routes mount, through the [boot cache](#the-boot-cache); [restart the workers](#restarting-the-workers-of-a-core)).
- **The extension cannot check them at the write**: a value it refuses stops the workers at their next start. Restart one core first.
- A core whose extension needs other options pins the key (`platform.configStore.localOnly: [oauth.extensionOptions]`).
- Set with the generic [`PUT /system/admin/platform-config/oauth.extensionOptions`](/reference-admin/#set-a-platform-configuration-key), or a core's shell: `node bin/platform-config.js set --secret oauth.extensionOptions --value-file <file>`, or copied from a core's files with `seed --with-secrets --keys oauth.extensionOptions`.

### Secrets from a core's shell

```
node bin/platform-config.js set --secret <key>
node bin/platform-config.js core set --secret <key>
node bin/platform-config.js core set --secret <key> --value-file <file>
node bin/platform-config.js secrets status
node bin/platform-config.js seed --with-secrets [--keys a,b]
node bin/platform-config.js export --no-secrets
node bin/platform-config.js secrets rekey --old-root-file <file> [--dry-run]
node bin/platform-config.js core secrets rekey --old-key-file <file> [--dry-run]
```

- `set --secret` and `core set --secret` read the value from stdin (a prompt without echo, or a pipe) or from `--value-file <file>` (JSON or text; refused when other users may read the file: `chmod 600` it first), **never from an argument**: `set <secret> <value>` is refused (the process list and the shell history would hold it). A secret whose value is a text (`services.email.key`) is taken as typed. A credential bound to a destination prints the destination it is sealed for (credentials in a URL masked; from 2.0.0-rc.110 a URL prints as its origin and path only).
- `get`, `list`, `core get`, `core list` and `cache show` print a secret as `(secret, set, fingerprint 0f1e2d3c, opens here: yes)`. `secrets status` lists every secret row of both families: whether it opens here or why not, whether its destination matches, whether this core's files hold a line and whether it is equal (by fingerprint), and whether another core holds the same `core.secretsKey`.
- `seed --with-secrets` (this core's shell only) seals this core's file secrets where no row exists: the platform secrets, and this core's own keys. Without the flag, secrets are skipped and named.
- `export` writes the secrets sealed, never in clear; `--no-secrets` leaves them out (a file for another platform, or for a ticket). `import` writes a sealed value as it is, printing when it was sealed (an older export puts an older credential back), refuses a secret in clear (use `set --secret`), and needs `--force` for one this core cannot open. From 2.0.0-rc.110, importing the very same sealed export again repairs a row whose time was changed in the store (it was skipped as unchanged).
- Each secret write and removal is recorded in the core's platform trail, by fingerprint: `admin.cli.platformConfig.set` and `.unset`, `admin.cli.coreConfig.set` and `.unset`. From 2.0.0-rc.113 a write whose record the tool cannot write is refused, nothing written: [run it as the server's user](#run-it-as-the-servers-user).

### Sealing the secrets again after a change of key

A secret row opens only under the key that sealed it. From 2.0.0-rc.110 two commands seal the rows again under the key in effect, from a former key, without anyone entering a value:

```
node bin/platform-config.js core secrets rekey --old-key-file <file> [--dry-run]
node bin/platform-config.js secrets rekey --old-root-file <file> [--dry-run]
```

- **`core secrets rekey`**, on the shell of the core whose `core.secretsKey` changed, after its restart on the new key: that core's rows (its own secrets and its rows of a platform secret), from the former `core.secretsKey` to the current one.
- **`secrets rekey`**, on one core, once every core runs the new `auth.keyRoot`: the platform secret rows and the stored [telemetry headers](#telemetry-headers-bound-to-their-endpoint), from the former key root to `auth.keyRoot` (which must be set). The key root itself cannot be changed in this release (a core whose root is not the platform's refuses to start, see [the key root](/customer-resources/administrators/#the-key-root-and-rotating-the-admin-key)): this command is the step a declared change of root, in a later release, relies on.
- **The former key is read from a file** only its owner may read (`chmod 600`; refused when the group or other users may read it), one trailing line break dropped; never an argument, never printed. Delete the file afterwards.
- **What it does**: each row that opens under the former key is sealed again under the current one, with the same value and the same destination, in a compare-and-set write (one revision and one history entry per row). A row already under the current key is skipped. A row that opens under neither key, or a row under the current key that does not open (damaged), is listed and left: set it again.
- **`--dry-run`** lists what would be sealed again and writes nothing. Run it first.
- **Exit code**: 0 when done; 2 when a row (or the telemetry headers) was left; 1 when the key file is refused, no current key is set, or a store error stopped the run part way (what was sealed before is recorded: run the command again to go on).
- **Recorded** in the core's platform trail (`admin.cli.platformConfig.rekey`, `admin.cli.coreConfig.rekey`): `rekey: true`, each key with its fingerprint before and after (a fingerprint changes with the key that seals it; the value is the same), the rows left, the telemetry headers' outcome, and `failed` when a store error stopped the run. Never a key or a value.
- **Restart nothing**: the value of each row is the same; the cores follow at their next poll (`platform.configPollSeconds`), and each core's master writes its boot cache again at its next load.
- Works with the API down (it talks to the platform store directly). Old ciphertext may remain in the store's snapshots and in backups, opened only with the former key: keep or destroy that key accordingly.

### Copies of a platform, backups and rollback

- **A copy of a platform** with the same `auth.keyRoot` (a staging platform cloned from production) opens and applies the platform's secrets, the SMS provider's credential among them, at its first load. Clone it with another key root, or move the configuration with `bin/platform-config.js export --no-secrets`.
- **Back up `auth.keyRoot` and each core's `core.secretsKey`** with the other secrets of the files, next to the export of the platform configuration. Restored onto a platform with the same keys, the secrets open again; otherwise each is reported (`secrets status`) and entered again, or, from 2.0.0-rc.110, sealed again from the former key ([Sealing the secrets again after a change of key](#sealing-the-secrets-again-after-a-change-of-key)).
- **Rolling back** to a release before this one: it ignores the secret rows (skipped as rows it cannot load) and uses its files' credentials. Keep the file lines of a credential set in the store until no core can be rolled back: the [files report](#slimming-a-cores-files) says when a line equals its sealed row. A `platform.configStore.secrets` line left in a file is ignored by such a release. Rolled back to 2.0.0-rc.109, a core ignores the sign-in rows (it runs on its files' `sso` block) and cannot open telemetry headers set by a later release (it sends none: run `set-header` from it).
- **Lockdown:** the `gitops` [profile](#profiles) of this release lists the new platform keys read-only (the rows of a core are covered by `coreConfig: readonly`); to keep secrets out of the store on a core, add `platform: { configStore: { secrets: false } }` to its files.

## Editing over HTTP

| Route | Permission |
|---|---|
| [`GET /system/admin/platform-config`](/reference-admin/#list-the-platform-configuration) | `config:read` |
| [`GET /system/admin/platform-config/history`](/reference-admin/#list-the-platform-configuration-history) (from 2.0.0-rc.99) | `config:read` |
| [`GET /system/admin/platform-config/{key}`](/reference-admin/#get-a-platform-configuration-key) | `config:read` |
| [`PUT /system/admin/platform-config/{key}`](/reference-admin/#set-a-platform-configuration-key) `{ "value": ... }` | `config:write` |
| [`DELETE /system/admin/platform-config/{key}`](/reference-admin/#delete-a-platform-configuration-key) | `config:write` |
| [`POST /system/admin/platform-config/seed`](/reference-admin/#seed-the-platform-configuration-from-a-cores-files) (from 2.0.0-rc.100) | `config:write`, step-up |

`config:write` is a platform-wide write: only a grant at scope `platform` gives it (roles `owner` and `operator`). The admin key in scope `full` works too (these routes are not break-glass). A value the schema refuses answers 400 with the errors; a key the store cannot hold answers 404. From 2.0.0-rc.108 a value a key's own check refuses (the trusted proxies, the trusted applications, the hostings hierarchy, the hosted sites and adapter routes, the log levels) gives its reason in the 400's message, `The value of "<key>" is refused: <reason>.`, not only in `data.errors`; a schema refusal keeps `The value of "<key>" does not match its schema.` (both `400 invalid-parameters-format`, for the platform rows and the rows of a core).

For each key, the list answers the stored value (if any) with when and by whom it was written, where the value comes from (`source`: `platform-db` or `local`), `effective` (what this core reads), `localOverride` (the local value a store value hides on this core), `appliesAt` ([when a change applies](#when-a-change-applies)), `stepUp`, `capability` and `locked` (this core's [lockdown](#lockdown) refuses its writes); from 2.0.0-rc.93 also `pinnedLocal` and `notApplied` ([pinning](#pinning-keys-to-a-cores-files-platformconfigstore)). It also answers the store's revision `rev`, `coresBehind`, from 2.0.0-rc.93 `configStore` (this core's switch), and from 2.0.0-rc.99 `ownerOnly` per key and the cores waiting for a restart (`restartPending`, `hostRestartPending`). From 2.0.0-rc.109 a [secret](#secrets-in-the-platform-store) key is answered without any value: `secret: true`, `set`, `fingerprint`, `opensHere`, `effective` and `local` by fingerprint, `boundTo`.

**Conditional writes** (from 2.0.0-rc.93): `PUT` (in the body) and `DELETE` (in the query) take `ifRev`, the `rev` read before; the write is made only while the platform revision is still that one, else `409 platform-config-rev-moved` with the current `rev`. A tool that edits from what it read (the portal does) sends it, so that two administrators do not overwrite each other unseen.

**Checking a value first** (from 2.0.0-rc.99): add `"validateOnly": true` to the body of the `PUT`. The core runs every check of the write and writes nothing; it asks for no second factor, and the answer's `stepUp` says whether the write will.

```bash
curl -X PUT -H 'Authorization: AdminSession <token>' -H 'Content-Type: application/json' \
  "https://core-a.example.com/system/admin/platform-config/service.name" \
  -d '{ "value": "My Platform", "validateOnly": true }'
```

Put it in the body, not in the query: while some cores still run an earlier release, such a core refuses the unknown body parameter, but ignores the query parameter **and writes the value**.

**Values the startup checks would refuse** are refused at the write (from 2.0.0-rc.99): `400 platform-config-cross-check`, with the reasons in `data.problems`. Only problems that the value adds count, so a core that already has one can still be corrected.

**Writing the value a key already holds** changes nothing (from 2.0.0-rc.99): the revision stays, nothing enters the history, no core is asked to restart.

A row of a key this release does not know (left by a newer release, or stale) is removed with `config:write` and a recent second factor; from 2.0.0-rc.99 it also needs `config:security` (an owner), as a newer release may mark the key owner-only.

Every write and deletion is recorded in the [platform trail](/customer-resources/admin-audit/) of the core that served it, with the key and the values before and after (from 2.0.0-rc.108, `force: true` for a removal asked with `force=true`). The reads and the checks with `validateOnly` are not recorded.

### Removing the row of a value the boot requires

From 2.0.0-rc.108, deleting the row of `service.name`, `service.home`, `service.support`, `service.terms`, `service.eventTypes`, `auth.trustedApps`, `auth.passwordResetPageURL` or `auth.emailVerificationPageURL` (`DELETE /system/admin/platform-config/{key}`, and `DELETE /system/admin/core-config/{coreId}/{key}` for such a key that accepts a row of a core: none in this release) answers `409 core-config-boot-required`, with `data.key`: the cores whose files lack the line lose the value at once, and their sign-ins, password resets or service information may break. Check that every core's files hold the line, then repeat with `?force=true`. `force` takes `true` or `false` only (`400 invalid-parameters-format` otherwise). Removing such a key that has no row is not refused. The removal of a core's own row is refused only when no platform row would give that core a value once its row is gone (a platform row it applies: not ignored, not pinned to its files, not refused by its checks).

**A forced removal leaves a trace.** A removal asked with `force=true` (any key, both routes, whether or not the guard would have refused it) has `force: true` in its [platform trail](/customer-resources/admin-audit/) record, beside `key`, `before`, `after`, `changed` (and `target.coreId` for a core's row); a removal not forced has no such field.

```bash
curl -X DELETE -H 'Authorization: AdminSession <token>' \
  "https://core-a.example.com/system/admin/platform-config/service.terms?force=true"
```

From a core's shell, `unset`, `core unset` and a `revert` that removes such a row are refused (exit code 1) unless `--force`. `core unset --force` puts `force: true` in its platform-trail record (`admin.cli.coreConfig.unset`); `unset --force` and `revert --force`, which write no platform-trail record, name `--force` in the tool's log line.

## History and reverting a change

From 2.0.0-rc.99 the platform store keeps the last 100 changes, whoever made them (portal, API, shell tool), newest first: the revision, when, by whom, and each key's value before and after. The values of sensitive keys are not kept, only a fingerprint. Read them with [`GET /system/admin/platform-config/history`](/reference-admin/#list-the-platform-configuration-history), or from a core's shell:

```bash
node bin/platform-config.js history
```

To undo a change:

- **over HTTP**, write the `before` value back with a `PUT` (or `DELETE` the key when `before` is `null`), with `ifRev` set to the `rev` you read. It is an ordinary write: same permissions, second factor and checks, its own line in the history and in the trail;
- **from a core's shell**, `node bin/platform-config.js revert <rev>` puts back every key of that change.

From 2.0.0-rc.113 each value is masked by the key's definition at the time of the read (also in the history of one core's rows, `GET /system/admin/core-config/:coreId/history`): an entry kept in clear for a key that is now sensitive or secret is answered as `{ set: true, fingerprint }`, one for a key this release does not know as `{ set: true }`, and such a change is not revertible. The stored entries are unchanged.

A change cannot be reverted when the key was changed again since (revert the later change first, or write the value you want), when its value is sensitive (write the value again: the history does not hold it), or when this release does not know the key. The history says so per key: `revertible: false`, with the reason in `notRevertible`.

Changes made before the upgrade to 2.0.0-rc.99 are not in the history; the [platform trail](/customer-resources/admin-audit/) of the core that served each one holds them.

## Editing from a core's shell: `bin/platform-config.js`

Talks to the platform store directly, so it works while the API is down:

```
node bin/platform-config.js list
node bin/platform-config.js get <key>
node bin/platform-config.js set <key> <value>
node bin/platform-config.js unset <key>
node bin/platform-config.js seed [--keys a,b]
node bin/platform-config.js export
node bin/platform-config.js import <file>
node bin/platform-config.js history          # from 2.0.0-rc.99
node bin/platform-config.js revert <rev>     # from 2.0.0-rc.99
node bin/platform-config.js files-report     # from 2.0.0-rc.99
node bin/platform-config.js set accountErasure.ledger.retentionDays <days> --shorten-ledger-retention   # from 2.0.0-rc.101
node bin/platform-config.js unset accountErasure.ledger.retentionDays --shorten-ledger-retention       # from 2.0.0-rc.101
node bin/platform-config.js set hostings <value> --allow-orphans   # from 2.0.0-rc.106, also with unset, seed, import, revert
node bin/platform-config.js core list|get|set|unset|history|prune  # from 2.0.0-rc.107: the rows of one core
node bin/platform-config.js import <file> --with-core-rows        # from 2.0.0-rc.107
node bin/platform-config.js cache show|clear                      # from 2.0.0-rc.108: this core's boot cache
node bin/platform-config.js unset <key> --force                   # from 2.0.0-rc.108: a value the boot requires
node bin/platform-config.js set hostedSites <value> --force        # from 2.0.0-rc.108: a site name already in use, also with import
node bin/platform-config.js set --secret <key>                    # from 2.0.0-rc.109, also core set --secret
node bin/platform-config.js secrets status                        # from 2.0.0-rc.109
node bin/platform-config.js seed --with-secrets                   # from 2.0.0-rc.109
node bin/platform-config.js export --no-secrets                   # from 2.0.0-rc.109
node bin/platform-config.js secrets rekey --old-root-file <file>   # from 2.0.0-rc.110
node bin/platform-config.js core secrets rekey --old-key-file <file>   # the same
```

The `core` commands and `--with-core-rows` are described in [Per-core rows: from a core's shell](#from-a-cores-shell), the `cache` commands in [The boot cache](#the-boot-cache), the secrets commands in [Secrets from a core's shell](#secrets-from-a-cores-shell) and [Sealing the secrets again after a change of key](#sealing-the-secrets-again-after-a-change-of-key). From 2.0.0-rc.108 `unset`, `core unset` and a `revert` that removes the row of a value the boot requires are refused (exit code 1) unless `--force` ([Removing the row of a value the boot requires](#removing-the-row-of-a-value-the-boot-requires)), and `unset` and `core unset` also remove the key from this core's boot cache. A removal done with `--force` says so: `force: true` in the platform-trail record of `core unset`, `--force` in the tool's log line of `unset` and `revert`. From 2.0.0-rc.108 `set` and `import` also refuse a `hostedSites` value naming a site whose name the platform already uses (an account, a core id, a name a core answers itself, a DNS record), as the API does with [`409 hosted-site-name-in-use`](#hosted-sites-and-adapter-routes) (`import` then imports nothing); `--force` writes it anyway, and a core's boot leaves such a site out.

`set` takes JSON or a plain string. `unset` deletes the row: each core reads its files again. `seed` copies this core's current local values into the store for the keys that have no row yet (skipping keys without a local value or whose value the schema refuses; from 2.0.0-rc.100 also a value that is the default the release ships; from 2.0.0-rc.101 a key outside the schema given with `--keys` refuses the whole seed before anything is written, where the keys listed before it were written without a revision bump nor a history entry); the API form is [`POST /system/admin/platform-config/seed`](#sign-in-pages-allow-lists-and-the-portals-address). `export` prints the rows as JSON (from 2.0.0-rc.101 the tool's console logs go to stderr, so the output can be piped even with console logs on); `import` sets every key of an export's `entries` (or of a `{ key: value }` file), and reports the keys this release does not know without importing them. `history` prints the last changes; `revert` writes back the values the change of that revision replaced (see [above](#history-and-reverting-a-change)): every key is checked first and nothing is reverted when one cannot be; if another change lands while it runs, it stops and prints what was reverted and what was not. `files-report` is described in [Slimming a core's files](#slimming-a-cores-files). From 2.0.0-rc.99 `set`, `import` and `revert` refuse a value the startup checks of this core refuse, as the API does; `--force` writes it anyway. From 2.0.0-rc.101 they and `unset` refuse to lower or delete the row in force of `accountErasure.ledger.retentionDays`, `--force` or not; `set` and `unset` of that key with `--shorten-ledger-retention` do it, recorded in the core's platform trail ([only lengthens](#the-erasure-ledgers-retention-only-lengthens)). From 2.0.0-rc.103 `import` and `revert` check that rule before their first write: a file or revision that would shorten the retention is refused whole ("nothing imported" / "nothing reverted"); up to 2.0.0-rc.102 they stopped part way, after earlier keys were written. From 2.0.0-rc.106 `set`, `unset`, `seed`, `import` and `revert` run the [in-use guard of the hostings hierarchy](#the-hostings-hierarchy) as the API does: a hierarchy that leaves a core's hosting or an active administrator grant's scope out is refused (`import` and `revert` refuse the whole file or revision), and they print the warnings about OAuth clients and publishers. `--force` does not lift it; `--allow-orphans` does, with these five commands only: the write is recorded in the core's platform trail (`admin.cli.platformConfig.orphansAllowed`, with the cores and grants left out), and nothing is done when the tool cannot write that record (run it as the operating-system user the server runs as). After a change of a key read at startup, `set` and `revert` say what to restart. Each write (`set`, `unset`, `seed`, `import`, `revert`) leaves one line in the tool's log with the operating-system user and the core id; it is not recorded in the platform trail, except a shortening of the erasure ledger's retention (`admin.cli.platformConfig.ledgerRetentionShortened`) and, from 2.0.0-rc.106, a hostings hierarchy written with `--allow-orphans` (`admin.cli.platformConfig.orphansAllowed`). The stored row says who wrote it (`updatedBy.kind: cli`). `--config <file>` layers a host configuration file, as for `bin/master.js`.

Shell access to a core is the operator's proof: the tool does not ask for a second factor and is not bound by the core's lockdown.

### Run it as the server's user

From open-pryv.io 2.0.0-rc.113, a write whose record goes to the core's [platform trail](/customer-resources/admin-audit/) is refused, nothing written (exit code 1), when the tool cannot write that record: typically the tool run as root in the container while the trail file belongs to the server's `node` user. These writes are a row of this core (`core set`, `core unset` when a row exists, `core prune`, `import --with-core-rows`), a secret (`set --secret`, `core set --secret`, the removal of a secret platform row, the import of secrets, `seed --with-secrets`), a re-key (`secrets rekey` and `core secrets rekey`, not with `--dry-run`) and an act on the OpenID Connect signing keys (`signing-keys ...`). The message says `refused, nothing written` and names the fix. Up to 2.0.0-rc.112 the row was written and only a warning said its record was missing (exit code 3).

Run the tool as the operating-system user the server runs as, in the Docker image:

```
docker exec --user node <container> node bin/platform-config.js <command>
```

`--force`, where the command takes it, writes anyway: the tool says `written without its platform-trail record (--force)` and exits with code 3. `core prune`, `seed --with-secrets` and `core secrets rekey` take no `--force`. A plain write of a platform row that is not a secret (`set`, `unset`) records nothing in the trail and is unchanged.

## Slimming a core's files

Once values are held in the platform store, many lines of each core's files no longer do anything. From 2.0.0-rc.99, run on each core:

```bash
node bin/platform-config.js files-report
```

It prints one line per key set in this core's files, environment or command line, with where it is set and what that line does now. No value is printed, so the report can be shared.

| Status | What it means | What to do |
|---|---|---|
| `removable` | the line changes nothing: its value is the default, or the platform store value this core applies | remove the line |
| `movable` | the platform store can hold the key, and this core's value is its own (or a store value already replaces it) | move it with `seed`, `set` or the portal, then remove the line (the report says when the line must stay anyway) |
| `floor` | the line stays in this core's files; the report says why: how to reach the store, a secret, a per-core setting such as a port, a key the store does not hold in this release, a key this core pins (`platform.configStore`), a value the core checks at startup before it reads the store, or from 2.0.0-rc.104 a line of a [sign-in policy](#a-cores-own-minimum) key, which is this core's minimum (even when it equals the default or the store value) | keep it |

From 2.0.0-rc.107 a line of a [per-core key](#the-per-core-keys) is `movable` (to a row of this core: `core set` or the API), `removable` when it equals the row of this core that the core applies, and `floor` when that row is not applied.

From 2.0.0-rc.108 a line of a [value the boot requires](#the-override-rule) (`service.*`, `auth.trustedApps`, the password-reset and verification pages) equal to the row this core applies is `removable`, with a caveat: keep it on a core that may be rolled back to an earlier release, or whose boot cache may be cleared while the store does not answer. A line that differs from the row is `movable`. A line of a per-core key whose value no row may hold, such as a log level at `error` ([a row never hides warnings](#the-per-core-keys)), is `floor` ("a row of this core may not hold this value").

From 2.0.0-rc.109 a line of a [secret](#secrets-in-the-platform-store) is compared with its sealed row by fingerprint, never by value (`services.email.smtp.auth` counts as one line): `removable` when equal to the row this core applies, with the rollback caveat (an earlier release reads the line, not the row).

Start with the `removable` lines, restart the core, and run the report again. Remove a line only on the core whose report says so: each core has its own files. The same report is in the [effective configuration](/reference-system/#get-the-effective-configuration) of a core, under `files`. From 2.0.0-rc.115 `bin/check-config.js` also lists, by name, the lines of keys the store can hold, by what a row does to them, without reading the store: see [Configuration without files](/customer-resources/configuration-without-files/#what-bincheck-configjs-says).

## Comparing the secrets of the cores

Some secrets must be the same on every core and stay in each core's files, never in the store. From 2.0.0-rc.99 each core publishes a short fingerprint of those it holds, so that a wrong one is found without copying any secret around: an owner (permission `config:security`, or the admin key) reads `secretFingerprints` per core in [`GET /system/admin/cores`](/reference-admin/#list-cores), next to the core's `release`.

The secrets compared: `auth.adminAccessKey`, `auth.filesReadTokenSecret`, `platform.piiHmacKey`, `letsEncrypt.atRestKey`, `letsEncrypt.atRestKeyPrevious` (from 2.0.0-rc.114, while a [rotation of the at-rest key](/customer-resources/ssl-certificate/#rotating-the-at-rest-key-letsencryptatrestkeyprevious) is under way), `cluster.peerKey`, `accountErasure.ledger.hmacKey` and the platform store's password (`storages.engines.rqlite.auth.password`). The key root `auth.keyRoot` (from 2.0.0-rc.108) is not in this list: a core whose key root is not the platform's refuses to start (see [the key root](/customer-resources/administrators/#the-key-root-and-rotating-the-admin-key)).

- **Same fingerprint on every core:** they hold the same value.
- **One core differs:** it holds another value. Correct its file and restart the service on that host: fingerprints are published when a core starts.
- **A fingerprint is missing:** the secret is not set on that core, or it is too weak to be fingerprinted (shorter than 16 characters, a placeholder, or a value published for development). Replace a weak secret on every core. A core of an earlier release publishes none.

Other administrators get an empty list: whoever reads a fingerprint can test guesses of the secret against it. This list is not the `secretFingerprints` flag of the effective configuration, which is about that document's own fingerprints.

**`core.secretsKey` must differ between cores** (from 2.0.0-rc.109): it is not in `secretFingerprints`. The same answer gives `secretsKey` (whether the core has one) for each core and, to the same owners, `secretsKeySharedWith`: the other cores holding the same key, which should always be empty. See [`core.secretsKey`](#coresecretskey-the-key-of-a-cores-own-secrets).

## When a change applies

| `appliesAt` | When | What to do |
|---|---|---|
| `live` | at once on the core that served the write, within `platform.configPollSeconds` on the others | nothing |
| `restart` | when the workers of a core start (`service.eventTypes`; from 2.0.0-rc.101 `uploads.maxSizeMb`, `uploads.maxFiles`, `accessTracking.isActive`, `account.storageUsed.intervalHours`, `account.autoDeletion.sweepIntervalMs`; from 2.0.0-rc.103 `services.email.from.name`, `services.email.from.address` (live in practice from 2.0.0-rc.109, [above](#mail)), `cmc.memberAccess.defaultTtl`, `minTtl`, `maxTtl`, `allowNameOnly`; from 2.0.0-rc.108 `integrity.isActive.events`, `integrity.isActive.attachments` and the per-core `logs.console.level`, `logs.file.level`, through the [boot cache](#the-boot-cache), and `hostedSites`, `adapterRoutes`; from 2.0.0-rc.110 the per-core `sso.enabled`, `sso.landingPageURL`, `sso.callbackBaseURL` and `sso.providers`, through the boot cache) | [restart the workers](#restarting-the-workers-of-a-core) of each core listed in `restartPending` |
| `host-restart` (from 2.0.0-rc.99; from 2.0.0-rc.107 some [per-core keys](#the-per-core-keys); from 2.0.0-rc.108 the platform key `integrity.isActive.accesses`) | when the master process of a core starts (or, for `eventFiles.previews*`, its previews worker) | restart the service (systemd, Docker, Dokku...) on the host of each core listed in `hostRestartPending` |

From 2.0.0-rc.99 the master process of a core loads the store's values too, right after it reaches the store (before, only the workers did). What it reads before that, how to reach the store and the core's identity, stays in the files; from 2.0.0-rc.108 the keys read before the store answers take their row from the core's [boot cache](#the-boot-cache). From 2.0.0-rc.103 it also acts on each reload: a change of the [Let's Encrypt keys](#lets-encrypt) starts, stops or rebuilds its certificate orchestrator, without a restart.

`restartPending` and `hostRestartPending`, in the answer of [`GET /system/admin/platform-config`](/reference-admin/#list-the-platform-configuration), name the cores that started before the last change of such a key. A core leaves the list once it has restarted. A core that started while the platform store did not answer ran on its files' values, so it is listed as soon as such a change exists; so is a core of an earlier release, which records nothing: upgrade it. From 2.0.0-rc.108 such a core ran on its [boot cache](#the-boot-cache) and records the cache's revision once the store answers (0, so listed, when entries of the cache were left out); a key read before the store answers (`early: true`) that changed while a core was down lists it in `hostRestartPending` once more.

## Restarting the workers of a core

From 2.0.0-rc.99, [`POST /system/admin/core/restart-workers`](/reference-admin/#restart-a-cores-workers) restarts the API and HFS workers of the core that answers, one at a time, while the core keeps answering. It needs `cores:write` from a grant at scope `platform` (roles `owner` and `operator`) with a recent second factor, or the admin key in scope `full`; the [lockdown](#lockdown) of `cores` refuses it.

**To apply a change on the whole platform**, one core after the other:

1. Read `restartPending` (`GET /system/admin/platform-config`).
2. On the first core listed, send `POST /system/admin/core/restart-workers`. It answers at once.
3. Read [`GET /system/admin/core/restart-workers`](/reference-admin/#get-the-state-of-a-workers-restart) on that same core every few seconds (`cores:read`) until `restart.state` is `done`.
4. Go on with the next core, then check that `restartPending` is empty.

```bash
curl -X POST -H 'Authorization: AdminSession <token>' \
  "https://core-a.example.com/system/admin/core/restart-workers"
curl -H 'Authorization: AdminSession <token>' \
  "https://core-a.example.com/system/admin/core/restart-workers"
```

| What you read | What it means | What to do |
|---|---|---|
| `running` | workers are being replaced (`replaced` of `total`) | wait |
| `done` | every worker was replaced | next core |
| `failed` | stopped, the reason is in `error`: for example a new worker died, or did not listen within 2 minutes. The workers not replaced yet keep serving | read the core's log, correct the cause, send the `POST` again |
| `idle`, `masterStartedAt` after your `POST` | the service itself was restarted meanwhile: every worker is new | nothing |
| `idle`, `masterStartedAt` before your `POST` | no restart was started | send the `POST` again |
| `409 core-restart-running` | a restart is already running on this core | wait for it |
| `503 core-restart-unavailable` with `data.noAnswer: true` | the master did not answer within 3 seconds; **the restart may still start** | read the state before sending the `POST` again |
| `503 core-restart-unavailable` without `data.noAnswer` | the core runs as a single process, without a master | restart the service on its host |

**What happens to each worker.** Its replacement is started first. Once the replacement listens, the old worker takes no new connection, has 10 seconds to finish its requests, then is ended. A core with a single API worker keeps answering too: the old and the new worker share the port during the swap. A planned replacement does not count as a crash.

**What users and integrations may notice:**

- a request still running 10 seconds after its worker was replaced is cut (a long export or upload, for example): its client sends it again;
- live socket connections (socket.io) of a replaced worker drop, and reconnect to another worker;
- for about 10 seconds, the old and the new worker both run the webhooks service: a webhook can be called twice for the same change. Receivers should already accept that;
- cross-account messages (CMC) waiting to be sent again are handed over without overlap: the new worker starts that loop only once the old one has ended, so no message goes out twice.

**What it does not restart:** the master process (the keys with `appliesAt: host-restart`, and everything set in the files that the master reads, such as ports, TLS and the DNS server) and the previews worker. Restart the service on the host for those. Stopping the service while a restart runs ends every worker, the ones finishing their requests included.

Each restart asked is recorded in the [platform trail](/customer-resources/admin-audit/) (`system.coreWorkers.restart`, with the core id).

## Closing a core to new accounts

From 2.0.0-rc.106, [`PUT /system/admin/cores/{coreId}/availability`](/reference-admin/#open-or-close-a-core-to-new-accounts) with `{ "available": false }` closes a core to new accounts, and `{ "available": true }` opens it again, without touching that core's files. Send it to any core: a core that is down can be closed from another one. A closed core is no longer chosen for a registration, and `/reg/hostings` counts it as unavailable (a hosting whose cores are all closed is listed with `available: false`); the accounts it holds keep working.

```bash
curl -X PUT -H 'Authorization: AdminSession <token>' -H 'Content-Type: application/json' \
  "https://core-a.example.com/system/admin/cores/core-b/availability" \
  -d '{ "available": false }'
```

It needs `cores:write` and the permission `cores:availability`, both from a grant at scope `platform` (roles `owner` and `operator`), with a recent second factor, or the admin key in scope `full`. The [lockdown](#lockdown) of `cores` refuses it, and so does a lockdown that refuses the permission `cores:availability` (the `gitops` profile does), while the restart of a core's workers stays allowed.

**Two causes of a closure.** [`GET /system/admin/cores`](/reference-admin/#list-cores) tells them apart for each core:

| Field | Means |
|---|---|
| `closed` (with `closedAt`, `closedBy`) | an administrator closed the core through this route |
| `closedInFiles` | the core's own files say `core.available: false` |
| `joined` | the core started and joined the platform (a pre-registered core has not) |
| `place`, `hierarchy` | where the core's hosting sits in the [hostings hierarchy](#the-hostings-hierarchy) (`{ region, zone }`, or `null`), and whether there is a hierarchy at all |

The files win: opening a core whose files say `core.available: false` answers `409 core-closed-in-files` (change its files and restart it), and opening a core that has not joined yet answers `409 core-not-joined` (its join acknowledgement opens it). From this release the join acknowledgement no longer opens a core an administrator closed.

**What it does not do:**

- It does not change the registration itself. On a single-core platform registrations still create accounts on the core, and with every core closed a registration that asks no hosting still lands on the core that receives it. The answer's `warnings` says so in both cases.
- A closure is kept over the restarts of a core of 2.0.0-rc.106 or later. A core of an earlier release rewrites its entry without it at its next start, and `bin/bootstrap.js new-core --replace` writes a fresh entry (its acknowledgement opens the replacement): close it again afterwards.

From the same release, `bin/bootstrap.js revoke-token <coreId> --ip <ip>` (and the rollback of a failed `new-core`) removes only a pre-registered core that never started: the entry and DNS records of a core that joined are left alone, also when it is closed.

Each call is recorded in the [platform trail](/customer-resources/admin-audit/) (`system.cores.setAvailability`, with the core id, and `available` and `closed` before and after).

## How a change spreads

The process that writes reloads at once and tells the other workers of its core. Every other process checks the store's revision every `platform.configPollSeconds` (default 15, from 1 to 3600) and reloads when it moved. A key that does not apply at once waits for a restart: see [When a change applies](#when-a-change-applies).

`coresBehind` in the list answer names the cores whose processes have not loaded the latest revision yet, by the last process of each core that reported: it says which cores to wait for, not that every process of a core has reloaded, nor (from 2.0.0-rc.99) which cores to restart (`restartPending` and `hostRestartPending` do). A core that ignores the store or pins a key records its revision too, so it reads as up to date although it does not apply that key: ask its own list route (`configStore`, `pinnedLocal`, `notApplied`).

## Lockdown

When administration is managed outside the API (a PaaS, GitOps, a front proxy that owns TLS and DNS), `admin.lockdown`, in a core's own configuration file, marks what the API may not change **on that core**:

```yaml
admin:
  lockdown:
    capabilities:
      dns: readonly
      certs: hidden
    platformConfig:
      readonly: [service.name]
    permissions:
      refused: [dns:zone, cores:availability]
```

- **`capabilities.<capability>`**: `editable` (the default), `readonly` or `hidden`. The writes of a `readonly` or `hidden` capability answer `403 admin-lockdown-capability`; their reads still work. `hidden` also leaves the capability out of the portal context, so the portal does not show the module.
- **`platformConfig.readonly`**: writing or deleting one of these platform configuration keys answers `403 admin-lockdown-key`. A key whose own capability is locked is refused too. From 2.0.0-rc.107 the list may also name [per-core keys](#the-per-core-keys), and a key listed is refused in its platform row and in this core's row alike.
- **`capabilities.coreConfig`** (from 2.0.0-rc.107): `readonly` refuses the writes of this core's [per-core rows](#per-core-rows-values-of-one-core). `hidden` behaves as `readonly` for the routes: their reads are gated by `config:read` (capability `config`), so the portal hides the module while the read routes still answer.
- **`permissions.refused`** (from 2.0.0-rc.98): the acts only that permission allows are refused (`403 admin-lockdown-permission`, `data.permission`), the rest of its capability staying editable. Two names: `dns:zone` (the bare domain's row `@` written or deleted, a static entry of the files moved to the store: see [The bare domain in the platform store](/customer-resources/dns-config/#the-bare-domain-in-the-platform-store)) and, from 2.0.0-rc.106, `cores:availability` ([a core opened or closed to new accounts](#closing-a-core-to-new-accounts); the restart of a core's workers stays allowed, and each core's `core.available` decides). A release that does not know a name refuses to start with it: on a rollback, remove it.

The capability names: `setup`, `roles`, `claimCodes`, `users`, `invitations`, `cores`, `config`, `configEffective`, `certs`, `dns`, `mail`, `observability`, `migrations`, `integrity`, `audit`, `erasures`, `extId`, `autoDeletion`, `delegation`, `oauthClients`, `publishers`, `bootstrap`, from 2.0.0-rc.97 `managedStorage`, and from 2.0.0-rc.107 `coreConfig` (a core of an earlier release refuses to start with it: name it only once every core runs that release). A capability is named like the first part of the [permissions](/customer-resources/admin-roles/#permissions) that act on it.

**What it binds.** Every caller: administrator sessions, the setup session and the admin key, on the `/system` routes and on the admin-key writes outside them (`/reg/records` is `dns`, `/reg/admin/servers/{src}/rename/{dst}` is `cores`, `/reg/admin/invitations/post` is `invitations`, an account deletion with the admin key is `users`). It never locks reads, the session routes, setup, role management nor claim codes: naming `setup`, `roles` or `claimCodes` with another state than `editable` is a boot problem, so that a copied profile cannot lock an operator out of removing an administrator. Restrict those with [`auth.adminAccessKeyScope`](/customer-resources/administrators/#the-admin-key-authadminaccesskeyscope) and roles.

**Per core.** Lockdown is read from each core's own file, never from the platform store, and no route changes it. The platform configuration is platform-wide while lockdown is per core: a core without the block still writes the platform configuration keys for every core. Put the same block on every core when the intent is platform-wide. A core whose lockdown differs from another registered core's logs `[admin-lockdown-drift]` at start.

**Checks.** An unknown capability or key, or a lock on setup, roles or claim codes, stops the boot and is reported by `bin/check-config.js`. A `platformConfig.readonly` written for a newer release (a key this release does not know) stops an older core: remove it before rolling back. Without the block, everything stays editable, as before.

### Profiles

Ready to copy from `config/lockdown-profiles/` of the release into a core's `override-config.yml`, then restart the core. From 2.0.0-rc.93 the install wizard writes one for you: `node bin/init.js --lockdown-profile=<name>` (answer key `lockdown.profile`; an unknown name is refused before any prompt), and `--inside-paas` writes `dokku` unless `--lockdown-profile=none`.

| Profile | Assumes | Locks |
|---|---|---|
| `dokku` | a PaaS terminates TLS and renews certificates, DNS is managed by the PaaS and the DNS provider, a single core deployed from an image | `certs`, `dns`, `bootstrap` hidden |
| `gitops` | every core's files come from a repository and a pipeline, which also adds cores; platform-wide settings keep coming from the files | `bootstrap` hidden; from 2.0.0-rc.107 `coreConfig` read-only (each core's own values stay in its files); every key the platform store can hold read-only (from 2.0.0-rc.106 `hostings` included, from 2.0.0-rc.108 the [integrity switches and account limits](#integrity-switches-and-account-limits), `hostedSites` and `adapterRoutes`, from 2.0.0-rc.109 the [second factor by SMS](#second-factor-by-sms) keys; `platform.configStore.secrets: false` is a line to add beside it, see [Secrets in the platform store](#secrets-in-the-platform-store); from 2.0.0-rc.110 a core's sign-in rows fall under `coreConfig: readonly`, and the telemetry headers, written with `observability:write`, stay writable unless `observability: readonly` is added); the permissions `dns:zone` and, from 2.0.0-rc.106, `cores:availability` refused (each core's `core.available` decides; the restart of a core's workers stays allowed) |
| `behind-cloudflare` | a front proxy or CDN terminates TLS with its own certificates and the DNS zone is at its provider | `certs`, `dns` hidden |
| `air-gap` | no outbound connection, cores installed from the operator's own media | `observability`, `bootstrap` hidden |

Lockdown hides and refuses through the API only: it does not switch a core's own DNS server or certificate renewal off. Set `dns.active` and `letsEncrypt.enabled` to `false` for that; from 2.0.0-rc.103, also pin `letsEncrypt.enabled` (`platform.configStore.localOnly`) on such a core, so that a row of the store cannot turn its certificate renewal on ([Let's Encrypt](#lets-encrypt)).
