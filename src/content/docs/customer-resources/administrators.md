---
title: 'First boot and administrators'
description: "How a new Pryv.io platform gets its first administrator (setup code, built-in setup page), how administrators sign in (administrator sessions, step-up), how more administrators get a role (claim codes), and what the admin key still does."
---


A Pryv.io platform is administered by **administrators**: accounts of the platform that hold an administrator **role**. This page covers the first boot of a new platform, how an administrator signs in to the administration API, how more administrators get a role, and what the admin key (`auth.adminAccessKey`) still does. Roles, their scopes and each core's local policy are in [Roles, scopes and local policy](/customer-resources/admin-roles/); what administrators do is recorded in the [administration audit trail](/customer-resources/admin-audit/). Every route is in the [Admin API reference](/reference-admin/).

The setup step, administrator sessions, the `owner` role, claim codes and the break-glass key scope come with open-pryv.io 2.0.0-rc.91. The other roles, the grant scopes and role management over HTTP come with 2.0.0-rc.92. The refusal of delegate tokens and of accounts that have a delegate comes with 2.0.0-rc.95, the erasure of an account from an administrator session with 2.0.0-rc.96.

## Setup state

The platform store holds a setup state: `pending` (the platform waits for its first administrator) or `ready`.

- **A fresh platform** (no account, no other core): the first core that boots writes `pending` and mints the setup code. The first writer wins, so only one core of a platform does it.
- **An existing platform upgraded** to 2.0.0-rc.91 or later (it has accounts, or other cores): its first boot writes `ready` directly. No code is printed, and admin-key calls behave as before. Its first administrator gets the role from a [claim code](#claim-codes).
- A core that joins a platform later (`bin/master.js --bootstrap`) never mints a code: it reads the state.

**While setup is pending, registration is closed** (`setup.registrationWhilePending: closed`, the default): `POST /users` answers 403, except for the first administrator's account created through the setup session. This changes the first boot of a fresh install only.

**Automated installs** (CI rigs, images, infrastructure as code) that provision with the admin key and never open the setup page finish setup without a first administrator: `node bin/admin.js setup finish` on a core, or `POST /system/setup/finish` with the admin key. Registration opens; the first administrator comes later from a claim code. Or set `setup.registrationWhilePending: open` to keep registration open meanwhile.

## The setup code

- 130 random bits, shown as 26 characters of Crockford base32 in groups (`XXXXX-XXXXX-XXXXX-XXXXX-XXXXXX`). Typing is lenient: case, dashes and spaces are ignored, `O` reads as `0`, `I` and `L` as `1`.
- **Printed once**, in one marked block of the boot log (stdout), with the addresses of the setup page. Also written to `setup-code.txt` next to the configuration file (mode 0600), deleted once setup is done: the folder of the `--config` file, else the configuration folder of the server. In the Docker image, a core started without `--config`, its configuration mounted into `/app/config`, has the code in its log only: that folder belongs to the image and the server (user `node`) cannot write it, which the log says in an info line (from open-pryv.io 2.0.0-rc.108; a warning before). `setup.printCode: false` leaves the block out of the log (the file is still written when possible). The code is never logged otherwise.
- Only its SHA-256 is kept, in the platform store: a restart keeps a pending code valid but cannot show it again. The log says when it was issued and how to replace it.
- Valid for `setup.codeTtlHours` (24). Redeeming it is limited to 10 tries per 15 minutes per core: past that the tries answer 429 until the window ends, and the code stays valid.
- **Replace it:** `node bin/admin.js setup-code --new` on a core (shell access is the proof of being the operator; in a container, `docker exec <container> node bin/admin.js setup-code --new`), or `POST /system/admin/setup/code` with the admin key. The previous code stops working.
- **Choose it in advance** (images, CI, marketplace): `node bin/admin.js setup-code --hash` prints a new code and its SHA-256. Put only the hash in `setup.codeHash` (environment variable `pryv_setup__codeHash`, or `node bin/init.js --setup-code-hash=<sha256>`): the first boot then accepts that code and prints none. The hash is the SHA-256 (hex) of the canonical code (the 26 characters, upper case, no separator); `setup-code --hash <code>` computes it. Generate the code with `setup-code --hash`: nothing checks the strength of a code you make up.

## The built-in setup page

`/system/setup/` is served by every core, on any host name and on the bare IP address (`http://<ip>:3000/system/setup/`, or `https://<ip>/system/setup/` with TLS), in both topologies. It needs no hosted site, no DNS, no certificate and no outbound access: it is the way in when the administration portal cannot be reached yet. It answers 404 once setup is done.

The steps:

1. Enter the setup code. The page opens a **setup session** (2 hours).
2. Read the checks: configuration, public address, DNS delegation, certificates and how they are issued, migrations, second factor, registration, portal, admin key scope. Each check is `ok`, `info`, `warn` or `blocking`.
3. Sign in with an account of the platform, or create one. When administrators need a second factor (`services.mfa` on and `admin.session.requireMfa: true`), enable a TOTP factor on that account, then sign in again with it.
4. That account becomes the first administrator, with role `owner` at scope `platform`.
5. Finish. Registration opens, the setup code and the setup session stop working.

The page is three static files of the release (HTML, one script, one style sheet), with no external resource. Every answer carries `content-security-policy: default-src 'none'; script-src 'self'; style-src 'self'; connect-src 'self'; form-action 'self'; frame-ancestors 'none'; base-uri 'none'` and `cache-control: no-store`. The setup session and the account's token live in the page's memory only: reloading the page ends the session, and a new code is then needed (the page asks before it is left).

The page's registration asks for the basic fields only (username, email, password). A platform that requires more (extra account fields in `custom.systemStreams`, an invitation token, a proved email with `account.emailVerification.requireAtRegistration`) refuses it: create the account first with [`POST /system/create-user`](/reference-admin/#create-user) (admin key) or with the account app, then sign in with it on the page.

Signing in from the page uses the app id `pryv-setup-page`, which `auth.trustedApps` does not need to list: a sign-in with that app id is accepted when it comes from the core's own origin (the request's own host, `core.url` or `dnsLess.publicUrl`) and carries a valid setup session while setup is pending. Anywhere else the app id is checked against `auth.trustedApps` like any other.

The same steps can be scripted with the [setup routes](/reference-admin/#setup).

## Administrator sessions

An administrator authenticates to the `/system` routes with an **administrator session**, opened from a sign-in to the account:

1. The administrator signs in on the account's home core as in any Pryv.io app (password, then the second factor). The sign-in gives a personal token.
2. `POST /system/admin/session` with that personal token in the `Authorization` header and `{ "username": "<username>" }` in the body opens the session (256 random bits, `admin.session.ttlMinutes`, default 60). Only its SHA-256 is stored, in the platform store, so every core of the platform accepts it.
3. Calls carry `Authorization: AdminSession <token>`. On each request the core that serves it reads the account's role row and computes the permissions the account holds **on that core** (see [Roles, scopes and local policy](/customer-resources/admin-roles/)).
4. `POST /system/admin/session/renew` with `{ "personalToken": "..." }` extends the session; `DELETE /system/admin/session` ends it.

A session opens for any account that holds an active grant, even a grant that gives no permission on this core. The answer lists what the session holds here (`permissions`) and the permissions of its roles it does not hold here, with the reason (`denied`: `scope` or `local-policy`). An app access or a shared access of an administrator opens nothing: only a personal access from a sign-in of the account itself does. From 2.0.0-rc.95 a delegate token of the account ([account delegation](/guides/account-delegation/)) is personal but refused too (404, as a wrong token), on every route that takes a personal token (session, renewal, step-up, claim, first administrator): the delegate acts on the account's data, never as its administrator. A personal token is accepted on its account's home core only: elsewhere these routes answer an error with the home core's URL (`data.homeCoreUrl`), or from open-pryv.io 2.0.0-rc.101 `503 api-unavailable` when the platform has no usable address for that core (none, or one that leads back to the core that answers).

**Second factor.** With `services.mfa` on and `admin.session.requireMfa: true` (the default), the sign-in behind the personal token must have passed its second factor. The home core records the account's latest second-factor sign-in in its local memory (one entry per account, lost at a restart: the administrator then signs in again). Without it the session is refused (403, `data.mfaRequired: true`). From 2.0.0-rc.104 only the sign-in that released the token counts: a sign-in made with the password only that gets back the token of an earlier sign-in with the second factor (an app's session is reused while it lives) has not passed it. Whatever the requirement, [`GET /system/admin/session`](/reference-admin/#read-the-administrator-session) answers `secondFactor`: whether the sign-in behind the session passed a second factor.

**Refused requests are limited.** Any account's personal token can ask for a session, so refused requests are counted: 10 per 15 minutes per account, then `429` with `Retry-After` (from 2.0.0-rc.92). From 2.0.0-rc.93 only the refusals of an account that holds no administrator grant are counted: an administrator refused for its second factor or while setup is pending always gets that answer, then its session.

**Step-up.** Granting or revoking roles, minting claim codes, deleting and erasing accounts (`roles:grant`, `claimCodes:mint`, `users:delete`, and from 2.0.0-rc.96 `users:erase`), from 2.0.0-rc.99 [restarting the workers of a core](/customer-resources/platform-configuration/#restarting-the-workers-of-a-core), and writing some [platform configuration](/customer-resources/platform-configuration/) keys, need a second factor younger than `admin.session.stepUpMinutes` (default 5). Without it the call answers 403 with `data.stepUp: true`. The administrator signs in again and sends that new personal token to `POST /system/admin/session/step-up`, then repeats the call. A core accepts a second factor stamped up to 60 seconds in its future (the clock difference with the home core).

**Ending sessions.** Deleting the account's role row, or `node bin/admin.js sessions revoke <userId|username>`, stops every session of the account at its next request, on every core. A session opened before the account's role row was deleted stays refused if the account gets a role again. From 2.0.0-rc.104, removing the account's second factor (deactivating it, removing it with a recovery code, or the operator's reset `DELETE /system/users/{username}/mfa`) also ends the account's administrator sessions on every core, as `sessions revoke` does: a new session needs a second factor again where administrators need one.

**Origin rule.** A call to `/system` that carries an `Origin` header and is not authenticated by the admin key is accepted only from the core's own origin, the portal's origin (from `portal.site` and the topology, or `portal.url`) or an origin listed in `portal.cors.allowedOrigins`, and gets CORS headers for that origin only. Admin-key calls and calls without `Origin` keep the API-wide behaviour.

**dnsLess and other hosted sites.** In dnsLess every hosted site is served on the API's origin, the portal's too, and the portal keeps the administrator session in that origin's `sessionStorage`: a page of another hosted site can read it. Host there only sites you would trust with an administrator session, or use the DNS topology, where each site has its own origin. `bin/check-config.js` warns when the portal shares its origin this way.

**Refusals.** A refused credential (no credential, an unknown or ended session, a permission not held, the admin key outside its scope) answers `404 unknown-resource`, as an unknown route does.

## No administration while delegated

From open-pryv.io 2.0.0-rc.95. A delegate acts as the account's owner on its data, and can reach a sign-in of it (it can change the account's email, then reset its password). So an account that has a delegate, as the controlled side of a [delegation](/guides/account-delegation/) relationship in any status (a pending request, an active or a stale relationship, until it is detached), is not used for administration:

- with the account's own sign-in, `POST /system/admin/session`, `.../session/renew`, `.../session/step-up`, `POST /system/admin/roles/claim` and `POST /system/setup/first-admin` answer `400 invalid-operation` with `data.id: account-has-delegate`: detach the delegates, or cancel the pending request, first (a wrong or delegate token still gets the uniform 404, so nothing is told to anyone but the account itself);
- [`PUT /system/admin/roles/{userId}`](/reference-admin/#grant-a-role) for such an account answers the same 400, nothing written;
- an account holding an active administrator grant cannot ask for a delegate: `POST /{username}/delegations/attach-request` answers `400 invalid-operation` with `data.id: account-holds-admin-role` (revoke its role first).

The relationship is read on the account's own core, which is where these routes run. An administrator session opened before the account had a delegate stays valid until it expires (`admin.session.ttlMinutes`) but is not renewed; `node bin/admin.js sessions revoke` stops it at once. `bin/admin.js roles grant` (the operator's tool, on a core's shell) does not check delegation.

Before 2.0.0-rc.95 (from 2.0.0-rc.91), a delegate token was accepted on these routes: an accepted delegate of an account holding an administrator grant (or able to claim one) could open or renew that account's administrator session, claim a role for it or make it the first administrator. The acts gated by step-up stayed out of its reach.

## Claim codes

A **claim code** gives a role to the account that redeems it: same format as the setup code, role and scope fixed when it is minted, valid 15 minutes by default (24 hours at most), single use (of two concurrent claims exactly one wins).

- **Mint one** with `node bin/admin.js claim-code --role <role> --scope <scope> --ttl 15m` on a core, or [`POST /system/admin/claim-codes`](/reference-admin/#mint-a-claim-code) `{ role, scope, ttlMinutes }` with the admin key or an owner's session (step-up). Not with the setup session: a code outlives it. Without `role` and `scope` the code gives `owner` at `platform`. The code is answered once and never stored (only its SHA-256 is).
- **Redeem it:** the person signs in on the account's home core and calls [`POST /system/admin/roles/claim`](/reference-admin/#claim-a-role) with the personal token in `Authorization` and `{ username, code }`. The same second-factor rule as for a session applies. An account may try 10 codes per 15 minutes (429 past that).
- The grant records `via: claim-code` and who minted the code.

This is also how an upgraded platform, or one finished by automation, gets its first administrator: mint an `owner` code on a core's shell and hand it to that person.

Roles are stored in the platform store under the account id, never a username or an email; no credential is in them. From 2.0.0-rc.95 a role is granted to an account of the core that answers only: any other id answers `404 unknown-resource` and nothing is written, so on a multi-core platform send the grant to the account's home core (`GET /system/admin/roles/by-username/{username}` names it when asked elsewhere). `bin/admin.js roles grant` takes the same rule; a stray row written before is still revoked with `DELETE` (or `roles revoke`). **The last lasting owner grant** (`owner` at scope `platform`, without expiry) cannot be revoked nor replaced by an expiring one: the call answers `400 invalid-operation` with `data.id: last-owner`. `node bin/admin.js roles revoke --force` does it anyway, after which the platform is administered with the admin key and a claim code. Two revocations racing to remove the last two owners both fail.

Deleting an account deletes its role row (its sessions stop). The holder of the last lasting owner grant cannot delete that account with its own token (`400 invalid-operation`, `data.id: last-owner`); a deletion with the admin key goes through.

## Erasing an account

From open-pryv.io 2.0.0-rc.96, an administrator session erases an account for good (GDPR Art. 17 handled by the operator) with [`POST /system/admin/users/erase`](/reference-admin/#erase-an-account) `{ username, userId?, dryRun? }`: its data, attachments, series, its own audit trail (unless `audit.onUserDelete: keep`), its platform rows, its relationships with other accounts (delegations, consent grants, apps), then the erasure ledger row. It is the same erasure as `DELETE /users/{username}` with the admin key, resumed by the core when it stops midway. Before, a session reached only the registry-only `DELETE /system/users/{username}?onlyReg=true`, and a full erasure needed the admin key, which `break-glass` takes away.

| | `DELETE /system/users/{username}?onlyReg=true` | `POST /system/admin/users/erase` | `DELETE /users/{username}` (admin key) |
|---|---|---|---|
| Permission | `users:delete` (`support`, `owner`) | `users:erase` (`owner` only) | admin key, full scope |
| Second factor | recent (step-up), checked by the gate | recent (step-up), checked by the method | none |
| What goes | the account's unique and indexed platform rows only: the account stays hosted and usable | everything, ledger row with trigger `admin` | everything, ledger row with trigger `admin` |
| Core | the core holding the account | the account's home core only (elsewhere 400 with `data.homeCoreUrl`; from open-pryv.io 2.0.0-rc.101 `503 api-unavailable` when the platform has no usable address for that core) | the core holding the account |
| Deletion guards (last owner, a controlled account left without a way in) | not run | run strict: an objection, a guard that fails or one that cannot decide refuses, also for the admin key; no override | logged, the erasure goes on |
| An administrator's account (an active role grant) | its platform rows only | only by a subject holding `roles:grant` (a platform owner) or the admin key; its roles are revoked | erased, its roles revoked |
| `auth.adminAccessKeyScope: break-glass` | key refused | key refused, a session still erases | key refused |
| `admin.lockdown`, capability `users` not editable | refused | refused (`403 admin-lockdown-capability`), key included | refused |
| `user-account.delete` without `adminToken` | not read | refused (403, `data.setting: user-account.delete`) | refused |

- **Dry run first.** `dryRun: true` runs every check (second factor, home core, the account exists, an administrator's account, an erasure already in progress, the deletion guards) and erases nothing. Both answer `{ erasure: { userId, username, dryRun, roleGrants } }`: the account's id and canonical name (a former name or an alias resolves to it) and its active role grants. Send the dry run's `userId` with the erasure: when the name resolves to another account by then, the erasure is refused (`400 invalid-operation`, `data.id: account-changed`). A done erasure adds `userDeletion: { username }`.
- **Lifting a guard's objection** (`400 invalid-operation` with the guard's `data` and `guard`; there is no override on this route): `id: last-owner`, grant `owner` at scope `platform` to another account first; `controlledAccountsWithoutEmail`, set an email on those accounts (or erase them first; from open-pryv.io 2.0.0-rc.99, an address awaiting verification is not an email until its holder proves it); `unavailable: true` (a guard failed, or a controlled account's core did not answer: `uncheckedRelationships`), try again later. With the admin key in full scope, `DELETE /users/{username}` still erases despite an objection, logged.
- **An administrator's account**: `400 invalid-operation` with `data.id: administrator-account` when the caller cannot revoke roles (an owner scoped to a core, or a local owner grant). A platform owner erases it, or revokes its roles first.
- **Scope.** `users:erase` is not a platform-only write: an `owner` grant scoped to a core, or a local `owner` grant of that core, gives it on that core, for the accounts that hold no role. `admin.localPolicy.requireLocalScope: [users:erase]` keeps it from replicated grants.
- **Audit.** Each call, done or refused by the route's method, is recorded in the [platform trail](/customer-resources/admin-audit/) (method `system.users.erase`) with the administrator, the account's id and the keyed hash of its name (never the name), `dryRun` and the role grants revoked (`result.rolesRevoked`); a done erasure also in the acting administrator's own trail when that account is on this core. The gate's 404 and the lockdown's 403 come first and are not recorded. The erasure ledger row remains the proof of the erasure.
- **Two owners erased at the same moment** (each other, or each its own account) may both pass the last-owner check: the platform is then left without a lasting owner. Recover with the admin key and a claim code (`node bin/admin.js claim-code --role owner`).

From the same release, a deletion guard that fails and is checked fail-closed (the auto-deletion sweep, this route) answers `the deletion check "<guard>" could not be done (see the server log)`, without the error text.

## The admin key: `auth.adminAccessKeyScope`

The admin key (`auth.adminAccessKey`, sent as the raw value in the `Authorization` header) still works beside administrator sessions. What it reaches depends on `auth.adminAccessKeyScope`, set in the configuration file of every core (the same value on each):

- **`full`** (the default, unchanged behaviour): the admin key authenticates every route that takes it.
- **`break-glass`**: on `/system`, the admin key reaches only the routes marked break-glass in the [Admin API reference](/reference-admin/#authentication) (calls between cores, the setup code, claim codes, role listing and revocation, status routes); a `/system` path not in the route table is refused too. Outside `/system` the key no longer deletes accounts (`DELETE /users/{username}`: the account's own token still can, when `user-account.delete` allows it) and no longer reaches `/reg/records` (use `bin/dns-records.js`) nor the `/reg/admin/*` routes. The previews cache clean-up keeps the key. Everything else needs an administrator session. A refused admin-key call answers 404.

The key cannot be retired (the break-glass routes take it and, until [`auth.keyRoot`](#the-key-root-and-rotating-the-admin-key) is set, other keys are derived from it): keep it for recovery. Before switching to `break-glass`, check that no script provisions accounts or writes DNS records with the key.

## The key root and rotating the admin key

From open-pryv.io 2.0.0-rc.108, **`auth.keyRoot`** is the root of the keys the platform derives, one per purpose: those of stored access tokens and session ids, TOTP secrets, the erasure ledger, account-transfer identities and links, the hashed budget and challenge keys, the SMS destination counters and the telemetry credentials; from 2.0.0-rc.109 also the `mac` of each core's [boot cache](/customer-resources/platform-configuration/#the-boot-cache) and the sealing of the platform's [secrets in the store](/customer-resources/platform-configuration/#secrets-in-the-platform-store) (a secret of the whole platform is written only while `auth.keyRoot` is set). A purpose with its own key set (`auth.accessTokensKey`, `services.mfa.methods.totp.secretsKey`, `accountErasure.ledger.hmacKey`, `account.autoDeletion.transfer.identitySecretsKey`) uses that key instead.

- **A platform secret.** The same value on every core, in each core's configuration file only (never in the platform store); a string used as is, never decoded. It must differ from `auth.filesReadTokenSecret`, `cluster.peerKey` and the rqlite password. Back it up with the other platform secrets: losing it is losing the keys of stored tokens and TOTP secrets.
- **Optional in this release.** Empty, the keys are derived from `auth.adminAccessKey`, as in earlier releases. That key is also sent as a credential, so the core warns at every start and the setup checks show `key-root` as `warn`. **From 2.0.0-rc.112 (at the latest 2.0.0) `auth.keyRoot` is mandatory:** a core without it refuses to start. Before upgrading to that release, set `auth.keyRoot` to the current value of `auth.adminAccessKey` on every core and restart: nothing stored changes. From the release after 2.0.0-rc.109 the boot warning, `bin/check-config.js` and the `key-root` setup check name that release. The install wizard (`bin/init.js`) generates it for new installs, `bin/check-config.js` checks it, and a core that joins later receives it in its [bootstrap bundle](/customer-resources/single-node-to-cluster/#step-3--issue-a-bootstrap-bundle-for-the-new-core).
- **A core whose key root is not the platform's refuses to start:** `auth.adminAccessKey` changed while `auth.keyRoot` is unset, or `auth.keyRoot` differs between cores. Its message names the setting to fix. The first core started with this release records a check value of the root in the platform store (row `key-root/check`, never edit it by hand); before, a changed admin key made TOTP codes and the telemetry credentials fail silently. A platform whose cores already hold different admin keys is refused: make them equal, or set the same `auth.keyRoot` everywhere. Command-line tools never write the row. From the release after 2.0.0-rc.109, the tools that read or write data under keys derived from the root (`access-tokens`, `admin`, `backup`, `erasures`, `migrate`, `observability`, `platform-config`, `integrity-check`, `breach-scope`, `access-scope-audit`, `backfill-access-index`, `hfs-author-scrub`, `cmc-scrub-credentials`, `reconcile-user-cores`, `oauth-client`, `mail`, `keys pin`) check it first and refuse to run (exit code 1, the setting to fix in the message) with a root that is not the platform's, read-only commands included, and with no root at all once the platform has recorded one: run them with the configuration of the core (the way out is the configuration, never the row). Before any core of that release has started they run and say the root was not checked. The `key-root` setup check also reports the row: matching, not matching (`blocking`), absent (`warn`: the next core start writes it) or not readable (`warn`). The check value of the row identifies the root without giving any key; do not publish it while the root is a short legacy admin key.
- **`bin/keys.js`** (from the release after 2.0.0-rc.109) never prints a key. `node bin/keys.js status [--json] [--pin-file <file>]` shows, for each purpose, whether its key comes from its dedicated setting, from `auth.keyRoot` or from `auth.adminAccessKey`; for a dedicated key, whether it is `pinned` (equal to the key the root in effect derives) or independent of it (expected after a change of root; otherwise a pin from another platform or root, which makes TOTP codes fail, transfer identities read as absent and ledger records unmatched); the key ids stored with the token and ledger rows; the state of the `key-root/check` row; with `--pin-file`, whether a pin file was made from the root this platform recorded (a damaged pin file is refused by the position where it fails, never quoted). Exit code 2 when the root, or the pin file's root, is not the platform's. `node bin/keys.js pin --out <file>` writes to a new file (mode 0600, never printed) the dedicated settings `services.mfa.methods.totp.secretsKey` and `accountErasure.ledger.hmacKey`, set to the keys the root derives today, and names the check value of that root (`--purposes` picks some of them). By default it also writes `account.autoDeletion.transfer.identitySecretsKey` (`--include-identity` is still accepted), and the transfer claim and decline links mailed before keep verifying; apply an identity pin once every core runs this release. It is refused unless the platform has recorded the root in effect (`--unverified-root`: also before any core of the release has started). Copy the settings into the configuration file of every core, restart, check `status`, back them up with the other platform secrets, then delete the file. A core joined later receives the pinned keys in its [bootstrap bundle](/customer-resources/single-node-to-cluster/#step-3--issue-a-bootstrap-bundle-for-the-new-core) (version 7). Nothing stored changes, and a later change of the root no longer moves these keys. A pin keeps the keys of the root it was made from: it does not protect data from someone who knows that root.
- **`auth.keyRootPrevious`** (from the release after 2.0.0-rc.109, a platform secret, empty by default) names the root the platform ran under before `auth.keyRoot`, a string used as is. It is only ever used to read, never to seal. It prepares a declared change of the key root, which comes with a later release: today a core whose `auth.keyRoot` is not the root the platform records still refuses to start (when `auth.keyRootPrevious` holds the recorded root, the message says to put that value back in `auth.keyRoot`). One the platform does not record is warned about at start and by the tools: remove it. While it is set, transfer claim and decline links made under it still verify. Each core start also records a progress row `key-root/core/<core id>` in the platform store (the check value of its root and its release, never a root).
- **It cannot be changed in this release.** A core started with another root refuses to start, and `bin/access-tokens.js rekey` serves `auth.accessTokensKey`, not the root. A declared change of root comes with a later release.

**Rotating the admin key.** On an existing platform, separate the two keys first, then rotate (upstream: [SINGLE-TO-MULTIPLE.md, "Rotating the admin key"](https://github.com/pryv/open-pryv.io/blob/master/SINGLE-TO-MULTIPLE.md#rotating-the-admin-key)):

1. On every core, set `auth.keyRoot` to **the current value of `auth.adminAccessKey`**, then restart the cores one by one. Nothing is migrated: every derived key stays the same, no token, TOTP enrolment or ledger record changes, and backups restore as before. The `key-root` setup check of each core then says "auth.keyRoot equals auth.adminAccessKey" (not "is not set").
2. Set a new `auth.adminAccessKey` (`openssl rand -base64 32`) on every core, then restart. With `cluster.peerAuth: signed` or `signed-only` on every core, the cores may hold different admin keys during the rollout; with `adminKey` (the default), the calls between a core on the old key and one on the new key are refused until both have restarted: do the restarts close together.
3. Update whatever holds the admin key (scripts, monitoring, break-glass notes). Nothing else: no `rekey`, no TOTP enrolment lost, no ledger key to set first. The `key-root` check is now `ok`.

To undo the rotation, put the former value back in `auth.adminAccessKey`: the root never moved. To go back to a release without `auth.keyRoot`, put that former value back in `auth.adminAccessKey` first; such a release ignores `auth.keyRoot` and the `key-root/check` row.

**When the root may be known to someone else** (an admin key that travelled before it became the root, an exposed bootstrap bundle): the root stays, and each purpose kept at rest gets its own new dedicated key, the same on every core unless said otherwise:

- `auth.accessTokensKey` (may differ per core), then on each core, stopped, `node bin/access-tokens.js rekey --previous-key-file <file>` with the root value in the file;
- `services.mfa.methods.totp.secretsKey`: the enrolled secrets no longer open, so those users sign in with their recovery codes and enrol again;
- `account.autoDeletion.transfer.identitySecretsKey`: stored beneficiary names and dates of birth read as absent, and claim and decline links already mailed stop working until the next re-send;
- `accountErasure.ledger.hmacKey`: earlier ledger records stay listed but are no longer matched by an id or a name (see [the erasure ledger key](/customer-resources/backup/#configuration));
- the telemetry credential: rotate it at the backend and store it again (`bin/observability.js set-header`, or from the release after 2.0.0-rc.109 the portal; see [Observability](/customer-resources/observability/#rotating-credentials)): sealed under the root, the stored headers open to whoever holds it and a copy of the store;
- from 2.0.0-rc.109, the platform's [secrets in the store](/customer-resources/platform-configuration/#secrets-in-the-platform-store) (the SMS provider's endpoints): sealed under the root, they open to whoever holds it and a copy of the store: rotate the credential at its provider, and while the root may be known keep the new one in each core's files (remove the row) rather than in the store.

`bin/keys.js pin` is not a remedy here: a pinned key is derived from the exposed root.

What stays on the root: the hashed keys of the per-address budgets, email challenges and verification codes, and the SMS destination counters, which are short-lived pseudonyms holding no secret. Upstream: [SINGLE-TO-MULTIPLE.md, "Taking the stored data off an exposed root"](https://github.com/pryv/open-pryv.io/blob/master/SINGLE-TO-MULTIPLE.md#taking-the-stored-data-off-an-exposed-root).

## `bin/admin.js`

Runs on a core's shell and talks to the platform store directly, so it works while the API is down. Shell access to a core is the proof of being the operator.

```
node bin/admin.js setup-code
node bin/admin.js setup-code --new
node bin/admin.js setup-code --hash [<code>]
node bin/admin.js setup finish
node bin/admin.js claim-code [--role owner] [--scope platform] [--ttl 15m]
node bin/admin.js roles list
node bin/admin.js roles grant <userId|username> --role <role> --scope <scope> [--expires 90m|12h|30d|<ISO date>] [--force]
node bin/admin.js roles revoke <userId|username> [--role <role>] [--scope <scope>] [--force]
node bin/admin.js sessions revoke <userId|username>
node bin/admin.js accesses revoke <username> <accessId> [--unused-since <when>] [--dry-run]
node bin/admin.js limits report [--account <userId|username>] [--assume <limit>=<value>]... [--json]
node bin/admin.js cmc audit-peers [--username <name>] [--offline] [--json] [--max-hosts <n>]
node bin/admin.js delegation audit-delegates [--username <name>] [--apply] [--offline] [--json]
node bin/admin.js audit tail [--method <id>] [--account <userId> | --username <name|->] [--since 90m|12h|30d|<ISO date>] [--limit <n>]
node bin/admin.js audit export --out <file> [--since <when>] [--until <when>]
node bin/admin.js audit prune --before <when> --dry-run | --yes
```

`audit export` (from 2.0.0-rc.99) writes the platform trail of the core as JSON Lines with a manifest holding its SHA-256, and records the export in the trail: see [Export it](/customer-resources/admin-audit/#export-it). `audit prune` (from 2.0.0-rc.99) removes the oldest records of that trail, after recording the removal in it: see [Remove by hand](/customer-resources/admin-audit/#remove-by-hand).

`setup-code` without option prints the setup state and the pending code's times; `--new` replaces the code and prints it once; `--hash` prints a code and its SHA-256 for `setup.codeHash` (no store access). `roles grant`, `roles list` and `audit tail` come with 2.0.0-rc.92, `audit tail --account` and `--username -` with 2.0.0-rc.93. `--expires` takes a duration from now, a date (read as 00:00 UTC) or an ISO 8601 date-time with its time zone (`2027-01-01T00:00:00Z`, `2027-01-01T01:00:00+01:00`): from 2.0.0-rc.103 a date-time without its zone is refused, as for `--since` (it was read in the host's time zone). `--config <file>` layers a host configuration file, as for `bin/master.js`. A username is looked up on the core the tool runs on. `roles revoke` and `sessions revoke` also take the user id of an account of another core; `roles grant`, `accesses revoke` and `limits report --account` take an account of this core only (grant a role to an account of another core on its home core). A name given on the command line lands in the shell history: prefer `--account <userId>`, or `--username -`, which reads the name from the standard input. A code is printed once: keep the output out of shared logs.

`accesses revoke` (from open-pryv.io 2.0.0-rc.104) deletes one access of an account of the core it runs on, without the owner's token, as `accesses.delete` deletes it: the accesses it created go with it and are listed, and the deletion is recorded in the account's audit trail (`accesses.deleted`, source `operator-cli`, cause `operator-revoked`) and in the platform trail (`admin.cli.access.revoked`, never a token nor a name). Refused, nothing written: a personal access (a sign-in session, ended by signing out), a platform access of the managed store (use `managed-storage root delete`), an access of the account-delegation plugin, a consent relationship access (`accesses.delete` tells its counterparty), and a composite id `<id>:<serial>` that is not the current version. `--unused-since <when>` refuses when the access, or one going with it, was used after `<when>` or was never used and created after it (a duration ago, a date read as 00:00 UTC, or an ISO 8601 date-time with its zone); it is refused where `accessTracking.isActive` is not true. Last use counts the API calls made while access tracking is on: high-frequency series reads and writes and image previews are not counted, so a token used only for those reads as never used. `--dry-run` prints the access and what would go with it, what each is for, and whether the deletion would be recorded; it writes nothing. The output says whether the account's audit trail holds the record (a record that could not be written exits 1) and whether a running core of this host was told; when none was, it may accept the deleted token until its access cache expires (`caching.accessMaxAgeSeconds`, 60 s by default, at most 300). A deletion that fails once the access is gone is still recorded (`partial`) and exits 1.

Each act of the tool (code replaced, setup finished, claim code minted, role granted or revoked, sessions revoked, an access revoked) is recorded in the core's [platform trail](/customer-resources/admin-audit/) and, when `audit.syslog.active`, written as one line to the audit syslog channel: the act, the role and scope, the target account id, the operating-system user and the core id, never a code.

**Run it as the server's user.** From 2.0.0-rc.93 an act whose platform-trail record the tool cannot write (the trail belongs to another operating-system user or is not writable, as with `docker exec` as root) is refused before it is done, with a message naming the fix: `docker exec -u node <container> node bin/admin.js ...` in the image.

**Reports on the accounts of a core.** `limits report` (from 2.0.0-rc.100) lists what each account of the core holds against the account quotas, and the stored items larger than each size limit: see [Stored sizes and account quotas](/customer-resources/rate-limiting/#before-you-upgrade-the-report). `cmc audit-peers` (from 2.0.0-rc.100) lists the consent relationships whose counterparty does not verify against the host it names, or is outside `cmc.allowedPeerHosts`: see [Auditing the counterparties](/guides/cross-account-messaging/#auditing-the-counterparties-cmc-audit-peers). Both read the core's own storage, so run them on every core; they change nothing. `delegation audit-delegates` (from 2.0.0-rc.107) does the same for the delegation relationships, and can retire them with `--apply`: see below.

### Delegation relationships: `delegation audit-delegates`

From open-pryv.io 2.0.0-rc.107 a [delegation relationship](/guides/account-delegation/#when-the-delegate-account-is-gone) is bound to the delegate account, not its name. `node bin/admin.js delegation audit-delegates [--username <name>] [--apply] [--offline] [--json]` lists the active relationships of this core's accounts (as controlled accounts) with a verdict on each delegate account:

| Verdict | Meaning |
|---|---|
| `ok` | The delegate account holds the relationship. |
| `gone` | It does not: deleted, or its name registered again by another account (`credential-refused`: the delegate's core refused the relationship's credential). |
| `unknown` | Undecided: the delegate's core is unreachable, runs an earlier release, or was not asked (`--offline`). |

The delegate's side is asked through the relationship's own notify credential, which only the account the relationship was opened with holds; on this core it is read directly. **Without `--apply` nothing changes.** With `--apply`, a `gone` relationship has its credentials on the controlled account retired (the delegate token and its session, the control access, what the delegate granted except consent grants) and stays listed `stale` for its owner, who reviews the consent grants when removing the delegate; an `ok` one gets the delegate's account id recorded when it lacked it (relationships made before 2.0.0-rc.47); an `unknown` one is not touched. After retiring credentials, `--apply` tells the running core through the pub/sub broker, as `accesses revoke` does; when it cannot (the line `Running core: not told` says why), restart the core's API to stop the retired tokens at once.

Exit codes: `0` no delegate gone; `3` a delegate gone; `4` none gone but some undecided; `1` failed. The output names accounts: keep it out of shared logs. Each run is recorded in the [platform trail](/customer-resources/admin-audit/) (`admin.cli.delegation.delegatesAudited`: counts, and the account id with `--username`).

A full run makes one bounded call (3 s at most) to the delegate's core for each relationship across cores: on a large core, run it with `--offline` first to see the relationships of this core alone. A relationship that stays `unknown` for good (`no-notify-endpoint`: a cross-core relationship whose record holds no notify endpoint of the delegate) is ended only by its owner's detach.

The same check runs at every delegate token request and, after answering, when an account lists its delegates (at most 10 relationships a call, each at most once a day, an undecided one at most once an hour); a delegate found gone is retired the same way. The end of a relationship that the deletion of an account sends to another core (a release, an invite refusal, a detach notice) is retried from the core's deletion outbox for 30 hours when it does not get through: the retry loop (`cmc.retryLoop.enabled`, on by default) carries these notices too; with it off they are sent once and not queued.

**Upgrade step.** Once every core runs 2.0.0-rc.107 or later, run the report on each core, read it, then run it with `--apply`.

**After restoring a core.** A core that refuses every relationship credential (its token protection key lost, or restored from a backup older than its relationships) is read by the other cores as "the delegate no longer holds it": they retire the relationships whose delegate lives there at the next token request or list check, and this cannot be undone. After restoring such a core, and before the other cores' accounts reach it again, run `audit-delegates` without `--apply` on the other cores: the `credential-refused` rows show the relationships at stake.

## Configuration

| Key | Category | Default | Meaning |
|---|---|---|---|
| `setup.codeTtlHours` | platform-wide | `24` | lifetime of a setup code |
| `setup.codeHash` | bootstrap | `null` | SHA-256 of a setup code chosen by the deployer |
| `setup.printCode` | per core | `true` | print the setup code block at boot |
| `setup.registrationWhilePending` | platform-wide | `closed` | `closed` or `open` |
| `auth.adminAccessKeyScope` | platform-wide (in each core's file, never in the platform store) | `full` | `full` or `break-glass` |
| `auth.keyRoot` | secret, platform-wide (in each core's file, never in the platform store) | `''` | from 2.0.0-rc.108, the root of the derived keys; empty: `auth.adminAccessKey` (see [the key root](#the-key-root-and-rotating-the-admin-key)); from 2.0.0-rc.109 it also seals the platform's [secrets in the store](/customer-resources/platform-configuration/#secrets-in-the-platform-store) |
| `core.secretsKey` | secret, per core (in each core's file, never in the platform store nor a bootstrap bundle) | none | from 2.0.0-rc.109, the key that seals this core's own [secrets in the store](/customer-resources/platform-configuration/#coresecretskey-the-key-of-a-cores-own-secrets): at least 32 characters, different on every core; generated by the install wizard and at join |
| `admin.session.ttlMinutes` | platform-wide | `60` | administrator session lifetime |
| `admin.session.stepUpMinutes` | platform-wide | `5` | how recent the second factor must be for a sensitive act |
| `admin.session.requireMfa` | platform-wide | `true` | administrators need a second factor whenever `services.mfa` is on |
| `admin.localPolicy` | per core | none | see [local policy](/customer-resources/admin-roles/#local-policy) |
| `admin.lockdown` | per core | none | see [lockdown](/customer-resources/platform-configuration/#lockdown) |
| `portal.site` | platform-wide | `null` | the hosted site that is the administration portal (the install wizard writes `admin`) |
| `portal.url` | platform-wide | `null` | address of a portal hosted outside the platform (instead of `portal.site`) |
| `portal.cors.allowedOrigins` | platform-wide | `[]` | other origins a portal may call `/system` from |
| `portal.customCapabilities` | platform-wide | `[]` | from 2.0.0-rc.93: the platform's own capability names (`x-<name>`, 1 to 40 of `a-z 0-9 -`, at most 50) offered in the portal context after the built-in ones, to gate the platform's own portal modules; an invalid list stops the boot |

Boot and `bin/check-config.js` check these keys (`portal.site` must name a configured hosted site and is not set together with `portal.url`). From 2.0.0-rc.100 the four `portal.*` keys can also be held once in the platform store (owner-only, except `portal.customCapabilities`, with a lockout guard): see [Sign-in pages, allow-lists and the portal's address](/customer-resources/platform-configuration/#sign-in-pages-allow-lists-and-the-portals-address). How the portal is exposed and upgraded: [Serving the portal](/customer-resources/portal-serving/). The portal signs in with the app id `pryv-platform-portal`: `auth.trustedApps` must accept it from the portal's origin. The install wizard adds `pryv-platform-portal@<portal origin>` when it writes a `portal.site` entry; with `portal.url`, add it yourself, or the portal's sign-in is refused.

From 2.0.0-rc.104 the three `admin.session.*` keys and `auth.trustedApps` can also be held once in the platform store (owner only, with a recent second factor; `requireMfa` only `true` there; a core keeps its own stricter value; a value of `auth.trustedApps` that no longer trusts the calling portal is refused): see [Sign-in policy and a core's own minimum](/customer-resources/platform-configuration/#sign-in-policy-and-a-cores-own-minimum).

## Moving the platform store between engines

`bin/migrate-platform.js` copies every row, the setup state, the role rows and the live codes and sessions included. Codes and sessions are stored by their SHA-256 only, so no secret moves; a pending setup code, a claim code or an administrator session stays valid on the new engine until it expires.
