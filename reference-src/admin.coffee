# Admin API reference: the `/system/*` administration routes served by every
# core, and the operator command-line tools. Rendered by /reference-admin and
# listed in llms-full.txt. Not published as OpenAPI.

# The credential paragraph of a method: who may call it.
# `permission`: what an administrator session needs; `breakGlass`: the admin key
# still reaches the route with `auth.adminAccessKeyScope: break-glass`.
credential = (permission, breakGlass) ->
  key = if breakGlass then "the admin key (also under `break-glass`)" else "the admin key (scope `full` only)"
  return "**Credential:** #{key}, or an [administrator session](#authentication) holding `#{permission}`."

stepUp = "A session needs a recent second factor for this act ([step-up](#step-up)): without one the call answers `403 forbidden` with `data.stepUp: true`."

keyOnly = (breakGlass) ->
  extra = if breakGlass then " (also under `break-glass`)" else ""
  return "**Credential:** the admin key only#{extra}."

sinceSetup = "From open-pryv.io 2.0.0-rc.91."
since92 = "From open-pryv.io 2.0.0-rc.92."
since93 = "From open-pryv.io 2.0.0-rc.93."
since94 = "From open-pryv.io 2.0.0-rc.94."
since96 = "From open-pryv.io 2.0.0-rc.96."
since98 = "From open-pryv.io 2.0.0-rc.98."
since99 = "From open-pryv.io 2.0.0-rc.99."
since100 = "From open-pryv.io 2.0.0-rc.100."
since101 = "From open-pryv.io 2.0.0-rc.101."
since103 = "From open-pryv.io 2.0.0-rc.103."
since104 = "From open-pryv.io 2.0.0-rc.104."
since106 = "From open-pryv.io 2.0.0-rc.106."
since107 = "From open-pryv.io 2.0.0-rc.107."
since108 = "From open-pryv.io 2.0.0-rc.108."
since109 = "From open-pryv.io 2.0.0-rc.109."
since110 = "From open-pryv.io 2.0.0-rc.110."
since111 = "From open-pryv.io 2.0.0-rc.111."
since114 = "From open-pryv.io 2.0.0-rc.114."
since117 = "From open-pryv.io 2.0.0-rc.117."

# The generic destination guard of a platform write (secrets in the platform store, 2.0.0-rc.110).
platformGuard = "#{since110} **A destination of a stored credential** is guarded on the platform rows as on the rows of a core: a write or removal of a destination key that would move where a stored credential bound to it is sent answers `409 platform-config-secret-bound` unless `clearSecrets` is `true`, which removes the platform credential row and this core's own row of it in the same call (`clearedSecrets`). The rows of other cores bound to that destination are never removed: they are answered as `leftSecrets` (`[{ coreId, key }]`; they read `secret-destination` on their core) and recorded. A write that changes or removes the platform row of the destination is guarded even when the answering core keeps its own destination (its own row of it, or a pin). No platform key is bound to a destination in this release: the guard is there for a later one."

# What the views of a secret key answer instead of a value (secrets in the platform store).
secretView = "#{since109} For a **secret** key (`secret: true`), never a value: `set` (a row exists), `fingerprint` (8 hex characters, computed with the sealing key: compare it with `local.fingerprint` of the same answer), `opensHere` (this core holds the key that opens it), `effective` (`{ set, fingerprint, source }`: what this core uses), `local` (`{ set, fingerprint }`, when this core's files hold a value), `boundTo` (the destination keys it is bound to), and with a row `updatedAt`, `updatedBy` and, when this core does not apply it, `notApplied` with `notAppliedReason`: `secret-key` (no key to open it, or sealed under another), `secret-damaged`, `secret-destination` (this core's destination is not the one it was entered for), `secrets-off` (`platform.configStore.secrets: false`); the core then keeps its files' value. See [Secrets in the platform store](/customer-resources/platform-configuration/#secrets-in-the-platform-store)."

# The templates that carry a one-time secret (2.0.0-rc.100).
secretTemplates = "From open-pryv.io 2.0.0-rc.100, a template that carries a one-time secret (the password reset, address verification, welcome and registration code mails, under their configured and default names, and any type whose source or a stored row prints a secret variable: `*_TOKEN`, `*_CODE`, `*_LINK`, `*_SECRET`, `*_KEY`, `CODE`) also needs `config:security` from a grant at scope `platform` (role `owner`) and a recent second factor ([step-up](#step-up)). See [Templates that carry a one-time secret](/customer-resources/emails-setup/#templates-that-carry-a-one-time-secret)."

# The team-member relation of the separation of duties, and the delegates of members (2.0.0-rc.98).
memberConflict = "From 2.0.0-rc.98 also when it holds an active membership of the owner's account (`data.reason` `member-of-owner`, or `membership-unverified`), or is an active delegate of such a member whose account is on the owner's home core (`delegate-of-member`, or `member-delegation-unverified`)."
membersUnavailable = "(from 2.0.0-rc.98 also its memberships and its members' delegations)"

# The personal-token routes (session, renewal, step-up, claim, first administrator) since 2.0.0-rc.95.
delegateRefused = "From 2.0.0-rc.95 a delegate token of the account (account delegation) is refused (404), as a wrong token is: the token must come from a sign-in of the account itself. An account that has a delegate is refused with its own sign-in too (`400 invalid-operation`, `data.id: account-has-delegate`): see [No administration while delegated](/customer-resources/administrators/#no-administration-while-delegated)."
accountHasDelegate = "From 2.0.0-rc.95: `data.id: account-has-delegate`, the account has a delegate (a pending request, an active or a stale relationship): detach the delegates, or cancel the request, first."

# The review acts that check the separation of duties (2.0.0-rc.96).
reviewConflict = "From 2.0.0-rc.96, for an administrator session, **separation of duties**: the act is refused when the session's account owns the client or is the publisher, or is an active delegate of that account, or, from 2.0.0-rc.98, holds an active membership of that account as a team member of a group account, or is an active delegate of such a member whose account is on the owner's home core (`403 review-conflict-of-interest`), and it is served by **the owner's home core only** (`421 not-home-core` with `data.check: 'review-conflict'` elsewhere). The admin key is not concerned and is served on every core. See [Separation of duties](/customer-resources/oauth-review/#separation-of-duties)."
notifiedText = "From 2.0.0-rc.94 the answer also carries `notified: { event, mail }`: whether a decision notice was written in the developer's account and a mail sent (see [Review apps and publishers](/customer-resources/oauth-review/#decision-notices))."

# The answer of a call that another core serves, when that core has no usable address (2.0.0-rc.101).
noHomeAddress = "From open-pryv.io 2.0.0-rc.101, when the platform has no usable address for that core (none, or one that leads back to the core that answers, in any spelling), the call answers `503 api-unavailable` instead: retry later, or have the operator set that core's `core.url` (or `dns.domain`)."

homeCore = "A personal token is accepted on its account's home core only: elsewhere the call answers `400 invalid-operation` with `data.homeCoreUrl`, the URL of the core to send it to. #{noHomeAddress}"

module.exports = exports =
  id: "admin"
  title: "Admin API"
  sections: [
    id: "overview"
    title: "Admin API"
    description: """
                 The admin API is the operator-facing surface of a Pryv.io core: a set of `/system/*` HTTP routes served by every core, complemented by the `bin/*.js` operator tools (see [Operator CLIs](#operator-clis)).

                 There is no separate administration server, no config-leader and no admin-panel GUI: platform-wide state lives in the platform store, which every core reads, and the administration portal (when configured) calls these routes.

                 The account, erasure, external-id, auto-deletion and effective-configuration routes are documented in the [System API reference](/reference-system/#admin); they take the same credentials, described below.

                 Guides: [First boot and administrators](/customer-resources/administrators/), [Roles, scopes and local policy](/customer-resources/admin-roles/), [Administration audit trail](/customer-resources/admin-audit/), [Platform configuration](/customer-resources/platform-configuration/), [OAuth control levels and app review](/customer-resources/oauth-app-review/), [Review apps and publishers](/customer-resources/oauth-review/).
                 """
  ,
    id: "authentication"
    title: "Authentication"
    description: """
                 A `/system` request carries one of these credentials in the `Authorization` header:

                 - **The admin key**, verbatim (the `auth.adminAccessKey` value, not a `Bearer` token). It holds every permission. With `auth.adminAccessKeyScope: break-glass` it reaches only the routes marked "also under `break-glass`" below; a `/system` path no route serves is refused too. The key is required at boot and must be identical on every core of a platform.
                 - **An administrator session** (from open-pryv.io 2.0.0-rc.91): `Authorization: AdminSession <token>`, opened with [Open an administrator session](#open-an-administrator-session) once setup is finished. On each request the core reads the account's role row and computes the permissions the account holds **on this core** (its grants whose scope covers this core, under this core's local policy: see [Roles, scopes and local policy](/customer-resources/admin-roles/)); the route's permission must be among them.
                 - **A setup session**, `Authorization: SetupSession <token>`, while setup is pending, on the routes that say so. It holds every permission.
                 - **A script token** (from open-pryv.io 2.0.0-rc.117): `Authorization: AdminToken pryv-adm-<43 characters>` (the scheme is case-insensitive), minted by a platform owner with [Mint a script token](#mint-a-script-token). Read-only, and off until a core's own configuration file sets `admin.scriptTokens.accept: true`. It reaches two routes only, [List users](#list-users) and [Get managed storage status](/reference-system/#get-managed-storage-status), with the permissions listed on it (`users:read`, `managedStorage:read`) that its holder's grants give on this core, now. It is refused (404) on every other route, with an `Origin` header (no CORS header is sent) and while setup is pending. See [Script tokens](#script-tokens).

                 Some routes take their own credential: a personal token of the account from a sign-in of the account itself (the session, claim and first-administrator routes; from 2.0.0-rc.95 a delegate token is refused there, and an account that has a delegate opens no session: see [No administration while delegated](/customer-resources/administrators/#no-administration-while-delegated)), a one-time join token (`POST /system/admin/cores/ack`, and from 2.0.0-rc.114 `POST /system/admin/cores/join`, where the token keys a MAC on the request and never travels), a core's node certificate and key (`POST /system/admin/cores/cert`, from 2.0.0-rc.114), or none (`GET /system/setup/status`, `GET /system/portal/settings`).

                 ```bash
                 curl -i -H 'Authorization: <adminAccessKey>' \\
                   "https://{core}.{domain}/system/admin/cores"
                 curl -i -H 'Authorization: AdminSession <token>' \\
                   "https://{core}.{domain}/system/admin/cores"
                 ```

                 **Refusals answer `404 unknown-resource`**, as an unknown route does: no credential, a wrong key, an unknown or ended session, a permission not held, the admin key outside its scope, a session while setup is pending. No hint is given to retry.

                 **Origin rule.** A call that carries an `Origin` header and is not authenticated by the admin key is accepted only from the core's own origin, the portal's origin (`portal.site` with the topology, or `portal.url`) or an origin listed in `portal.cors.allowedOrigins`, and gets CORS headers for that origin only. Admin-key calls and calls without `Origin` keep the API-wide behaviour.

                 **Lockdown.** A core's `admin.lockdown` may refuse the writes of a capability (`403 admin-lockdown-capability`), of a platform configuration key (`403 admin-lockdown-key`) or, from 2.0.0-rc.98, the acts of a permission (`403 admin-lockdown-permission`: `dns:zone`, and from 2.0.0-rc.106 `cores:availability`), whatever the credential; from 2.0.0-rc.107 the capability `coreConfig` covers the writes of a core's [per-core rows](#per-core-configuration): see [Lockdown](/customer-resources/platform-configuration/#lockdown).
                 """
    sections: [
      id: "step-up"
      title: "Step-up"
      description: """
                   Granting or revoking roles (`roles:grant`), minting claim codes (`claimCodes:mint`), deleting an account's platform fields (`users:delete`), erasing an account (`users:erase`, from 2.0.0-rc.96, checked by the route's method), restarting a core's workers (from 2.0.0-rc.99), opening or closing a core to new accounts (from 2.0.0-rc.106), seeding a core's per-core rows (from 2.0.0-rc.107) and writing the platform configuration keys and per-core keys marked so need, from an administrator session, a second factor younger than `admin.session.stepUpMinutes` (default 5). Without it the call answers `403 forbidden` with `data.stepUp: true`: sign in again, send the new personal token to [Confirm a second factor](#confirm-a-second-factor), then repeat the call. The admin key and the setup session never need one.
                   """
    ]
  ,
    id: "setup"
    title: "Setup"
    description: """
                 #{sinceSetup} The first boot of a fresh platform: the setup code, the setup session, the first administrator. See [First boot and administrators](/customer-resources/administrators/#setup-state). The built-in setup page `GET /system/setup/` (with `setup.js` and `setup.css`) is served without credential while setup is pending, and answers 404 after.
                 """
    sections: [
      id: "setup-status"
      type: "method"
      title: "Get the setup state"
      http: "GET /system/setup/status"
      description: """
                   Whether the platform waits for its first administrator. No credential. It does not say when setup was done. Not audited.
                   """
      result:
        http: "200 OK"
        properties: [
          key: "setup"
          type: "object"
          description: """
                       `state` (`pending` or `ready`), `codePending` (a valid setup code exists), `codeExpiresAt` (milliseconds since the epoch, or `null`), `mfaRequired` (administrators need a second factor), `setupPageUrl` and `portalUrl` (or `null`).
                       """
        ]
    ,
      id: "setup-checks"
      type: "method"
      title: "Get the setup checks"
      http: "GET /system/setup/checks"
      description: """
                   The checks the setup page shows: configuration, public address, DNS delegation, certificates and how they are issued, migrations, second factor, registration, portal, sign-in pages, admin key scope, cluster credentials, key root. Not audited.

                   #{credential("setup:read", true)} A setup session too.
                   """
      result:
        http: "200 OK"
        properties: [
          key: "checks"
          type: "array of objects"
          description: """
                       One object per check: `id` (`config`, `topology`, `dns`, `dns-port`, `certificates`, `certificates-key`, `migrations`, `mfa`, `registration`, `portal`, `sign-in-pages`, `admin-key`, `cluster-credentials`, `key-root`), `status` (`ok`, `info`, `warn` or `blocking`), `title`, `detail`. From open-pryv.io 2.0.0-rc.115, `sign-in-pages` (a platform store row counts): `warn` when `access.defaultAuthUrl` is not set, or `oauth.consentUrl` is not set while OAuth is in use (an OAuth client is registered, or `oauth.clientMetadataDocuments.mode` is `allowList` or `any`; also when the clients cannot be counted); `info` when only `service.account` is not set, or `oauth.consentUrl` is not set while OAuth is unused (an empty consent page keeps OAuth authorization off); `ok` when all three are set. From open-pryv.io 2.0.0-rc.115, `portal`: `ok` when a portal is configured (`portal.url`, or `portal.site` with an address), `info` without one (earlier releases: `info` either way). See [Configuration without files](/customer-resources/configuration-without-files/#the-setup-check-sign-in-pages).
                       """
        ]
    ,
      id: "setup-session"
      type: "method"
      title: "Open a setup session"
      http: "POST /system/setup/session"
      description: """
                   Redeems the setup code for a setup session (2 hours). No credential. Limited to 10 tries per 15 minutes per core; the code stays valid past that. Only answered while setup is pending.
                   """
      params:
        properties: [
          key: "code"
          type: "string"
          description: """
                       The setup code. Case, dashes and spaces are ignored; `O` reads as `0`, `I` and `L` as `1`.
                       """
        ]
      result:
        http: "201 Created"
        properties: [
          key: "setupSession"
          type: "object"
          description: """
                       `token` (use it as `Authorization: SetupSession <token>`) and `expiresAt`.
                       """
        ]
      errors: [
        key: "unknown-resource"
        http: "404"
        description: """
                     Wrong, used or expired code, or setup is not pending.
                     """
      ,
        key: "too-many-requests"
        http: "429"
        description: """
                     More than 10 tries in 15 minutes on this core; `Retry-After` says when to try again.
                     """
      ]
    ,
      id: "setup-first-admin"
      type: "method"
      title: "Make the first administrator"
      http: "POST /system/setup/first-admin"
      description: """
                   Gives role `owner` at scope `platform` to an account of this core, proved by its personal token. When administrators need a second factor, the sign-in behind the token must have passed it. #{delegateRefused}

                   **Credential:** a setup session only.
                   """
      params:
        properties: [
          key: "username"
          type: "string"
          description: """
                       The account.
                       """
        ,
          key: "personalToken"
          type: "string"
          description: """
                       A personal token of that account, from a sign-in on this core.
                       """
        ]
      result:
        http: "200 OK"
        properties: [
          key: "role"
          type: "object"
          description: """
                       `userId`, `grants` (`role`, `scope`, `grantedAt`, `grantedBy`, `via`, `expiresAt`), `updatedAt`.
                       """
        ]
      errors: [
        key: "unknown-resource"
        http: "404"
        description: """
                     The username and token do not prove a personal access of an account of this core (from 2.0.0-rc.95, also a delegate token).
                     """
      ,
        key: "forbidden"
        http: "403"
        description: """
                     The sign-in did not pass the second factor (`data.mfaRequired: true`).
                     """
      ,
        key: "invalid-operation"
        http: "400"
        description: """
                     #{accountHasDelegate}
                     """
      ]
    ,
      id: "setup-finish"
      type: "method"
      title: "Finish setup"
      http: "POST /system/setup/finish"
      description: """
                   Marks the platform ready: registration opens, the setup code and the setup session stop working, and the setup code file is deleted. With the setup session, a first administrator must exist; with the admin key, setup finishes without one (automated installs: the first administrator then comes from a [claim code](#mint-a-claim-code)). `node bin/admin.js setup finish` does the same from a core's shell.

                   **Credential:** a setup session, or the admin key (scope `full` only).
                   """
      result:
        http: "200 OK"
        properties: [
          key: "setup"
          type: "object"
          description: """
                       `state` (`ready`) and `readyAt`.
                       """
        ]
      errors: [
        key: "invalid-operation"
        http: "400"
        description: """
                     Setup is not pending, or (setup session) there is no first administrator yet.
                     """
      ]
    ,
      id: "setup-code"
      type: "method"
      title: "Replace the setup code"
      http: "POST /system/admin/setup/code"
      description: """
                   Mints a new setup code, answered once; the previous one stops working. `node bin/admin.js setup-code --new` does the same from a core's shell. Answered with `Cache-Control: no-store`.

                   #{credential("setup:write", true)} A setup session too.
                   """
      result:
        http: "201 Created"
        properties: [
          key: "setupCode"
          type: "object"
          description: """
                       `code` (grouped for display) and `expiresAt`.
                       """
        ]
      errors: [
        key: "invalid-operation"
        http: "400"
        description: """
                     Setup is not pending: there is no setup code to replace.
                     """
      ]
    ]
  ,
    id: "admin-sessions"
    title: "Administrator sessions"
    description: """
                 #{sinceSetup} See [Administrator sessions](/customer-resources/administrators/#administrator-sessions). A session lasts `admin.session.ttlMinutes` (60); only its SHA-256 is stored, in the platform store, so every core accepts it. Sessions open once setup is finished.
                 """
    sections: [
      id: "session-create"
      type: "method"
      title: "Open an administrator session"
      http: "POST /system/admin/session"
      description: """
                   Opens a session for an account that holds an active grant (any role, any scope, even one that gives nothing on this core). With `services.mfa` on and `admin.session.requireMfa: true` (the default), the sign-in behind the token must have passed its second factor. #{since104} Only the sign-in that released the token counts: a sign-in with the password only that gets back the token of an earlier sign-in with the second factor has not passed it; and removing the account's second factor ends its administrator sessions on every core.

                   **Credential:** the account's personal token in the `Authorization` header (raw or `Bearer`). An app or shared access opens nothing. #{delegateRefused} #{homeCore}
                   """
      params:
        properties: [
          key: "username"
          type: "string"
          description: """
                       The account.
                       """
        ]
      result:
        http: "201 Created"
        properties: [
          key: "adminSession"
          type: "object"
          description: """
                       `token` (use it as `Authorization: AdminSession <token>`), `expiresAt`, `userId`, `homeCore`, `mfaAt` (when the second factor was passed, or `null`), `stepUpFresh`, `permissions` (held on this core) and `denied` (from 2.0.0-rc.92: `[{ permission, reason }]`, the permissions of the account's roles not held on this core, `reason` `scope` or `local-policy`).
                       """
        ]
      errors: [
        key: "unknown-resource"
        http: "404"
        description: """
                     The token is not a personal token of the account (from 2.0.0-rc.95, also a delegate token), or the account holds no active grant.
                     """
      ,
        key: "forbidden"
        http: "403"
        description: """
                     The sign-in did not pass the second factor (`data.mfaRequired: true`).
                     """
      ,
        key: "invalid-operation"
        http: "400"
        description: """
                     Setup is not finished, or the account's home core is another one (`data.homeCoreUrl`). #{noHomeAddress} #{accountHasDelegate}
                     """
      ,
        key: "too-many-requests"
        http: "429"
        description: """
                     From 2.0.0-rc.92: more than 10 refused requests in 15 minutes for this account, with `Retry-After`. From 2.0.0-rc.93 only the refusals of an account that holds no administrator grant are counted: an account with a grant always gets its own answer (`403` for the second factor, `400` while setup is pending), then its session.
                     """
      ]
    ,
      id: "session-get"
      type: "method"
      title: "Read the administrator session"
      http: "GET /system/admin/session"
      description: """
                   What the session holds on the core that answers. Not audited.

                   **Credential:** an administrator session.
                   """
      result:
        http: "200 OK"
        properties: [
          key: "adminSession"
          type: "object"
          description: """
                       `userId`, `homeCore`, `mfaAt`, `createdAt`, `expiresAt`, `stepUpFresh`, `permissions` and `denied` (on this core), `grants` (each with `scopeState`: `ok`, or `orphan` when its scope names nothing the platform knows), and `localPolicy` when this core's policy is not the default (`acceptReplicatedGrants`, `requireLocalScope`, `localRoles`: the roles it grants this account locally).

                       #{since104} `secondFactor` (boolean): whether the sign-in behind the session passed a second factor, whatever `admin.session.requireMfa` says (recorded when the session opens and at each step-up; `false` for a session opened before 2.0.0-rc.104). A session without it cannot write `admin.session.requireMfa` or `services.mfa.active` in the platform store (`409 would-lock-out`, see [Set a platform configuration key](#set-a-platform-configuration-key)).
                       """
        ]
    ,
      id: "session-delete"
      type: "method"
      title: "End the administrator session"
      http: "DELETE /system/admin/session"
      description: """
                   **Credential:** an administrator session.
                   """
      result:
        http: "204 No Content"
    ,
      id: "session-renew"
      type: "method"
      title: "Renew the administrator session"
      http: "POST /system/admin/session/renew"
      description: """
                   Extends the session by `admin.session.ttlMinutes`, proved by a personal token of the session's own account. Sent to the session's home core. #{delegateRefused} A session opened before the account had a delegate stays valid until it expires, but is not renewed.

                   **Credential:** an administrator session, and the personal token in the body.
                   """
      params:
        properties: [
          key: "personalToken"
          type: "string"
          description: """
                       A personal token of the session's account.
                       """
        ]
      result:
        http: "200 OK"
        properties: [
          key: "adminSession"
          type: "object"
          description: """
                       `expiresAt` and `mfaAt`.
                       """
        ]
      errors: [
        key: "invalid-operation"
        http: "400"
        description: """
                     Not the session's home core (`data.homeCoreUrl`). #{noHomeAddress} #{accountHasDelegate}
                     """
      ]
    ,
      id: "session-step-up"
      type: "method"
      title: "Confirm a second factor"
      http: "POST /system/admin/session/step-up"
      description: """
                   Records a recent second factor on the session, for the acts that need [step-up](#step-up): sign in again (with the second factor), then send that new personal token. Sent to the session's home core. A core accepts a second factor stamped up to 60 seconds in its future. #{delegateRefused}

                   **Credential:** an administrator session, and the personal token in the body.
                   """
      params:
        properties: [
          key: "personalToken"
          type: "string"
          description: """
                       A personal token of the session's account, from a sign-in younger than `admin.session.stepUpMinutes`.
                       """
        ]
      result:
        http: "200 OK"
        properties: [
          key: "adminSession"
          type: "object"
          description: """
                       `expiresAt` and `mfaAt`.
                       """
        ]
      errors: [
        key: "forbidden"
        http: "403"
        description: """
                     The sign-in behind the token is not recent enough (`data.stepUp: true`).
                     """
      ,
        key: "invalid-operation"
        http: "400"
        description: """
                     Not the session's home core (`data.homeCoreUrl`). #{noHomeAddress} #{accountHasDelegate}
                     """
      ]
    ]
  ,
    id: "roles"
    title: "Roles and claim codes"
    description: """
                 Roles `owner`, `operator`, `support`, `auditor`, `app-reviewer` and `viewer` at a scope `platform`, `region:<id>`, `zone:<id>`, `hosting:<id>` or `core:<id>` (an id is 1 to 128 of `A-Z a-z 0-9 . _ -`). See [Roles, scopes and local policy](/customer-resources/admin-roles/). Role rows name accounts by id only. Claim codes, the role list and revocation come with open-pryv.io 2.0.0-rc.91 (role `owner` at `platform` only); the other roles and scopes, the one-account reads and the grant route with 2.0.0-rc.92.
                 """
    sections: [
      id: "claim-codes-create"
      type: "method"
      title: "Mint a claim code"
      http: "POST /system/admin/claim-codes"
      description: """
                   A one-time code that gives a role at a scope to the account that redeems it with [Claim a role](#claim-a-role). Answered once (only its SHA-256 is stored), with `Cache-Control: no-store`. Not with the setup session: a code outlives it.

                   #{credential("claimCodes:mint", true)} #{stepUp}
                   """
      params:
        properties: [
          key: "role"
          type: "string"
          optional: true
          description: """
                       The role the code gives. Defaults to `owner`.
                       """
        ,
          key: "scope"
          type: "string"
          optional: true
          description: """
                       The scope of the grant. Defaults to `platform`.
                       """
        ,
          key: "ttlMinutes"
          type: "number"
          optional: true
          description: """
                       Lifetime, a whole number of minutes from 1 to 1440. Defaults to 15.
                       """
        ]
      result:
        http: "201 Created"
        properties: [
          key: "claimCode"
          type: "object"
          description: """
                       `code`, `role`, `scope`, `expiresAt`.
                       """
        ]
      errors: [
        key: "invalid-parameters-format"
        http: "400"
        description: """
                     Unknown role or scope, a `ttlMinutes` out of range, or another parameter.
                     """
      ]
    ,
      id: "roles-claim"
      type: "method"
      title: "Claim a role"
      http: "POST /system/admin/roles/claim"
      description: """
                   Redeems a claim code for the signed-in account: the code is consumed (of two concurrent claims exactly one wins) and its grant written, `via: claim-code`. The same second-factor rule as for [opening a session](#open-an-administrator-session) applies. 10 tries per 15 minutes per account.

                   **Credential:** the account's personal token in the `Authorization` header. #{delegateRefused} #{homeCore}
                   """
      params:
        properties: [
          key: "username"
          type: "string"
          description: """
                       The account.
                       """
        ,
          key: "code"
          type: "string"
          description: """
                       The claim code.
                       """
        ]
      result:
        http: "200 OK"
        properties: [
          key: "role"
          type: "object"
          description: """
                       `userId`, `grants`, `updatedAt`.
                       """
        ]
      errors: [
        key: "unknown-resource"
        http: "404"
        description: """
                     Unknown, used or expired code, or the token does not prove a personal access of the account.
                     """
      ,
        key: "forbidden"
        http: "403"
        description: """
                     The sign-in did not pass the second factor (`data.mfaRequired: true`).
                     """
      ,
        key: "too-many-requests"
        http: "429"
        description: """
                     More than 10 tries in 15 minutes for this account.
                     """
      ,
        key: "invalid-operation"
        http: "400"
        description: """
                     The account's home core is another one (`data.homeCoreUrl`). #{noHomeAddress} #{accountHasDelegate}
                     """
      ]
    ,
      id: "roles-list"
      type: "method"
      title: "List roles"
      http: "GET /system/admin/roles"
      description: """
                   Every role row of the platform. Not audited.

                   #{credential("roles:read", true)}
                   """
      result:
        http: "200 OK"
        properties: [
          key: "roles"
          type: "array of objects"
          description: """
                       Per account: `userId`, `username` (when the account is on this core, else `null`), `grants` (each with `scopeState`: `ok` or `orphan`), `updatedAt`, `sessionsRevokedAt`.
                       """
        ]
    ,
      id: "roles-get"
      type: "method"
      title: "Get an account's roles"
      http: "GET /system/admin/roles/{userId}"
      description: """
                   #{since92} One account's grants. Not audited.

                   #{credential("roles:read", true)}
                   """
      params:
        properties: [
          key: "userId"
          type: "string"
          http:
            text: "set in request path"
          description: """
                       The account id.
                       """
        ]
      result:
        http: "200 OK"
        properties: [
          key: "role"
          type: "object"
          description: """
                       `userId`, `username` (or `null`), `grants` (with `scopeState`), `updatedAt`, `sessionsRevokedAt`.
                       """
        ]
      errors: [
        key: "unknown-resource"
        http: "404"
        description: """
                     The account holds no role.
                     """
      ]
    ,
      id: "roles-get-by-username"
      type: "method"
      title: "Get an account's roles by username"
      http: "GET /system/admin/roles/by-username/{username}"
      description: """
                   #{since92} The same answer, by username: how a username becomes the account id a grant needs. Answered by the account's home core only. Not audited.

                   #{credential("roles:read", false)}
                   """
      params:
        properties: [
          key: "username"
          type: "string"
          http:
            text: "set in request path"
          description: """
                       The username (any case).
                       """
        ]
      result:
        http: "200 OK"
        properties: [
          key: "role"
          type: "object"
          description: """
                       `userId`, `username`, `grants` (empty when the account holds no role), `updatedAt`, `sessionsRevokedAt`.
                       """
        ]
      errors: [
        key: "invalid-operation"
        http: "400"
        description: """
                     The account's home core is another one (`data.homeCoreUrl`). #{noHomeAddress}
                     """
      ,
        key: "unknown-resource"
        http: "404"
        description: """
                     No such account.
                     """
      ]
    ,
      id: "roles-set"
      type: "method"
      title: "Grant a role"
      http: "PUT /system/admin/roles/{userId}"
      description: """
                   #{since92} Grants a role at a scope to an account, or replaces the account's grant of that role and scope (to change its expiry, for example). Recorded as `via: grant` (`admin-key` with the key). Replacing the last lasting owner grant (`owner` at `platform`, no expiry) with an expiring one is refused.

                   From 2.0.0-rc.95 the account must be an account of the core that answers: any other id (`undefined` included) answers `404 unknown-resource` and nothing is written. An account id is known on its home core only, so on a multi-core platform send the grant to the account's home core ([Get an account's roles by username](#get-an-accounts-roles-by-username) names it when asked elsewhere). An account that has a delegate is granted no role. Before, a grant was written for any well-formed id, and listed as a grant of no account (`username: null`): such a row is still revoked with [Revoke roles](#revoke-roles).

                   #{credential("roles:grant", false)} #{stepUp}
                   """
      params:
        properties: [
          key: "userId"
          type: "string"
          http:
            text: "set in request path"
          description: """
                       The account id ([Get an account's roles by username](#get-an-accounts-roles-by-username) gives it).
                       """
        ,
          key: "role"
          type: "string"
          description: """
                       The role.
                       """
        ,
          key: "scope"
          type: "string"
          description: """
                       The scope.
                       """
        ,
          key: "expiresAt"
          type: "number"
          optional: true
          description: """
                       When the grant ends, in milliseconds since the epoch, in the future. Absent or `null`: no expiry.
                       """
        ]
      result:
        http: "200 OK"
        properties: [
          key: "role"
          type: "object"
          description: """
                       The account's row after the grant, as [Get an account's roles](#get-an-accounts-roles) answers it.
                       """
        ]
      errors: [
        key: "invalid-parameters-format"
        http: "400"
        description: """
                     A malformed user id, an unknown role or scope, an `expiresAt` not in the future, or another parameter.
                     """
      ,
        key: "invalid-operation"
        http: "400"
        description: """
                     `data.id: last-owner`: the change would leave the platform without a lasting owner grant. #{accountHasDelegate}
                     """
      ,
        key: "unknown-resource"
        http: "404"
        description: """
                     From 2.0.0-rc.95: the id is no account of this core; nothing is written.
                     """
      ]
    ,
      id: "roles-delete"
      type: "method"
      title: "Revoke roles"
      http: "DELETE /system/admin/roles/{userId}"
      description: """
                   Removes all the account's grants (its row is deleted), or with `role` (and optionally `scope`) only those. Takes effect at the next request on every core. The last lasting owner grant cannot be revoked (`node bin/admin.js roles revoke --force` can).

                   #{credential("roles:grant", true)} #{stepUp}
                   """
      params:
        properties: [
          key: "userId"
          type: "string"
          http:
            text: "set in request path"
          description: """
                       The account id.
                       """
        ,
          key: "role"
          type: "string"
          optional: true
          http:
            text: "query parameter"
          description: """
                       Only the grants of this role.
                       """
        ,
          key: "scope"
          type: "string"
          optional: true
          http:
            text: "query parameter"
          description: """
                       With `role`: only the grant at this scope.
                       """
        ]
      result:
        http: "200 OK"
        properties: [
          key: "revoked"
          type: "boolean"
          description: """
                       `true`.
                       """
        ]
      errors: [
        key: "unknown-resource"
        http: "404"
        description: """
                     Nothing matched: no role row, or no grant of that role and scope.
                     """
      ,
        key: "invalid-operation"
        http: "400"
        description: """
                     `data.id: last-owner`.
                     """
      ]
    ]
  ,
    id: "script-tokens"
    title: "Script tokens"
    description: """
                 #{since117} Read-only administrator credentials for scripts that run where no one signs in (a mailer, a reporting job, a disaster-recovery box), used as `Authorization: AdminToken pryv-adm-<43 characters>` (see [Authentication](#authentication)). **Off by default:** a core takes a token, and mints one, only when its own configuration file sets `admin.scriptTokens.accept: true` (files only, never the platform store); `admin.scriptTokens.maxTtlDays` (default 90, 1 to 366) caps the lifetime of the tokens it takes, whatever core minted them. A token reaches [List users](#list-users) and [Get managed storage status](/reference-system/#get-managed-storage-status) only, with the permissions listed on it (`users:read`, `managedStorage:read`) that its holder's grants give on the core that answers, under that core's local policy. It ends when it expires, is revoked, when its holder's role ends or with `node bin/admin.js sessions revoke <holder>`. Every refusal at use answers `404`; a known token refused is recorded as `admin.token.refused`, at most once a minute per token and reason in each API process. See [Script tokens](/customer-resources/administrators/#script-tokens).

                 A token, as the routes below answer it: `id` (the first 16 hex characters of the secret's SHA-256), `name`, `holder` (the holder's account id), `permissions`, `createdAt`, `expiresAt`, `createdBy`, `createdOn` (the minting core), `revokedAt`, `revokedBy` (`cli`, `admin-key` or an account id). Never the secret nor its hash.
                 """
    sections: [
      id: "admin-tokens-create"
      type: "method"
      title: "Mint a script token"
      http: "POST /system/admin/tokens"
      description: """
                   Mints a script token, answered once (`Cache-Control: no-store`): only its SHA-256 is stored, in the platform store, never in a log or an audit record. At most 100 live tokens on the platform; the mint also deletes the rows expired or revoked for more than 30 days. Recorded in the platform trail (`system.adminTokens.create`: the token id, the holder, `tokenName`, the permissions, `expiresAt`) and in the holder's own trail (`admin.token.created`).

                   **Credential:** an [administrator session](#authentication) holding `adminTokens:write` (role `owner`, from a grant at scope `platform`); never the admin key, under either scope, nor a setup session. #{stepUp}
                   """
      params:
        properties: [
          key: "name"
          type: "string"
          description: """
                       1 to 64 of `A-Z a-z 0-9 . _ -` and space. Two live tokens may share a name.
                       """
        ,
          key: "permissions"
          type: "array of strings"
          description: """
                       Among `users:read` and `managedStorage:read`.
                       """
        ,
          key: "expiresInDays"
          type: "number"
          optional: true
          description: """
                       1 to this core's `admin.scriptTokens.maxTtlDays`. Defaults to the smaller of 90 and that cap.
                       """
        ,
          key: "holderUserId"
          type: "string"
          optional: true
          description: """
                       The account id of the token's holder, which must hold an active administrator grant now (a service identity, say an account granted `auditor` at `core:<id>`). Defaults to the caller.
                       """
        ]
      result:
        http: "201 Created"
        properties: [
          key: "token"
          type: "object"
          description: """
                       The token (see above).
                       """
        ,
          key: "secret"
          type: "string"
          description: """
                       `pryv-adm-` and 43 base64url characters, answered only here. Keep it in the script host's secret store.
                       """
        ]
      errors: [
        key: "invalid-parameters-format"
        http: "400"
        description: """
                     `name` or `expiresInDays` out of range (`data.maxTtlDays`), an unknown parameter, or a permission outside the list (`data.allowed` lists the permitted names).
                     """
      ,
        key: "invalid-operation"
        http: "400"
        description: """
                     `data.id`: `script-tokens-off` (this core does not set `admin.scriptTokens.accept: true`), `holder-without-role`, `holder-recently-revoked` (the holder's sessions were revoked under a minute ago: such a token would be refused, mint it a minute later) or `token-limit-reached`.
                     """
      ,
        key: "forbidden"
        http: "403"
        description: """
                     `data.stepUp: true`: the session's second factor is not recent enough. Recorded.
                     """
      ,
        key: "unknown-resource"
        http: "404"
        description: """
                     The credential does not hold `adminTokens:write` here.
                     """
      ]
    ,
      id: "admin-tokens-list"
      type: "method"
      title: "List script tokens"
      http: "GET /system/admin/tokens"
      description: """
                   Every token of the platform, with its state. A read: not recorded, it deletes nothing. `node bin/admin.js tokens list [--json]` does the same on a core's shell.

                   #{credential("adminTokens:read", true)} Roles `owner`, `operator` and `auditor` hold it.
                   """
      result:
        http: "200 OK"
        properties: [
          key: "tokens"
          type: "array of objects"
          description: """
                       Each token (see above) with `state`, the row's, the same on every core: `active`, `expired`, `revoked` or `holder-without-role` (no active grant, or the holder's sessions were revoked with `sessions revoke` after the mint while it keeps its role); and `here: { usable, reason, permissions }`: whether the core that answers takes it now, as its gate judges it, and with which permissions; `reason` is `core-policy` (this core takes no token), `revoked`, `expired`, `holder`, `ttl-cap` (its lifetime exceeds this core's cap) or `no-permission` (its holder's grants give none of its permissions here). To know where a token works, read the list on each core.
                       """
        ,
          key: "maxLiveTokens"
          type: "number"
          description: """
                       The platform's ceiling of live tokens (100).
                       """
        ]
    ,
      id: "admin-tokens-delete"
      type: "method"
      title: "Revoke a script token"
      http: "DELETE /system/admin/tokens/{tokenId}"
      description: """
                   Revokes a token on every core at its next use. Idempotent: a revoked token answers `200` as it is. The row is kept (the list shows it `revoked`); the revocation deletes the rows expired or revoked for more than 30 days. Recorded in the platform trail (`system.adminTokens.delete`) and in the holder's own trail (`admin.token.revoked`). `node bin/admin.js tokens revoke <tokenId>` does the same on a core's shell (recorded as `admin.cli.token.revoked`).

                   #{credential("adminTokens:write", true)} #{stepUp} Under `break-glass` the admin key keeps this route: the incident path never needs a sign-in.
                   """
      params:
        properties: [
          key: "tokenId"
          type: "string"
          http:
            text: "set in request path"
          description: """
                       The token id the list answers.
                       """
        ]
      result:
        http: "200 OK"
        properties: [
          key: "token"
          type: "object"
          description: """
                       The token (see above), with `revokedAt` and `revokedBy`.
                       """
        ]
      errors: [
        key: "unknown-resource"
        http: "404"
        description: """
                     No token under that id, or the credential does not hold `adminTokens:write` here.
                     """
      ,
        key: "invalid-operation"
        http: "400"
        description: """
                     `data.id: ambiguous-token-id`: the id names more than one token.
                     """
      ]
    ]
  ,
    id: "audit"
    title: "Administration audit"
    description: """
                 #{since92} Each core stores the records of the administration acts it serves in its platform trail. See [Administration audit trail](/customer-resources/admin-audit/).
                 """
    sections: [
      id: "audit-get"
      type: "method"
      title: "Read the platform trail"
      http: "GET /system/admin/audit"
      description: """
                   The records of this core's platform trail, most recent first. Each core answers for its own trail: read every core. Answered with `Cache-Control: no-store`.

                   From 2.0.0-rc.96 the reads are recorded in the trail itself, as `system.audit.read`: the first read of an administrator session (or of the admin key, or the setup session) with a given filter set (`methodId`, `subject`, `target`, `targetUsername`) in an hour on that core; paging and refreshing add nothing. The record holds who read and the filters, never the results nor a time range (the hour's window covers every range read with the same filters); an account named by a filter is recorded by its id when it is an account of this core (also as the record's `target`), any other `target` by its keyed hash (`targetHash`), a `targetUsername` by its keyed hash (`usernameHash`, `hashKeyId`). A refused read is not recorded. Before, the reads were not audited.

                   With a `subject` or `target` filter, at most 20 000 records are read to answer a page; when that stops the read before the page is full, the answer carries `scanLimitReached: true` and `scannedToTime`: continue with `toTime` set to that value and `skip: 0`, dropping by `id` the records already read (`toTime` is inclusive).

                   #{credential("audit:read", false)}
                   """
      params:
        properties: [
          key: "fromTime"
          type: "number"
          optional: true
          http:
            text: "query parameter"
          description: """
                       Only the records at or after this time, in seconds since the epoch.
                       """
        ,
          key: "toTime"
          type: "number"
          optional: true
          http:
            text: "query parameter"
          description: """
                       Only the records at or before this time, in seconds since the epoch.
                       """
        ,
          key: "methodId"
          type: "string"
          optional: true
          http:
            text: "query parameter"
          description: """
                       Only the records of this method id (for example `system.roles.set`).
                       """
        ,
          key: "subject"
          type: "string"
          optional: true
          http:
            text: "query parameter"
          description: """
                       Only the acts of this administrator's account id, or of `admin-key`, `setup` or `cli`.
                       """
        ,
          key: "target"
          type: "string"
          optional: true
          http:
            text: "query parameter"
          description: """
                       Only the acts that name this value as their object: an account id, a username hash, a namespace...
                       """
        ,
          key: "targetUsername"
          type: "string"
          optional: true
          http:
            text: "query parameter"
          description: """
                       From 2.0.0-rc.92: only the acts on the account of this username, matched by the keyed hash of the name (1 to 256 characters). The name is neither stored nor answered, and request logs leave it out (from 2.0.0-rc.93). From 2.0.0-rc.93 an administrator session also needs `users:read` on this core for it (a local policy may withhold it with `admin.localPolicy.requireLocalScope`): search by the account id with `target` otherwise.
                       """
        ,
          key: "limit"
          type: "number"
          optional: true
          http:
            text: "query parameter"
          description: """
                       Records per page, 1 to 1000. Defaults to 100.
                       """
        ,
          key: "skip"
          type: "number"
          optional: true
          http:
            text: "query parameter"
          description: """
                       Matching records to skip, 0 to 10000 (read further by narrowing `toTime`).
                       """
        ]
      result:
        http: "200 OK"
        properties: [
          key: "auditEvents"
          type: "array of objects"
          description: """
                       The records: audit events whose `content.record` holds `subject` (`via`, `userId`, `sessionId`, `role`, `scope`, `localGrant`), `target`, `diff` and `result`.
                       """
        ,
          key: "limit"
          type: "number"
          description: """
                       The page size used.
                       """
        ,
          key: "skip"
          type: "number"
          description: """
                       The records skipped.
                       """
        ,
          key: "hasMore"
          type: "boolean"
          description: """
                       Matching records may follow this page.
                       """
        ,
          key: "scanLimitReached"
          type: "boolean"
          optional: true
          description: """
                       `true` when the read stopped at the scan limit (see above).
                       """
        ,
          key: "scannedToTime"
          type: "number"
          optional: true
          description: """
                       With `scanLimitReached`: the time of the last record read.
                       """
        ]
      errors: [
        key: "invalid-parameters-format"
        http: "400"
        description: """
                     A malformed parameter, or another parameter.
                     """
      ,
        key: "forbidden"
        http: "403"
        description: """
                     From 2.0.0-rc.93: `targetUsername` from a session that does not hold `users:read` on this core (`data.permission: "users:read"`).
                     """
      ,
        key: "api-unavailable"
        http: "503"
        description: """
                     Audit is off on this core, or its audit storage does not keep the platform trail; with `targetUsername`, the core has no key to hash the name with.
                     """
      ]
    ]
  ,
    id: "platform-config"
    title: "Platform configuration"
    description: """
                 #{since92} The platform-wide settings held in the platform store: a stored value replaces the files' value on every core; deleting it gives each core its local value back. See [Platform configuration](/customer-resources/platform-configuration/). Answers carry `Cache-Control: no-store`. The writes are recorded in the platform trail with the values before and after; the reads are not audited.

                 Keys: `service.name`, `service.home`, `service.support`, `service.terms`, `service.eventTypes`, `service.assets.definitions` (from 2.0.0-rc.92); `oauth.clientRegistration.mode`, `oauth.clientRegistration.whoMayRegister`, `oauth.clientRegistration.levels.<nonValidated|publisherValidated|appValidated>.<consent|scopeTemplate|maxGrants>` (capability `oauthClients`), `portal.spaces`, `portal.modules.disabled`, `portal.modules.order` (from 2.0.0-rc.93); `managedStorage.userAccess.permissions` (capability `managedStorage`, from 2.0.0-rc.97); from 2.0.0-rc.100 the sign-in pages, allow-lists and the portal's address: `service.account`, `auth.passwordResetPageURL`, `auth.emailVerificationPageURL`, `access.defaultAuthUrl`, `access.trustedAuthUrls`, `access.returnOrigins`, `access.logoHosts`, `oauth.consentUrl`, `oauth.logoHosts` (capability `oauthClients`), `portal.site`, `portal.url`, `portal.cors.allowedOrigins`, `portal.customCapabilities` (all `appliesAt: live`; all but `portal.customCapabilities` `ownerOnly`, with a recent second factor); from 2.0.0-rc.101 the data policy, one key per setting: `versioning.forceKeepHistory`, `versioning.deletionMode`, `uploads.maxSizeMb`, `uploads.maxFiles`, `webhooks.minIntervalMs`, `webhooks.maxRetries`, `webhooks.maxPerAccess`, `webhooks.maxPerUser`, `webhooks.maxScopes`, `webhooks.requestTimeoutMs`, `accessTracking.isActive`, `user-account.delete`, `updates.ignoreProtectedFields`, `auth.usernameChangeLimit`, `account.maxEmails`, the `account.emailVerification.*` settings, `account.storageUsed.intervalHours`, the `account.autoDeletion.*` settings, `managedStorage.onUserDelete` and `managedStorage.retentionDays` (capability `managedStorage`), `accountErasure.ledger.retentionDays`. `ownerOnly` with a recent second factor: `versioning.*`, `accessTracking.isActive`, `user-account.delete`, `auth.usernameChangeLimit`, every `account.autoDeletion.*` key, `managedStorage.*`, `accountErasure.ledger.retentionDays`; a recent second factor only: `account.emailVerification.requireAtRegistration` and the limits of the unauthenticated mail paths (`registrationCodesPerIpPerHour`, `addressesPerAccountPerDay`, `resendCooldownMs`, `registrationCodeResendCooldownMs`, which the store cannot set to 0). `appliesAt: restart`: `uploads.*`, `accessTracking.isActive`, `account.storageUsed.intervalHours`, `account.autoDeletion.sweepIntervalMs`; the others `live`. See [Data policy](/customer-resources/platform-configuration/#data-policy-what-is-kept-uploads-webhooks-and-the-account-policy).

                 #{since103} The services settings, one key per setting: mail (`services.email.enabled`, the `services.email.send...` switches, `maxPerHour`, the `...Template` names, `templateLinkHosts`, `from.name`, `from.address`), Let's Encrypt (`letsEncrypt.enabled`, `staging`, `email`, `renewBeforeDays`), OAuth (capability `oauthClients`: `oauth.accessTokenTTL`, `refreshTokenTTL`, `refreshReuseGraceSeconds`, `refreshRetireGraceSeconds`, `idTokenTTL`, `developerTerms` as one value `{ url, version }`, `clientRegistration.limits.appsPerAccount`, `clientRegistration.limits.creationsPerDay`, `clientRegistration.audiences`, each `clientMetadataDocuments` setting but `client.scope` and `client.allowedAudiences`), cross-account messaging (`cmc.trustedPeers`, `cmc.allowedPeerHosts`, the `cmc.memberAccess` budgets and lifetimes, `allowNameOnly`), delegation (`delegation.maxPendingInvitesReceived`, `maxPendingInvitesSent`, `accountCreation.followRegistrationPolicy`, `accountCreation.maxPerDay`), shared secrets (`sharedSecrets.enabled`, `maxSizeBytes`, `maxTtl`) and setup (`setup.codeTtlHours`, `setup.registrationWhilePending`). `ownerOnly` with a recent second factor: the template names, `templateLinkHosts`, `from.*`, `letsEncrypt.enabled` and `staging`, `oauth.accessTokenTTL`, `refreshTokenTTL`, `clientRegistration.audiences`, every `clientMetadataDocuments` key, `cmc.trustedPeers`, `cmc.allowedPeerHosts`, `delegation.accountCreation.followRegistrationPolicy`, `sharedSecrets.enabled`, `setup.*`; a recent second factor only: the mail switches, `maxPerHour` (at least 1), `letsEncrypt.email`, `renewBeforeDays` (7 to 60), the other OAuth keys, `cmc.memberAccess.minTtl`, `maxTtl`, `allowNameOnly`, `delegation.accountCreation.maxPerDay`, `sharedSecrets.maxTtl`. `appliesAt: restart`: `services.email.from.*`, `cmc.memberAccess.defaultTtl`, `minTtl`, `maxTtl`, `allowNameOnly`; the others `live` (the master applies the Let's Encrypt keys at its next check of the store, without a restart). The files are a floor for `letsEncrypt.enabled`: a row `true` is not applied on a core without a usable `letsEncrypt.atRestKey`, a row `false` on a core whose files say `true` (`notApplied`). See [Services](/customer-resources/platform-configuration/#services-mail-certificates-oauth-messaging-delegation-shared-secrets-setup).

                 #{since104} The sign-in policy, 25 keys, every one `ownerOnly` with a recent second factor, `appliesAt: live`, shown in clear: `auth.passwordComplexityMinLength` (0 to 64), `auth.passwordComplexityMinCharCategories` (0 to 4), `auth.passwordPreventReuseHistoryLength` (0 to 50), `auth.passwordAgeMinDays` (0 to 365), `auth.passwordAgeMaxDays` (0, or 30 to 3650); `auth.passwordAttempts.freeFailures` (0 to 5), `.baseSeconds` (2 to 300), `.maxSeconds` (300 to 86400), `.windowSeconds` (900 to 86400), `.perIp.maxFailures` (3 to 30), `.perIp.windowSeconds` (900 to 86400); `auth.sessionMaxAge` (5 minutes to 365 days, ms), `auth.passwordResetRequestMaxAge` (5 minutes to 7 days, ms); `auth.trustedApps`; `admin.session.ttlMinutes` (5 to 1440), `admin.session.stepUpMinutes` (1 to 60), `admin.session.requireMfa` (`true` only); `services.mfa.active`, `services.mfa.methods.totp.active` (`true` only), `services.mfa.allowLoginWhenMethodInactive` (`false` only), `services.mfa.attempts.perSession` (1 to 5), `.perAccountWindowSeconds` (900 to 86400), `.backoff.freeFailures` (0 to 3), `.backoff.baseSeconds` (2 to 300), `.backoff.maxSeconds` (300 to 86400). **A core's own minimum:** every key but `auth.trustedApps` has an order (`floor` in the entry); a row laxer than the value this core's operator set (any layer but the store and the shipped defaults) is not applied here (`notApplied`, `clampedBy`), and a write is never refused for it. A row cannot hold a limiter laxer than the shipped default, the second factor off, an expiry within 30 days, nor a trusted-apps entry trusting every origin or near any (`*.com`, `*.co.uk`, `*.github.io`, ...). `auth.trustedApps` replaces each core's list whole (a core that keeps its own pins it); its line stays in each core's files. See [Sign-in policy and a core's own minimum](/customer-resources/platform-configuration/#sign-in-policy-and-a-cores-own-minimum).

                 #{since106} `hostings`, the regions > zones > hostings hierarchy that [Get hostings](/reference-system/#get-hostings) lists and that the `region:`, `zone:` and `hosting:` scopes of administrator grants and the regions of OAuth clients and publishers are matched against: one row, `ownerOnly` with a recent second factor, `appliesAt: live`. The stored value **replaces** the files' whole `hostings` value on every core, it is never merged with it (a region the row leaves out is gone); removing the row gives each core its files' value back. Value: `{ regions: { <region>: { name?, localizedName?, zones: { <zone>: { name?, localizedName?, hostings: { <hosting>: { name?, description?, localizedDescription?, url? } } } } } } }`, 1 to 32 regions, 0 to 32 zones and hostings per node, keys of 1 to 64 of `A-Z a-z 0-9 . _ -` starting with a letter or a digit, texts of 1 to 200 characters, localized texts by language code (at most 20); `available` and `availableCore` are accepted and ignored. A zone key listed in two regions, or a hosting key in two zones, is refused with the schema errors (`400 invalid-parameters-format`, `data.errors`). **In-use guard:** a write (also with `validateOnly`), the removal of the row or a seed that would leave a core's hosting (`core.hosting`, `default` when unset) or an active administrator grant's scope out of the hierarchy answers `409 platform-config-in-use`; OAuth clients and publishers restricted to a region the new hierarchy drops are not refused, the answer's `warnings` counts them. `core.hosting` stays each core's own setting (in its files, or #{since107} a per-core row of that core). See [The hostings hierarchy](/customer-resources/platform-configuration/#the-hostings-hierarchy).

                 #{since107} **Values of one core:** the per-core keys (`core.hosting`, the limits, processes, DNS server and caches of a core) are not platform keys: they are held as rows of one core, through [Per-core configuration](#per-core-configuration), and a write of one here answers `404 unknown-resource`. `services.email.from.name` and `services.email.from.address` accept both a platform row and a row of one core (`perCore: true` in the list).

                 #{since108} **Keys read before the store answers** (`early: true` in the list): `integrity.isActive.events`, `integrity.isActive.attachments` [restart] and `integrity.isActive.accesses` [host-restart], `true` only (turning a check off stays a file line), `ownerOnly` with a recent second factor. Each process of a core reads them when it starts, before the platform store answers: a row applies through that core's [boot cache](/customer-resources/platform-configuration/#the-boot-cache), at the next start of the processes that read it; a core without a boot cache (`platform.configStore.cacheFile: false`) lists the row as `notApplied`. **Account limits**, a recent second factor, `appliesAt: live`: `limits.account.maxEvents` (0 to 1000000000), `limits.account.maxAttachmentBytes` (0 to 10^15), `limits.account.maxAccesses` (0 to 10000000; 0 is off, as shipped), `limits.fields.maxClientDataBytes` (1024 to 100000000), `limits.fields.maxDescriptionBytes` (256 to 100000000), `limits.accesses.maxPermissions` (10 to 100000), `limits.events.maxAttachments` (1 to 10000), `limits.events.maxContentBytes` (1024 to 10^10); a quota of events or attachment bytes is not applied on a core whose data store cannot count it, or that runs a data store of its own (`notApplied`). **Values the boot requires** (`service.name`, `service.home`, `service.support`, `service.terms`, `service.eventTypes`, `auth.trustedApps`, `auth.passwordResetPageURL`, `auth.emailVerificationPageURL`): removing the row of one answers `409 core-config-boot-required` unless `force=true` (see [Delete a platform configuration key](#delete-a-platform-configuration-key)).

                 #{since108} **Hosted sites and adapter routes**, `ownerOnly` with a recent second factor, `appliesAt: restart`: `hostedSites` (`{ <name>: { proxy, headers?, frameAncestors?, hsts?, forwardQuery? } }`, 1 to 20 proxied sites to a public `https://` host, no `static`; `headers` limited to `cache-control`, `content-security-policy`, `cross-origin-embedder-policy`, `cross-origin-opener-policy`, `cross-origin-resource-policy`, `permissions-policy`, `x-robots-tag`; `frameAncestors` `'self'`, `'none'` alone or `https://` origins without wildcard; `hsts` `auto` or `always`) and `adapterRoutes` (`{ <name>: { paths } }`, 1 to 50 routes; `upstream`, `maxBodyBytes` and `idleTimeoutMs` stay in each core's files). Each row merges by name with each core's files and only adds: a core whose files hold a site of one of the row's names does not apply the `hostedSites` row (`notApplied`; a write through it answers `400 platform-config-cross-check`), a route without an upstream in a core's files is not served there, and an `adapterRoutes` row none of whose routes has one there is not applied there. A site name already held by an account, a core id, a name a core answers itself or a DNS record answers `409 hosted-site-name-in-use`. A row site a core's boot checks refuse is left out there, never stopping the boot. See [Hosted sites and adapter routes](/customer-resources/platform-configuration/#hosted-sites-and-adapter-routes).

                 #{since109} **The second factor by SMS**, `ownerOnly` with a recent second factor, `appliesAt: live`: `services.mfa.defaultMethod` (`totp`, `sms`), `services.mfa.methods.sms.active`, `.mode` (`single`, `challenge-verify`), `.contentKeys` (up to 20 names), `.codeLength` (6 to 10, higher is stricter), `.codeTtlSeconds` (30 to 3600, lower is stricter), `.sendLimits.minIntervalSeconds` (1 to 3600, higher is stricter), `.sendLimits.perUserPerHour` (1 to 1000), `.perCorePerHour` (1 to 1000000), `.perDestinationPerDay` (1 to 1000) (lower is stricter; 0, off, stays a line of the files); a core's own stricter value stays for those with an order (`floor`, `clampedBy`), the others replace the files' value. Checked as at boot (`400 platform-config-cross-check`). And the **secret** `services.mfa.methods.sms.endpoints` (`{ single }` or `{ challenge, verify }`, per endpoint `url` (`https://`, or `http://` to `localhost`, `127.0.0.1` or `[::1]`, without credentials), `method` (`POST`, `GET`), `body` (a text), `headers` (up to 30), and `verify.success`), which replaces the files' endpoints whole and accepts a row of one core too (`perCore: true`). The legacy `services.mfa.sms.*` and `services.mfa.mode` stay in the files. See [Second factor by SMS](/customer-resources/platform-configuration/#second-factor-by-sms).

                 #{since109} **Secrets** (`secret: true` in the list): stored **sealed** (AES-256-GCM, the row named in the authenticated data, padded), never answered by any route: the views give a fingerprint instead (see the list below). A secret of the whole platform is sealed under a key derived from `auth.keyRoot` (written only while `auth.keyRoot` is set on the core written through, else `409 platform-config-key-root-unset`); a row of one core under that core's `core.secretsKey`. Writes and removals are owner only (`config:security`, `coreConfig:security` for a row of one core) with a recent second factor; a core with `platform.configStore.secrets: false` applies none, caches none and refuses those written through it (`403 platform-config-secrets-off`). The history keeps fingerprints and never reverts a secret; the seed never copies one (skipped with the reason; `bin/platform-config.js seed --with-secrets` on the core's shell does). Writing the same value again seals it again (new revision, same fingerprint): it repairs a row reported `secret-key` or `secret-damaged`. The platform trail records `secret: true` and `before` / `after` as `{ set, fingerprint }`, never a value. See [Secrets in the platform store](/customer-resources/platform-configuration/#secrets-in-the-platform-store).

                 #{since111} **OpenID Connect signing keys and the OAuth extension's options**, platform secrets of capability `oauthClients`, owner only with a recent second factor: `oauth.signingKeys` (`appliesAt: live`: read at each use, it replaces the list of the files on every core that applies it; the first stored key turns OpenID Connect on there) is written only through the acts of [OpenID Connect signing keys](#openid-connect-signing-keys): a `PUT` of it answers `409 oauth-signing-keys-use-acts` (its `validateOnly` dry run still answers, with a warning), its `DELETE` stays. `oauth.extensionOptions` (`appliesAt: restart`, read early through the [boot cache](/customer-resources/platform-configuration/#the-boot-cache): plain JSON, at most 16 KiB and 8 levels deep, no member named `__proto__`, `constructor` or `prototype` nor holding `:`) replaces the files' options whole at the next start of the workers. A core that keeps its own value pins the key (`platform.configStore.localOnly`). See [OpenID Connect signing keys](/customer-resources/platform-configuration/#openid-connect-signing-keys-one-set-per-platform).

                 **Never in the store**, by decision: `audit.*`, `accountErasure.ledger.enabled`, `webhooks.allowedPrivateHosts`, `integrity.*` (#{since108} except `integrity.isActive.*`, above) and `storages.contentIndexes`; from 2.0.0-rc.103 also the mail transport and its credentials (`services.email.method`, `url`, `key`, `smtp.*`, `mergeLanguage`; #{since109} `smtp.host`, `smtp.port`, `smtp.secure`, `smtp.auth`, `url` and `key` take a [row of one core](#per-core-configuration), never a platform row), `services.email.defaultLang`, `templatesRootDir`, `letsEncrypt.atRestKey`, `certRenewer`, `tlsDir`, `onRotateScript`, `directoryUrl`, `oauth.issuer`, `perUserIssuer`, `refreshTokenAbsoluteTTL`, `dpop.*`, `clientRevokeCheckSeconds`, `extensionHookTimeoutMs`, `grantTypesSupported`, `audienceBoundSessions`, `stateKey`, `signingKeys` and `extensionOptions` until 2.0.0-rc.110 (#{since111} both are platform secrets, above), `cmc.allowedPrivateHosts`, `cmc.retryLoop.*`, `cmc.memberAccess.maxInFlightPerMembership`, `sweepIntervalMs`, `delegation.active`, `setup.codeHash`, `setup.printCode`. #{since109} Whatever the key, never: what opens or reaches the store (`storages.engines.rqlite.auth.*`, `.tls.*`, `platform.piiHmacKey`), the database and object-store credentials, `auth.keyRoot`, `auth.adminAccessKey`, `core.secretsKey`, the at-rest and ledger keys, `cluster.peerKey`, `auth.filesReadTokenSecret`, `oauth.stateKey`, `sso.stateKey`, and the settings that run code or name a path. A write answers `404 unknown-resource`, and a row of them put straight into the store is not loaded. See [What stays in the files](/customer-resources/platform-configuration/#what-stays-in-the-files-and-why) and [Services settings that stay in the files](/customer-resources/platform-configuration/#services-settings-that-stay-in-the-files).

                 **Only lengthens** (#{since101}): a write that lowers the row in force of `accountErasure.ledger.retentionDays` (0 is forever, so 0 to a number of days is a lowering), or deletes it, answers `409 platform-config-lengthen-only`; only `bin/platform-config.js --shorten-ledger-retention`, from a core's shell, lowers or removes it, recorded in that core's platform trail. See [The erasure ledger's retention only lengthens](/customer-resources/platform-configuration/#the-erasure-ledgers-retention-only-lengthens).

                 **Lockout guard** (from open-pryv.io 2.0.0-rc.100): a write (also with `validateOnly`) or a deletion of `portal.site`, `portal.url` or `portal.cors.allowedOrigins` after which the core that answers would no longer accept the request's own `Origin` is refused, `409 would-lock-out`. Not for the admin key, a request without `Origin`, nor a page of the core's own origin. It speaks for the core that answers: another core accepts by its own files and rows. #{since104} Two more cases, also at the seed: a value of `auth.trustedApps` that no longer trusts the portal (`pryv-platform-portal`) from the request's origin (an administrator or setup session; the removal is checked against this core's own files), and a write of `admin.session.requireMfa` or `services.mfa.active` by an administrator session whose sign-in did not pass a second factor (except `services.mfa.active: true` through the session's home core where the second factor is off). They keep administrators from locking themselves out; the owner permission, the second factor, the audit and the history are the controls.

                 **When a change applies** (`appliesAt`): `live`, at once; `restart`, read by the workers when they start ([Restart a core's workers](#restart-a-cores-workers) applies it, from 2.0.0-rc.99); `host-restart` (from 2.0.0-rc.99), read by the master process when it starts: restart the service on the host. No key of 2.0.0-rc.99 is `host-restart`. From 2.0.0-rc.99 the master process loads the platform store's values too, right after it reaches the store.

                 From 2.0.0-rc.99: a key marked `ownerOnly` also needs `config:security` from a grant at scope `platform` (role `owner`; no key of 2.0.0-rc.99 is marked, the keys of 2.0.0-rc.100 above are); a write of the value the row already holds changes nothing (same revision, no history entry, no restart asked); the last 100 changes are kept ([List the platform configuration history](#list-the-platform-configuration-history)).

                 From 2.0.0-rc.93: a write of a key of another capability than `config` also needs that capability's `:write` permission from a grant at scope `platform` (`oauthClients:write`: in practice an owner); a key this core pins to its own files (`platform.configStore.localOnly`) is not written through this core; `ifRev` makes a write conditional on the platform revision.
                 """
    sections: [
      id: "platform-config-list"
      type: "method"
      title: "List the platform configuration"
      http: "GET /system/admin/platform-config"
      description: """
                   Every key the platform store may hold in this release, with its value and where it comes from.

                   #{credential("config:read", false)}
                   """
      result:
        http: "200 OK"
        properties: [
          key: "rev"
          type: "number"
          description: """
                       The revision of the platform configuration, bumped by every change.
                       """
        ,
          key: "entries"
          type: "array of objects"
          description: """
                       Per key, sorted: `key`, `effective` (what this core reads), `source` (`platform-db` or `local`), `appliesAt` (`live`, `restart`, or from 2.0.0-rc.99 `host-restart`), `sensitive`, `stepUp`, `capability`, `ownerOnly` (from 2.0.0-rc.99: a write also needs `config:security`), `locked` (this core's lockdown refuses its writes), `pinnedLocal` (from 2.0.0-rc.93: this core takes the key from its own files); with a stored value also `value`, `updatedAt`, `updatedBy` (`{ kind: session | admin-key | setup | cli, userId?, coreId }`) and either `localOverride` (`{ value }`, this core's own value the store hides) or, from 2.0.0-rc.93, `notApplied` (why this core does not apply the stored value: it ignores the store, pins the key, or the key's local check refuses it, as `oauth.clientRegistration.mode: delegated` on a core without an OAuth extension; from 2.0.0-rc.100 also a `portal.site` this core does not list in `hostedSites`, `portal.site` and `portal.url` both set, `oauth.consentUrl` without this core's `oauth.stateKey`, and any value the startup checks of the key's area refuse; `source` is then `local`).

                       #{since104} For a sign-in policy key: `floor` (`{ stricter: 'higher' | 'lower' | true | false, zeroIsOff? }`: which value is stricter; `zeroIsOff: true` where 0 is the laxest), `localFloor` (`{ value }`: the value this core's operator set, whether or not a row exists; absent when only the shipped default applies), and `clampedBy` (`{ local }`, beside `notApplied`) when the stored value is not applied here because this core's own value is stricter.

                       #{since107} For a key that also accepts a row of one core: `perCore: true`, and `coreOverride` (`{ value }`) when the row of the core answering hides the platform row there (`effective` is then that value). See [Per-core configuration](#per-core-configuration).

                       #{since108} `early` (boolean): the key is read when each process of a core starts, before the platform store answers; its row reaches the processes through the core's [boot cache](/customer-resources/platform-configuration/#the-boot-cache), at their next start (`notApplied` on a core without a boot cache).

                       #{secretView} For `services.mfa.methods.sms.endpoints`, `coreOverride` is `{ set, fingerprint }` of this core's row.
                       """
        ,
          key: "coresBehind"
          type: "array of objects"
          description: """
                       `[{ coreId, rev }]`: the cores whose last reporting process has not loaded the latest revision (`rev`: the revision it loaded, or `null`). A core that ignores the store or pins a key records its revision too: it is not listed although it does not apply that key (its own list route tells).
                       """
        ,
          key: "restartPending"
          type: "array of strings"
          description: """
                       #{since99} The ids of the cores whose workers started before the last change of a key with `appliesAt: restart`: [restart their workers](#restart-a-cores-workers). A core that recorded no start revision (an earlier release, or a start while the platform store did not answer) is listed once such a change exists. #{since107} A change of a core's own rows counts for that core. #{since108} A core started on its boot cache while the store did not answer records the cache's revision (0 when entries of the cache were left out).
                       """
        ,
          key: "hostRestartPending"
          type: "array of strings"
          description: """
                       #{since99} The ids of the cores whose master process started before the last change of a key with `appliesAt: host-restart`: restart the service on those hosts. #{since107} A change of a core's own rows counts for that core. #{since108} A core is also listed when a key read before the store answers (`early`) changed while it was down (its master logs `[platform-config-early]`): restart the service once more.
                       """
        ,
          key: "configStore"
          type: "object"
          description: """
                       From 2.0.0-rc.93: this core's own switch (`platform.configStore` in its files): `ignore` (`true`: it applies no stored value) and `localOnly` (the keys or key prefixes it takes from its files); from 2.0.0-rc.109 also `secrets` (`false`: this core applies, caches and writes no secret from the store).
                       """
        ]
    ,
      id: "platform-config-history"
      type: "method"
      title: "List the platform configuration history"
      http: "GET /system/admin/platform-config/history"
      description: """
                   #{since99} The last 100 changes of the platform configuration, newest first. Takes no parameter. Not audited.

                   **Reverting a change** has no route of its own: write the `before` value back with [Set a platform configuration key](#set-a-platform-configuration-key), or [delete the key](#delete-a-platform-configuration-key) when `before` is `null`, with the same permissions, step-up and checks as any write (send `ifRev` so that a change made meanwhile is not overwritten). `node bin/platform-config.js revert <rev>` reverts every key of one change from a core's shell.

                   #{credential("config:read", false)}
                   """
      result:
        http: "200 OK"
        properties: [
          key: "entries"
          type: "array of objects"
          description: """
                       One entry per change: `rev` (the revision the change made), `at` (milliseconds since the epoch), `updatedBy` (`{ kind: session | admin-key | setup | cli, userId?, coreId }`) and `changes`, one item per key changed (several for one `seed` of the shell tool): `{ key, before, after, revertible, notRevertible? }`.

                       `before` and `after` are `{ value }`, `{ set: true, fingerprint? }` for a sensitive key and for a key this release does not know (the value is not kept), or `null` when no value was stored. `revertible` is `false` with the reason in `notRevertible`: a sensitive value, a key this release does not know, or a key changed again since. #{since109} A secret is a sensitive value: `{ set: true, fingerprint }`, never revertible.
                       """
        ]
    ,
      id: "platform-config-get"
      type: "method"
      title: "Get a platform configuration key"
      http: "GET /system/admin/platform-config/{key}"
      description: """
                   #{credential("config:read", false)}
                   """
      params:
        properties: [
          key: "key"
          type: "string"
          http:
            text: "set in request path"
          description: """
                       The dotted key, for example `service.name`.
                       """
        ]
      result:
        http: "200 OK"
        properties: [
          key: "entry"
          type: "object"
          description: """
                       As an item of `entries` above.
                       """
        ]
      errors: [
        key: "unknown-resource"
        http: "404"
        description: """
                     Not a key the platform store may hold.
                     """
      ]
    ,
      id: "platform-config-set"
      type: "method"
      title: "Set a platform configuration key"
      http: "PUT /system/admin/platform-config/{key}"
      description: """
                   Writes the value for every core. The core that served the call reads it at once, the others within `platform.configPollSeconds` (15); a key with `appliesAt: restart` is read again when each core's workers start ([Restart a core's workers](#restart-a-cores-workers), from 2.0.0-rc.99).

                   **Checking a value without writing it** (from 2.0.0-rc.99): with `validateOnly: true` in the body, every check of the write runs (schema, permissions, lockdown, pin, `ifRev`, and the startup checks of the key's area with the value applied), nothing is written and no second factor is asked; the call is not recorded in the trail. **Send it in the body.** `?validateOnly=true` in the query works too (and wins over the body), but a core of an earlier release ignores an unknown query parameter and writes the value, while it refuses an unknown body parameter (`400 invalid-parameters-format`).

                   #{credential("config:write", false)} For a key with `stepUp: true` (`service.eventTypes`, `service.assets.definitions`, every `oauth.clientRegistration.*` key, every `ownerOnly` key, and from 2.0.0-rc.101 `account.emailVerification.requireAtRegistration` and the limits of the unauthenticated mail paths; from 2.0.0-rc.103 every OAuth key, the mail switches and `maxPerHour`, `letsEncrypt.email` and `renewBeforeDays`, `cmc.memberAccess.minTtl`, `maxTtl` and `allowNameOnly`, `delegation.accountCreation.maxPerDay` and `sharedSecrets.maxTtl`), a session needs a recent second factor ([step-up](#step-up)). A key of capability `oauthClients` also needs `oauthClients:write` from a grant at scope `platform`, and, from 2.0.0-rc.99, a key marked `ownerOnly` also needs `config:security`.

                   #{since109} **A secret key** (`services.mfa.methods.sms.endpoints`): the value is checked on its clear form (schema, the key's checks), then sealed under a key derived from `auth.keyRoot` and written; it is never answered. The answer adds `secret: true`, `set`, `fingerprint`, `updatedAt` and `updatedBy`, and its `entry` is the secret view (see [List the platform configuration](#list-the-platform-configuration)). The same value written again is sealed again (new revision, same fingerprint; the audit record says `changed: false`). Prefer the portal or `bin/platform-config.js set --secret` (the value from stdin) to a command line that keeps the value in a shell history.

                   #{platformGuard}
                   """
      params:
        properties: [
          key: "key"
          type: "string"
          http:
            text: "set in request path"
          description: """
                       The dotted key.
                       """
        ,
          key: "value"
          type: "any type"
          description: """
                       The value, checked against the key's schema.
                       """
        ,
          key: "ifRev"
          type: "number"
          optional: true
          description: """
                       From 2.0.0-rc.93: write only while the platform revision is this one (the `rev` read before), else `409 platform-config-rev-moved`.
                       """
        ,
          key: "validateOnly"
          type: "boolean"
          optional: true
          description: """
                       #{since99} `true`: run every check and write nothing (see above).
                       """
        ,
          key: "clearSecrets"
          type: "boolean"
          optional: true
          description: """
                       #{since110} `true`: for a destination key, remove in the same call the stored credentials bound to it (the platform row and this core's row) that the change would leave sealed for another destination (else `409 platform-config-secret-bound`). `true` or `false` only (default `false`).
                       """
        ,
          key: "force"
          type: "boolean"
          optional: true
          description: """
                       #{since111} `true`: write a secret key of the whole platform although a change of the key root is declared (else `409 platform-config-key-root-change-declared`); recorded in the platform trail (`force`, `keyRootChangeDeclared`). Default `false`.
                       """
        ]
      result:
        http: "200 OK"
        properties: [
          key: "entry"
          type: "object"
          description: """
                       The key after the write. Absent with `validateOnly: true`.
                       """
        ,
          key: "appliesAt"
          type: "string"
          description: """
                       `live`, `restart`, or from 2.0.0-rc.99 `host-restart`.
                       """
        ,
          key: "rev"
          type: "number"
          description: """
                       The new revision (from 2.0.0-rc.99, unchanged when the row already held the value). Absent with `validateOnly: true`.
                       """
        ,
          key: "valid"
          type: "boolean"
          optional: true
          description: """
                       With `validateOnly: true` only: `true`. The answer is `{ valid, key, appliesAt, stepUp }`, where `stepUp` says whether the write itself will need a recent second factor.
                       """
        ,
          key: "wouldApplyHere"
          type: "boolean"
          optional: true
          description: """
                       #{since104} With `validateOnly: true` only: whether this core would apply the value. When `false`, the answer also carries `notApplied` (why) and, when this core's own value is stricter (a sign-in policy key), `clampedBy` (`{ local }`). A write is never refused because the core written through holds a stricter value: the value is for the other cores, and the written `entry` shows `clampedBy` for this core.
                       """
        ,
          key: "warnings"
          type: "array of strings"
          optional: true
          description: """
                       #{since104} Non-blocking warnings, with or without `validateOnly`: for `auth.trustedApps`, the sign-in pages of this core (`service.account`, `access.defaultAuthUrl`, `auth.passwordResetPageURL`) whose origin no entry trusts, and one per wildcard entry accepted ("the entry of `<appId>` trusts every host under `<domain>`"); for `services.mfa.active: true` written by a session without a second factor (the exception of `would-lock-out` below), a reminder to enrol one before the next sign-in. #{since106} For `hostings`: how many OAuth clients and publishers are restricted to a region the new hierarchy drops (no core of that region serves such a client any more, and only a reviewer at scope `platform` reaches them: change their regions).
                       """
        ,
          key: "secret"
          type: "boolean"
          optional: true
          description: """
                       #{since109} `true` for a secret key (also with `validateOnly`). After a write the answer then also carries `key`, `set` (`true`), `fingerprint`, `updatedAt` and `updatedBy`; never the value.
                       """
        ,
          key: "clearedSecrets"
          type: "array of strings"
          optional: true
          description: """
                       #{since110} The credentials `clearSecrets` removed. With `validateOnly: true`, `wouldClearSecrets` instead.
                       """
        ,
          key: "notClearedSecrets"
          type: "array of strings"
          optional: true
          description: """
                       #{since110} The credentials `clearSecrets` failed to remove: their rows stay, not applied where the destination moved (`secret-destination`). Remove them again.
                       """
        ,
          key: "leftSecrets"
          type: "array of objects"
          optional: true
          description: """
                       #{since110} `[{ coreId, key }]`: the rows of other cores bound to the destination, never removed by this call (also with `validateOnly`, and in the `data` of the 409). Remove them through each core if they should go.
                       """
        ]
      errors: [
        key: "invalid-parameters-format"
        http: "400"
        description: """
                     The body is not `{ "value": ... }` (with an optional `ifRev` and, from 2.0.0-rc.99, `validateOnly`), or the value does not match the key's schema (`data.errors`; from 2.0.0-rc.106 also a `hostings` value listing a zone key in two regions or a hosting key in two zones). #{since108} A value the key's own check refuses (the trusted proxies, the trusted applications, the hostings hierarchy, the hosted sites and adapter routes) gives its reason in the message, `The value of "<key>" is refused: <reason>.`; a schema refusal keeps `The value of "<key>" does not match its schema.` #{since109} For a secret key, never the value nor the validator's errors: `data: { key, secret: true, paths }`, the places refused (cut at the first name the schema does not declare), and the message says the value is not quoted.
                     """
      ,
        key: "platform-config-cross-check"
        http: "400"
        description: """
                     #{since99} The startup checks of the key's area refuse this core's configuration with the value applied (`data.key`, `data.problems`: the list of reasons). Only the problems the value adds count. Nothing is written. #{since108} Also a `hostedSites` value naming a site that this core's files define (static or proxy): a row only adds sites; change that site in the files, or give the row's site another name.
                     """
      ,
        key: "forbidden"
        http: "403"
        description: """
                     A session without a recent second factor (`data.stepUp: true`), or, from 2.0.0-rc.93, without the key's capability permission from a grant at scope `platform` (`data.permission`, for example `oauthClients:write`); from 2.0.0-rc.99, also without `config:security` for a key marked `ownerOnly`.
                     """
      ,
        key: "admin-lockdown-key"
        http: "403"
        description: """
                     This core's lockdown makes the key read-only (`admin-lockdown-capability` when its capability is locked).
                     """
      ,
        key: "platform-config-pinned"
        http: "403"
        description: """
                     From 2.0.0-rc.93: this core takes the key from its own files (`platform.configStore.localOnly`, `data.key`): write it through another core.
                     """
      ,
        key: "platform-config-secrets-off"
        http: "403"
        description: """
                     #{since109} A secret key written through a core whose files say `platform.configStore.secrets: false` (`data.key`): write it through another core, or set it in this core's files.
                     """
      ,
        key: "unknown-resource"
        http: "404"
        description: """
                     Not a key the platform store may hold (also the keys that stay in the files by decision: `audit.*`, `accountErasure.ledger.enabled`, `webhooks.allowedPrivateHosts`, `integrity.*`, `storages.contentIndexes`; from 2.0.0-rc.103 the services keys that stay in the files, such as the mail transport, `letsEncrypt.atRestKey` and `certRenewer`, `oauth.issuer`, `cmc.allowedPrivateHosts`, `delegation.active`: see [Services settings that stay in the files](/customer-resources/platform-configuration/#services-settings-that-stay-in-the-files)).
                     """
      ,
        key: "platform-config-rev-moved"
        http: "409"
        description: """
                     From 2.0.0-rc.93: the platform revision is no longer `ifRev` (`data.rev`, the current one): read again, then repeat.
                     """
      ,
        key: "would-lock-out"
        http: "409"
        description: """
                     #{since100} A write of `portal.site`, `portal.url` or `portal.cors.allowedOrigins` (also with `validateOnly`) after which this core would no longer accept the request's own `Origin` (`data: { key, origin }`): first add the origin to `portal.cors.allowedOrigins`, or open the portal from an address that stays accepted, then repeat. Nothing is written.

                     #{since104} Also (with `validateOnly` too): a value of `auth.trustedApps` that no longer trusts the portal from the request's origin, written by an administrator or setup session (`data: { key, origin, appId: 'pryv-platform-portal' }`): keep an entry for it; a write of `admin.session.requireMfa` or `services.mfa.active` by an administrator session whose sign-in did not pass a second factor (`data: { key, secondFactor: false }`), whatever this core requires: sign in again with the second factor, then repeat. Exception: `services.mfa.active: true` written through the session's home core while the second factor is off there is accepted, with a `warnings` entry. Not for the admin key.
                     """
      ,
        key: "platform-config-lengthen-only"
        http: "409"
        description: """
                     #{since101} A write that would lower the row in force of `accountErasure.ledger.retentionDays` (also with `validateOnly`; from 0, forever, any number of days is a lowering), `data: { key, current }` with the row's value. Nothing is written, and no parameter of the API lifts it. To shorten the retention: from a core's shell, `node bin/platform-config.js set accountErasure.ledger.retentionDays <days> --shorten-ledger-retention` (recorded in that core's platform trail), or in each core's files with the key pinned there (`platform.configStore.localOnly`) while a longer row is in the store.
                     """
      ,
        key: "platform-config-in-use"
        http: "409"
        description: """
                     #{since106} A `hostings` value (also with `validateOnly`) that would leave a core's hosting (`core.hosting`, `default` when unset) or an active administrator grant's scope (`region:`, `zone:`, `hosting:`) out of the hierarchy: `data: { key, cores: [{ id, hosting }], coresTotal, grants: [{ userId, role, scope }], grantsTotal }` (20 cores and 20 grants at most, the totals apart). Nothing is written. The first row (none in the store yet) must list every core's hosting, `default` included, whatever the files of the core that serves the call say; a later write is judged on the hierarchy that core reads, so a core already outside it does not block other changes. Keep them in the hierarchy, or first change the cores' `core.hosting` (and restart them) and the grants. No parameter of the API lifts it; from a core's shell, `bin/platform-config.js --allow-orphans` does, recorded in that core's platform trail.
                     """
      ,
        key: "hosted-site-name-in-use"
        http: "409"
        description: """
                     #{since108} A `hostedSites` value (also with `validateOnly`) naming a site whose name the platform already uses: `data: { key, names: [{ name, heldBy }] }`, `heldBy` one of `account` (an account or one of its aliases), `core` (a core id), `dns-name` (a name a core answers itself, such as a `dns.staticEntries` name or its OAuth issuer label, or a DNS record of the platform store). Nothing is written. Pick another site name, or rename the account first. `bin/platform-config.js set` and `import` refuse it too; their `--force` writes it anyway (a core's boot then leaves such a site out).
                     """
      ,
        key: "platform-config-key-root-unset"
        http: "409"
        description: """
                     #{since109} A secret key written through a core without `auth.keyRoot` (`data.key`): a secret of the whole platform is sealed under a key derived from the key root, never from the admin key, which is also sent as a credential. Set `auth.keyRoot` on every core (on an existing platform, to the current value of `auth.adminAccessKey`), restart, then repeat. Nothing is written.
                     """
      ,
        key: "platform-config-secret-bound"
        http: "409"
        description: """
                     #{since110} A destination key (also with `validateOnly`) whose new value would change where a stored credential is sent (`data: { key, secrets }`, the credentials bound to it, and `leftSecrets` when other cores hold rows of them). Nothing is written. Repeat with `clearSecrets: true`, then set the credential for the new destination.
                     """
      ,
        key: "platform-config-key-root-change-declared"
        http: "409"
        description: """
                     #{since111} A secret key of the whole platform written (also with `validateOnly`) while a change of the key root is declared (`data.key`): the cores still under the other root could not open it until switched. Repeat with `force: true` to write it anyway (recorded), or after `bin/keys.js change-root finish`. The rows of a core are not affected.
                     """
      ,
        key: "oauth-signing-keys-use-acts"
        http: "409"
        description: """
                     #{since111} A write of `oauth.signingKeys` (`data.key`, `data.acts`: the paths of the three acts): the signing keys are generated and rotated by the core, through [OpenID Connect signing keys](#openid-connect-signing-keys); no route takes a private key. Checked after the lockdown, permission and pin refusals; nothing is written. With `validateOnly` the dry run answers, with a warning that the write is refused.
                     """
      ]
    ,
      id: "platform-config-delete"
      type: "method"
      title: "Delete a platform configuration key"
      http: "DELETE /system/admin/platform-config/{key}"
      description: """
                   Removes the stored value: each core reads its configuration files again. A key this release does not know (a row left by a newer release) can be deleted too, and is treated as needing a second factor and, from 2.0.0-rc.99, `config:security` (a later release may mark it owner-only). A key this core pins can be removed through it (from 2.0.0-rc.93): it gives no added power, and the pin still protects what this core reads; the other cores then read their own files, which may be laxer than the removed value.

                   #{since108} **A value the boot requires** (`service.name`, `service.home`, `service.support`, `service.terms`, `service.eventTypes`, `auth.trustedApps`, `auth.passwordResetPageURL`, `auth.emailVerificationPageURL`): removing its row answers `409 core-config-boot-required` unless `force=true`. The cores whose files lack the line lose the value at once, and their sign-ins, password resets or service information may break. Removing such a key that has no row is not refused. The check comes after the lockdown, the permissions and the lengthen-only rule, before the second factor. A removal asked with `force=true` (any key, whether or not the check would have refused it) has `force: true` in its platform-trail record, beside `key`, `before`, `after` and `changed`; a removal not forced has no such field.

                   #{since109} Removing a secret's row is answered and recorded without any value (`before` as `{ set, fingerprint }`); each core then uses its files' value again.

                   #{since110} Removing the row of a destination key under a stored credential bound to it is guarded as a write is ([Set a platform configuration key](#set-a-platform-configuration-key)): `409 platform-config-secret-bound` unless `clearSecrets=true` in the query; the answer then carries `clearedSecrets`, `notClearedSecrets` and `leftSecrets` as a write does.

                   #{credential("config:write", false)} The same step-up, capability and `ownerOnly` rules as for a write.
                   """
      params:
        properties: [
          key: "key"
          type: "string"
          http:
            text: "set in request path"
          description: """
                       The dotted key.
                       """
        ,
          key: "ifRev"
          type: "number"
          optional: true
          http:
            text: "query parameter"
          description: """
                       From 2.0.0-rc.93: delete only while the platform revision is this one, else `409 platform-config-rev-moved`.
                       """
        ,
          key: "force"
          type: "boolean"
          optional: true
          http:
            text: "query parameter"
          description: """
                       #{since108} `true`: remove the row of a value the boot requires anyway (else `409 core-config-boot-required`); the removal's platform-trail record then says `force: true`. `true` or `false` only (default `false`).
                       """
        ,
          key: "clearSecrets"
          type: "boolean"
          optional: true
          http:
            text: "query parameter"
          description: """
                       #{since110} `true`: for a destination key, remove in the same call the stored credentials bound to it (else `409 platform-config-secret-bound`). `true` or `false` only (default `false`).
                       """
        ]
      result:
        http: "200 OK"
        properties: [
          key: "key"
          type: "string"
          description: """
                       The key.
                       """
        ,
          key: "deleted"
          type: "boolean"
          description: """
                       `false` when no value was stored.
                       """
        ,
          key: "entry"
          type: "object"
          description: """
                       The key after the deletion (absent for a key this release does not know).
                       """
        ,
          key: "clearedSecrets"
          type: "array of strings"
          optional: true
          description: """
                       #{since110} The credentials `clearSecrets` removed (`notClearedSecrets`: those it failed to remove; `leftSecrets`: the rows of other cores bound to the destination, never removed here), as for a write.
                       """
        ,
          key: "rev"
          type: "number"
          description: """
                       The revision.
                       """
        ,
          key: "warnings"
          type: "array of strings"
          optional: true
          description: """
                       #{since104} After the removal of `auth.trustedApps`: each core goes back to the trusted applications of its own files (check that the portal and the sign-in pages are listed there). #{since106} After the removal of `hostings`: the OAuth clients and publishers restricted to a region the files' hierarchy of this core does not list, as for a write.
                       """
        ]
      errors: [
        key: "invalid-parameters-format"
        http: "400"
        description: """
                     `ifRev` is not a revision, or (#{since108}) `force` is neither `true` nor `false` (#{since110} nor `clearSecrets`).
                     """
      ,
        key: "forbidden"
        http: "403"
        description: """
                     A session without a recent second factor (`data.stepUp: true`), or without the key's capability permission (`data.permission`; from 2.0.0-rc.99 `config:security` for a key marked `ownerOnly` or not known to this release).
                     """
      ,
        key: "admin-lockdown-key"
        http: "403"
        description: """
                     This core's lockdown makes the key read-only.
                     """
      ,
        key: "platform-config-rev-moved"
        http: "409"
        description: """
                     From 2.0.0-rc.93: the platform revision is no longer `ifRev` (`data.rev`).
                     """
      ,
        key: "would-lock-out"
        http: "409"
        description: """
                     #{since100} Removing `portal.site`, `portal.url` or `portal.cors.allowedOrigins` would make this core refuse the request's own `Origin` (`data: { key, origin }`). Nothing is removed. #{since104} Also removing `auth.trustedApps` when this core's own files do not trust the portal from the request's origin (`data: { key, origin, appId }`). The removal of `admin.session.requireMfa` or `services.mfa.active` is never refused.
                     """
      ,
        key: "platform-config-lengthen-only"
        http: "409"
        description: """
                     #{since101} The row in force of `accountErasure.ledger.retentionDays` cannot be deleted through the API: it would shorten the retention of the proof of erasures (`data: { key, current }`). Nothing is removed. From a core's shell, `node bin/platform-config.js unset accountErasure.ledger.retentionDays --shorten-ledger-retention` removes it, recorded in that core's platform trail.
                     """
      ,
        key: "platform-config-in-use"
        http: "409"
        description: """
                     #{since106} Removing the `hostings` row would leave a core's hosting or an active administrator grant's scope out of the hierarchy, judged on the files of the core that serves the call (the hierarchy it would read): the `data` of [Set a platform configuration key](#set-a-platform-configuration-key). Nothing is removed.
                     """
      ,
        key: "core-config-boot-required"
        http: "409"
        description: """
                     #{since108} The key holds a value the boot requires and has a row (`data.key`): the cores whose files lack the line would lose the value at once. Nothing is removed. Repeat with `force=true` to remove it anyway.
                     """
      ,
        key: "platform-config-secret-bound"
        http: "409"
        description: """
                     #{since110} Removing the row of a destination key would change where a stored credential is sent (`data: { key, secrets }`, and `leftSecrets`). Nothing is removed. Repeat with `clearSecrets=true`.
                     """
      ]
    ,
      id: "platform-config-seed"
      type: "method"
      title: "Seed the platform configuration from a core's files"
      http: "POST /system/admin/platform-config/seed"
      description: """
                   #{since100} Copies the local values of the named keys on the core that answers (its files, environment and command line) into the platform store, for each key that has no row yet: the API form of `node bin/platform-config.js seed`, with the refusals of the API. Each key meets the refusals of a write of that key (lockdown, capability permission, `ownerOnly`, pin): when one key is refused, nothing is written. The checks across keys and the lockout guard of the portal's origins are not run: what this core reads does not change, but what the other cores read can. #{since104} The two guards that speak for the other cores are run on what the seed would write: the value of `auth.trustedApps` must trust the portal calling, and a session without a second factor may not seed `admin.session.requireMfa` or `services.mfa.active` (`409 would-lock-out`, nothing written). #{since106} So is the in-use guard of `hostings` (`409 platform-config-in-use`). Recorded in the platform trail as `system.platformConfig.seed`, with the values.

                   Skipped (listed in `skipped`, also by the command): a key that already has a row, a key whose local value is null or empty, or is the default the release ships (as a row it would replace what another core's files set), or does not match the key's schema (from 2.0.0-rc.104 also a sign-in policy value a row cannot hold: a limiter laxer than the shipped default, the second factor off, a trusted-apps entry trusting every origin or near any). #{since109} A secret key is always skipped (`reason`: set it again, or seed it from this core's shell with `bin/platform-config.js seed --with-secrets`): the API never copies a credential out of a core's files.

                   #{credential("config:write", false)} Always with a recent second factor for a session, whatever the keys ([step-up](#step-up)).
                   """
      params:
        properties: [
          key: "keys"
          type: "array of strings"
          description: """
                       The keys to copy: distinct keys the platform store may hold.
                       """
        ]
      result:
        http: "200 OK"
        properties: [
          key: "written"
          type: "array of strings"
          description: """
                       The keys written.
                       """
        ,
          key: "skipped"
          type: "array of objects"
          description: """
                       `[{ key, reason }]`: the keys not written, and why.
                       """
        ,
          key: "entries"
          type: "array of objects"
          description: """
                       The keys after the seed, as items of `entries` of [List the platform configuration](#list-the-platform-configuration).
                       """
        ,
          key: "rev"
          type: "number"
          description: """
                       The revision after the seed.
                       """
        ,
          key: "warnings"
          type: "array of strings"
          optional: true
          description: """
                       #{since104} When `auth.trustedApps` was written: the warnings of [Set a platform configuration key](#set-a-platform-configuration-key) for that value. #{since106} Likewise when `hostings` was written.
                       """
        ]
      errors: [
        key: "invalid-parameters-format"
        http: "400"
        description: """
                     The body is not `{ "keys": [...] }`, a non-empty list of distinct keys.
                     """
      ,
        key: "forbidden"
        http: "403"
        description: """
                     A session without a recent second factor (`data.stepUp: true`), or without a key's capability permission or `config:security` for a key marked `ownerOnly` (`data.permission`).
                     """
      ,
        key: "admin-lockdown-key"
        http: "403"
        description: """
                     This core's lockdown makes one of the keys read-only (`admin-lockdown-capability` when its capability is locked).
                     """
      ,
        key: "platform-config-pinned"
        http: "403"
        description: """
                     This core takes one of the keys from its own files (`platform.configStore.localOnly`).
                     """
      ,
        key: "unknown-resource"
        http: "404"
        description: """
                     A key the platform store may not hold.
                     """
      ,
        key: "would-lock-out"
        http: "409"
        description: """
                     #{since104} The `auth.trustedApps` value the seed would write no longer trusts the portal from the request's origin (`data: { key, origin, appId }`), or an administrator session whose sign-in did not pass a second factor would seed `admin.session.requireMfa` or `services.mfa.active` (`data: { key, secondFactor: false }`). Nothing is written.
                     """
      ,
        key: "platform-config-in-use"
        http: "409"
        description: """
                     #{since106} The `hostings` value the seed would write (the first row of the store) leaves a core's hosting or an active administrator grant's scope out of the hierarchy: every core's hosting must be listed, `default` included, whatever this core's files say. The `data` of [Set a platform configuration key](#set-a-platform-configuration-key). Nothing is written.
                     """
      ]
    ]
  ,
    id: "core-config"
    title: "Per-core configuration"
    description: """
                 #{since107} The values of **one core** held in the platform store, as rows of that core (`core-config/<coreId>/<key>`): a core reads its own row of a key over the platform row, which it reads over its files and environment; a pin of its files (`platform.configStore.localOnly`, or `ignore: true`) covers both. Each row is judged on its own at each load: a row of a core that it does not apply leaves the platform row in force, else the files (`notApplied`). Nothing is written at upgrade. See [Per-core rows](/customer-resources/platform-configuration/#per-core-rows-values-of-one-core). Answers carry `Cache-Control: no-store`.

                 **Served by the core concerned only.** `{coreId}` must be the id of the core that answers: any other answers `409 core-config-wrong-core` with `data.coreId`, the id of the core that answered, and nothing is read nor written. Send each call to the core's own address.

                 **Keys** (`appliesAt` in brackets; S: a recent second factor; O: `ownerOnly`, also needs `coreConfig:security`): `core.hosting` [live, S; see below]; `caching.isActive`, `caching.accessMaxAgeSeconds` (1 to 300) [restart]; `limits.batch.maxTotalItems`, `limits.requests.maxInflightPerUser`, `.maxInflightPerAccess`, `limits.json.maxDepth` (8 to 1000), `.maxObjectKeys` (100 to 1000000), `limits.streams.maxDepth`, `.maxPerAccount`, `limits.audit.maxConcurrentReadsPerAccess`, `.maxReadWaitMs`, `limits.routing.unknownNamesPerClientPerMinute` [live]; `socketIO.maxConnectionsPerAccess`, `.maxConnectionsPerUser`, `.maxInflightCallsPerConnection`, `.maxScopesPerConnection` [live], `socketIO.maxMessageBytes` [restart]; `access.maxLiveRequestsPerIp`, `access.unopenedRequestTtl` [live], `access.openedOnlyByAuthPage` (`true` only), `access.requesterDisplay` (`off` only) [live, S]; `accesses.maxAliasesPerAccount` [live]; `accesses.deletionRecords.retentionDays` [host-restart, O, S; lengthen only, below]; `dns.defaultTTL` [host-restart], `dns.responseRateLimit.perSecond`, `.missesPerSecond`, `.slip` [host-restart, S]; `cluster.apiWorkers`, `cluster.hfsWorkers`, `cluster.previewsWorker` [host-restart, S]; `cluster.userCoreCache.positiveTtlMs`, `.negativeTtlMs` [live]; `http.trustedProxies` [restart, O, S; an entry the boot refuses, or a list trusting every client, is refused], `http.responseIdleTimeoutMs` [restart]; `storages.platform.integrityCheckIntervalMs` (60000 to 86400000) [host-restart]; `auth.passwordCheckConcurrency` (1 to 64), `auth.passwordCheckQueue` [restart, S]; `eventFiles.previewsMaxInputPixels`, `.previewsRenderConcurrency` [host-restart]; `oauth.audienceBoundSessions` (`true` only) [live, O, S]; #{since108} `logs.console.level`, `logs.file.level` (`warn`, `info`, `debug`: a row never hides warnings, `error` stays a line of the files and a write of it answers `400 invalid-parameters-format` with the reason; a stored or cached `error` row is not applied) [restart, S; `early`: read when each process sets up its logger, before the platform store answers, so a row applies through the core's [boot cache](/customer-resources/platform-configuration/#the-boot-cache), and is `notApplied` on a core without one; the master's own logs at a restart of the service]. A limit, a DNS rate limit, `auth.passwordCheckConcurrency` and the platform integrity check cannot be turned off by a row (0 stays a file line). The platform keys `services.email.from.name` and `services.email.from.address` also accept a row of a core, with the key's schema and guards [restart, O, S]. #{since109} The mail transport of the core: `services.email.smtp.host` (a host name or a bracketed IP address), `.port` (1 to 65535), `.secure` (boolean), `services.email.url` (`https://`, or `http://` to `localhost`, `127.0.0.1` or `[::1]`, without credentials) [live, O, S: they decide where the credential is sent], and the **secrets** `services.email.smtp.auth` (`{ user, pass }`, one object, bound to `smtp.host`, `smtp.port` and `smtp.secure`) and `services.email.key` (bound to `services.email.url`) [live, O, S]; the platform key `services.mfa.methods.sms.endpoints` also accepts a row of a core (a secret) [live, O, S]. #{since110} The third-party sign-in of the core: `sso.enabled` (boolean), `sso.landingPageURL` and `sso.callbackBaseURL` (an `https://` URL, or empty; the landing page without a fragment), and the **secret** `sso.providers` (at most 10 providers keyed by id, each `{ issuer, clientId, clientSecret, label? }`, the issuer and its client secret sealed together; the row replaces the providers of the files whole) [restart, O, S; `early`: applied through the core's boot cache at the next start of its workers, `notApplied` on a core without one; refused at the write, and not applied, where the boot would refuse it]; one provider at a time: [Third-party sign-in providers](#third-party-sign-in-providers). The bounds of each key: [The per-core keys](/customer-resources/platform-configuration/#the-per-core-keys).

                 #{since109} **Secrets of a core** are sealed under that core's `core.secretsKey` (a core without it answers `409 core-secrets-key-missing` to a secret write): the other cores replicate a value they cannot open. They are answered as the secret views of [List the platform configuration](#list-the-platform-configuration), never by value. **A credential is bound to its destination**: it applies only on a core whose destination is the one it was entered for (`notAppliedReason: secret-destination` otherwise, the files' value staying), and a write or removal that would change this core's destination under a stored credential answers `409 platform-config-secret-bound` unless `clearSecrets` is `true`, which removes the bound credentials in the same call. See [Secrets in the platform store](/customer-resources/platform-configuration/#secrets-in-the-platform-store).

                 **Permissions.** Reads: `config:read`. Writes: `coreConfig:write` (roles `owner` and `operator`), a key marked `ownerOnly` also `coreConfig:security` (role `owner`). Neither is a platform-wide write: a grant scoped to the core, its hosting, zone or region, or a local grant, gives them on that core (`admin.localPolicy.requireLocalScope` withholds them). An owner scoped to a core can so set the mail sender of that core, where the platform row needs `config:security` at scope `platform`. **`core.hosting`** (which `hosting:`, `zone:` and `region:` grants cover the core) needs `config:security` from a grant at scope `platform` and a recent second factor, whatever else the caller holds, also to remove or seed it; it must name a hosting of the hierarchy the core reads (`409 core-hosting-unknown`). Applied at once: the grants follow, and the core's master writes its entry in the platform store again with the new hosting. The admin key in scope `full` passes every permission check.

                 **Lockdown.** `admin.lockdown.capabilities.coreConfig` (`readonly` or `hidden`) refuses the writes (`403 admin-lockdown-capability`); `hidden` does not hide the reads, which `config:read` gates. A key listed in `platformConfig.readonly` is refused here too (`403 admin-lockdown-key`), and a key of capability `config` (the mail sender) is refused by the lockdown of `config`. The `gitops` profile sets `coreConfig: readonly`. A core of an earlier release refuses to start with a lockdown naming `coreConfig`.

                 **Lengthen only.** A row of `accesses.deletionRecords.retentionDays` keeps the access deletion records at least as long as this core's own value (its files; 0, forever, the shipped value, is the longest): a shorter value answers `409 platform-config-lengthen-only` (also with `validateOnly`), and such a row put into the store anyway is not applied. Its removal is accepted.

                 **A core id the platform store cannot name** (#{since108}): on a core whose `core.id` does not match `^[A-Za-z0-9._-]{1,128}$`, every method below answers `400 invalid-operation` with `data: { setting: 'core.id', pattern }` (per-core rows do not apply on such a core) instead of `500`, and the core warns `[platform-config-core-id]` at start; the platform rows still apply there. The boot's checks already refuse such an id: this covers a process started without them.

                 #{since108} **Removing the row of a value the boot requires** answers `409 core-config-boot-required` unless `force=true`, as for the platform rows ([Delete a platform configuration key](#delete-a-platform-configuration-key)), and only when no platform row this core applies would give it a value once its row is gone; no key a row of a core may hold is such a value in this release (the guard is there for a later one). A removal asked with `force=true` has `force: true` in its platform-trail record.

                 The platform revision (`rev`, `ifRev`) is shared with the platform rows. The writes are recorded in the platform trail as `system.coreConfig.set`, `system.coreConfig.delete` and `system.coreConfig.seed`, with the key, `target.coreId` and the values before and after; the reads and a write with `validateOnly` (`system.coreConfig.validate`) are not. A core of an earlier release answers `404` to these routes.
                 """
    sections: [
      id: "core-config-list"
      type: "method"
      title: "List a core's configuration rows"
      http: "GET /system/admin/core-config/{coreId}"
      description: """
                   #{since107} Every key a row of this core may hold, with what this core reads and where it comes from.

                   #{credential("config:read", false)}
                   """
      params:
        properties: [
          key: "coreId"
          type: "string"
          http:
            text: "set in request path"
          description: """
                       The id of the core that answers.
                       """
        ]
      result:
        http: "200 OK"
        properties: [
          key: "coreId"
          type: "string"
          description: """
                       This core's id.
                       """
        ,
          key: "rev"
          type: "number"
          description: """
                       The platform revision, shared with the platform rows.
                       """
        ,
          key: "entries"
          type: "array of objects"
          description: """
                       Per key: `key`, `family` (`core`: a per-core key; `platform`: a platform key that also accepts a row of a core), `effective` (what this core reads), `source` (`core-db`: this core's row; `platform-db`: the platform row; `local`: the files), `appliesAt`, `sensitive`, `stepUp`, `capability`, `ownerOnly` (a write also needs `coreConfig:security`), `platformScope` (`core.hosting`: a write needs `config:security` at scope `platform`), `locked` (this core's lockdown refuses its writes), `pinnedLocal`; `platformRow` (`{ value }`) when a platform row applies; with a row of this core also `value`, `updatedAt`, `updatedBy`, and either `notApplied` (why this core does not apply its row; `clampedBy` beside it when a floor holds it back) or `localOverride` (`{ value }`, the local value the row hides). #{since108} `early` (boolean): the key is read when each process starts, before the platform store answers; its row applies through the boot cache, at the next start of those processes.

                       #{secretView} For `services.mfa.methods.sms.endpoints` read from the platform row, `effective` and `local` are fingerprinted under the platform's key, so they compare with each other.
                       """
        ,
          key: "restartPending"
          type: "boolean"
          description: """
                       Whether this core's workers started before the last change of a key with `appliesAt: restart` (its own rows and the platform rows): [restart its workers](#restart-a-cores-workers).
                       """
        ,
          key: "hostRestartPending"
          type: "boolean"
          description: """
                       Whether this core's master process started before the last change of a key with `appliesAt: host-restart`: restart the service on its host.
                       """
        ,
          key: "configStore"
          type: "object"
          description: """
                       This core's switch (`platform.configStore` in its files): `ignore`, `localOnly` and, from 2.0.0-rc.109, `secrets`.
                       """
        ,
          key: "bootCache"
          type: "object"
          description: """
                       #{since108} This core's [boot cache](/customer-resources/platform-configuration/#the-boot-cache), no value: `enabled` (the core has a cache path: `platform.configStore.cacheFile` is not `false`), `present` (a usable file is there now), `rev` and `writtenAt` (milliseconds since the epoch) of that file, or `null`; `problem` (why the file there is not used, for example written for another core, edited, or keyed with an earlier admin key; it names no path), or `null`; and what the process answering did at its start: `usedAtBoot` (it read values from the file), `bootRev` (the file's revision then, or `null`) and `dropped` (the entries it left out, as `<family>:<key>`: refused when read, or dropped by the boot checks).
                       """
        ]
      errors: [
        key: "invalid-operation"
        http: "400"
        description: """
                     #{since108} This core's `core.id` is not a core id of the platform store (`data: { setting: 'core.id', pattern }`): per-core rows do not apply on this core.
                     """
      ,
        key: "core-config-wrong-core"
        http: "409"
        description: """
                     `{coreId}` is not the core that answers (`data.coreId`: the id of the core that answered). Send the request to the core named.
                     """
      ]
    ,
      id: "core-config-history"
      type: "method"
      title: "List the history of a core's configuration rows"
      http: "GET /system/admin/core-config/{coreId}/history"
      description: """
                   #{since107} The last 100 changes of this core's rows, newest first. Not audited. A change is reverted by writing its `before` value back with [Set a core's configuration row](#set-a-cores-configuration-row), or [deleting the row](#delete-a-cores-configuration-row) when `before` is `null`.

                   #{credential("config:read", false)}
                   """
      params:
        properties: [
          key: "coreId"
          type: "string"
          http:
            text: "set in request path"
          description: """
                       The id of the core that answers.
                       """
        ]
      result:
        http: "200 OK"
        properties: [
          key: "coreId"
          type: "string"
          description: """
                       This core's id.
                       """
        ,
          key: "entries"
          type: "array of objects"
          description: """
                       One entry per change: `rev`, `at` (milliseconds since the epoch), `updatedBy`, `coreId` and `changes`, one item per key: `{ key, before, after, revertible, notRevertible? }`, as in [List the platform configuration history](#list-the-platform-configuration-history).
                       """
        ]
      errors: [
        key: "invalid-operation"
        http: "400"
        description: """
                     #{since108} This core's `core.id` is not a core id of the platform store (`data: { setting: 'core.id', pattern }`).
                     """
      ,
        key: "core-config-wrong-core"
        http: "409"
        description: """
                     `{coreId}` is not the core that answers (`data.coreId`).
                     """
      ]
    ,
      id: "core-config-get"
      type: "method"
      title: "Get a core's configuration row"
      http: "GET /system/admin/core-config/{coreId}/{key}"
      description: """
                   #{since107} #{credential("config:read", false)}
                   """
      params:
        properties: [
          key: "coreId"
          type: "string"
          http:
            text: "set in request path"
          description: """
                       The id of the core that answers.
                       """
        ,
          key: "key"
          type: "string"
          http:
            text: "set in request path"
          description: """
                       The dotted key, for example `limits.batch.maxTotalItems`.
                       """
        ]
      result:
        http: "200 OK"
        properties: [
          key: "entry"
          type: "object"
          description: """
                       As an item of `entries` of [List a core's configuration rows](#list-a-cores-configuration-rows).
                       """
        ]
      errors: [
        key: "invalid-operation"
        http: "400"
        description: """
                     #{since108} This core's `core.id` is not a core id of the platform store (`data: { setting: 'core.id', pattern }`).
                     """
      ,
        key: "unknown-resource"
        http: "404"
        description: """
                     Not a key a row of a core may hold in this release.
                     """
      ,
        key: "core-config-wrong-core"
        http: "409"
        description: """
                     `{coreId}` is not the core that answers (`data.coreId`).
                     """
      ]
    ,
      id: "core-config-set"
      type: "method"
      title: "Set a core's configuration row"
      http: "PUT /system/admin/core-config/{coreId}/{key}"
      description: """
                   #{since107} Writes this core's row of the key. This core reads it at once; a key with `appliesAt: restart` when [its workers restart](#restart-a-cores-workers), `host-restart` when the service restarts on its host.

                   The checks, in order: the key (404), the core (409 `core-config-wrong-core`), the lockdown, the permissions (`coreConfig:security` for an `ownerOnly` key, `config:security` at scope `platform` for `core.hosting`), the pin of this core's files, the schema and the key's checks on this core's configuration with the platform rows applied, the hosting of `core.hosting`, the retention of `accesses.deletionRecords.retentionDays`, then the second factor. **Checking a value without writing it:** `validateOnly: true` in the body (method `system.coreConfig.validate`) runs every check but the second factor, writes nothing and is not recorded; the permission checks included.

                   #{since109} **A secret key** (`services.email.smtp.auth`, `services.email.key`, a row of `services.mfa.methods.sms.endpoints`): checked on its clear form, then sealed under this core's `core.secretsKey`, with the destination the store gives when it is written; never answered. **A destination key** (`services.email.smtp.host`, `.port`, `.secure`, `services.email.url`) whose change would move this core's destination under a stored credential bound to it answers `409 platform-config-secret-bound` unless `clearSecrets: true`: the bound credentials are then removed in the same call (`clearedSecrets`), recorded beside the write (`clearSecrets`), and the answered `rev` is the revision after the removals.

                   #{credential("coreConfig:write", false)} A recent second factor for a key with `stepUp: true` and for `core.hosting` ([step-up](#step-up)).
                   """
      params:
        properties: [
          key: "coreId"
          type: "string"
          http:
            text: "set in request path"
          description: """
                       The id of the core that answers.
                       """
        ,
          key: "key"
          type: "string"
          http:
            text: "set in request path"
          description: """
                       The dotted key.
                       """
        ,
          key: "value"
          type: "any type"
          description: """
                       The value, checked against the key's schema.
                       """
        ,
          key: "ifRev"
          type: "number"
          optional: true
          description: """
                       Write only while the platform revision is this one, else `409 platform-config-rev-moved`.
                       """
        ,
          key: "validateOnly"
          type: "boolean"
          optional: true
          description: """
                       `true`: run every check and write nothing.
                       """
        ,
          key: "clearSecrets"
          type: "boolean"
          optional: true
          description: """
                       #{since109} `true`: for a destination key, remove in the same call the stored credentials bound to it that the change would leave sealed for another destination (else `409 platform-config-secret-bound`). `true` or `false` only (default `false`).
                       """
        ]
      result:
        http: "200 OK"
        properties: [
          key: "entry"
          type: "object"
          description: """
                       The key after the write, as an item of `entries` of [List a core's configuration rows](#list-a-cores-configuration-rows). Absent with `validateOnly: true`.
                       """
        ,
          key: "appliesAt"
          type: "string"
          description: """
                       `live`, `restart` or `host-restart`.
                       """
        ,
          key: "rev"
          type: "number"
          description: """
                       The new revision (unchanged when the row already held the value). Absent with `validateOnly: true`. #{since109} After `clearSecrets` removed credentials, the revision after those removals.
                       """
        ,
          key: "valid"
          type: "boolean"
          optional: true
          description: """
                       With `validateOnly: true` only: `true`. The answer is then `{ valid, key, coreId, appliesAt, stepUp, wouldApplyHere }` (`stepUp`: whether the write will need a recent second factor), with `notApplied` (and `clampedBy`) when `wouldApplyHere` is `false`. #{since109} Also `secret: true` for a secret key, and `wouldClearSecrets` (the credentials `clearSecrets` would remove) for a destination key.
                       """
        ,
          key: "secret"
          type: "boolean"
          optional: true
          description: """
                       #{since109} `true` for a secret key. After a write the answer then also carries `key`, `set` (`true`), `fingerprint`, `updatedAt` and `updatedBy`; never the value.
                       """
        ,
          key: "clearedSecrets"
          type: "array of strings"
          optional: true
          description: """
                       #{since109} The credentials `clearSecrets` removed.
                       """
        ,
          key: "notClearedSecrets"
          type: "array of strings"
          optional: true
          description: """
                       #{since109} The credentials `clearSecrets` failed to remove: their rows stay, not applied on this core (`secret-destination`). Remove them again.
                       """
        ,
          key: "wouldNotApplySecrets"
          type: "array of strings"
          optional: true
          description: """
                       #{since110} The platform credentials this core will no longer apply because this row moves their destination on this core only (they read `secret-destination` here; the other cores keep applying them). Also with `validateOnly`. Nothing is refused on that account. No platform key is bound to a destination in this release.
                       """
        ]
      errors: [
        key: "invalid-parameters-format"
        http: "400"
        description: """
                     The body is not `{ "value": ... }` (with an optional `ifRev` and `validateOnly`), or the value does not match the key's schema (`data.errors`). #{since108} A value the key's own check refuses (`http.trustedProxies`, a log level at `error`: a row never hides warnings) gives its reason in the message, `The value of "<key>" is refused: <reason>.`; a schema refusal keeps `The value of "<key>" does not match its schema.` #{since109} `clearSecrets` is neither `true` nor `false`; for a secret key, never the value nor the validator's errors: `data: { key, secret: true, paths }`, the places refused.
                     """
      ,
        key: "invalid-operation"
        http: "400"
        description: """
                     #{since108} This core's `core.id` is not a core id of the platform store (`data: { setting: 'core.id', pattern }`). Nothing is written (also with `validateOnly`).
                     """
      ,
        key: "platform-config-cross-check"
        http: "400"
        description: """
                     The key's checks refuse this core's configuration with the value applied (`data.key`, `data.problems`). Nothing is written.
                     """
      ,
        key: "forbidden"
        http: "403"
        description: """
                     A session without a recent second factor (`data.stepUp: true`), or without a permission the key needs (`data.permission`): `coreConfig:security` for a key marked `ownerOnly`, `config:security` from a grant at scope `platform` for `core.hosting` (an owner scoped to the core is refused).
                     """
      ,
        key: "admin-lockdown-capability"
        http: "403"
        description: """
                     This core's lockdown locks the capability `coreConfig`, or the key's own capability (`config` for the mail sender).
                     """
      ,
        key: "admin-lockdown-key"
        http: "403"
        description: """
                     This core's lockdown lists the key in `platformConfig.readonly`.
                     """
      ,
        key: "platform-config-pinned"
        http: "403"
        description: """
                     This core takes the key from its own files (`platform.configStore.localOnly`, `data.key`).
                     """
      ,
        key: "platform-config-secrets-off"
        http: "403"
        description: """
                     #{since109} A secret key on a core whose files say `platform.configStore.secrets: false` (`data.key`): this core takes no secret from the store; set it in its files.
                     """
      ,
        key: "unknown-resource"
        http: "404"
        description: """
                     Not a key a row of a core may hold in this release (a platform key without `perCore`, or a key the store does not hold).
                     """
      ,
        key: "core-config-wrong-core"
        http: "409"
        description: """
                     `{coreId}` is not the core that answers (`data.coreId`: the id of the core that answered). Nothing is written: send the request to the core named.
                     """
      ,
        key: "core-hosting-unknown"
        http: "409"
        description: """
                     A `core.hosting` value (also with `validateOnly`) that is not a hosting of the hierarchy this core reads (`data: { key, hostings }`, the hostings known). With no hierarchy, no value is accepted: only the removal of the row. Nothing is written.
                     """
      ,
        key: "platform-config-lengthen-only"
        http: "409"
        description: """
                     A value of `accesses.deletionRecords.retentionDays` (also with `validateOnly`) that keeps the access deletion records less long than this core's own value (`data: { key, local }`, this core's value; 0 is forever, so with the shipped 0 only 0 is accepted). Nothing is written. To keep them shorter, change the core's files.
                     """
      ,
        key: "platform-config-rev-moved"
        http: "409"
        description: """
                     The platform revision is no longer `ifRev` (`data.rev`): read again, then repeat.
                     """
      ,
        key: "core-secrets-key-missing"
        http: "409"
        description: """
                     #{since109} A secret key on a core without a usable `core.secretsKey` (at least 32 characters, `data.key`): its own secrets cannot be sealed. Add the line to the core's files (a random value, e.g. `openssl rand -base64 48`), restart it, then repeat. Nothing is written.
                     """
      ,
        key: "platform-config-secret-bound"
        http: "409"
        description: """
                     #{since109} A destination key (also with `validateOnly`) whose new value would change where a stored credential of this core is sent (`data: { key, secrets }`, the credentials bound to it). Nothing is written. Repeat with `clearSecrets: true` (the bound credentials are removed in the same call), then set the credential for the new destination.
                     """
      ]
    ,
      id: "core-config-delete"
      type: "method"
      title: "Delete a core's configuration row"
      http: "DELETE /system/admin/core-config/{coreId}/{key}"
      description: """
                   #{since107} Removes this core's row of the key: the core reads the platform row, else its files, again. The row of a key this release does not know (left by a newer release, or stale) can be removed too, as a sensitive, owner-only key (`coreConfig:security` and a recent second factor).

                   #{since108} Removing the row of a value the boot requires answers `409 core-config-boot-required` unless `force=true`, as for a [platform row](#delete-a-platform-configuration-key), and only when no platform row this core applies (not ignored, not pinned to its files, not refused by its checks) would give it a value once the row is gone; no key a row of a core may hold is such a value in this release. A removal asked with `force=true` has `force: true` in its platform-trail record, beside `key`, `before`, `after`, `changed` and `target.coreId`.

                   #{since109} Removing the row of a destination key (`services.email.smtp.host`, `.port`, `.secure`, `services.email.url`) that would move this core's destination under a stored credential answers `409 platform-config-secret-bound` unless `clearSecrets=true`, as for a [write](#set-a-cores-configuration-row). Removing a secret's row is answered and recorded without any value.

                   #{credential("coreConfig:write", false)} The same lockdown, permission and step-up rules as for a write.
                   """
      params:
        properties: [
          key: "coreId"
          type: "string"
          http:
            text: "set in request path"
          description: """
                       The id of the core that answers.
                       """
        ,
          key: "key"
          type: "string"
          http:
            text: "set in request path"
          description: """
                       The dotted key.
                       """
        ,
          key: "ifRev"
          type: "number"
          optional: true
          http:
            text: "query parameter"
          description: """
                       Delete only while the platform revision is this one, else `409 platform-config-rev-moved`.
                       """
        ,
          key: "force"
          type: "boolean"
          optional: true
          http:
            text: "query parameter"
          description: """
                       #{since108} `true`: remove the row of a value the boot requires anyway (else `409 core-config-boot-required`); the removal's platform-trail record then says `force: true`. `true` or `false` only (default `false`).
                       """
        ,
          key: "clearSecrets"
          type: "boolean"
          optional: true
          http:
            text: "query parameter"
          description: """
                       #{since109} `true`: for a destination key, remove in the same call the stored credentials bound to it (else `409 platform-config-secret-bound`). `true` or `false` only (default `false`).
                       """
        ]
      result:
        http: "200 OK"
        properties: [
          key: "key"
          type: "string"
          description: """
                       The key.
                       """
        ,
          key: "coreId"
          type: "string"
          description: """
                       This core's id.
                       """
        ,
          key: "deleted"
          type: "boolean"
          description: """
                       `false` when this core had no row of the key.
                       """
        ,
          key: "entry"
          type: "object"
          description: """
                       The key after the removal (absent for a key this release does not know).
                       """
        ,
          key: "rev"
          type: "number"
          description: """
                       The revision; from 2.0.0-rc.109, the revision after the removals of `clearSecrets` too.
                       """
        ,
          key: "clearedSecrets"
          type: "array of strings"
          optional: true
          description: """
                       #{since109} The credentials `clearSecrets` removed.
                       """
        ,
          key: "notClearedSecrets"
          type: "array of strings"
          optional: true
          description: """
                       #{since109} The credentials `clearSecrets` failed to remove: their rows stay, not applied on this core.
                       """
        ]
      errors: [
        key: "invalid-parameters-format"
        http: "400"
        description: """
                     `ifRev` is not a revision, or (#{since108}) `force` is neither `true` nor `false`, or (from 2.0.0-rc.109) `clearSecrets` is neither.
                     """
      ,
        key: "invalid-operation"
        http: "400"
        description: """
                     #{since108} This core's `core.id` is not a core id of the platform store (`data: { setting: 'core.id', pattern }`). Nothing is removed.
                     """
      ,
        key: "forbidden"
        http: "403"
        description: """
                     A session without a recent second factor (`data.stepUp: true`), or without a permission the key needs (`data.permission`).
                     """
      ,
        key: "admin-lockdown-capability"
        http: "403"
        description: """
                     This core's lockdown locks the capability `coreConfig` or the key's own.
                     """
      ,
        key: "admin-lockdown-key"
        http: "403"
        description: """
                     This core's lockdown lists the key in `platformConfig.readonly`.
                     """
      ,
        key: "unknown-resource"
        http: "404"
        description: """
                     Not a key a row of a core may hold, and this core has no row of it.
                     """
      ,
        key: "core-config-wrong-core"
        http: "409"
        description: """
                     `{coreId}` is not the core that answers (`data.coreId`). Nothing is removed.
                     """
      ,
        key: "platform-config-rev-moved"
        http: "409"
        description: """
                     The platform revision is no longer `ifRev` (`data.rev`).
                     """
      ,
        key: "core-config-boot-required"
        http: "409"
        description: """
                     #{since108} The key holds a value the boot requires, this core has a row of it (`data.key`) and no platform row this core applies would give it a value. Nothing is removed. Repeat with `force=true` to remove it anyway.
                     """
      ,
        key: "platform-config-secret-bound"
        http: "409"
        description: """
                     #{since109} Removing the row of a destination key would change where a stored credential of this core is sent (`data: { key, secrets }`). Nothing is removed. Repeat with `clearSecrets=true`, then set the credential for the new destination.
                     """
      ]
    ,
      id: "core-config-seed"
      type: "method"
      title: "Seed a core's configuration rows from its files"
      http: "POST /system/admin/core-config/{coreId}/seed"
      description: """
                   #{since107} Copies the local values of the named keys on this core (its files, environment and command line) into rows of this core, for each key that has no row yet. Each key meets the refusals of a write of that key (lockdown, permissions, pin; `core.hosting` must name a hosting of the hierarchy): when one key is refused, nothing is written. Skipped, and listed in `skipped`: a key that already has a row of this core, or whose local value cannot be a row; #{since109} a secret key, always (set it again, or seed it from this core's shell with `bin/platform-config.js seed --with-secrets`). Recorded in the platform trail as `system.coreConfig.seed`, with `target.coreId` and the values.

                   #{credential("coreConfig:write", false)} Always with a recent second factor for a session, whatever the keys ([step-up](#step-up)).
                   """
      params:
        properties: [
          key: "coreId"
          type: "string"
          http:
            text: "set in request path"
          description: """
                       The id of the core that answers.
                       """
        ,
          key: "keys"
          type: "array of strings"
          description: """
                       The keys to copy: distinct keys a row of a core may hold.
                       """
        ]
      result:
        http: "200 OK"
        properties: [
          key: "coreId"
          type: "string"
          description: """
                       This core's id.
                       """
        ,
          key: "written"
          type: "array of strings"
          description: """
                       The keys written.
                       """
        ,
          key: "skipped"
          type: "array of objects"
          description: """
                       `[{ key, reason }]`: the keys not written, and why.
                       """
        ,
          key: "entries"
          type: "array of objects"
          description: """
                       The keys after the seed, as items of `entries` of [List a core's configuration rows](#list-a-cores-configuration-rows).
                       """
        ,
          key: "rev"
          type: "number"
          description: """
                       The revision after the seed.
                       """
        ]
      errors: [
        key: "invalid-parameters-format"
        http: "400"
        description: """
                     The body is not `{ "keys": [...] }`, a non-empty list of distinct keys.
                     """
      ,
        key: "invalid-operation"
        http: "400"
        description: """
                     #{since108} This core's `core.id` is not a core id of the platform store (`data: { setting: 'core.id', pattern }`). Nothing is written.
                     """
      ,
        key: "forbidden"
        http: "403"
        description: """
                     A session without a recent second factor (`data.stepUp: true`), or without a permission a key needs (`data.permission`).
                     """
      ,
        key: "admin-lockdown-key"
        http: "403"
        description: """
                     This core's lockdown makes one of the keys read-only (`admin-lockdown-capability` when its capability is locked).
                     """
      ,
        key: "platform-config-pinned"
        http: "403"
        description: """
                     This core takes one of the keys from its own files (`platform.configStore.localOnly`).
                     """
      ,
        key: "unknown-resource"
        http: "404"
        description: """
                     A key a row of a core may not hold.
                     """
      ,
        key: "core-config-wrong-core"
        http: "409"
        description: """
                     `{coreId}` is not the core that answers (`data.coreId`). Nothing is written.
                     """
      ,
        key: "core-hosting-unknown"
        http: "409"
        description: """
                     The local value of `core.hosting` is not a hosting of the hierarchy this core reads (`data: { key, hostings }`). Nothing is written.
                     """
      ]
    ]
  ,
    id: "sso-providers"
    title: "Third-party sign-in providers"
    description: """
                 #{since110} The [third-party sign-in](/customer-resources/auth-sso/) providers of **one core**, held in the platform store as the row of that core `sso.providers` (a secret, sealed under the core's `core.secretsKey`), one provider at a time: changing a label or a client id does not ask for every client secret again. The generic routes of [Per-core configuration](#per-core-configuration) still write the whole value, and the other keys (`sso.enabled`, `sso.landingPageURL`, `sso.callbackBaseURL`); `sso.stateKey` stays a line of each core's files.

                 **Served by the core concerned only**, as the rows of a core: another `{coreId}` answers `409 core-config-wrong-core` (`data.coreId`). **Applied at the next start of the core's workers** ([restart them](#restart-a-cores-workers)), through its boot cache: `restartPending` says so. **A client secret is never answered**: the views give its fingerprint. A provider id is a url-safe slug: lowercase letters, digits, `-` or `_`, at most 32 characters, starting and ending with a letter or digit.

                 **The row replaces the providers of the core's files whole**: once it exists, only the stored providers are offered. A write that leaves providers of the files out answers `warnings` naming them (by id). To move the providers of a core's files into the store: `node bin/platform-config.js seed --with-secrets --keys sso.providers,sso.enabled,sso.landingPageURL,sso.callbackBaseURL` on its shell, restart, check a sign-in, then remove the file lines one release later.

                 The writes are recorded in the platform trail as `system.ssoProviders.set` and `system.ssoProviders.delete`, with `target.coreId`, `key`, the provider `id`, `issuerChanged`, `secretChanged`, and `before` / `after` as `{ set, fingerprint }`: never a client secret. The read is not recorded. See [Secrets in the platform store](/customer-resources/platform-configuration/#third-party-sign-in-providers-of-a-core).
                 """
    sections: [
      id: "sso-providers-get"
      type: "method"
      title: "List a core's sign-in providers"
      http: "GET /system/admin/sso/{coreId}/providers"
      description: """
                   #{since110} The stored providers of this core, those it runs, and the callback URL to register at each provider.

                   #{credential("config:read", false)}
                   """
      params:
        properties: [
          key: "coreId"
          type: "string"
          http:
            text: "set in request path"
          description: """
                       The id of the core that answers.
                       """
        ]
      result:
        http: "200 OK"
        properties: [
          key: "stored"
          type: "array of objects"
          description: """
                       The providers of the row, sorted by id: `{ id, issuer, clientId, label, clientSecret: { set, fingerprint } }` (the fingerprint computed with the key that opened the row). `[]` without a row; `null` when the row does not open here, with `storedNotOpened: { reason, detail }` (`reason`: `secret-key` or `secret-damaged`).
                       """
        ,
          key: "effective"
          type: "array of objects"
          description: """
                       The providers this core runs now (`{ id, issuer, clientId, label, source }`, `source`: `core-db` for the row, `local` for its files): what its workers mounted at their start. Never a client secret.
                       """
        ,
          key: "enabled"
          type: "boolean"
          description: """
                       `sso.enabled` as this core reads it.
                       """
        ,
          key: "callbackUrls"
          type: "object"
          description: """
                       Per provider id, the callback URL to register at that provider: `<sso.callbackBaseURL>/auth/sso/<id>/callback`, else from the `https` origin of `service.api`; `null` when neither gives one.
                       """
        ,
          key: "restartPending"
          type: "boolean"
          description: """
                       Whether this core's workers must restart to apply the latest change.
                       """
        ,
          key: "fingerprint"
          type: "string"
          optional: true
          description: """
                       With a row: the fingerprint of the whole value, with `updatedAt` and `updatedBy`.
                       """
        ,
          key: "notApplied"
          type: "string"
          optional: true
          description: """
                       With a row this core does not apply: why, with `notAppliedReason` (for example `secret-key`, `secret-damaged`, `secrets-off`, or `not-applicable` on a core without a boot cache), as in [List a core's configuration rows](#list-a-cores-configuration-rows).
                       """
        ,
          key: "coreId"
          type: "string"
          description: """
                       The id of the core that answered.
                       """
        ,
          key: "rev"
          type: "number"
          description: """
                       The platform revision (send it back as `ifRev`).
                       """
        ]
      errors: [
        key: "invalid-operation"
        http: "400"
        description: """
                     This core's `core.id` is not a core id of the platform store (`data: { setting: 'core.id', pattern }`).
                     """
      ,
        key: "core-config-wrong-core"
        http: "409"
        description: """
                     `{coreId}` is not the core that answers (`data.coreId`).
                     """
      ]
    ,
      id: "sso-providers-set"
      type: "method"
      title: "Set a core's sign-in provider"
      http: "PUT /system/admin/sso/{coreId}/providers/{id}"
      description: """
                   #{since110} Adds a provider, or changes one, in this core's row (the row is created with the first provider). **The client secret may be left out only to change a provider whose issuer stays**: the stored one is then kept. A new provider, or a new issuer, needs its client secret (`409 sso-provider-secret-bound`): a client secret is never sent to an issuer it was not entered for. A row this core cannot open is never changed partly (`409 platform-config-secret-unreadable`): set the whole value again (`core set --secret sso.providers` on its shell, or [Set a core's configuration row](#set-a-cores-configuration-row)).

                   The value with the change is checked as a write of `sso.providers` is: the schema, then the checks of the boot on this core's configuration (`400 platform-config-cross-check`: the embedded DNS, shared secrets off, no `sso.stateKey` in the core's files, providers without a landing page).

                   The checks, in order: the parameters, the core, `ifRev`'s form, the lockdown (`coreConfig`, and `sso.providers` listed read-only), `coreConfig:security`, the pin of this core's files, `platform.configStore.secrets`, `core.secretsKey`, then the second factor; the revision, the stored row, the client secret rule, the schema and the checks of the boot after it.

                   #{credential("coreConfig:write", false)} Also `coreConfig:security` (role `owner`): the key is `ownerOnly`. #{stepUp}
                   """
      params:
        properties: [
          key: "coreId"
          type: "string"
          http:
            text: "set in request path"
          description: """
                       The id of the core that answers.
                       """
        ,
          key: "id"
          type: "string"
          http:
            text: "set in request path"
          description: """
                       The provider id (a url-safe slug, at most 32 characters).
                       """
        ,
          key: "issuer"
          type: "string"
          description: """
                       The provider's OpenID Connect issuer, an `https://` URL without user information.
                       """
        ,
          key: "clientId"
          type: "string"
          description: """
                       1 to 256 characters.
                       """
        ,
          key: "clientSecret"
          type: "string"
          optional: true
          description: """
                       1 to 1024 characters. Required for a new provider or a new issuer.
                       """
        ,
          key: "label"
          type: "string"
          optional: true
          description: """
                       Shown on the sign-in button, 1 to 100 characters without control characters.
                       """
        ,
          key: "ifRev"
          type: "number"
          optional: true
          description: """
                       Write only while the platform revision is this one, else `409 platform-config-rev-moved`.
                       """
        ]
      result:
        http: "200 OK"
        properties: [
          key: "stored"
          type: "array of objects"
          description: """
                       The view of [List a core's sign-in providers](#list-a-cores-sign-in-providers) after the write (`stored`, `effective`, `enabled`, `callbackUrls`, `restartPending`, `fingerprint`, `coreId`).
                       """
        ,
          key: "appliesAt"
          type: "string"
          description: """
                       `restart`.
                       """
        ,
          key: "rev"
          type: "number"
          description: """
                       The new revision.
                       """
        ,
          key: "warnings"
          type: "array of strings"
          optional: true
          description: """
                       The providers of this core's files that the stored row lacks (by id): they are no longer offered after the next start of the workers. Add them here to keep them.
                       """
        ]
      errors: [
        key: "invalid-parameters-format"
        http: "400"
        description: """
                     An unknown parameter, a provider id that is not a slug, an `ifRev` that is not a revision, or a value the schema refuses (the places refused, never a value).
                     """
      ,
        key: "platform-config-cross-check"
        http: "400"
        description: """
                     The checks of the boot refuse this core's configuration with the change applied (`data.key`, `data.problems`). Nothing is written.
                     """
      ,
        key: "forbidden"
        http: "403"
        description: """
                     Without `coreConfig:security` (`data.permission`), or a session without a recent second factor (`data.stepUp: true`).
                     """
      ,
        key: "admin-lockdown-capability"
        http: "403"
        description: """
                     This core's lockdown locks the capability `coreConfig` (`admin-lockdown-key` when it lists `sso.providers` read-only).
                     """
      ,
        key: "platform-config-pinned"
        http: "403"
        description: """
                     This core takes `sso.providers` from its own files (`platform.configStore.localOnly`).
                     """
      ,
        key: "platform-config-secrets-off"
        http: "403"
        description: """
                     This core's files say `platform.configStore.secrets: false`.
                     """
      ,
        key: "core-config-wrong-core"
        http: "409"
        description: """
                     `{coreId}` is not the core that answers (`data.coreId`). Nothing is written.
                     """
      ,
        key: "core-secrets-key-missing"
        http: "409"
        description: """
                     This core has no usable `core.secretsKey`: add it to its files and restart it.
                     """
      ,
        key: "sso-provider-secret-bound"
        http: "409"
        description: """
                     A new provider, or a new issuer, without its client secret (`data: { key, id }`). Nothing is written. Repeat with `clientSecret`.
                     """
      ,
        key: "platform-config-secret-unreadable"
        http: "409"
        description: """
                     The stored row does not open on this core (`data: { key, reason }`, `reason`: `secret-key` or `secret-damaged`): it is not changed partly. Set the whole value again, or check this core's `core.secretsKey`.
                     """
      ,
        key: "platform-config-rev-moved"
        http: "409"
        description: """
                     The platform revision is no longer `ifRev` (`data.rev`). Nothing is written.
                     """
      ]
    ,
      id: "sso-providers-delete"
      type: "method"
      title: "Delete a core's sign-in provider"
      http: "DELETE /system/admin/sso/{coreId}/providers/{id}"
      description: """
                   #{since110} Removes one provider from this core's row; removing the last one removes the row, and the providers of the core's files apply again at the next start of its workers. The refusals of [Set a core's sign-in provider](#set-a-cores-sign-in-provider) apply, but for the client secret.

                   #{credential("coreConfig:write", false)} Also `coreConfig:security`. #{stepUp}
                   """
      params:
        properties: [
          key: "coreId"
          type: "string"
          http:
            text: "set in request path"
          description: """
                       The id of the core that answers.
                       """
        ,
          key: "id"
          type: "string"
          http:
            text: "set in request path"
          description: """
                       The provider id.
                       """
        ,
          key: "ifRev"
          type: "number"
          optional: true
          http:
            text: "query parameter"
          description: """
                       Delete only while the platform revision is this one, else `409 platform-config-rev-moved`.
                       """
        ]
      result:
        http: "200 OK"
        properties: [
          key: "deleted"
          type: "boolean"
          description: """
                       `true`, with the view of [List a core's sign-in providers](#list-a-cores-sign-in-providers) after the removal.
                       """
        ,
          key: "rev"
          type: "number"
          description: """
                       The new revision.
                       """
        ,
          key: "warnings"
          type: "array of strings"
          optional: true
          description: """
                       While a row stays: the providers of this core's files it lacks (by id). None once the last provider is removed.
                       """
        ]
      errors: [
        key: "forbidden"
        http: "403"
        description: """
                     Without `coreConfig:security`, or a session without a recent second factor (`data.stepUp: true`).
                     """
      ,
        key: "unknown-resource"
        http: "404"
        description: """
                     The row holds no provider of that id. Nothing is written.
                     """
      ,
        key: "platform-config-secret-unreadable"
        http: "409"
        description: """
                     The stored row does not open on this core (`data: { key, reason }`). Nothing is written.
                     """
      ,
        key: "platform-config-rev-moved"
        http: "409"
        description: """
                     The platform revision is no longer `ifRev` (`data.rev`). Nothing is written.
                     """
      ]
    ]
  ,
    id: "oauth-review"
    title: "OAuth app review"
    description: """
                 #{since92} The review acts of `bin/oauth-client.js` and the decisions about app publishers, over HTTP. None asks for a second factor; none is break-glass. These permissions come only from grants at scope `platform` or `region:<r>`, and each route keeps to the rows the caller's grants cover by region: a row out of reach answers 404, as a missing one. See [OAuth control levels and app review](/customer-resources/oauth-app-review/#review-over-http). Answers carry `Cache-Control: no-store`, never a secret hash, and mask a capability URL's token. The acts are recorded in the platform trail, in the acting administrator's trail and in the client owner's or publisher's trail; the reads are not audited (except a submission read, from 2.0.0-rc.94).

                 From 2.0.0-rc.94, with the [developer API](/guides/publish-an-app/): the review of developers' submissions (on the owner's home core) and decision notices to developers. See [Review apps and publishers](/customer-resources/oauth-review/).

                 From 2.0.0-rc.96, **separation of duties**: an administrator session does not decide about its own account's applications. `approve`, `unvalidate`, `resume`, `submission/approve`, `submission/reject` and the publisher decisions are refused to a session whose account owns the client or is the publisher, or is an active delegate of that account, or, from 2.0.0-rc.98, holds an active membership of that account (a team member of a group account, whatever its team and level), or is an active delegate of such a member whose account is on the owner's home core: `403 review-conflict-of-interest`, `data: { clientId | publisherUserId, reason }`, `reason` one of `own-account`, `delegate-of-owner`, `delegation-unverified`, and from 2.0.0-rc.98 `member-of-owner`, `membership-unverified` (a membership recorded without its member's account id, whose member the owner's core cannot tell apart from the administrator), `delegate-of-member`, `member-delegation-unverified` (a member's active delegate recorded without its account id that the owner's core cannot tell apart from the administrator, or a member with 1000 active delegation records or more). Nothing is written; the refusal is recorded in the platform trail (its target naming the reason, `conflict`). For a session these acts are served by **the owner's home core only** (the delegation records and the memberships live in the owner's account, and the members' delegation records are read there for the members whose account is on that core; a member on another core is not read): any other core answers `421 not-home-core` with `data.check: 'review-conflict'`; a lookup that fails answers `503 review-conflict-unavailable` (nothing done, retry). `suspend` stays open to such an administrator and on every core; the admin key is not concerned. See [Separation of duties](/customer-resources/oauth-review/#separation-of-duties).
                 """
    sections: [
      id: "oauth-clients-list"
      type: "method"
      title: "List OAuth clients"
      http: "GET /system/admin/oauth/clients"
      description: """
                   The filters combine. From 2.0.0-rc.96 the filters and `total` apply after the region rule: a reviewer scoped to a region neither sees nor counts a client out of its reach.

                   #{credential("oauthClients:read", false)}
                   """
      params:
        properties: [
          key: "queue"
          type: "boolean"
          optional: true
          http:
            text: "query parameter"
          description: """
                       `true`: only the review queue (developer clients whose review does not stand, and clients under review), computed at each read. From 2.0.0-rc.94 the queue also holds the developer clients waiting with a submission.
                       """
        ,
          key: "pending"
          type: "boolean"
          optional: true
          http:
            text: "query parameter"
          description: """
                       #{since94} `true`: only the clients with a submission waiting for a reviewer; `false`: only those without.
                       """
        ,
          key: "origin"
          type: "string"
          optional: true
          http:
            text: "query parameter"
          description: """
                       `operator`, `metadata-document` or `developer`.
                       """
        ,
          key: "status"
          type: "string"
          optional: true
          http:
            text: "query parameter"
          description: """
                       `active`, `suspended` or `review`.
                       """
        ,
          key: "level"
          type: "string"
          optional: true
          http:
            text: "query parameter"
          description: """
                       #{since96} `nonValidated`, `publisherValidated` or `appValidated`: the level the client has now.
                       """
        ,
          key: "region"
          type: "string"
          optional: true
          http:
            text: "query parameter"
          description: """
                       #{since96} A region key (a letter or digit, then up to 63 letters, digits, `.`, `_` or `-`): the clients whose `regions` list it. `-`: the clients listing none (served in every region).
                       """
        ,
          key: "owner"
          type: "string"
          optional: true
          http:
            text: "query parameter"
          description: """
                       #{since96} An account id: the developer clients it owns.
                       """
        ,
          key: "limit"
          type: "number"
          optional: true
          http:
            text: "query parameter"
          description: """
                       1 to 1000. Without `limit` and `skip`, every row.
                       """
        ,
          key: "skip"
          type: "number"
          optional: true
          http:
            text: "query parameter"
          description: """
                       Rows to skip.
                       """
        ]
      result:
        http: "200 OK"
        properties: [
          key: "clients"
          type: "array of objects"
          description: """
                       One line per client: `clientId`, `kind`, `origin`, `owner`, `name`, `status`, `regions`, `updatedAt` and the review fields (`validation`, `digest`, `reviewStands`, `inQueue`); from 2.0.0-rc.94, `pending: { digest, submittedAt, by }` when a submission waits (`by`: the account id, or `delegate:<relationship id>`). From 2.0.0-rc.96 a metadata-document client's line also carries `metadataUrl`, its id on the wire; its `clientId` stays the row key `url~<40 hex>`, which every `/system/admin/oauth/clients/{clientId}` route takes (its URL there answers 404).
                       """
        ,
          key: "total"
          type: "number"
          description: """
                       #{since96} The number of clients every filter keeps at the time of the call, before `skip` and `limit` (a client added or removed between two calls shifts the pages).
                       """
        ]
      errors: [
        key: "invalid-parameters-format"
        http: "400"
        description: """
                     A malformed filter.
                     """
      ]
    ,
      id: "oauth-clients-get"
      type: "method"
      title: "Get an OAuth client"
      http: "GET /system/admin/oauth/clients/{clientId}"
      description: """
                   The client as `bin/oauth-client.js show` prints it.

                   #{credential("oauthClients:read", false)}
                   """
      result:
        http: "200 OK"
        properties: [
          key: "client"
          type: "object"
          description: """
                       The row, with `clientSecretHash: "(set)"` (never the hash), key sets by thumbprint, and its `statusLog`.
                       """
        ,
          key: "validation"
          type: "object"
          description: """
                       The block the consent screen gets: `level`, `publisher`, `validatedAt`.
                       """
        ,
          key: "digest"
          type: "string"
          description: """
                       The review digest of the row as it stands: what [Approve an OAuth client](#approve-an-oauth-client) takes.
                       """
        ,
          key: "reviewStands"
          type: "boolean"
          description: """
                       Whether the stored app review still matches the row.
                       """
        ,
          key: "inQueue"
          type: "boolean"
          description: """
                       Whether the client is in the review queue.
                       """
        ]
      errors: [
        key: "unknown-resource"
        http: "404"
        description: """
                     No such client, or out of the caller's reach.
                     """
      ]
    ,
      id: "oauth-clients-approve"
      type: "method"
      title: "Approve an OAuth client"
      http: "POST /system/admin/oauth/clients/{clientId}/approve"
      description: """
                   Validates the row as the reviewer read it. On a developer's client it records the app review; on a client under review it also approves the held changes (back to `active`); on a suspended one it approves the changes made meanwhile (it stays suspended). The answer does not give the new digest: read the client again.

                   From 2.0.0-rc.94: it also brings back a client of any kind left under review; on a developer's client waiting with a submission, it clears the submission when the submission's digest is the one approved (its content is the row's), while a submission holding other content keeps waiting for [Approve a submission](#approve-a-submission) or [Reject a submission](#reject-a-submission). #{notifiedText}

                   #{reviewConflict}

                   #{credential("oauthClients:review", false)}
                   """
      params:
        properties: [
          key: "digest"
          type: "string"
          description: """
                       The client's current review digest, as read.
                       """
        ,
          key: "reason"
          type: "string"
          optional: true
          description: """
                       1 to 500 characters, given to the client's owner as written.
                       """
        ]
      result:
        http: "200 OK"
        description: """
                     The client as [Get an OAuth client](#get-an-oauth-client) answers it, with `changed`.
                     """
      errors: [
        key: "stale-resource"
        http: "409"
        description: """
                     The digest is not the current one: nothing was written.
                     """
      ,
        key: "invalid-operation"
        http: "400"
        description: """
                     Nothing to approve (an operator's or a metadata-document client with nothing held), or a row the registration rules now refuse (`invalid-row`; nothing written, `suspend` still works on it).
                     """
      ,
        key: "unknown-resource"
        http: "404"
        description: """
                     No such client, or out of the caller's reach.
                     """
      ,
        key: "concurrent-update"
        http: "409"
        description: """
                     From 2.0.0-rc.94: the row kept changing under the act; nothing written, read it again.
                     """
      ,
        key: "review-conflict-of-interest"
        http: "403"
        description: """
                     #{since96} The session's account owns the client, or is an active delegate of its owner (`data: { clientId, reason }`). #{memberConflict}
                     """
      ,
        key: "not-home-core"
        http: "421"
        description: """
                     #{since96} A session's act sent to a core that is not the owner's home core (`data.check: 'review-conflict'`).
                     """
      ,
        key: "review-conflict-unavailable"
        http: "503"
        description: """
                     #{since96} The owner's delegations #{membersUnavailable} could not be read (`data.check: 'review-conflict'`); nothing done, retry.
                     """
      ]
    ,
      id: "oauth-clients-unvalidate"
      type: "method"
      title: "Withdraw an app review"
      http: "POST /system/admin/oauth/clients/{clientId}/unvalidate"
      description: """
                   Withdraws a developer's client review: it is no longer App Validated. #{notifiedText}

                   #{reviewConflict}

                   #{credential("oauthClients:review", false)}
                   """
      params:
        properties: [
          key: "reason"
          type: "string"
          description: """
                       1 to 500 characters.
                       """
        ]
      result:
        http: "200 OK"
        description: """
                     The client, with `changed`.
                     """
      errors: [
        key: "review-conflict-of-interest"
        http: "403"
        description: """
                     #{since96} The session's account owns the client, or is an active delegate of its owner. #{memberConflict}
                     """
      ,
        key: "not-home-core"
        http: "421"
        description: """
                     #{since96} A session's act sent to a core that is not the owner's home core.
                     """
      ,
        key: "review-conflict-unavailable"
        http: "503"
        description: """
                     #{since96} The owner's delegations #{membersUnavailable} could not be read; retry.
                     """
      ]
    ,
      id: "oauth-clients-suspend"
      type: "method"
      title: "Suspend an OAuth client"
      http: "POST /system/admin/oauth/clients/{clientId}/suspend"
      description: """
                   Stops the client from being served (authorization, consent and refresh refused) until it is resumed. #{notifiedText}

                   From 2.0.0-rc.96 it stays open to an administrator whose account owns the client (for instance on a leaked key), and is served on every core; lifting it ([Resume an OAuth client](#resume-an-oauth-client)) is left to another reviewer.

                   #{credential("oauthClients:review", false)}
                   """
      params:
        properties: [
          key: "reason"
          type: "string"
          description: """
                       1 to 500 characters.
                       """
        ]
      result:
        http: "200 OK"
        description: """
                     The client, with `changed`.
                     """
    ,
      id: "oauth-clients-resume"
      type: "method"
      title: "Resume an OAuth client"
      http: "POST /system/admin/oauth/clients/{clientId}/resume"
      description: """
                   Serves a suspended client again. Refused for a client under review or holding unapproved changes: approve it first. #{notifiedText}

                   #{reviewConflict}

                   #{credential("oauthClients:review", false)}
                   """
      params:
        properties: [
          key: "reason"
          type: "string"
          optional: true
          description: """
                       1 to 500 characters.
                       """
        ]
      result:
        http: "200 OK"
        description: """
                     The client, with `changed`.
                     """
      errors: [
        key: "invalid-operation"
        http: "400"
        description: """
                     The client is under review or holds unapproved changes.
                     """
      ,
        key: "review-conflict-of-interest"
        http: "403"
        description: """
                     #{since96} The session's account owns the client, or is an active delegate of its owner. #{memberConflict}
                     """
      ,
        key: "not-home-core"
        http: "421"
        description: """
                     #{since96} A session's act sent to a core that is not the owner's home core.
                     """
      ,
        key: "review-conflict-unavailable"
        http: "503"
        description: """
                     #{since96} The owner's delegations #{membersUnavailable} could not be read; retry.
                     """
      ]
    ,
      id: "oauth-submission-get"
      type: "method"
      title: "Get a submission"
      http: "GET /system/admin/oauth/clients/{clientId}/submission"
      description: """
                   #{since94} A developer's submission (`oauthApps.submit`): the draft it names, read again in the owner's account and compared with the live client. The content is in the account, so **the owner's home core** serves this route; another core answers `421 not-home-core` (send the request to the account's core: the portal asks the cores it reaches). The region rule comes first: a client out of the caller's reach answers 404 on every core.

                   Recorded in the platform trail (`target: { clientId, draftEventId }`, no content): it reads the owner's account. Not recorded in the account's trail.

                   #{credential("oauthClients:read", false)}
                   """
      params:
        properties: [
          key: "clientId"
          type: "string"
          http:
            text: "set in request path"
          description: """
                       The client id.
                       """
        ]
      result:
        http: "200 OK"
        description: """
                     The client as [Get an OAuth client](#get-an-oauth-client) answers it, plus `submission`.
                     """
        properties: [
          key: "submission"
          type: "object"
          description: """
                       `pending` (`{ digest, submittedAt, by, eventId, eventModified }`, as the client row holds it), `digest` (the review digest of the draft as read now), `matches` (it is still the submitted one), `changedSinceSubmit` (the draft event's `modified` is no longer `pending.eventModified`), `applied` (the live row already holds that content: an app without a standing review applies a submission at once), `fields` and `diff` (the reviewed fields it changes, `{ from, to }`), `audiencesOutsideBound` (audiences of the draft the platform no longer offers in `oauth.clientRegistration.audiences`), `candidate` (the row approving it would write). An approval is possible only while `matches` is `true`, `changedSinceSubmit` `false` and `audiencesOutsideBound` empty.
                       """
        ]
      errors: [
        key: "unknown-resource"
        http: "404"
        description: """
                     No such client, out of the caller's reach, not a developer's client, or no submission waiting.
                     """
      ,
        key: "not-home-core"
        http: "421"
        description: """
                     The owner's account is not on this core (`data.clientId`; the home core is not named).
                     """
      ]
    ,
      id: "oauth-submission-approve"
      type: "method"
      title: "Approve a submission"
      http: "POST /system/admin/oauth/clients/{clientId}/submission/approve"
      description: """
                   #{since94} Applies the submitted draft to the client and records the app review on the content approved (a `statusLog` entry `validate` with the reviewed `fields` changed); held changes are approved as [Approve an OAuth client](#approve-an-oauth-client) does, and `pending` is cleared. Never taken from a draft: the secret, the owner, the origin, the kind, the regions. On the owner's home core only (`421 not-home-core` elsewhere). #{notifiedText}

                   #{reviewConflict}

                   #{credential("oauthClients:review", false)}
                   """
      params:
        properties: [
          key: "clientId"
          type: "string"
          http:
            text: "set in request path"
          description: """
                       The client id.
                       """
        ,
          key: "digest"
          type: "string"
          description: """
                       `pending.digest` of the submission as read.
                       """
        ,
          key: "reason"
          type: "string"
          optional: true
          description: """
                       1 to 500 characters, given to the developer as written.
                       """
        ]
      result:
        http: "200 OK"
        description: """
                     The client after the act, with `changed` and `notified`.
                     """
      errors: [
        key: "invalid-submission"
        http: "400"
        description: """
                     The draft is refused by the registration rules, or lists an audience the platform no longer offers (`data.audiences`): the developer submits again.
                     """
      ,
        key: "unknown-resource"
        http: "404"
        description: """
                     No such client, or out of the caller's reach.
                     """
      ,
        key: "stale-resource"
        http: "409"
        description: """
                     `digest` is not `pending.digest`: a newer submission replaced it.
                     """
      ,
        key: "submission-changed"
        http: "409"
        description: """
                     The draft no longer gives that digest, or is not the event version submitted.
                     """
      ,
        key: "submission-gone"
        http: "409"
        description: """
                     The draft was deleted, trashed, moved or retyped.
                     """
      ,
        key: "no-submission"
        http: "409"
        description: """
                     Withdrawn or decided since it was read.
                     """
      ,
        key: "not-home-core"
        http: "421"
        description: """
                     The owner's account is not on this core (from 2.0.0-rc.96 a session's request also gets `data.check: 'review-conflict'`).
                     """
      ,
        key: "review-conflict-of-interest"
        http: "403"
        description: """
                     #{since96} The session's account owns the client, or is an active delegate of its owner. #{memberConflict}
                     """
      ,
        key: "review-conflict-unavailable"
        http: "503"
        description: """
                     #{since96} The owner's delegations #{membersUnavailable} could not be read; retry.
                     """
      ]
    ,
      id: "oauth-submission-reject"
      type: "method"
      title: "Reject a submission"
      http: "POST /system/admin/oauth/clients/{clientId}/submission/reject"
      description: """
                   #{since94} Clears the submission (`statusLog` entry `reject` with the reason), nothing else: the live version keeps serving. Content already applied at submit (an app without a standing review) stays live: the answer says so with `applied: true`; suspend the client to stop it. Needs no account data: valid on any core with the admin key (but the notice and the mail are written by the owner's home core only); from 2.0.0-rc.96 an administrator session is served by the owner's home core, where the separation of duties is checked. `bin/oauth-client.js reject-submission <clientId> --digest <d> --reason <text>` does the same. #{notifiedText}

                   #{reviewConflict}

                   #{credential("oauthClients:review", false)}
                   """
      params:
        properties: [
          key: "clientId"
          type: "string"
          http:
            text: "set in request path"
          description: """
                       The client id.
                       """
        ,
          key: "digest"
          type: "string"
          description: """
                       `pending.digest` of the submission.
                       """
        ,
          key: "reason"
          type: "string"
          description: """
                       1 to 500 characters, given to the developer as written.
                       """
        ]
      result:
        http: "200 OK"
        description: """
                     The client after the act, with `changed`, `applied` and `notified`.
                     """
      errors: [
        key: "unknown-resource"
        http: "404"
        description: """
                     No such client, or out of the caller's reach.
                     """
      ,
        key: "stale-resource"
        http: "409"
        description: """
                     `digest` is not `pending.digest`.
                     """
      ,
        key: "no-submission"
        http: "409"
        description: """
                     Withdrawn or decided since it was read.
                     """
      ,
        key: "review-conflict-of-interest"
        http: "403"
        description: """
                     #{since96} The session's account owns the client, or is an active delegate of its owner. #{memberConflict}
                     """
      ,
        key: "not-home-core"
        http: "421"
        description: """
                     #{since96} A session's act sent to a core that is not the owner's home core (`data.check: 'review-conflict'`).
                     """
      ,
        key: "review-conflict-unavailable"
        http: "503"
        description: """
                     #{since96} The owner's delegations #{membersUnavailable} could not be read; retry.
                     """
      ]
    ,
      id: "publishers-list"
      type: "method"
      title: "List publishers"
      http: "GET /system/admin/oauth/publishers"
      description: """
                   The publisher rows the caller's grants cover.

                   #{credential("publishers:read", false)}
                   """
      params:
        properties: [
          key: "status"
          type: "string"
          optional: true
          http:
            text: "query parameter"
          description: """
                       `none`, `pending`, `validated` or `suspended`.
                       """
        ,
          key: "limit"
          type: "number"
          optional: true
          http:
            text: "query parameter"
          description: """
                       1 to 1000.
                       """
        ,
          key: "skip"
          type: "number"
          optional: true
          http:
            text: "query parameter"
          description: """
                       Rows to skip.
                       """
        ]
      result:
        http: "200 OK"
        properties: [
          key: "publishers"
          type: "array of objects"
          description: """
                       Per publisher: `userId`, `status`, `displayName`, `regions`, `updatedAt`; from 2.0.0-rc.94 also `agreement` (the developer terms the account accepted), and a stored row that cannot be read as `{ userId, unreadable: true }`, to a reader at scope `platform` and without a `status` filter.
                       """
        ]
    ,
      id: "publishers-get"
      type: "method"
      title: "Get a publisher"
      http: "GET /system/admin/oauth/publishers/{userId}"
      description: """
                   #{credential("publishers:read", false)}
                   """
      result:
        http: "200 OK"
        properties: [
          key: "publisher"
          type: "object"
          description: """
                       `userId`, `status`, `displayName`, `regions`, `updatedAt` and `statusLog` (the last 50 decisions: `{ at, by, from, to, reason }`). From 2.0.0-rc.94: `agreement` (`{ version, acceptedAt }`), the account's own requests in `statusLog` (reason `request`, at most 10 kept), and `{ userId, unreadable: true }` for a stored row that cannot be read, to a reader at scope `platform` (404 to others).
                       """
        ]
      errors: [
        key: "unknown-resource"
        http: "404"
        description: """
                     No such publisher row, or out of the caller's reach.
                     """
      ]
    ,
      id: "publishers-set"
      type: "method"
      title: "Decide about a publisher"
      http: "PUT /system/admin/oauth/publishers/{userId}"
      description: """
                   Sets a publisher's status: `validated` makes its apps Publisher Validated, on every core, from their next consent offer or refresh. Creating a row (none stored yet) needs a grant at scope `platform`; a reviewer scoped to a region decides only the rows assigned to its region, and may only leave them in regions it covers. Suspending a publisher does not un-validate its reviewed apps: suspend each such client to stop it.

                   **From 2.0.0-rc.94, possibly breaking for review tools:** an account writes its own publisher row when it asks for a validation (`oauthPublisher.request`, with the name it asks for). So a decision `validated` on a row `none` or `pending` must say what the reviewer saw: `displayName` (the name validated) or `ifUpdatedAt` (the row's `updatedAt` as read); with neither it answers `400`. Any decision may carry `ifUpdatedAt`. The trail's `diff` records the name before and after. A decision keeps the row's `agreement`. A change of status is noticed to an account that entered the developer space itself (accepted the developer terms, asked for a validation, or holds a developer client), on its home core; about any other account it is recorded only. #{notifiedText}

                   From 2.0.0-rc.96, for an administrator session, separation of duties: a decision about the session's own account, or about an account it is an active delegate of or, from 2.0.0-rc.98, holds an active membership of (a team member of a group account) or is an active delegate of a member of (a member whose account is on the publisher account's home core), is refused (`403 review-conflict-of-interest`, `data: { publisherUserId, reason }`), and a session's decision is served by the publisher account's home core only (`421 not-home-core` with `data.check: 'review-conflict'` elsewhere). See [Separation of duties](/customer-resources/oauth-review/#separation-of-duties).

                   #{credential("publishers:review", false)}
                   """
      params:
        properties: [
          key: "userId"
          type: "string"
          http:
            text: "set in request path"
          description: """
                       The publisher's account id.
                       """
        ,
          key: "status"
          type: "string"
          description: """
                       `none`, `pending`, `validated` or `suspended`.
                       """
        ,
          key: "displayName"
          type: "string"
          optional: true
          description: """
                       At most 128 characters, answered to consent screens once validated. Left out: kept; `null`: removed.
                       """
        ,
          key: "regions"
          type: "array of strings"
          optional: true
          description: """
                       The regions the publisher is assigned to. Left out: kept; `null`: removed.
                       """
        ,
          key: "reason"
          type: "string"
          description: """
                       1 to 500 characters, given to the publisher as written.
                       """
        ,
          key: "ifUpdatedAt"
          type: "number"
          optional: true
          description: """
                       #{since94} The `updatedAt` of the row as read: the decision is made only while the row is unchanged, else `409 stale-resource`.
                       """
        ,
          key: "replaceUnreadable"
          type: "boolean"
          optional: true
          description: """
                       #{since94} `true` replaces a stored row that cannot be read (its trail and agreement are lost; the new trail entry says `from: unreadable`). Only from a reviewer at scope `platform`.
                       """
        ]
      result:
        http: "200 OK"
        properties: [
          key: "publisher"
          type: "object"
          description: """
                       The row after the decision, with its `statusLog`.
                       """
        ,
          key: "notified"
          type: "object"
          optional: true
          description: """
                       #{since94} `{ event, mail }`: what was left in the account.
                       """
        ]
      errors: [
        key: "invalid-parameters-format"
        http: "400"
        description: """
                     A malformed parameter, or `regions` outside the reviewer's reach; from 2.0.0-rc.94, `validated` on a row `none` or `pending` without `displayName` nor `ifUpdatedAt`.
                     """
      ,
        key: "invalid-operation"
        http: "400"
        description: """
                     #{since94} The stored row cannot be read (`data.unreadable: true`): repeat with `replaceUnreadable: true` at scope `platform`.
                     """
      ,
        key: "stale-resource"
        http: "409"
        description: """
                     #{since94} The row changed since `ifUpdatedAt`.
                     """
      ,
        key: "concurrent-update"
        http: "409"
        description: """
                     #{since94} The row kept changing under the decision; nothing written, read it again.
                     """
      ,
        key: "unknown-resource"
        http: "404"
        description: """
                     Out of the caller's reach.
                     """
      ,
        key: "review-conflict-of-interest"
        http: "403"
        description: """
                     #{since96} The session's account is the publisher, or an active delegate of it. From 2.0.0-rc.98 also when it holds an active membership of the publisher account (`data.reason` `member-of-owner`, or `membership-unverified`), or is an active delegate of such a member whose account is on the publisher account's home core (`delegate-of-member`, or `member-delegation-unverified`).
                     """
      ,
        key: "not-home-core"
        http: "421"
        description: """
                     #{since96} A session's decision sent to a core that is not the publisher account's home core (`data.check: 'review-conflict'`).
                     """
      ,
        key: "review-conflict-unavailable"
        http: "503"
        description: """
                     #{since96} The publisher account's delegations #{membersUnavailable} could not be read; retry.
                     """
      ]
    ]
  ,
    id: "openid-connect-signing-keys"
    title: "OpenID Connect signing keys"
    description: """
                 #{since111} The OpenID Connect signing keys of the platform: one sealed row of the platform store, `oauth.signingKeys`, read at each use by every core that applies it (no restart), so that every core publishes the same JWK Set and signs with the same first key. **The first stored key turns OpenID Connect on on every core that applies the row** (the `openid` scope, the discovery document and the JWK Set); a core that keeps its own file keys pins the key (`platform.configStore.localOnly: [oauth.signingKeys]`). A key is generated on the core and sealed under the key root: **no route takes or returns a private key**, the views give the `kid` and the RFC 7638 thumbprint. The generic `PUT` of the key is refused (`409 oauth-signing-keys-use-acts`); its `DELETE` stays. A key that exists already is stored from a core's shell (`node bin/platform-config.js signing-keys adopt`). The same acts from a core's shell: `node bin/platform-config.js signing-keys status | generate | promote <kid> | retire <kid> [--force]`, which works while the API is down. See [OpenID Connect signing keys](/customer-resources/platform-configuration/#openid-connect-signing-keys-one-set-per-platform).

                 The acts (generate, promote, retire) need, in order: the lockdown of `oauthClients` and of the key not set (`403 admin-lockdown-capability`, `admin-lockdown-key`), `config:security` and `oauthClients:write` from a grant at scope `platform` (`403 forbidden`, `data.permission`), the key not pinned on this core (`403 platform-config-pinned`), the refusals of any secret write (`platform-config-secrets-off`, `platform-config-key-root-unset`), and a recent second factor. **The core enforces the waits** (`force: true` lifts every refusal but the full row, and is recorded in the audit and the platform trail, with `overridden`): a promote is refused less than 300 s plus two polls of the platform store after the key was generated, a retire less than `oauth.idTokenTTL` plus two polls plus a minute after the key stopped signing, and both while a core has not loaded the current revision; generate and promote while a core runs a release that does not read the row; the first generate while this core's files hold keys (adopt them first); every act while a change of the key root is declared. Each act answers the view of [Get the signing keys](#get-the-signing-keys), plus `action`, `kid`, `thumbprint`, `rev`, `overridden` when forced, and `warnings` (the first key turns OpenID Connect on; no key left; a forced act during a change of the key root). Recorded under the audit methods `system.oauthSigningKeys.get`, `.generate`, `.promote` and `.retire` (kids and thumbprints only).
                 """
    sections: [
      id: "oauth-signing-keys-get"
      type: "method"
      title: "Get the signing keys"
      http: "GET /system/admin/oauth/signing-keys"
      description: """
                   #{since111} The stored keys, the keys this core uses, the waits and each core's readiness. Never a private key.

                   #{credential("config:read", false)}
                   """
      result:
        http: "200 OK"
        properties: [
          key: "stored"
          type: "array of objects"
          description: """
                       The stored keys, the one that signs first: `{ kid, thumbprint, signing, createdAt, signingSince?, signedUntil? }`; `null` when the row does not open on this core (`storedNotOpened` then says why).
                       """
        ,
          key: "effective"
          type: "array of objects"
          description: """
                       The keys this core uses now: `{ kid, thumbprint, signing, source }`, `source` `store` or `files` (`effectiveProblem` when they do not load).
                       """
        ,
          key: "applied"
          type: "boolean"
          description: """
                       Whether this core applies the stored row; when not, `notApplied` and `notAppliedReason` say why. `pinnedLocal`: this core pins the key.
                       """
        ,
          key: "oidc"
          type: "boolean"
          description: """
                       Whether OpenID Connect is on on this core (it uses at least one key).
                       """
        ,
          key: "waits"
          type: "object"
          description: """
                       `{ publishSeconds, retireSeconds }`, the waits before a promote and a retire, with `idTokenTTL`.
                       """
        ,
          key: "cores"
          type: "array of objects"
          description: """
                       Each core of the platform: `{ coreId, release, readsRow, rev, behind }` (whether its release reads the row, the revision it loaded, whether it is behind the current one).
                       """
        ,
          key: "keyRootChangeDeclared"
          type: "boolean"
          description: """
                       Whether a change of the key root is declared (every act is then refused unless forced).
                       """
        ,
          key: "rev"
          type: "number"
          description: """
                       The current platform revision, for `ifRev`. With a row also `fingerprint`, `updatedAt` and `updatedBy`; and `coreId`, the core that answered.
                       """
        ]
    ,
      id: "oauth-signing-keys-generate"
      type: "method"
      title: "Generate a signing key"
      http: "POST /system/admin/oauth/signing-keys/generate"
      description: """
                   #{since111} A new RSA-3072 key generated on this core, appended to the row: published, not signing (the only key signs at once). At most 4 keys.

                   #{credential("config:write", false)} Also `config:security` and `oauthClients:write` from a grant at scope `platform` (role `owner`). #{stepUp}
                   """
      params:
        properties: [
          key: "force"
          type: "boolean"
          optional: true
          description: """
                       `true`: lift the waits and the refusals below but `oauth-signing-keys-full` (recorded).
                       """
        ,
          key: "ifRev"
          type: "number"
          optional: true
          description: """
                       Act only while the platform revision is this one, else `409 platform-config-rev-moved`.
                       """
        ]
      result:
        http: "200 OK"
        properties: [
          key: "kid"
          type: "string"
          description: """
                       The new key's id, with `thumbprint`, and the view of [Get the signing keys](#get-the-signing-keys).
                       """
        ]
      errors: [
        key: "oauth-signing-keys-full"
        http: "409"
        description: """
                     The row holds 4 keys (`data.max`): retire one first. Not lifted by `force`.
                     """
      ,
        key: "oauth-signing-keys-cores-behind"
        http: "409"
        description: """
                     A core of the platform runs a release that does not read the row (`data.cores`): it would publish a JWK Set without the stored keys. Upgrade it first, or force it.
                     """
      ,
        key: "oauth-signing-keys-files-not-adopted"
        http: "409"
        description: """
                     The first key while this core's files hold some (`data.count`): adopt them first (`signing-keys adopt` on the shell of each core whose files hold keys), or force it.
                     """
      ,
        key: "platform-config-key-root-change-declared"
        http: "409"
        description: """
                     A change of the key root is declared (`data.key`): the row is sealed under the key root. Repeat with `force: true` (warned and recorded), or after the change.
                     """
      ,
        key: "platform-config-secret-unreadable"
        http: "409"
        description: """
                     The stored row does not open on this core (`data.reason`): it is never changed partly. Act through a core that opens it.
                     """
      ,
        key: "platform-config-rev-moved"
        http: "409"
        description: """
                     The platform revision is no longer `ifRev` (`data.rev`): read again, then repeat.
                     """
      ]
    ,
      id: "oauth-signing-keys-promote"
      type: "method"
      title: "Promote a signing key"
      http: "POST /system/admin/oauth/signing-keys/promote"
      description: """
                   #{since111} Moves a key first: it signs from then on; the former one stays published.

                   #{credential("config:write", false)} Also `config:security` and `oauthClients:write` from a grant at scope `platform` (role `owner`). #{stepUp}
                   """
      params:
        properties: [
          key: "kid"
          type: "string"
          description: """
                       The stored key to promote.
                       """
        ,
          key: "force"
          type: "boolean"
          optional: true
          description: """
                       `true`: lift the waits and the refusals below (recorded).
                       """
        ,
          key: "ifRev"
          type: "number"
          optional: true
          description: """
                       Act only while the platform revision is this one, else `409 platform-config-rev-moved`.
                       """
        ]
      result:
        http: "200 OK"
        properties: [
          key: "kid"
          type: "string"
          description: """
                       The key promoted, with `thumbprint`, and the view of [Get the signing keys](#get-the-signing-keys).
                       """
        ]
      errors: [
        key: "invalid-operation"
        http: "400"
        description: """
                     The key already signs.
                     """
      ,
        key: "unknown-resource"
        http: "404"
        description: """
                     No stored key has this `kid`.
                     """
      ,
        key: "oauth-signing-key-not-published"
        http: "409"
        description: """
                     Less than 300 s plus two polls of the platform store (`platform.configPollSeconds`) since the key was generated, or a core has not loaded the current revision (`data.secondsLeft`, `data.cores`): relying parties may not hold it yet. Promote it then, or force it.
                     """
      ,
        key: "oauth-signing-keys-cores-behind"
        http: "409"
        description: """
                     A core of the platform runs a release that does not read the row (`data.cores`). Upgrade it first, or force it.
                     """
      ,
        key: "platform-config-key-root-change-declared"
        http: "409"
        description: """
                     A change of the key root is declared (`data.key`). Repeat with `force: true` (warned and recorded), or after the change.
                     """
      ,
        key: "platform-config-rev-moved"
        http: "409"
        description: """
                     The platform revision is no longer `ifRev` (`data.rev`): read again, then repeat.
                     """
      ]
    ,
      id: "oauth-signing-keys-retire"
      type: "method"
      title: "Retire a signing key"
      http: "POST /system/admin/oauth/signing-keys/retire"
      description: """
                   #{since111} Removes a key that does not sign; a key that never signed retires at once. The last key only forced: OpenID Connect is then off on the cores that apply the row, the others use their files' keys again.

                   #{credential("config:write", false)} Also `config:security` and `oauthClients:write` from a grant at scope `platform` (role `owner`). #{stepUp}
                   """
      params:
        properties: [
          key: "kid"
          type: "string"
          description: """
                       The stored key to retire.
                       """
        ,
          key: "force"
          type: "boolean"
          optional: true
          description: """
                       `true`: lift the waits and the refusals below (recorded); for a compromised key, retire it now.
                       """
        ,
          key: "ifRev"
          type: "number"
          optional: true
          description: """
                       Act only while the platform revision is this one, else `409 platform-config-rev-moved`.
                       """
        ]
      result:
        http: "200 OK"
        properties: [
          key: "kid"
          type: "string"
          description: """
                       The key retired, with `thumbprint`, and the view of [Get the signing keys](#get-the-signing-keys).
                       """
        ]
      errors: [
        key: "invalid-operation"
        http: "400"
        description: """
                     The key signs while another key is stored: promote another first.
                     """
      ,
        key: "unknown-resource"
        http: "404"
        description: """
                     No stored key has this `kid`.
                     """
      ,
        key: "oauth-signing-key-in-use"
        http: "409"
        description: """
                     Less than `oauth.idTokenTTL` plus two polls plus a minute since the key stopped signing, or a core has not loaded the current revision (it may still sign with it), or the last key (`data.secondsLeft`, `data.last`, `data.cores`). Retire it then, or force it.
                     """
      ,
        key: "platform-config-key-root-change-declared"
        http: "409"
        description: """
                     A change of the key root is declared (`data.key`). Repeat with `force: true` (warned and recorded), or after the change.
                     """
      ,
        key: "platform-config-rev-moved"
        http: "409"
        description: """
                     The platform revision is no longer `ifRev` (`data.rev`): read again, then repeat.
                     """
      ]
    ]
  ,
    id: "portal"
    title: "Portal"
    description: """
                 What the [platform portal](/customer-resources/portal/) reads. How a core exposes it: [Serving the portal](/customer-resources/portal-serving/).
                 """
    sections: [
      id: "portal-settings"
      type: "method"
      title: "Get the portal settings"
      http: "GET /system/portal/settings"
      description: """
                   #{since92} What the portal shows on this platform, from `portal.*`. No credential, nothing secret. A call with an `Origin` follows the origin rule.
                   """
      result:
        http: "200 OK"
        properties: [
          key: "contract"
          type: "number"
          description: """
                       The portal contract this core implements.
                       """
        ,
          key: "spaces"
          type: "array of strings"
          description: """
                       `portal.spaces` (default `admin`, `developer`).
                       """
        ,
          key: "modules"
          type: "object"
          description: """
                       `disabled` and `order`: module ids from `portal.modules.disabled` and `portal.modules.order`.
                       """
        ,
          key: "developer"
          type: "object"
          optional: true
          description: """
                       #{since94} The app registration policy, so the developer space knows it without a session: `registration` (`curated` or `delegated`, the mode in force) and `whoMayRegister`. Without it, registration counts as `curated`.
                       """
        ]
    ,
      id: "portal-context"
      type: "method"
      title: "Get the portal context"
      http: "GET /system/admin/portal/context"
      description: """
                   #{sinceSetup} What the caller may do on the core that answers. Not audited; answered with `Cache-Control: no-store`.

                   **Credential:** any administrator subject: the admin key (also under `break-glass`), an administrator session, or a setup session.
                   """
      result:
        http: "200 OK"
        properties: [
          key: "portalContext"
          type: "object"
          description: """
                       `core` (`id`, `url` with a trailing slash, an empty string when the core knows no address), `setup` (`state`), `subject` (`kind`: `key`, `session` or `setup`; `userId`, `permissions`, `denied`), `capabilities` (the capabilities this core offers, without those its lockdown hides; from 2.0.0-rc.93 followed by the platform's own names of `portal.customCapabilities`, `x-<name>`, which gate the platform's own portal modules and no server route: see [custom capabilities](/customer-resources/portal-modules/#custom-capabilities)), `portal` (`url`, `setupPageUrl`), `adminSession` (`ttlMinutes`, `stepUpMinutes`, `mfaRequired`), and when they say something, `lockdown` (`capabilities`: `{ <capability>: readonly | hidden }`, `platformConfig.readonly`) and `localPolicy`.
                       """
        ]
    ]
  ,
    id: "cores"
    title: "Cluster and cores"
    sections: [
      id: "list-cores"
      type: "method"
      title: "List cores"
      http: "GET /system/admin/cores"
      description: """
                   Lists the cluster's cores with a per-core user count.

                   #{credential("cores:read", true)}
                   """
      result:
        http: "200 OK"
        properties: [
          key: "cores"
          type: "array of objects"
          description: """
                       One entry per core: `id`, `url`, `hosting` (or null), `available` (boolean: the core takes new accounts), `userCount`; from 2.0.0-rc.99 also `release` (the open-pryv.io version the core recorded at its last start, or `null`) and `secretFingerprints`. From 2.0.0-rc.108, on a platform without `dns.domain`, the `url` of a core that joined moments ago is read from its platform row, so it is listed at once (before, this core's own URL could be shown for it).

                       #{since106} Also why a core is closed to new accounts, and where it sits in the hierarchy: `closed` (an administrator closed it with [Open or close a core to new accounts](#open-or-close-a-core-to-new-accounts); then `closedAt`, milliseconds since the epoch, and `closedBy`, the administrator's account id, or `admin-key` or `setup`), `closedInFiles` (`core.available: false` in the core's own files), `joined` (the core started and joined the platform; a pre-registered core has not), `place` (`{ region, zone }` of the core's hosting in the `hostings` hierarchy the answering core reads, or `null`) and `hierarchy` (whether there is a hierarchy at all, so that a hosting the hierarchy does not list is told from no hierarchy).

                       `secretFingerprints` maps the platform-wide secrets of the core's own files to 8 hex characters computed from the secret: two cores that show the same fingerprint hold the same value, a core that differs holds another one. No value leaves a core. Keys: `auth.adminAccessKey`, `auth.filesReadTokenSecret`, `platform.piiHmacKey`, `letsEncrypt.atRestKey`, `letsEncrypt.atRestKeyPrevious` (from 2.0.0-rc.114, while set: see [Rotating the at-rest key](/customer-resources/ssl-certificate/#rotating-the-at-rest-key-letsencryptatrestkeyprevious)), `cluster.peerKey`, `accountErasure.ledger.hmacKey`, `storages.engines.rqlite.auth.password`. A key is absent when the secret is not set on that core, or is too weak to fingerprint (shorter than 16 characters, a placeholder, or a value published for development). Answered to the holders of `config:security` at scope `platform` (the admin key included); `{}` for anyone else, and for a core of an earlier release. See [Comparing the secrets of the cores](/customer-resources/platform-configuration/#comparing-the-secrets-of-the-cores).

                       #{since109} `secretsKey` (boolean, to everyone): whether the core has a usable `core.secretsKey`, so that its own [secrets](/customer-resources/platform-configuration/#secrets-in-the-platform-store) can be written; `false` for a core of an earlier release. `secretsKeySharedWith` (array of core ids): the other cores that publish the same check of their `core.secretsKey` (a configuration file copied between cores: each would open the other's secrets); always empty on a sound platform. Answered to the holders of `config:security` at scope `platform`, `[]` for anyone else. The check itself (8 hex characters, never the key) is not answered.

                       #{since114} `nodeCertNotAfter` (the end of the validity of the core's [node certificate](/customer-resources/single-node-to-cluster/#node-certificates-lifetime-renewal-and-reissue), milliseconds since the epoch; `null` when the core does not publish it, a core of an earlier release for one) and `caHolder` (boolean: the core holds the cluster CA, where the other cores renew their node certificates). Each core writes both in its platform row at its start, and `nodeCertNotAfter` again after each renewal.
                       """
        ]
    ,
      id: "core-restart-workers"
      type: "method"
      title: "Restart a core's workers"
      http: "POST /system/admin/core/restart-workers"
      description: """
                   #{since99} Restarts the API and HFS workers of **the core that answers**, one at a time, without stopping the core: it applies a change of a platform configuration key with `appliesAt: restart`. Takes no parameter. Answered at once; read the progress with [Get the state of a workers restart](#get-the-state-of-a-workers-restart). See [Restarting the workers of a core](/customer-resources/platform-configuration/#restarting-the-workers-of-a-core) for what users notice.

                   The settings the master process reads, and the previews worker, are not restarted: restart the service on the host for those.

                   Recorded in the platform trail (`system.coreWorkers.restart`, target the core id). Answered with `Cache-Control: no-store`.

                   #{credential("cores:write", false)} `cores:write` comes only from a grant at scope `platform` (roles `owner` and `operator`). #{stepUp}
                   """
      result:
        http: "200 OK"
        properties: [
          key: "coreId"
          type: "string"
          description: """
                       The core whose workers are restarted.
                       """
        ,
          key: "restart"
          type: "object"
          description: """
                       The state, as [Get the state of a workers restart](#get-the-state-of-a-workers-restart) answers it: `state: running`.
                       """
        ]
      errors: [
        key: "core-restart-running"
        http: "409"
        description: """
                     A restart is already running on this core (or its service is stopping): `data.coreId`, and the state in `data.restart`. Wait for it to end.
                     """
      ,
        key: "core-restart-unavailable"
        http: "503"
        description: """
                     Without `data.noAnswer`: this core runs as a single process, without a master that could restart workers: restart the service on its host. With `data.noAnswer: true`: the master did not answer within 3 seconds and **may still start the restart**: read the state before asking again. `data.coreId` in both cases.
                     """
      ,
        key: "forbidden"
        http: "403"
        description: """
                     A session without a recent second factor (`data.stepUp: true`).
                     """
      ,
        key: "admin-lockdown-capability"
        http: "403"
        description: """
                     This core's lockdown of `cores` refuses it.
                     """
      ]
    ,
      id: "core-restart-workers-get"
      type: "method"
      title: "Get the state of a workers restart"
      http: "GET /system/admin/core/restart-workers"
      description: """
                   #{since99} The state of the current or last workers restart of **the core that answers**. Takes no parameter. Not audited. Answered with `Cache-Control: no-store`.

                   The state is kept in the memory of the core's master process. Once a restart started it never reads `idle` again on that master, so after your `POST`: `idle` with a `masterStartedAt` later than the `POST` means that the service itself was restarted meanwhile (which replaced every worker); `idle` with an earlier `masterStartedAt` means that no restart was started.

                   #{credential("cores:read", false)}
                   """
      result:
        http: "200 OK"
        properties: [
          key: "coreId"
          type: "string"
          description: """
                       The core that answers.
                       """
        ,
          key: "restart"
          type: "object"
          description: """
                       `state`:
                       - `idle`: no restart since the master started;
                       - `running`: in progress;
                       - `done`: every worker was replaced;
                       - `failed`: stopped, the reason in `error`; the workers not replaced yet keep serving;
                       - `unavailable`: the core has no master, or its master did not answer within 3 seconds (no other field).

                       Except for `unavailable`, `masterStartedAt` says when the master process started; once a restart started, `startedAt`, `total` (workers to replace) and `replaced` (replaced so far); once it ended, `finishedAt`. Times in milliseconds since the epoch.
                       """
        ]
    ,
      id: "core-set-availability"
      type: "method"
      title: "Open or close a core to new accounts"
      http: "PUT /system/admin/cores/{coreId}/availability"
      description: """
                   #{since106} Closes a core to new accounts, or opens it again, from any core (a core that is down can be closed from another one). A closed core is no longer chosen for a registration and [Get hostings](/reference-system/#get-hostings) counts it as unavailable; its accounts keep working as before. The closure is recorded in the core's entry of the platform store (`closed`, with when and by whom) and kept over the restarts of a core of this release or later. See [Closing a core to new accounts](/customer-resources/platform-configuration/#closing-a-core-to-new-accounts).

                   `core.available: false` in a core's own files still wins: such a core cannot be opened here. Closing a core already closed keeps its first `closedAt` and `closedBy`; opening a core that is open changes nothing.

                   **What it does not change:** the registration itself. On a single-core platform registrations still create accounts on the core, and with every core closed a registration that asks no hosting still lands on the core that receives it: the answer's `warnings` says so in both cases. A core of an earlier release rewrites its entry without the closure at its next start, and `bin/bootstrap.js new-core --replace` writes a fresh entry (its join acknowledgement opens the replacement).

                   Recorded in the platform trail (`system.cores.setAvailability`, target the core id, with `available` and `closed` before and after). Answered with `Cache-Control: no-store`.

                   #{credential("cores:write", false)} The session also needs `cores:availability`; both come only from a grant at scope `platform` (roles `owner` and `operator`). #{stepUp} The lockdown of `cores` refuses it, and so does a lockdown that refuses the permission `cores:availability` (the `gitops` profile does).
                   """
      params:
        properties: [
          key: "coreId"
          type: "string"
          http:
            text: "set in request path"
          description: """
                       The core's id, as [List cores](#list-cores) lists it.
                       """
        ,
          key: "available"
          type: "boolean"
          description: """
                       `false` closes the core to new accounts, `true` opens it.
                       """
        ]
      result:
        http: "200 OK"
        properties: [
          key: "core"
          type: "object"
          description: """
                       The core after the call, read back from the platform store: `id`, `available`, `closed`, `closedAt` and `closedBy` (when an administrator closed it), `closedInFiles`, `joined`, as in [List cores](#list-cores).
                       """
        ,
          key: "warnings"
          type: "array of strings"
          optional: true
          description: """
                       When the closure does not keep new accounts out: the platform runs a single core, or every core is now closed.
                       """
        ]
      errors: [
        key: "invalid-parameters-format"
        http: "400"
        description: """
                     The body is not `{ "available": true | false }`.
                     """
      ,
        key: "forbidden"
        http: "403"
        description: """
                     A session without `cores:availability` from a grant at scope `platform` (`data.permission: "cores:availability"`), or without a recent second factor (`data.stepUp: true`).
                     """
      ,
        key: "admin-lockdown-capability"
        http: "403"
        description: """
                     This core's lockdown of `cores` refuses it.
                     """
      ,
        key: "admin-lockdown-permission"
        http: "403"
        description: """
                     This core's lockdown refuses the permission `cores:availability` (`data.permission`), as the `gitops` profile does: there, each core's `core.available` decides.
                     """
      ,
        key: "unknown-resource"
        http: "404"
        description: """
                     No core of that id.
                     """
      ,
        key: "core-not-joined"
        http: "409"
        description: """
                     Opening a core that did not join the platform yet (`data.coreId`): its join acknowledgement opens it.
                     """
      ,
        key: "core-closed-in-files"
        http: "409"
        description: """
                     Opening a core whose own files say `core.available: false` (`data.coreId`): change them on that core and restart it.
                     """
      ]
    ,
      id: "ack-core"
      type: "method"
      title: "Acknowledge a core (bootstrap)"
      http: "POST /system/admin/cores/ack"
      description: """
                   Called by a freshly bootstrapped core to acknowledge joining the cluster. Flips the core to `available: true` and returns a cluster snapshot. #{since106} The core is opened unless its own files say `core.available: false` or an administrator closed it ([Open or close a core to new accounts](#open-or-close-a-core-to-new-accounts)). **Authenticated by a one-time join token in the request body**, not the admin key. Operators normally trigger this indirectly via `bin/bootstrap.js`.

                   #{since114} Used only by a core that joins with a bundle of the earlier form (version 7 or below, issued by a CA holder of an earlier release); a bundle of version 8 joins through [Join a core (certificate request)](#join-a-core-certificate-request). The route stays until the next major release.
                   """
      result:
        http: "200 OK"
        description: """
                     Cluster snapshot from the bootstrap handler.
                     """
    ,
      id: "join-core"
      type: "method"
      title: "Join a core (certificate request)"
      http: "POST /system/admin/cores/join"
      description: """
                   #{since114} Served by the core that holds the cluster CA (the CA holder). A core joining with a bundle of version 8 (`bin/master.js --bootstrap <bundle>`) sends a certificate request for a node key it generated itself, and receives its node certificate and the platform secrets. Operators never call it directly: `bin/bootstrap.js new-core` writes the bundle that names it, and `bin/bootstrap.js request-cert` uses it with a reissue token. See [How adding a core works](/customer-resources/single-node-to-cluster/#how-adding-a-core-works).

                   **Credential:** none of the `/system` credentials. The request is authenticated by an HMAC-SHA256 under a key derived from the one-time join token the bundle (or the reissue file of `bin/bootstrap.js reissue-cert`) carries; the token itself never travels. An admin key sent with it changes nothing.

                   **One token, one request.** The same request is answered again for 10 minutes, 4 answers in all, so a joining core can retry a lost answer; any other request with a used token is refused. The request time must be within 5 minutes of the CA holder's clock. The certificate's names are those fixed when the token was issued, never taken from the request; its lifetime is `cluster.ca.nodeCertDays` (30 days by default).

                   An accepted join is recorded in the platform trail as `system.cores.join`, with the core id and the issued certificate's fingerprint and serial (`replay: true` when the same request was answered again, `reissue: true` for a reissue, `liftedRemovalAt` for a new join of a core removed with `bin/bootstrap.js remove-core`). A refusal is a log line of the CA holder (none for a 429), never a stored record.
                   """
      params:
        properties: [
          key: "v"
          type: "number"
          description: """
                       `1`.
                       """
        ,
          key: "tokenId"
          type: "string"
          description: """
                       The public id of the join token.
                       """
        ,
          key: "coreId"
          type: "string"
          description: """
                       The id of the joining core, the one the token was issued for.
                       """
        ,
          key: "csrPem"
          type: "string"
          description: """
                       The certificate request (PKCS#10, PEM) for the joining core's node key: an EC P-256 key, subject `CN=<coreId>`, self-signed.
                       """
        ,
          key: "ephPub"
          type: "string"
          description: """
                       The joining core's ephemeral X25519 public key, to which the answer is encrypted.
                       """
        ,
          key: "ts"
          type: "number"
          description: """
                       The request time, milliseconds since the epoch.
                       """
        ,
          key: "nonce"
          type: "string"
          description: """
                       A random value of this request.
                       """
        ,
          key: "mac"
          type: "string"
          description: """
                       HMAC-SHA256, under a key derived from the token, over the token id, the core id, the SHA-256 of the request, the ephemeral key, the time and the nonce.
                       """
        ]
      result:
        http: "200 OK"
        properties: [
          key: "v"
          type: "number"
          description: """
                       `1`.
                       """
        ,
          key: "issEphPub"
          type: "string"
          description: """
                       The CA holder's ephemeral X25519 public key.
                       """
        ,
          key: "iv"
          type: "string"
        ,
          key: "ciphertext"
          type: "string"
          description: """
                       The grant, encrypted with AES-256-GCM to the joining core's ephemeral key and the token, and bound to this request: the joining core's node certificate, the CA certificate, the platform secrets the CA holder runs with at that moment, the platform's cores and the CA holder's URL (for a reissue token: the node certificate and the CA certificate only, no secret). Whatever ends TLS in front of the CA holder sees no token and no secret, and cannot swap the request.
                       """
        ,
          key: "tag"
          type: "string"
        ]
      errors: [
        key: "invalid-body"
        http: "400"
        description: """
                     The body is not of the shape above.
                     """
      ,
        key: "join-refused"
        http: "401"
        description: """
                     Every other refusal, with one answer (the reason is in the CA holder's log): an unknown, expired, revoked or used token, a request that does not verify, a token issued for another core id, a core not pre-registered or removed, a request time outside 5 minutes. A refused request does not use up the token.
                     """
      ,
        key: "too-many-attempts"
        http: "429"
        description: """
                     The address sent 20 refused requests within 10 minutes (with `Retry-After`), until that window ends. The budget is shared with [Renew a node certificate](#renew-a-node-certificate).
                     """
      ,
        key: "ca-unavailable"
        http: "503"
        description: """
                     This core cannot sign now: no readable cluster CA (its CA directory must be readable by the server's user), or not the CA its rqlited trusts, or no usable platform secrets. The token is left unused.
                     """
      ]
    ,
      id: "renew-node-cert"
      type: "method"
      title: "Renew a node certificate"
      http: "POST /system/admin/cores/cert"
      description: """
                   #{since114} Served by the CA holder. Each core's master renews its own node certificate with it (at boot and every 12 hours, once a third of the certificate's lifetime has passed), for a new key generated on the core; the CA holder signs its own renewal locally. Operators never call it directly. See [Node certificates: lifetime, renewal and reissue](/customer-resources/single-node-to-cluster/#node-certificates-lifetime-renewal-and-reissue).

                   **Credential:** proof of possession. `sig` is an ECDSA-SHA256 signature by the core's current node key over the request's fields and the host it is sent to. No admin key, no token. The current certificate must be issued by this cluster CA, for that core id, valid now (no grace for an expired one: use `bin/bootstrap.js reissue-cert` and `request-cert`), the core registered and not removed, the request time within 5 minutes.

                   **One new key per certificate.** A certificate already renewed for another key is refused and logged as `node-cert-fork` (two holders of one node key); the same key asking again gets the certificate already issued (a lost answer: nothing signed again). **One live line of certificates per core id:** after a join or a reissue, a certificate issued to that core id before it is refused and logged as `node-cert-superseded`; a certificate issued by an earlier release is accepted once per core id.

                   An accepted renewal is recorded in the platform trail as `system.cores.cert`, with the core id, the new certificate's fingerprint and serial and the renewed one's fingerprint (`repeated: true` when answered again); a refusal is a log line.
                   """
      params:
        properties: [
          key: "v"
          type: "number"
          description: """
                       `1`.
                       """
        ,
          key: "coreId"
          type: "string"
        ,
          key: "certPem"
          type: "string"
          description: """
                       The core's current node certificate (PEM).
                       """
        ,
          key: "csrPem"
          type: "string"
          description: """
                       The certificate request for the new key (PKCS#10, PEM).
                       """
        ,
          key: "ts"
          type: "number"
          description: """
                       The request time, milliseconds since the epoch.
                       """
        ,
          key: "nonce"
          type: "string"
        ,
          key: "sig"
          type: "string"
          description: """
                       The signature by the current node key (proof of possession).
                       """
        ]
      result:
        http: "200 OK"
        properties: [
          key: "certPem"
          type: "string"
          description: """
                       The new node certificate (public material): the names copied from the current certificate, lifetime `cluster.ca.nodeCertDays`. The core checks it against the CA it trusts before installing it.
                       """
        ,
          key: "caCertPem"
          type: "string"
          description: """
                       The cluster CA certificate.
                       """
        ]
      errors: [
        key: "invalid-body"
        http: "400"
        description: """
                     The body is not of the shape above.
                     """
      ,
        key: "renewal-refused"
        http: "401"
        description: """
                     Every refusal, with one answer (the reason is in the CA holder's log). A certificate of no cluster CA this core trusts (on a core without Raft TLS, every certificate) is refused this way before anything else.
                     """
      ,
        key: "too-many-attempts"
        http: "429"
        description: """
                     The refusal budget shared with [Join a core (certificate request)](#join-a-core-certificate-request).
                     """
      ,
        key: "ca-unavailable"
        http: "503"
        description: """
                     This core cannot sign now (its CA directory unreadable by the server's user, for example). Answered only to a member of the cluster.
                     """
      ]
    ]
  ,
    id: "certificates"
    title: "TLS certificates"
    sections: [
      id: "list-certs"
      type: "method"
      title: "List certificates"
      http: "GET /system/admin/certs"
      description: """
                   Lists TLS certificate metadata and, from the open-pryv.io release after 2.0.0-rc.115, the state of the last or current [forced renewal](#force-certificate-renewal). Never returns certificate or key material.

                   #{credential("certs:read", false)}
                   """
      result:
        http: "200 OK"
        properties: [
          key: "renewal"
          type: "object or null"
          optional: true
          description: """
                       From the open-pryv.io release after 2.0.0-rc.115; a core of an earlier release has no `renewal` key. The state of the last or current forced renewal, the same on every core (one row of the platform store): `{ running, startedAt, endedAt, ok, error, core }`, times in milliseconds, `core` the id of the `certRenewer` core (1 to 64 printable ASCII characters, else `null`). `null` when no forced renewal ever ran. The scheduled renewals do not write it. Its states:

                       - **Running:** `running: true`; `endedAt`, `ok` and `error` are `null`.
                       - **Done:** `running: false`, `ok: true`, `error: null`.
                       - **Failed:** `running: false`, `ok: false`, `error` a short message: one line, at most 200 printable characters, URLs reduced to their host, absolute paths to their last part, no e-mail address or long token. Show it as text, never as HTML: it may hold `<`, `>` and `"`. The full reason is in the `certRenewer` core's log.
                       - **Interrupted:** `running: false`, `ok: false`, `error: "interrupted"`, `endedAt` the time the core shut down. The renewal is not resumed after the restart: request it again.
                       - **Stale:** `running: false`, `ok: false`, `endedAt: null`, `error: "stale"`. No end was written within 20 minutes of `startedAt`: the core went away without its shutdown, the issuance is stuck, or it is only slow. This is not a failure but an unknown outcome, and not a final state: the row still turns into the outcome if the issuance ends later. Show it as unknown (see the `certRenewer` core's log), trust the dates in `certs`, and keep polling if needed.
                       """
        ,
          key: "certs"
          type: "array of objects"
          description: """
                       One entry per certificate: `hostname`, `issuedAt`, `expiresAt`, `daysUntilExpiry` (integer or null).
                       """
        ]
      examples: [
        title: "A forced renewal that succeeded"
        params: {}
        result:
          renewal:
            running: false
            startedAt: 1798700000000
            endedAt: 1798700150000
            ok: true
            error: null
            core: "core-1"
          certs: [
            hostname: "*.example.com"
            issuedAt: 1798700140000
            expiresAt: 1806476140000
            daysUntilExpiry: 90
          ]
      ]
    ,
      id: "force-renew"
      type: "method"
      title: "Force certificate renewal"
      http: "POST /system/admin/certs/force-renew"
      description: """
                   Triggers an operator-initiated ACME certificate rollover on the renewer core.

                   From the open-pryv.io release after 2.0.0-rc.115, the call answers `202` as soon as the renewal is started (at most 3 seconds later), without waiting for its outcome: an issuance with DNS-01 takes minutes, longer than a client or proxy keeps a request open. To follow it, poll [List certificates](#list-certificates) until `renewal.startedAt` is the `startedAt` of this answer and `renewal.running` is `false`, then read `renewal.ok` (`error: "stale"` is not an outcome); `certs` shows the new `issuedAt` and `expiresAt` once the certificate is stored. The `certRenewer` core also logs the outcome (`[acme] force-renew of <name> done: ...` or `... failed: ...`). A call while a forced renewal runs joins it (`alreadyRunning: true`, the same `startedAt`) and orders nothing more. A call while a scheduled issuance runs starts a forced renewal that waits for it, then orders. The platform trail records the request (a start or a join), not the outcome of the issuance. Up to 2.0.0-rc.115 the call answered `200 { ok, hostname, issuedAt, expiresAt }` once the certificate was issued.

                   #{credential("certs:write", false)}
                   """
      params:
        properties: [
          key: "hostname"
          type: "string"
          optional: true
          description: """
                       The host to renew; defaults to the core's primary host, the platform's certificate name. From open-pryv.io 2.0.0-rc.101 any other name is refused (`400 invalid-operation`); before, it was issued without the platform's other names and stored where no core reads it.
                       """
        ]
      result:
        http: "202 Accepted"
        properties: [
          key: "ok"
          type: "boolean"
          description: """
                       Always `true` (a refusal is an error, below).
                       """
        ,
          key: "hostname"
          type: "string or null"
          description: """
                       The certificate name being renewed.
                       """
        ,
          key: "startedAt"
          type: "number"
          description: """
                       When the forced renewal started, in milliseconds; the `renewal.startedAt` of [List certificates](#list-certificates) to wait for. On a join, the start of the renewal already running.
                       """
        ,
          key: "alreadyRunning"
          type: "boolean"
          description: """
                       `true` when this call joined a forced renewal already running.
                       """
        ,
          key: "message"
          type: "string"
          description: """
                       A sentence for the operator: started or joined, and where to follow the outcome.
                       """
        ]
      errors: [
        key: "invalid-parameters-format"
        http: "400"
        description: """
                     `hostname` is not a string. Up to 2.0.0-rc.95: `{ error: '<text>' }`.
                     """
      ,
        key: "invalid-operation"
        http: "400"
        description: """
                     Nothing was started: this core is not the renewer, Let's Encrypt is not enabled, `hostname` is not the platform's certificate name (from open-pryv.io 2.0.0-rc.101), the renewal could not be started, or (from the release after 2.0.0-rc.115) a forced renewal started more than 20 minutes ago has still not ended (see the `certRenewer` core's log, and restart that core if it is stuck); the reason is in `message`. From the release after 2.0.0-rc.115 an ACME failure (validation, rate limit) is no longer an answer of this call: it is in `renewal.error` of [List certificates](#list-certificates) and, in full, in the `certRenewer` core's log. Up to 2.0.0-rc.115 an ACME failure was this error, and from 2.0.0-rc.101 the call itself waited for an issuance already running before ordering its own: behind a slow DNS-01 issuance it could answer "timed out" while the certificate was still issued afterwards. Up to 2.0.0-rc.95 (changed while 2.0 is a release candidate): `{ ok: false, error: '<text>' }`. The platform trail keeps one record per refusal, with its subject and host name.
                     """
      ]
      examples: [
        title: "Starting a forced renewal"
        params: {}
        result:
          ok: true
          hostname: "*.example.com"
          startedAt: 1798700000000
          alreadyRunning: false
          message: "The renewal of the certificate started in the background. Its outcome is logged by the certRenewer core (\"[acme] force-renew of ... done\" or \"... failed\"); GET /system/admin/certs shows its state (`renewal`: running, then ok or error) and the new issuedAt and expiresAt once the certificate is stored."
      ]
    ]
  ,
    id: "invitations"
    title: "Invitation tokens"
    description: """
                 #{since93} The invitation tokens that registration may require (see `invitationTokens`), from an administrator session. Never under `break-glass`: the admin key reaches them in scope `full` only. `/reg/admin/invitations` and `/reg/admin/invitations/post` stay the admin-key routes, unchanged. The writes are recorded in the platform trail (how many tokens, never a token nor its description) and in the acting administrator's trail; the reads are not audited.
                 """
    sections: [
      id: "invitations-list"
      type: "method"
      title: "List invitation tokens"
      http: "GET /system/admin/invitations"
      description: """
                   #{credential("invitations:read", false)}
                   """
      result:
        http: "200 OK"
        properties: [
          key: "invitations"
          type: "array of objects"
          description: """
                       Oldest first: `id` (the token's SHA-256, never the token), `createdAt`, `createdBy`, `description`, `consumed`, `consumedAt`, and `consumedBy` (the account that used it: from open-pryv.io 2.0.0-rc.102, with `platform.piiMode: hashed`, the default, its username token as the other platform-store rows hold it, not the username; operators rewrite the rows written before with `node bin/platform-pii-migrate.js up` once every core runs that release) only to the admin key or a grant at scope `platform`. A still unused token seeded from `invitationTokens` of the configuration (a token a person chose) is listed under a keyed id instead of its SHA-256, or with `id: null` when the core has no key to compute one (it cannot be deleted here then).
                       """
        ]
    ,
      id: "invitations-create"
      type: "method"
      title: "Create invitation tokens"
      http: "POST /system/admin/invitations"
      description: """
                   New tokens, each answered once. `invitations:write` is a platform-wide write: only a grant at scope `platform` gives it (a token registers on any core).

                   #{credential("invitations:write", false)}
                   """
      params:
        properties: [
          key: "count"
          type: "number"
          optional: true
          description: """
                       How many, 1 to 100. Defaults to 1.
                       """
        ,
          key: "description"
          type: "string"
          optional: true
          description: """
                       At most 500 characters. From 2.0.0-rc.96 a control character (C0, DEL, C1) or a bidirectional control (U+202A to U+202E, U+2066 to U+2069) is refused.
                       """
        ]
      result:
        http: "200 OK"
        properties: [
          key: "invitations"
          type: "array of objects"
          description: """
                       `token` (answered only here), `id` (what the list and the deletion use), `createdAt`, `createdBy`, `description`.
                       """
        ]
      errors: [
        key: "invalid-parameters-format"
        http: "400"
        description: """
                     `count` or `description` out of range, a refused character in `description`, or another parameter.
                     """
      ,
        key: "invitations-limit"
        http: "409"
        description: """
                     #{since96} At most 10 000 rows are stored, consumed ones included (every registration reads them all): the creation would pass it (`data: { limit, stored }`). The admin-key route `/reg/admin/invitations` is unchanged.
                     """
      ]
    ,
      id: "invitations-delete"
      type: "method"
      title: "Delete an invitation token"
      http: "DELETE /system/admin/invitations/{id}"
      description: """
                   #{credential("invitations:write", false)}
                   """
      params:
        properties: [
          key: "id"
          type: "string"
          http:
            text: "set in request path"
          description: """
                       The id the list answers.
                       """
        ]
      result:
        http: "200 OK"
        properties: [
          key: "id"
          type: "string"
          description: """
                       The id.
                       """
        ,
          key: "deleted"
          type: "boolean"
          description: """
                       `true`.
                       """
        ]
      errors: [
        key: "unknown-resource"
        http: "404"
        description: """
                     No token listed under that id.
                     """
      ,
        key: "invitations-last-token"
        http: "409"
        description: """
                     The last stored token: without it registration would fall back to `invitationTokens` of the configuration (open to anyone when it is not set). Create another token first, or set `invitationTokens: []` to keep registration closed.
                     """
      ]
    ]
  ,
    id: "observability"
    title: "Observability settings"
    description: """
                 #{since93} The telemetry settings held in the platform store, as `bin/observability.js` writes them (see [Observability](/customer-resources/observability/)). The OTLP headers (the telemetry backend's credential) are never answered nor accepted by [Set the observability settings](#set-the-observability-settings): up to 2.0.0-rc.109 only `bin/observability.js set-header` on a core's shell writes them. A change applies at the next restart of each core. Never under `break-glass`. The writes are recorded in the platform trail (the fields and the values written, the headers by their removal only) and in the acting administrator's trail.

                 #{since110} **The OTLP headers have routes of their own**, write-only and owner only: [Set the OTLP headers](#set-the-otlp-headers) and [Remove the OTLP headers](#remove-the-otlp-headers). The stored headers are **bound to the endpoint they were entered for** (sealed with it, under a key derived from `auth.keyRoot`): a core whose endpoint in effect (its files', else the stored one) is another one sends none of them and warns once. Headers stored by an earlier release stay unbound (sent to any endpoint) until they are set again. **Set them from the API or the portal only once every core runs this release**: a core of an earlier release cannot open the new form and sends no header; after a rollback, run `bin/observability.js set-header` from the rolled-back core. Their writes are recorded with the stored headers as `{ set, count, fingerprint }` before and after, and the endpoint: never a name nor a value.
                 """
    sections: [
      id: "observability-get"
      type: "method"
      title: "Get the observability settings"
      http: "GET /system/admin/observability"
      description: """
                   #{credential("observability:read", false)}
                   """
      result:
        http: "200 OK"
        properties: [
          key: "observability"
          type: "object"
          description: """
                       `enabled`, `endpoint` (without a user part or query, `null` when none), `flushIntervalSeconds`, `appName`, `logLevel`, `headersSet` (whether this core sends OTLP headers; never their names or values), `origins` (per field and for the headers: `local`, `db` or `default`, where the value this core resolves comes from), `appliesAt: "restart"`. #{since110} Also `headers`, the stored headers row, never a name nor a value: `set`, `count`, `fingerprint`, `bound` (entered for an endpoint), `endpointMatches` (that endpoint is the one in effect on this core; `null` when unbound), `opensHere` (`false`: sealed under another key root, or damaged), `origin`.
                       """
        ]
    ,
      id: "observability-set"
      type: "method"
      title: "Set the observability settings"
      http: "PUT /system/admin/observability"
      description: """
                   Writes the given fields for every core (`null` removes a stored value). `observability:write` is a platform-wide write (grant at scope `platform`).

                   A new endpoint must not receive the credential of the old one: while OTLP headers are stored in the platform store, a new endpoint needs `clearHeaders: true` (then set the new backend's headers with `bin/observability.js set-header`, or from 2.0.0-rc.110 with [Set the OTLP headers](#set-the-otlp-headers)). `clearHeaders: true` stays a way to remove the stored headers, with this route's permission. It is refused while this core's own files set OTLP headers without an endpoint. **Another core whose files set headers without an endpoint would send them to the new endpoint after its restart: set the endpoint in that core's files too.**

                   #{credential("observability:write", false)} #{stepUp}
                   """
      params:
        properties: [
          key: "enabled"
          type: "boolean"
          optional: true
          description: """
                       Telemetry on or off.
                       """
        ,
          key: "endpoint"
          type: "string"
          optional: true
          description: """
                       The OTLP endpoint, at most 2048 characters, without user information, query or fragment (the OTLP paths are appended to it).
                       """
        ,
          key: "flushIntervalSeconds"
          type: "number"
          optional: true
          description: """
                       60 to 3600.
                       """
        ,
          key: "appName"
          type: "string"
          optional: true
          description: """
                       1 to 128 characters, no control character.
                       """
        ,
          key: "logLevel"
          type: "string"
          optional: true
          description: """
                       `error`, `warn`, `info` or `debug`.
                       """
        ,
          key: "clearHeaders"
          type: "boolean"
          optional: true
          description: """
                       `true` removes the OTLP headers stored in the platform store.
                       """
        ]
      result:
        http: "200 OK"
        properties: [
          key: "observability"
          type: "object"
          description: """
                       The settings after the write, as [Get the observability settings](#get-the-observability-settings) answers them.
                       """
        ]
      errors: [
        key: "invalid-parameters-format"
        http: "400"
        description: """
                     A value out of range, no field given, or `headers` / `otlp` sent (the headers are set with `bin/observability.js set-header`, or from 2.0.0-rc.110 with [Set the OTLP headers](#set-the-otlp-headers)).
                     """
      ,
        key: "forbidden"
        http: "403"
        description: """
                     A session without a recent second factor (`data.stepUp: true`).
                     """
      ,
        key: "observability-headers-bound"
        http: "409"
        description: """
                     A new endpoint while OTLP headers are stored: repeat with `clearHeaders: true`.
                     """
      ,
        key: "observability-headers-local"
        http: "409"
        description: """
                     A new endpoint while this core's files set OTLP headers without an endpoint: set the endpoint in the same files instead.
                     """
      ]
    ,
      id: "observability-headers-set"
      type: "method"
      title: "Set the OTLP headers"
      http: "PUT /system/admin/observability/headers"
      description: """
                   #{since110} Replaces the stored OTLP headers with the given map, sealed under a key derived from `auth.keyRoot` and **bound to the endpoint stored now**: a core whose endpoint in effect is another one sends none of them. Write-only: no route answers a header name or value. Each core sends them from its next restart. After a change of endpoint, set again each header the new backend needs.

                   The refusals, in order: the parameters, `config:security` at scope `platform`, the second factor, no stored endpoint (`409 observability-endpoint-unset`), `auth.keyRoot` not set (`409 platform-config-key-root-unset`), headers in this core's files (`409 observability-headers-local`). The lockdown of `observability` refuses it (`403 admin-lockdown-capability`).

                   #{credential("observability:write", false)} Also `config:security` from a grant at scope `platform` (role `owner`). #{stepUp}
                   """
      params:
        properties: [
          key: "headers"
          type: "object"
          description: """
                       The whole map, 1 to 16 headers: each name an HTTP token of 1 to 100 characters, each value a text of 1 to 4096 characters without control characters. A refusal quotes neither.
                       """
        ,
          key: "force"
          type: "boolean"
          optional: true
          description: """
                       #{since111} `true`: write the headers although a change of the key root is declared (else `409 platform-config-key-root-change-declared`); recorded in the platform trail. Default `false`.
                       """
        ]
      result:
        http: "200 OK"
        properties: [
          key: "observability"
          type: "object"
          description: """
                       The settings after the write, as [Get the observability settings](#get-the-observability-settings) answers them (`headers` by count and fingerprint).
                       """
        ]
      errors: [
        key: "invalid-parameters-format"
        http: "400"
        description: """
                     An unknown parameter, or a map that is not 1 to 16 valid headers.
                     """
      ,
        key: "forbidden"
        http: "403"
        description: """
                     Without `config:security` at scope `platform` (`data.permission`), or a session without a recent second factor (`data.stepUp: true`).
                     """
      ,
        key: "observability-endpoint-unset"
        http: "409"
        description: """
                     No endpoint is stored: the headers are bound to the endpoint they are entered for. Set the endpoint first ([Set the observability settings](#set-the-observability-settings)), then the headers. Nothing is written.
                     """
      ,
        key: "platform-config-key-root-unset"
        http: "409"
        description: """
                     This core has no `auth.keyRoot`: the headers are sealed under a key derived from it. Set it on every core, restart, then repeat. Nothing is written.
                     """
      ,
        key: "observability-headers-local"
        http: "409"
        description: """
                     This core's configuration files set OTLP headers, which win over a stored value on this core: change them in those files, or write the headers through another core. Nothing is written.
                     """
      ,
        key: "platform-config-key-root-change-declared"
        http: "409"
        description: """
                     #{since111} A change of the key root is declared: the cores still under the other root could not open the headers until switched. Repeat with `force: true`, or after `bin/keys.js change-root finish`. Nothing is written.
                     """
      ]
    ,
      id: "observability-headers-delete"
      type: "method"
      title: "Remove the OTLP headers"
      http: "DELETE /system/admin/observability/headers"
      description: """
                   #{since110} Removes the stored OTLP headers: each core sends only those of its own files from its next restart.

                   #{credential("observability:write", false)} Also `config:security` from a grant at scope `platform` (role `owner`). #{stepUp}
                   """
      result:
        http: "200 OK"
        properties: [
          key: "observability"
          type: "object"
          description: """
                       The settings after the removal.
                       """
        ]
      errors: [
        key: "forbidden"
        http: "403"
        description: """
                     Without `config:security` at scope `platform` (`data.permission`), or a session without a recent second factor (`data.stepUp: true`).
                     """
      ]
    ]
  ,
    id: "dns-records"
    title: "DNS records"
    description: """
                 #{since93} The runtime DNS records the platform's embedded DNS serves, held in the platform store (see [DNS configuration](/customer-resources/dns-config/)), from an administrator session. Never under `break-glass`. `/reg/records` stays the admin-key route and `bin/dns-records.js` the shell tool: use them for the records these routes refuse (below). The writes are recorded in the platform trail (the name and the kinds of record, never their values; for the bare domain `@`, its values before and after, which are public DNS data) and in the acting administrator's trail.

                 #{since98} Records hold MX and CAA records too, and the reserved name `@` holds the records of the bare domain, which replace `dns.records.root` of every core's files type by type (see [The bare domain in the platform store](/customer-resources/dns-config/#the-bare-domain-in-the-platform-store)). Writing or deleting `@`, and moving a static entry of a core's files to the store, need `dns:zone` (the `owner` role only, from a grant at scope `platform`). [Get the DNS zone](#get-the-dns-zone) shows what a core serves. The core that handled a write serves it at once, the other cores within their 30 s refresh or at once after [Refresh the DNS zone](#refresh-the-dns-zone) on each of them.
                 """
    sections: [
      id: "dns-records-list"
      type: "method"
      title: "List DNS records"
      http: "GET /system/admin/dns/records"
      description: """
                   #{credential("dns:read", false)}
                   """
      result:
        http: "200 OK"
        properties: [
          key: "dnsRecords"
          type: "array of objects"
          description: """
                       Sorted by name: `{ subdomain, records }`. ACME challenge records (`_acme-challenge[.<name>]`) are listed too.
                       """
        ]
    ,
      id: "dns-records-set"
      type: "method"
      title: "Set a DNS record"
      http: "POST /system/admin/dns/records"
      description: """
                   Adds or replaces the records of one name (the whole record set of that name). Refused, before any second factor is asked for: a **new** record under a name the platform answers itself (a core id, `reg`, `access`, `mfa`, `lsc`, a hosted-site name, the OAuth issuer label; a static entry before 2.0.0-rc.98), and any ACME challenge record. `dns:write` is a platform-wide write (grant at scope `platform`).

                   #{since98} The bare domain is the name `@`, and a name held by a core's `dns.staticEntries` may be written (the record moves to the store: the other cores serve it, the file entry still wins on the core that has it until it is removed there). Both need `dns:zone` as well: without it the call answers `403 forbidden` with `data.permission: "dns:zone"`. A write is then checked by the zone's guards: `dns-cores-not-ready`, `dns-caa-blocks-certificates` and `would-lock-out` below (see [Guards](/customer-resources/dns-config/#guards)).

                   #{credential("dns:write", false)} #{stepUp}

                   ```json
                   {
                     "subdomain": "@",
                     "records": {
                       "mx": [{ "priority": 10, "exchange": "mail.example.net" }],
                       "caa": [{ "flags": 0, "tag": "issue", "value": "letsencrypt.org" }]
                     }
                   }
                   ```
                   """
      params:
        properties: [
          key: "subdomain"
          type: "string"
          description: """
                       The name, under the platform's domain: lower-case letters, digits, `-` or `_` (labels of at most 63, at most 253 in all). From 2.0.0-rc.98, `@` for the bare domain.
                       """
        ,
          key: "records"
          type: "object"
          description: """
                       The records of that name, as for `/reg/records`: keys `a`, `aaaa`, `txt` (a string or a list of strings) and `cname` (for example `{ "a": ["203.0.113.10"] }`). From 2.0.0-rc.98 also:

                       - `mx`: at most 16 `{ priority, exchange }`, priority 0 to 65535, exchange a host name; or the null MX `[{ "priority": 0, "exchange": "." }]` alone ("this name receives no mail"). An exchange under the platform's domain whose record is a CNAME is refused.
                       - `caa`: at most 16 `{ flags, tag, value }`, flags 0 or 128, tag `issue`, `issuewild` or `iodef`, value at most 255 characters of printable ASCII (an issuer domain with optional `; name=value` parameters, or `;`, for `issue` / `issuewild`; a `mailto:` or `https:` URL for `iodef`).

                       On a name, `mx` and `caa` hold at least one record, and a name with a `cname` holds neither. At `@`: `a`, `aaaa`, `txt`, `mx`, `caa` (an empty list means "none", over the files), `ns` (1 to 16 host names) and `soa` (the fields `admin`, `refresh`, `retry`, `expiration`, `minimum`; `primary` and `serial` are generated); no `cname`. A type `@` does not carry is served from each core's files. `updatedAt` at `@` is set by the server (the SOA serial): a value sent is dropped.
                       """
        ,
          key: "acknowledge"
          type: "array of strings"
          optional: true
          description: """
                       #{since98} Guards passed knowingly: `caa-blocks-certificates` (a CAA set that stops the platform's Let's Encrypt renewal), `ns-delegates-away` (an `@` NS set that reaches no core running the DNS server). Recorded in the platform trail. Any other name answers `400`.
                       """
        ]
      result:
        http: "200 OK"
        properties: [
          key: "dnsRecord"
          type: "object"
          description: """
                       `{ subdomain, records }`.
                       """
        ,
          key: "adopted"
          type: "boolean"
          optional: true
          description: """
                       #{since98} `true` when the write moved a static entry of a core's files to the store.
                       """
        ,
          key: "warnings"
          type: "array of strings"
          optional: true
          description: """
                       #{since98} For example a CAA set that does not name `letsencrypt.org` while the platform renews its certificates with another ACME directory: check that the set names its CA.
                       """
        ]
      errors: [
        key: "invalid-parameters-format"
        http: "400"
        description: """
                     A malformed name or record set (the message names the first problem), an MX exchange that is a CNAME, or an `acknowledge` that is not a list of known acknowledgement names.
                     """
      ,
        key: "forbidden"
        http: "403"
        description: """
                     A session without a recent second factor (`data.stepUp: true`). From 2.0.0-rc.98, a write of `@` or of a static entry's name without `dns:zone` (`data.permission: "dns:zone"`).
                     """
      ,
        key: "dns-name-reserved"
        http: "409"
        description: """
                     A new record under a name the platform answers itself, or an ACME challenge record (`data.subdomain`): use `bin/dns-records.js` or `/reg/records`.
                     """
      ,
        key: "item-already-exists"
        http: "409"
        description: """
                     An account holds the name: a record under it would take that account's host.
                     """
      ,
        key: "dns-cores-not-ready"
        http: "409"
        description: """
                     #{since98} A write of `@`, or of a record holding `mx` or `caa`, while a core-info row carries no `release` (`data.cores`): a core of an earlier release would drop the record, and the name would stop resolving there. Upgrade those cores, or start them once on this release; for a core that never joined or no longer exists, write from a core's shell with `bin/dns-records.js load <file> --force`. See [`dns-cores-not-ready`](/customer-resources/dns-config/#dns-cores-not-ready).
                     """
      ,
        key: "dns-caa-blocks-certificates"
        http: "409"
        description: """
                     #{since98} With `letsEncrypt.enabled`, a write that changes the CAA set of `@` or of a name the platform serves over TLS itself (a core id, `reg`, `access`, `mfa`, a hosted site, the OAuth issuer label) to one that does not allow `letsencrypt.org` (`data.subdomain`): the certificates would stop renewing. Add `{ "tag": "issue", "value": "letsencrypt.org" }`, or repeat with `acknowledge: ["caa-blocks-certificates"]`. A write that keeps the stored set is not asked again.
                     """
      ,
        key: "would-lock-out"
        http: "409"
        description: """
                     #{since98} An `@` NS set none of whose names resolves, through the platform's own records, to a core running the DNS server (`data.subdomain`, `data.ns`): the zone would be delegated away from the platform. Point a name at a DNS core first (its core name `<coreId>.<domain>` does), or repeat with `acknowledge: ["ns-delegates-away"]`.
                     """
      ]
    ,
      id: "dns-records-delete"
      type: "method"
      title: "Delete a DNS record"
      http: "DELETE /system/admin/dns/records/{subdomain}"
      description: """
                   #{since98} `DELETE /system/admin/dns/records/@` removes the bare domain's row: every core serves its own `dns.records.root` again, and the generated NS and SOA where the files give none (see [Back to the files](/customer-resources/dns-config/#back-to-the-files)). It needs `dns:zone` as well, and is recorded in the platform trail with the row's values before.

                   #{credential("dns:write", false)} #{stepUp}
                   """
      params:
        properties: [
          key: "subdomain"
          type: "string"
          http:
            text: "set in request path"
          description: """
                       The name, or `@` for the bare domain.
                       """
        ]
      result:
        http: "200 OK"
        properties: [
          key: "subdomain"
          type: "string"
          description: """
                       The name.
                       """
        ,
          key: "deleted"
          type: "boolean"
          description: """
                       `true`.
                       """
        ]
      errors: [
        key: "forbidden"
        http: "403"
        description: """
                     A session without a recent second factor (`data.stepUp: true`). From 2.0.0-rc.98, `@` without `dns:zone` (`data.permission: "dns:zone"`).
                     """
      ,
        key: "unknown-resource"
        http: "404"
        description: """
                     No record under that name.
                     """
      ,
        key: "dns-name-reserved"
        http: "409"
        description: """
                     An ACME challenge record: removed by the certificate renewal, or with `bin/dns-records.js` / `/reg/records`.
                     """
      ]
    ,
      id: "dns-zone-get"
      type: "method"
      title: "Get the DNS zone"
      http: "GET /system/admin/dns/zone"
      description: """
                   #{since98} What **this core's** DNS server serves for the platform's domain. Compare the `digest` of every core after a write to check that all of them serve it (see [Checking that every core serves a change](/customer-resources/dns-config/#checking-that-every-core-serves-a-change)). Not recorded in the platform trail.

                   #{credential("dns:read", false)}
                   """
      result:
        http: "200 OK"
        properties: [
          key: "zone"
          type: "object"
          description: """
                       What this core serves.
                       """
          properties: [
            key: "domain"
            type: "string"
            description: """
                         This core's `dns.domain`, lower-case.
                         """
          ,
            key: "recordedDomain"
            type: "string"
            description: """
                         The platform's domain recorded in the store by its first core, or `null` when unknown.
                         """
          ,
            key: "domainMismatch"
            type: "boolean"
            description: """
                         `true` when this core's `dns.domain` differs from the recorded one (the core logs an error at boot).
                         """
          ,
            key: "dnsServer"
            type: "boolean"
            description: """
                         `true`: this core's DNS server answered, the view is what it serves. `false`: the view is computed from the configuration and the store (see `noAnswer`).
                         """
          ,
            key: "noAnswer"
            type: "boolean"
            description: """
                         With `dnsServer: false`: `false` when this core runs no DNS server (the view is what a DNS server of this core would serve); `true` when its DNS server did not answer in time: the view is for display only and confirms nothing (its digest must not be read as a confirmation).
                         """
          ,
            key: "refreshed"
            type: "boolean"
            description: """
                         Whether the store rows were reloaded for this answer (see [Refresh the DNS zone](#refresh-the-dns-zone)). Always `false` with `noAnswer: true`.
                         """
          ,
            key: "loadedAt"
            type: "number"
            description: """
                         When the store rows were last read, in milliseconds since the epoch; `null` before the first read.
                         """
          ,
            key: "digest"
            type: "string"
            description: """
                         SHA-256 (hex) of the store rows loaded at that read: equal on cores that read the same rows.
                         """
          ,
            key: "apex"
            type: "object"
            description: """
                         The bare domain, one key per type (`a`, `aaaa`, `mx`, `txt`, `caa`, `ns`, `soa`), each `{ value, source }`: `source` is `store` (the `@` row), `files` (`dns.records.root`), `generated` (NS, SOA) or `null` (nothing served).
                         """
          ,
            key: "staticEntries"
            type: "array of objects"
            description: """
                         This core's `dns.staticEntries`, sorted by name: `{ subdomain, records, inStore }`, `inStore` being `same` (the store holds the same records), `different` or `absent`.
                         """
          ,
            key: "generated"
            type: "array of objects"
            description: """
                         The names the platform answers itself: `{ name, kind }`, `kind` being `core`, `service`, `site` or `issuer`.
                         """
          ,
            key: "coresNotReady"
            type: "array of strings"
            description: """
                         The ids of the cores whose core-info row carries no `release` (see `dns-cores-not-ready` in [Set a DNS record](#set-a-dns-record)).
                         """
          ]
        ]
    ,
      id: "dns-zone-refresh"
      type: "method"
      title: "Refresh the DNS zone"
      http: "POST /system/admin/dns/refresh"
      description: """
                   #{since98} As [Get the DNS zone](#get-the-dns-zone), after this core's DNS server reloaded the store rows, so that it serves a change at once instead of within its 30 s refresh. At most one reload per second per core: a call within a second of the last reload answers without reloading (`refreshed: false`). No body. Not recorded in the platform trail.

                   #{credential("dns:read", false)}
                   """
      result:
        http: "200 OK"
        properties: [
          key: "zone"
          type: "object"
          description: """
                       As for [Get the DNS zone](#get-the-dns-zone); `refreshed: true` when the store rows were reloaded.
                       """
        ]
    ]
  ,
    id: "users"
    title: "Users"
    description: """
                 Since an administrator session may hold its permission through a grant covering this core only, these routes keep to this core for a session (from 2.0.0-rc.92): see each one. The admin key keeps the platform-wide behaviour.
                 """
    sections: [
      id: "list-users"
      type: "method"
      title: "List users"
      http: "GET /system/admin/users"
      description: """
                   Lists the users. Without `limit`, `skip` and `search`, every user, in the index's order.

                   #{credential("users:read", false)} #{since117} Also a [script token](#script-tokens) holding `users:read` on this core: it lists the accounts of the core that answers (on a multi-core platform, call each core).
                   """
      params:
        properties: [
          key: "limit"
          type: "number"
          optional: true
          http:
            text: "query parameter"
          description: """
                       From 2.0.0-rc.92: page size, 1 to 1000.
                       """
        ,
          key: "skip"
          type: "number"
          optional: true
          http:
            text: "query parameter"
          description: """
                       From 2.0.0-rc.92: users to skip.
                       """
        ,
          key: "search"
          type: "string"
          optional: true
          http:
            text: "query parameter"
          description: """
                       From 2.0.0-rc.92: a username prefix, at most 64 characters.
                       """
        ]
      result:
        http: "200 OK"
        properties: [
          key: "users"
          type: "array of objects"
          description: """
                       Per user: `username`, `id`, `email`, `language`, and `core` (only on multi-core). From 2.0.0-rc.98, also the account fields the platform shows (`isShown` in `custom.systemStreams`, e.g. a custom `phoneNumber`, and `storageUsed`); the hidden ones (`appId`, `invitationToken`, `referer`) never.
                       """
        ,
          key: "total"
          type: "number"
          description: """
                       With `limit`, `skip` or `search`: the users matching `search` (all without it), before `skip` and `limit`.
                       """
        ]
    ,
      id: "create-user"
      type: "method"
      title: "Create user"
      http: "POST /system/create-user"
      description: """
                   Registers a new user.

                   #{credential("users:write", false)}
                   """
      params:
        properties: [
          key: "username"
          type: "string"
        ,
          key: "password"
          type: "string"
        ,
          key: "email"
          type: "string"
        ,
          key: "appId"
          type: "string"
        ]
      result:
        http: "201 Created"
        properties: [
          key: "id"
          type: "string"
          description: """
                       The new user id.
                       """
        ]
    ,
      id: "user-info"
      type: "method"
      title: "Get user info"
      http: "GET /system/user-info/{username}"
      description: """
                   Per-user usage statistics and storage. From 2.0.0-rc.92 recorded in the platform trail and in the read account's own trail (`account.readByAdmin`).

                   #{credential("users:read", false)}
                   """
      params:
        properties: [
          key: "username"
          type: "string"
        ]
      result:
        http: "200 OK"
        properties: [
          key: "userInfo"
          type: "object"
          description: """
                       `username`, `storageUsed`, `lastAccess`, `callsTotal`, `callsDetail`, `callsPerAccess`.
                       """
        ]
      errors: [
        key: "unknown-resource"
        http: "404"
        description: """
                     Unknown user.
                     """
      ]
    ,
      id: "deactivate-mfa"
      type: "method"
      title: "Deactivate a user's MFA"
      http: "DELETE /system/users/{username}/mfa"
      description: """
                   Clears the user's multi-factor authentication. #{since104} When one was enrolled, it also ends the account's administrator sessions on every core, and the account's earlier sign-ins with the second factor no longer count as such.

                   #{credential("users:resetMfa", false)}
                   """
      params:
        properties: [
          key: "username"
          type: "string"
        ]
      result:
        http: "204 No Content"
    ,
      id: "update-user"
      type: "method"
      title: "Update user platform fields"
      http: "PUT /system/users"
      description: """
                   Updates a user's indexed / unique platform fields. The username cannot be changed. With an administrator session, a username with no account on this core answers 404.

                   #{credential("users:write", false)}
                   """
      params:
        properties: [
          key: "username"
          type: "string"
        ,
          key: "user"
          type: "object"
          description: """
                       Fields to set.
                       """
        ,
          key: "fieldsToDelete"
          type: "object"
          optional: true
        ]
      result:
        http: "200 OK"
        properties: [
          key: "user"
          type: "boolean"
        ]
      errors: [
        key: "invalid-parameters-format"
        http: "400"
        description: """
                     #{since101} `user` or `fieldsToDelete` is null or not an object. Before, `500`.
                     """
      ]
    ,
      id: "validate-user"
      type: "method"
      title: "Reserve a user (pre-registration)"
      http: "POST /system/users/validate"
      description: """
                   Reserves a username and unique fields ahead of registration, verifying an invitation token. With an administrator session, a `core` other than this one is refused before anything is reserved.

                   #{credential("users:write", false)}
                   """
      params:
        properties: [
          key: "username"
          type: "string"
        ,
          key: "invitationToken"
          type: "string"
        ,
          key: "uniqueFields"
          type: "object"
          optional: true
        ,
          key: "core"
          type: "string"
          optional: true
        ]
      result:
        http: "200 OK"
        properties: [
          key: "reservation"
          type: "boolean"
        ]
      errors: [
        key: "reservation-refused"
        http: "400"
        description: """
                     `{ reservation: false, error }` with id `invalid-parameters-format` (no username, or a username account creation would refuse: 5 to 60 lowercase letters, digits or dashes, starting and ending with a letter or digit; nothing is reserved; from 2.0.0-rc.101 also a `uniqueFields` that is null or not an object, which answered `500` before), `invitationToken-invalid` or `item-already-exists`.
                     """
      ]
    ,
      id: "registry-delete"
      type: "method"
      title: "Delete a user's platform fields"
      http: "DELETE /system/users/{username}"
      description: """
                   Deletes only the platform-side unique / indexed fields for a user (NOT their stored data).

                   #{credential("users:delete", false)} #{stepUp}
                   """
      params:
        properties: [
          key: "username"
          type: "string"
        ,
          key: "onlyReg"
          type: "boolean"
          description: """
                       Required (`?onlyReg=true`); this route never touches base storage.
                       """
        ,
          key: "dryRun"
          type: "boolean"
          optional: true
        ]
      result:
        http: "200 OK"
        properties: [
          key: "result"
          type: "object"
          description: """
                       `dryRun`, `deleted`.
                       """
        ]
      errors: [
        key: "invalid-operation"
        http: "400"
        description: """
                     Missing `onlyReg=true`. From 2.0.0-rc.96 the message names [Erase an account](#erase-an-account) for a full erasure (same id and status).
                     """
      ,
        key: "unknown-resource"
        http: "404"
        description: """
                     Unknown user.
                     """
      ]
    ,
      id: "users-erase"
      type: "method"
      title: "Erase an account"
      http: "POST /system/admin/users/erase"
      description: """
                   #{since96} Erases an account for good (GDPR Art. 17 handled by the operator): its data, attachments, series, its own audit trail (unless `audit.onUserDelete: keep`), its platform rows, its relationships with other accounts (delegations, consent grants, apps), then the erasure ledger row (trigger `admin`). The same erasure as [Delete a user (full)](#delete-a-user-full) with the admin key: same steps in the same order, resumed by the core when it stops midway. The name travels in the body, never in the path, so no request or proxy log holds it. See [Erasing an account](/customer-resources/administrators/#erasing-an-account).

                   - **Second factor, always** for a session, whatever the role: `403 forbidden` with `data.stepUp: true` (checked by the route's method).
                   - **Home core only**: another core answers `400 invalid-operation` with `data.homeCoreUrl`. #{noHomeAddress}
                   - **An administrator's account** (an active role grant) is erased only by a subject holding `roles:grant` (a platform owner) or the admin key; the erasure revokes its roles (`result.rolesRevoked` in the trail).
                   - **Deletion guards run strict** and fail closed: an objection, a guard that fails, and a guard that cannot decide refuse the erasure, whoever the subject, the admin key included. No override on this route (`DELETE /users/{username}` with the admin key keeps its override, unchanged).
                   - `users:erase` is held by `owner` only and is not a platform-only write: an `owner` grant scoped to a core, or a local `owner` grant, gives it on that core, for accounts that hold no role; `admin.localPolicy.requireLocalScope: [users:erase]` keeps it from replicated grants.
                   - Refused under `auth.adminAccessKeyScope: break-glass` for the key (404; a session still erases), by `admin.lockdown` when the `users` capability is not editable (`403 admin-lockdown-capability`, key included), and when `user-account.delete` does not include `adminToken` (`403 forbidden`, `data.setting: user-account.delete`).
                   - Recorded in the platform trail (method `system.users.erase`, group `admin-acts`), done or refused by its method, by the account's id and the keyed hash of its name, never the name, with `dryRun` and the roles revoked; a done erasure also in the acting administrator's own trail. The gate's 404 and the lockdown's 403 come first and are not recorded.

                   #{credential("users:erase", false)} #{stepUp}
                   """
      params:
        properties: [
          key: "username"
          type: "string"
          description: """
                       The account (a former name or an alias resolves to its canonical name).
                       """
        ,
          key: "userId"
          type: "string"
          optional: true
          description: """
                       The id a dry run answered: when the name resolves to another account by then (erased and registered again, or a former name), the erasure is refused.
                       """
        ,
          key: "dryRun"
          type: "boolean"
          optional: true
          description: """
                       `true` runs every check (second factor, home core, the account exists, an administrator's account, an erasure already in progress, the deletion guards) and erases nothing.
                       """
        ]
      result:
        http: "200 OK"
        properties: [
          key: "erasure"
          type: "object"
          description: """
                       `userId`, `username` (the canonical name), `dryRun` and `roleGrants` (the account's active role grants, `[{ role, scope }]`).
                       """
        ,
          key: "userDeletion"
          type: "object"
          optional: true
          description: """
                       `{ username }`, once erased.
                       """
        ]
      errors: [
        key: "forbidden"
        http: "403"
        description: """
                     `data.stepUp: true`: no recent second factor. `data.setting: user-account.delete`: administrator deletion is switched off on this core.
                     """
      ,
        key: "invalid-operation"
        http: "400"
        description: """
                     `data.homeCoreUrl`: another core hosts the account. #{noHomeAddress} `data.id: administrator-account`: the account holds a role and the caller cannot revoke roles. `data.id: account-changed`: `userId` no longer matches the name. A guard's objection, with the guard's `data` and `guard` (for example `id: last-owner`, `controlledAccountsWithoutEmail`, or `unavailable: true` with `uncheckedRelationships` when a guard failed or a controlled account's core did not answer). An erasure of the account is already running (also on a dry run).
                     """
      ,
        key: "invalid-parameters-format"
        http: "400"
        description: """
                     A missing name, a malformed `userId` or `dryRun`, or an unknown parameter.
                     """
      ,
        key: "unknown-resource"
        http: "404"
        description: """
                     No such account on this core (also: a caller without `users:erase`, as on every administration route).
                     """
      ,
        key: "admin-lockdown-capability"
        http: "403"
        description: """
                     The core's lockdown makes the `users` capability not editable.
                     """
      ,
        key: "unexpected-error"
        http: "500"
        description: """
                     The account's previews directory exists but cannot be written, or a step failed midway: the erasure is recorded as unfinished and the core completes it (its sweep resumes erasures stopped for 15 minutes); repeating the request before that answers "already running".
                     """
      ]
    ,
      id: "full-delete"
      type: "method"
      title: "Delete a user (full)"
      http: "DELETE /users/{username}"
      description: """
                   Full cascading delete of a user on their home core: base storage, attachments, high-frequency series, audit, sessions, platform and index entries. Served on the user's core (not under `/system`). Accepts either the admin key or the user's own personal token in the `Authorization` header (when `user-account.delete` includes `adminToken`, the default). Under `auth.adminAccessKeyScope: break-glass` the admin key no longer deletes accounts; a core's lockdown of `users` refuses an admin-key deletion. The holder of the platform's last lasting owner grant cannot delete that account with its own token (`400 invalid-operation`, `data.id: last-owner`). From 2.0.0-rc.96 an administrator session erases an account with [Erase an account](#erase-an-account).
                   """
      params:
        properties: [
          key: "username"
          type: "string"
        ]
      result:
        http: "200 OK"
    ,
      id: "get-access"
      type: "method"
      title: "Resolve an access"
      http: "GET /system/accesses/{accessId}"
      description: """
                   Resolves an access id to its owning user and metadata (used for breach scoping). With an administrator session on a multi-core platform, an access of another core's account answers 404.

                   #{credential("users:read", false)}
                   """
      params:
        properties: [
          key: "accessId"
          type: "string"
        ]
      result:
        http: "200 OK"
        properties: [
          key: "accessIndex"
          type: "object"
          description: """
                       Owning user and access metadata; includes `deleted` for deleted accesses.
                       """
        ]
      errors: [
        key: "unknown-resource"
        http: "404"
        description: """
                     Access not found.
                     """
      ]
    ]
  ,
    id: "mail-templates"
    title: "Mail templates"
    description: """
                 Manage the in-core email templates stored in the platform database. The CLI complement is `bin/mail.js` (`templates validate` checks every stored row). Every template is checked against the allowed Pug subset when written; from open-pryv.io 2.0.0-rc.100 the templates that carry a one-time secret follow stricter rules (where a secret is printed, no raw HTML, links and images on the platform's hosts or `services.email.templateLinkHosts`), and a stored row that breaks a rule is not used (the shipped template is sent in its place). See [Templates that carry a one-time secret](/customer-resources/emails-setup/#templates-that-carry-a-one-time-secret).
                 """
    sections: [
      id: "list-templates"
      type: "method"
      title: "List templates"
      http: "GET /system/admin/mail/templates"
      description: """
                   #{credential("mail:read", false)}
                   """
      result:
        http: "200 OK"
        properties: [
          key: "templates"
          type: "array of objects"
          description: """
                       `type`, `lang`, `part`, `length`; from open-pryv.io 2.0.0-rc.100 also `sha256` (of the source), `sensitive` (the type carries a one-time secret: its writes need `config:security`), `secretLocals` (the secret variables the row prints), `inUse` (`false` for a row that breaks a rule: another template is sent in its place), `problems` (why it is refused) and `warnings`.
                       """
        ]
    ,
      id: "get-template"
      type: "method"
      title: "Get a template"
      http: "GET /system/admin/mail/templates/{type}/{lang}/{part}"
      description: """
                   Returns the raw Pug of one template as `text/plain`.

                   #{credential("mail:read", false)}
                   """
      result:
        http: "200 OK"
      errors: [
        key: "unknown-resource"
        http: "404"
        description: """
                     Unknown template.
                     """
      ]
    ,
      id: "put-template"
      type: "method"
      title: "Upsert a template"
      http: "PUT /system/admin/mail/templates/{type}/{lang}/{part}"
      description: """
                   Creates or replaces a template. The serving core's workers use it from the next mail on; the other cores at their next start.

                   **Checking a template without writing it** (from open-pryv.io 2.0.0-rc.100): with `validateOnly: true` in the body, every check runs under the same permission, no second factor is asked, nothing is stored or recorded. A core of an earlier release ignores the parameter and writes the template.

                   #{credential("mail:write", false)} #{secretTemplates}
                   """
      params:
        properties: [
          key: "pug"
          type: "string"
          description: """
                       The template source (at most 65536 characters from 2.0.0-rc.100).
                       """
        ,
          key: "validateOnly"
          type: "boolean"
          optional: true
          description: """
                       #{since100} `true`: run every check and store nothing.
                       """
        ]
      result:
        http: "204 No Content"
        properties: [
          key: "valid"
          type: "boolean"
          optional: true
          description: """
                       With `validateOnly: true` only (`200 OK`): whether the template would be stored. The answer is `{ valid, problems, warnings, sensitive, secretLocals, hosts, stepUp }`: `problems` the reasons of a refusal, `sensitive` whether the type carries a one-time secret, `secretLocals` the secret variables it prints, `hosts` the hosts its links and images name, `stepUp` whether the write will need a recent second factor.
                       """
        ]
      errors: [
        key: "invalid-request-structure"
        http: "400"
        description: """
                     Body must be `{ pug }` (with an optional `validateOnly`, `true` or `false`).
                     """
      ,
        key: "invalid-parameters-format"
        http: "400"
        description: """
                     The template is not allowed (`data.problems`): outside the allowed Pug subset, or, from 2.0.0-rc.100, a tag that loads or runs something (also as raw HTML), an `on...` attribute, a dotted variable, a void tag with content, a source above 65536 characters, and in a template that prints a secret, a secret not standing alone or not the whole `href` of a link, raw HTML, a `style`, form or media tag, a link or image on a host that is neither the platform's nor in `services.email.templateLinkHosts`, or a templated address outside its rules.
                     """
      ,
        key: "forbidden"
        http: "403"
        description: """
                     #{since100} A template that carries a one-time secret, without `config:security` (`data.permission: 'config:security'`) or, for a write, without a recent second factor (`data.stepUp: true`).
                     """
      ]
    ,
      id: "delete-template"
      type: "method"
      title: "Delete a template"
      http: "DELETE /system/admin/mail/templates/{type}/{lang}/{part}"
      description: """
                   #{credential("mail:write", false)} #{secretTemplates}
                   """
      result:
        http: "204 No Content"
      errors: [
        key: "forbidden"
        http: "403"
        description: """
                     #{since100} A template that carries a one-time secret, without `config:security` (`data.permission`) or a recent second factor (`data.stepUp: true`).
                     """
      ]
    ,
      id: "send-test"
      type: "method"
      title: "Send a test mail"
      http: "POST /system/admin/mail/send-test"
      description: """
                   Sends a test email using a template. Requires SMTP to be configured. From open-pryv.io 2.0.0-rc.100 the mail is given `USERNAME` as the fixed name `sample` (which no account can take) and `EMAIL` as the recipient's address.

                   #{credential("mail:write", false)}
                   """
      params:
        properties: [
          key: "type"
          type: "string"
        ,
          key: "lang"
          type: "string"
        ,
          key: "recipient"
          type: "string | object"
          description: """
                       An email string, or `{ name, email }`.
                       """
        ]
      result:
        http: "200 OK"
        properties: [
          key: "sent"
          type: "boolean"
        ]
    ]
  ,
    id: "integrity"
    title: "Integrity"
    sections: [
      id: "check-platform-integrity"
      type: "method"
      title: "Check platform integrity"
      http: "GET /system/check-platform-integrity"
      description: """
                   Runs the platform and user-index integrity checks.

                   #{credential("integrity:read", true)}
                   """
      result:
        http: "200 OK"
        properties: [
          key: "checks"
          type: "array"
          description: """
                       The platform and users-index check results.
                       """
        ]
    ,
      id: "migrations-status"
      type: "method"
      title: "Storage migrations status"
      http: "GET /system/migrations-status"
      description: """
                   Whether the storage schema is behind the code, for deploy checks. With `migrations.autoRunOnStart: false` a core boots and serves with migrations pending, and the methods that need the new schema fail until `node bin/migrate.js up` has run: poll this route until `upToDate` is `true` before switching traffic. The state is read on every call. Answers 200 whenever the state could be read, pending or not; a 404 means no or a wrong credential, or a core older than this route.

                   #{credential("migrations:read", true)}
                   """
      result:
        http: "200 OK"
        properties: [
          key: "migrations"
          type: "object"
          description: """
                       `autoRunOnStart` (boolean), `upToDate` (boolean), `pending` (number of migrations not applied, all engines), `engines`: per migration-capable engine `{ id, currentVersion, targetVersion, pending }` (`pending`: the migration filenames not applied yet). With `autoRunOnStart: true`, `upToDate: false` means the boot-time run failed or was interrupted.
                       """
        ]
    ,
      id: "event-types-status"
      type: "method"
      title: "Event-types dictionary status"
      http: "GET /system/event-types-status"
      description: """
                   Whether the published event-types dictionary has loaded. While it has never loaded the core runs `degraded` on its embedded dictionary and refuses unknown event types: alert on `degraded: true`. From 2.0.0-rc.92, `lastError` of a failed download gives the HTTP status class only (`HTTP 4xx`).

                   #{credential("observability:read", true)}
                   """
      result:
        http: "200 OK"
        properties: [
          key: "eventTypes"
          type: "object"
          description: """
                       `degraded`, `everSucceeded`, `source`, `version`, `embeddedVersion`, `lastSuccessAt`, `lastAttemptAt`, `lastError`.
                       """
        ]
    ,
      id: "audit-status"
      type: "method"
      title: "Audit status"
      http: "GET /system/audit-status"
      description: """
                   From 2.0.0-rc.90. How many audit records the answering core could not write since it started: alert on `lost.total` above 0. Counts only, with no account, method or message; the core's `error` log lines carry the failures. Each core answers for itself, so poll every core. See [audit setup](/customer-resources/audit-setup/#records-that-could-not-be-written).

                   #{credential("observability:read", true)}
                   """
      result:
        http: "200 OK"
        properties: [
          key: "audit"
          type: "object"
          description: """
                       `active` (boolean, `audit.active`), `scope` (`core`: all the workers of the core; `process`: only the process that answered, when it runs without a master or the master did not answer in time: a partial answer on a core with several workers), `since` (when the counting process started, in seconds), `lost`: `total`, `byKind` (`valid`, `error`, `event`), `byReason` (`storage-write-failed`, `storage-unavailable`, `invalid-record`, `syslog-failed`), `lastAt` (time of the last one in seconds, or `null`).
                       """
        ]
    ]
  ,
    id: "operator-clis"
    title: "Operator CLIs"
    description: """
                 The `bin/*.js` scripts complement the HTTP surface (they open the storages / platform database directly, so they work while the API is down). Key ones:

                 - **admin.js**: setup and administrators: `setup-code`, `setup finish`, `claim-code`, `roles list|grant|revoke`, `sessions revoke`, `audit tail` (`--account <userId>` and `--username -` from 2.0.0-rc.93), `audit export`, `audit prune` (from 2.0.0-rc.99), `audit prune-users` (from 2.0.0-rc.109: the [retention of the accounts' trails](/customer-resources/audit-setup/#retention-of-the-accounts-trails) run by hand), `tokens list [--json]` and `tokens revoke <tokenId>` (from 2.0.0-rc.117: the shell side of [script tokens](#script-tokens); `sessions revoke` then also ends the account's script tokens minted until then), `managed-storage status|root create <username> --json` (from 2.0.0-rc.117: one JSON object on stdout, for scripts). See [First boot and administrators](/customer-resources/administrators/#binadminjs).
                 - **platform-config.js**: the platform configuration held in the platform store: `list`, `get`, `set`, `unset`, `seed`, `export`, `import`, and from 2.0.0-rc.99 `history`, `revert`, `files-report`. From 2.0.0-rc.101, `set accountErasure.ledger.retentionDays <days> --shorten-ledger-retention` and `unset accountErasure.ledger.retentionDays --shorten-ledger-retention` lower or remove the stored row of the erasure ledger's retention, which the store otherwise only lengthens (the API, the portal and `--force` refuse it): the flag goes with these two commands of this key only, the write is recorded in the core's platform trail (`admin.cli.platformConfig.ledgerRetentionShortened`), and nothing is done when that record cannot be written. From 2.0.0-rc.106, `set`, `unset`, `seed`, `import` and `revert` refuse a `hostings` hierarchy that leaves a core's hosting or an active administrator grant's scope out, as the API does, unless `--allow-orphans` (`--force` does not lift it): such a write is recorded in the core's platform trail (`admin.cli.platformConfig.orphansAllowed`, with the cores and grants left out), and nothing is done when that record cannot be written. #{since107} `core list`, `core get <key>`, `core set <key> <value>`, `core unset <key>` and `core history` act on the per-core rows of the core whose shell runs the tool (`core set` refuses what the API refuses unless `--force`; recorded in the core's platform trail as `admin.cli.coreConfig.set` / `.unset`, exit code 3 when the record cannot be written, the row being written anyway); `core prune <coreId>` removes the rows of a core that left the platform (`admin.cli.coreConfig.prune`); `export` adds the rows of every core (`cores`), `import --with-core-rows` writes those of the core it runs on. #{since108} `cache show` and `cache clear` read or remove this core's [boot cache](/customer-resources/platform-configuration/#the-boot-cache) (they work while the platform store is down); `unset` and `core unset` also remove the key from this core's boot cache; `unset`, `core unset` and a `revert` that removes the row of a value the boot requires are refused (exit code 1) unless `--force` (`core unset --force` puts `force: true` in its platform-trail record, `unset` and `revert` name `--force` in the tool's log line); `set` and `import` refuse a `hostedSites` value naming a site whose name the platform already uses, as the API does (`hosted-site-name-in-use`), unless `--force`. #{since109} `set --secret <key>` and `core set --secret <key>` write a [secret](/customer-resources/platform-configuration/#secrets-from-a-cores-shell), read from stdin (a prompt without echo, or a pipe) or `--value-file <file>` (refused when other users may read it), never from an argument; `secrets status` lists every secret row (opens here, destination, file line by fingerprint, a `core.secretsKey` shared with another core); `seed --with-secrets` seals this core's file secrets where no row exists; `export` writes secrets sealed, `--no-secrets` leaves them out; `import` writes a sealed value as it is, refuses a clear one, needs `--force` for one this core cannot open; `get`, `list` and `cache show` print fingerprints; each secret write is recorded in the platform trail (`admin.cli.platformConfig.set` / `.unset`, `admin.cli.coreConfig.set` / `.unset`). #{since110} `secrets rekey --old-root-file <file> [--dry-run]` seals the platform secret rows and the stored OTLP headers again under the current `auth.keyRoot`, from a former root; `core secrets rekey --old-key-file <file> [--dry-run]` seals this core's rows again under its current `core.secretsKey`, from a former one. The former key is read from a file only its owner may read, never an argument, never printed. Exit code 0 when done, 2 when rows are left (they open under neither key, or are damaged), 1 when a store error stopped the run (what was sealed before is recorded; run it again to go on). Recorded in the platform trail (`admin.cli.platformConfig.rekey`, `admin.cli.coreConfig.rekey`, fingerprints only); no restart. See [Sealing the secrets again after a change of key](/customer-resources/platform-configuration/#sealing-the-secrets-again-after-a-change-of-key). See [Platform configuration](/customer-resources/platform-configuration/#editing-from-a-cores-shell-binplatform-configjs) and [Per-core rows](/customer-resources/platform-configuration/#from-a-cores-shell).
                 - **admin.js limits report**, from 2.0.0-rc.100: what the accounts of a core hold against the size limits and quotas (read-only, run it on every core). See [Stored sizes and account quotas](/customer-resources/rate-limiting/#before-you-upgrade-the-report).
                 - **admin.js cmc audit-peers**, from 2.0.0-rc.100: the consent relationships whose counterparty does not verify against its host, or is outside `cmc.allowedPeerHosts` (read-only, run it on every core, recorded in the platform trail). See [Auditing the counterparties](/guides/cross-account-messaging/#auditing-the-counterparties-cmc-audit-peers).
                 - **admin.js delegation audit-delegates**, from 2.0.0-rc.107: the active delegation relationships of a core's accounts with a verdict on each delegate account (`ok`, `gone`, `unknown`); report only by default, `--apply` retires the relationships whose delegate is gone and tells the running core (run it on every core once every core runs 2.0.0-rc.107, recorded in the platform trail). See [Delegation relationships](/customer-resources/administrators/#delegation-relationships-delegation-audit-delegates).
                 - **bootstrap.js**: cluster bootstrap: `new-core`, `init-ca-holder`, `list-tokens`, `revoke-token`, `promote-core`. From 2.0.0-rc.101 `revoke-token <core> --ip <ip>` (and the rollback of a failed `new-core`) also removes the core's pre-registration, so `new-core` can issue again for that id without `--replace`; `new-core --replace` with another `--ip` removes the previous IP from `lsc.<domain>` unless another core has it. From 2.0.0-rc.106 `revoke-token` (and the rollback of `new-core`) undoes only a pre-registered core that never started: the entry and the DNS records of a core that joined are left alone, also when it is closed to new accounts. #{since114} `new-core` writes bundles of version 8 (a request ticket: no platform secret, no node key; the joining core gets both from [Join a core (certificate request)](#join-a-core-certificate-request)), prints the join URL instead of the ack URL, refuses a name the platform's DNS answers itself (`lsc`, `reg`, `access`, `mfa`) and, unless `--keep-accounts`, a core id with no core-info row to which accounts are still assigned; `revoke-token` says which case applies (the back-out of an unused version 8 bundle, a token already used, the token of a bundle of the earlier form). New: `reissue-cert <coreId> [--out <file>]` (on the CA holder: a one-hour reissue token, file mode 0600) and `request-cert --token-file <file> [--trust-system-ca]` (on the core: a new key and a node certificate, no secret), the way back for an expired certificate or a refused renewal; `remove-core <coreId> [--ip <ip>] [--force]` (on the CA holder: stops the core's renewals, closes its tokens, removes its Raft node, its row, its DNS name and its IP in `lsc`; recorded as `admin.cli.cores.removed`; exit 2 when a step is left, 3 when the record could not be written). Run as root, `new-core`, `init-ca-holder` and `reissue-cert` hand the CA directory to the server's user. See [Single node to cluster](/customer-resources/single-node-to-cluster/), [Node certificates](/customer-resources/single-node-to-cluster/#node-certificates-lifetime-renewal-and-reissue) and [Removing a core](/customer-resources/single-node-to-cluster/#removing-a-core-remove-core).
                 - **certificates.js**, #{since114}: the Let's Encrypt rows of the platform store. `status [--json]` says under which at-rest key each row opens (`letsEncrypt.atRestKey`, `letsEncrypt.atRestKeyPrevious`, neither, unreadable; exit 2 for neither or unreadable); `drop --yes [--account]` removes every certificate row (and with `--account` the ACME account row) so that the renewer issues afresh, after an exposure of the at-rest key or when the former key is lost (refused without `--yes`; recorded as `admin.cli.certificates.delete`; it revokes nothing at the CA). See [Rotating the at-rest key](/customer-resources/ssl-certificate/#rotating-the-at-rest-key-letsencryptatrestkeyprevious).
                 - **cmc-scrub-credentials.js**: removes, in place, the access tokens older records kept: the CMC records, and with `--legacy-collector` (from 2.0.0-rc.100; every field of a record and the copies in accesses' `clientData` from 2.0.0-rc.101) the records of a legacy collector app. `--dry-run` first, `--report <file>`. After a rewrite: restart the workers of each core, run the dry run again until it finds nothing, start a new full backup. See [Tokens left in stored records](/guides/cross-account-messaging/#for-platform-operators-tokens-left-in-stored-records).
                 - **dns-records.js**: manage persistent DNS records: `list`, `load`, `delete`, `export`. The only way, with `/reg/records`, to the records the [DNS record routes](#dns-records) refuse. From 2.0.0-rc.98: the bare domain is `@` (`delete @` gives it back to the files), `load --replace` keeps `@` when the file has none (`--replace-apex` removes it too), `load --force` writes `@`, MX or CAA although a core without a `release` is listed. See [DNS configuration](/customer-resources/dns-config/#bindns-recordsjs-cli).
                 - **observability.js**: OpenTelemetry posture: `show`, `enable`, `disable`, `set-endpoint`, `set-header`, `clear-headers`, `set-interval`, `set-app-name`. Up to 2.0.0-rc.109 `set-header` is the only way to the OTLP headers. #{since110} [Set the OTLP headers](#set-the-otlp-headers) writes them too; `set-header` binds the headers to the stored endpoint (unbound, with a warning, when none is stored) and keeps the stored ones only when they were entered for that endpoint, dropping the others (printed as a count); `set-endpoint` warns when stored headers were entered for another endpoint, or are unbound; `show` prints a count and a fingerprint, never a header name.
                 - **mail.js**: mail templates: `templates list|get|set|delete|seed`, `send-test`.
                 - **oauth-client.js**: OAuth2 app-account management: `create`, `list`, `show`, `update`, `revoke`, key revocation, and the review acts `validate`, `unvalidate`, `suspend`, `resume`; from 2.0.0-rc.94 `reject-submission <clientId> --digest <d> --reason <text>`, and `show` prints a waiting submission (no approval of a submission from the shell: it does not read account data).
                 - **audit-chain.js**, from 2.0.0-rc.108: the audit chain, tamper evidence of the audit log: `verify` (offline and read-only, on a copy of the audit store; `--pubkey`, `--anchors`, `--user`, `--chain-since`, `--json`, and from 2.0.0-rc.109 `--no-account-cuts`; exit 1 on a failure, 2 when incomplete), `keygen --out <file>` (a new Ed25519 checkpoint key), `checkpoint` (signs the heads of idle trails, from cron, as the server's OS user; `--reanchor` sends the stored signed checkpoints to the anchor again). See [The audit chain](/customer-resources/audit-setup/#the-audit-chain-tamper-evidence) and [Tamper evidence](/guides/audit-logs/#tamper-evidence-the-audit-chain).
                 - **backup.js** / **migrate.js** / **migrate-platform.js**: backup/restore and database/platform migrations.
                 - **integrity-check.js**, **backfill-access-index.js**, **breach-scope.js**, **reconcile-user-cores.js**: maintenance.
                 - **check-config.js**, **config-to-env.js**, **init.js**: configuration and install.

                 Run each with `--help` for its full options.

                 **Output** (#{since101}): every tool but `bin/master.js` sends its console logs to stderr (`logs.console.stderr`), so its output alone is on stdout and `--json | jq` works with console logs on (as `production-config.yml` has them). The logs stay visible in the terminal and in `docker exec` output; a script that read them from stdout reads them from stderr now.
                 """
  ]
