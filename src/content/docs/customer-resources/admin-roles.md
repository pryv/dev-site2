---
title: 'Roles, scopes and local policy'
description: "The administrator roles of Pryv.io, the permissions each role gives, the scopes a grant can have (platform, region, zone, hosting, core), each core's local policy, and how roles are granted and revoked."
---


An administrator's power is a set of **grants** stored in the platform store under the account id: each grant is a **role** (a fixed bundle of permissions) at a **scope** (where it counts), optionally with an expiry. Each core computes, on every request, what the grants give on that core, under that core's own **local policy**. Every route checks one permission; the [Admin API reference](/reference-admin/) names it for each route.

How administrators sign in and how the first one gets a role: [First boot and administrators](/customer-resources/administrators/).

From open-pryv.io 2.0.0-rc.91 there is one role, `owner`, at scope `platform`. The other five roles, the narrower scopes, the local policy and role management over HTTP come with 2.0.0-rc.92. With an unchanged configuration, an existing `owner` at `platform` keeps every permission on every core.

## Permissions

A permission is named `<capability>:<action>`. The list is a public contract: a name is added, never renamed nor reused with another meaning.

| Permission | What it allows |
|---|---|
| `setup:read` | read the setup checks |
| `setup:write` | replace the setup code, finish setup |
| `roles:read` | list the role rows, read one account's grants, find an account id by username |
| `roles:grant` | grant and revoke roles (step-up) |
| `claimCodes:mint` | mint claim codes (step-up) |
| `users:read` | list the accounts, read an account's usage, resolve an access id |
| `users:write` | create an account, reserve or update an account's platform fields |
| `users:delete` | delete an account's platform fields (step-up) |
| `users:erase` | [erase an account](/customer-resources/administrators/#erasing-an-account) for good (step-up; from 2.0.0-rc.96) |
| `users:resetMfa` | turn off an account's second factor |
| `invitations:read`, `invitations:write` | list, create and delete [invitation tokens](/reference-admin/#invitation-tokens) (from 2.0.0-rc.93) |
| `cores:read` | list the cores; from 2.0.0-rc.99 also read the state of a [workers restart](/customer-resources/platform-configuration/#restarting-the-workers-of-a-core) |
| `cores:write` | from 2.0.0-rc.99: [restart the workers of a core](/customer-resources/platform-configuration/#restarting-the-workers-of-a-core) (step-up; no route before) |
| `cores:availability` | from 2.0.0-rc.106, with `cores:write`: [close a core to new accounts, or open it again](/customer-resources/platform-configuration/#closing-a-core-to-new-accounts) (step-up); a [lockdown](/customer-resources/platform-configuration/#lockdown) may refuse it alone |
| `config:read`, `config:write` | read and write the [platform configuration](/customer-resources/platform-configuration/) held in the platform store; from 2.0.0-rc.99 `config:read` also reads its [history](/customer-resources/platform-configuration/#history-and-reverting-a-change) |
| `config:security` | from 2.0.0-rc.99, with `config:write`: write or delete a platform configuration key marked `ownerOnly` (none in 2.0.0-rc.99; from 2.0.0-rc.100 the [sign-in pages, allow-lists and the portal's address](/customer-resources/platform-configuration/#sign-in-pages-allow-lists-and-the-portals-address), from 2.0.0-rc.106 the [hostings hierarchy](/customer-resources/platform-configuration/#the-hostings-hierarchy)) and delete the row of a key the release does not know; read the [secret fingerprints](/customer-resources/platform-configuration/#comparing-the-secrets-of-the-cores) of the cores; from 2.0.0-rc.100, with `mail:write`, write or delete the [mail templates that carry a one-time secret](/customer-resources/emails-setup/#templates-that-carry-a-one-time-secret) (step-up) |
| `coreConfig:write` | from 2.0.0-rc.107: write, remove and seed the [per-core rows](/customer-resources/platform-configuration/#per-core-rows-values-of-one-core) of the core that serves the call (reads need `config:read`); the seed and some keys with a recent second factor. Not a platform-wide write: a grant scoped to the core gives it there |
| `coreConfig:security` | from 2.0.0-rc.107, with `coreConfig:write`: write or remove a per-core row of a key marked `ownerOnly` (`http.trustedProxies`, `accesses.deletionRecords.retentionDays`, `oauth.audienceBoundSessions`, the mail sender `services.email.from.name` and `.address`) or of a key the release does not know. Not a platform-wide write either: an `owner` grant scoped to the core gives it there. `core.hosting` needs `config:security` at scope `platform` instead |
| `configEffective:read` | read a core's [effective configuration](/reference-system/#get-the-effective-configuration) |
| `certs:read`, `certs:write` | list certificates, force a renewal |
| `dns:read`, `dns:write` | list and change the runtime [DNS records](/reference-admin/#dns-records) (from 2.0.0-rc.93); from 2.0.0-rc.98 `dns:read` also reads and refreshes [what a core's DNS serves](/reference-admin/#get-the-dns-zone) |
| `dns:zone` | with `dns:write`, write and delete the bare domain's records (`@`: MX, CAA, NS, SOA...) and move a static entry of a core's files to the platform store ([The bare domain in the platform store](/customer-resources/dns-config/#the-bare-domain-in-the-platform-store); step-up; from 2.0.0-rc.98) |
| `mail:read`, `mail:write` | read and change mail templates, send a test mail; from 2.0.0-rc.100 the templates that carry a one-time secret also need `config:security` |
| `observability:read` | read the event-types and audit status, and from 2.0.0-rc.93 the [observability settings](/reference-admin/#observability-settings) |
| `observability:write` | change the observability settings (from 2.0.0-rc.93) |
| `migrations:read` | read the storage migrations status |
| `integrity:read` | run the platform integrity check |
| `audit:read` | read the [administration audit trail](/customer-resources/admin-audit/) |
| `erasures:read` | read the [erasure ledger](/reference-system/#erasures) |
| `extId:read`, `extId:write`, `extId:release` | read and change [external-id](/customer-resources/external-ids/) namespaces, release an id |
| `autoDeletion:clear` | [stop a pending deletion](/reference-system/#stop-a-pending-deletion) |
| `delegation:write` | the calls between cores of account delegation (admin key only) |
| `oauthClients:read`, `oauthClients:review` | read OAuth clients, review them ([OAuth app review](/customer-resources/oauth-app-review/)) |
| `oauthClients:write` | from 2.0.0-rc.93, with `config:write`: write the OAuth registration policy keys of the [platform configuration](/customer-resources/platform-configuration/#keys-the-platform-store-holds) (from a grant at scope `platform` only) |
| `publishers:read`, `publishers:review` | read and decide about app publishers |
| `managedStorage:read`, `managedStorage:write`, `managedStorage:delete` | from 2.0.0-rc.97: read, change and purge [managed storage](/customer-resources/managed-storage/#administration) (`write` and `delete`: step-up) |
| `adminTokens:read`, `adminTokens:write` | from 2.0.0-rc.117: list [script tokens](/customer-resources/administrators/#script-tokens); mint and revoke them (`write`: step-up, platform-wide) |

Also defined, for an administration surface that no route serves with a session yet: `bootstrap:issue`. (`invitations:*`, `dns:*` and `observability:write` had no route before 2.0.0-rc.93, `cores:write` before 2.0.0-rc.99.)

## Roles

| Role | Permissions |
|---|---|
| `owner` | every permission |
| `operator` | `setup:read`, `roles:read`, `users:read`, `invitations:read`, `cores:read`, `cores:write`, `cores:availability` (from 2.0.0-rc.106), `config:read`, `config:write`, `coreConfig:write` (from 2.0.0-rc.107), `configEffective:read`, `certs:read`, `certs:write`, `dns:read`, `dns:write`, `mail:read`, `mail:write`, `observability:read`, `observability:write`, `migrations:read`, `integrity:read`, `extId:read`, `extId:write`, `oauthClients:read`, `publishers:read`, `adminTokens:read` (from 2.0.0-rc.117) |
| `support` | `users:read`, `users:write`, `users:delete`, `users:resetMfa`, `invitations:read`, `invitations:write`, `extId:read`, `extId:release`, `autoDeletion:clear` |
| `auditor` | `setup:read`, `roles:read`, `users:read`, `invitations:read`, `cores:read`, `config:read`, `configEffective:read`, `certs:read`, `dns:read`, `mail:read`, `observability:read`, `migrations:read`, `integrity:read`, `audit:read`, `erasures:read`, `extId:read`, `oauthClients:read`, `publishers:read`, `adminTokens:read` (from 2.0.0-rc.117) |
| `app-reviewer` | `oauthClients:read`, `oauthClients:write`, `oauthClients:review`, `publishers:read`, `publishers:review` |
| `viewer` | `cores:read`, `config:read`, `configEffective:read`, `certs:read`, `dns:read`, `mail:read`, `observability:read`, `migrations:read`, `integrity:read`, `oauthClients:read`, `publishers:read` |

Only `owner` holds `roles:grant`, `claimCodes:mint`, `setup:write`, `delegation:write`, `bootstrap:issue`, from 2.0.0-rc.96 `users:erase` (owners' sessions list it among their permissions from that release), from 2.0.0-rc.98 `dns:zone`, from 2.0.0-rc.99 `config:security`, from 2.0.0-rc.107 `coreConfig:security`, and from 2.0.0-rc.117 `adminTokens:write`. An unknown role in a role row gives nothing.

**Per-core rows** (from 2.0.0-rc.107). The capability `coreConfig` groups the writes of a core's [per-core rows](/customer-resources/platform-configuration/#per-core-rows-values-of-one-core). Both its permissions count on the core that serves the call, from any grant whose scope covers it or a local grant, so an `operator` (or an `owner`) scoped to `core:core-2` edits the per-core rows of `core-2` only; `admin.localPolicy.requireLocalScope: [coreConfig:write]` keeps them from replicated grants on a core. Two consequences, recorded as choices:

- **`core.hosting` is the exception.** It decides which `hosting:`, `zone:` and `region:` grants cover the core, so its row needs `config:security` from a grant at scope `platform`, with a recent second factor: an owner scoped to the core is refused.
- **The mail sender of one core.** An `owner` scoped to a core holds `coreConfig:security` there, so it can set the From name and address of the mails that core sends (the per-core rows of `services.email.from.name` and `.address`), where the platform row needs `config:security` at scope `platform`. Such an owner already erases accounts on its core; a core that does not want it pins the two keys to its files (`platform.configStore.localOnly`).

The [lockdown](/customer-resources/platform-configuration/#lockdown) `capabilities.coreConfig: readonly` refuses these writes (the `gitops` profile sets it). `hidden` behaves as `readonly`: the reads are gated by `config:read`, so the portal may hide the module while the read routes still answer.

**Step-up.** `roles:grant`, `claimCodes:mint`, `users:delete` and `users:erase` need a second factor younger than `admin.session.stepUpMinutes`, whatever the role (see [step-up](/customer-resources/administrators/#administrator-sessions)). So do the writes of the [DNS records](/reference-admin/#dns-records) (`dns:write`, and `dns:zone` for the bare domain), and from 2.0.0-rc.99 the restart of a core's workers (`cores:write`), and from 2.0.0-rc.106 opening or closing a core to new accounts (`cores:availability`), and from 2.0.0-rc.107 the seed of a core's per-core rows and the writes of the per-core keys marked so (`coreConfig:write`), and from 2.0.0-rc.117 the mint and the revocation of [script tokens](/customer-resources/administrators/#script-tokens) (`adminTokens:write`).

**Script tokens** (from 2.0.0-rc.117) hang off an account holding a role: on each core a token gives the permissions listed on it (`users:read`, `managedStorage:read` at most) that its holder's grants give there, now, under that core's local policy below. A token held by an account granted `auditor` at `core:<id>` reads that core's accounts only.

**An account that has a delegate** ([account delegation](/guides/account-delegation/)) opens no administrator session and is granted no role, from 2.0.0-rc.95: see [No administration while delegated](/customer-resources/administrators/#no-administration-while-delegated).

## Scopes

| Scope | Counts on |
|---|---|
| `platform` | every core |
| `region:<id>` | the cores whose hosting is in that region of the `hostings` hierarchy |
| `zone:<id>` | the cores whose hosting is in that zone |
| `hosting:<id>` | the cores of that hosting (`core.hosting`, `default` when unset) |
| `core:<id>` | that core (`core.id`) |

An id is 1 to 128 of `A-Z a-z 0-9 . _ -`. A core's place is read from its `core.id`, its `core.hosting` and the `hostings` hierarchy (regions, then zones, then hostings). An id that the hierarchy or the core list does not know never matches: such a grant is an **orphan** and gives nothing (the role list and `bin/admin.js roles list` show it with `scopeState: orphan`). Without a `hostings` hierarchy only `platform`, `hosting:default` and `core:<id>` can match.

Boot and `bin/check-config.js` refuse a `hostings` hierarchy in which a zone key appears in two regions or a hosting key in two zones: a `zone:` or `hosting:` scope would be ambiguous. Rename the duplicate before upgrading.

From 2.0.0-rc.106 the hierarchy can be held in the platform store ([The hostings hierarchy](/customer-resources/platform-configuration/#the-hostings-hierarchy)): the row replaces every core's files' hierarchy, and the scopes are matched against it as soon as it is written. A change that would turn an active grant into an orphan (a region, zone or hosting it names left out) is refused (`409 platform-config-in-use`): change or revoke the grant first.

What a grant gives on a core:

1. **Platform-wide writes** (`roles:grant`, `claimCodes:mint`, `setup:write`, `config:write`, `config:security` (from 2.0.0-rc.99), `dns:write`, `dns:zone` (from 2.0.0-rc.98), `mail:write`, `observability:write`, `invitations:write` (from 2.0.0-rc.93: a token registers on any core), `adminTokens:write` (from 2.0.0-rc.117: a script token is a platform row, read by every core), `extId:write`, `cores:write`, `cores:availability` (from 2.0.0-rc.106), `bootstrap:issue`, `delegation:write`) come only from grants at scope `platform`. So only a platform owner manages roles and mints claim codes, and a `support` grant scoped to a region, zone, hosting or core (or a local grant) no longer creates invitation tokens.
2. **OAuth client and publisher permissions** (`oauthClients:*`, `publishers:*`) come only from grants at scope `platform` or `region:<r>`. A region grant reaches only the clients and publishers whose `regions` are all `r` (see [OAuth app review](/customer-resources/oauth-app-review/#review-over-http)).
3. **Every other permission** comes from a grant whose scope covers the core serving the call. `users:erase` is one of them: an `owner` grant scoped to a core, or a local `owner` grant, erases on that core the accounts that hold no role (`requireLocalScope: [users:erase]` keeps it from replicated grants).

A grant at `core:core-2` with role `support` therefore lets its holder reset second factors and read accounts on `core-2` only, and gives nothing on the other cores. A session still opens on any core for an account that holds an active grant: the session answer lists the permissions of its roles not held on this core under `denied`, with `reason: scope`.

Because a grant may give a permission on this core only, the account routes keep to this core for a session: `PUT /system/users` answers 404 for a username with no account on this core, `POST /system/users/validate` refuses a `core` other than this one before anything is reserved, and `GET /system/accesses/{accessId}` on a multi-core platform answers 404 for an access of another core's account. The admin key keeps the platform-wide behaviour.

## Local policy

`admin.localPolicy` is set in a core's own configuration file, never in the platform store: any core can write a role row, only this core's file protects it. Cores holding different policies is expected (for example a core under a stricter regulation).

```yaml
admin:
  localPolicy:
    acceptReplicatedGrants: true
    requireLocalScope: [users:read, users:delete]
    localGrants:
      - userId: cj5d2kxvv0001example
        role: support
```

- **`acceptReplicatedGrants`** (default `true`): `false` means the grants of the platform store give nothing on this core; only `localGrants` do.
- **`requireLocalScope`** (default `[]`): permission names that only this core's `localGrants` give, whatever the scope of a replicated grant.
- **`localGrants`** (default `[]`): `{ userId, role }`, on this core only. The role's permissions minus the platform-wide writes and minus the OAuth client and publisher permissions. A local grant counts only for an account that also holds an active grant in the platform store (its session and its revocation live there); for any other account it gives nothing.

So on a core with `acceptReplicatedGrants: false` no session holds the OAuth client and publisher permissions: review apps on a core that accepts replicated grants. A permission refused by the policy is listed in the session's `denied` with `reason: local-policy`. The session read and the portal context give this core's policy when it is not the default, with the roles it grants the caller locally (never other accounts' grants).

The policy binds administrator sessions, never the admin key nor a setup session (the admin key's reach is [`auth.adminAccessKeyScope`](/customer-resources/administrators/#the-admin-key-authadminaccesskeyscope)). The core logs the effective policy at boot, without account ids. Boot and `bin/check-config.js` refuse an invalid one (unknown keys, an unknown permission name, a malformed account id or role) and warn about a `requireLocalScope` entry that no local grant can give.

## Managing roles

| Act | HTTP | Shell |
|---|---|---|
| list every role row | [`GET /system/admin/roles`](/reference-admin/#list-roles) | `node bin/admin.js roles list` |
| one account's grants | [`GET /system/admin/roles/{userId}`](/reference-admin/#get-an-accounts-roles) | |
| account id from a username | [`GET /system/admin/roles/by-username/{username}`](/reference-admin/#get-an-accounts-roles-by-username), on the account's home core | |
| grant a role at a scope | [`PUT /system/admin/roles/{userId}`](/reference-admin/#grant-a-role) `{ role, scope, expiresAt? }` | `node bin/admin.js roles grant <userId\|username> --role <r> --scope <s> [--expires 30d]` |
| revoke | [`DELETE /system/admin/roles/{userId}?role=&scope=`](/reference-admin/#revoke-roles) | `node bin/admin.js roles revoke <userId\|username> [--role <r>] [--scope <s>]` |
| give a role to someone not known yet | [claim code](/customer-resources/administrators/#claim-codes) at that role and scope | `node bin/admin.js claim-code --role <r> --scope <s>` |
| stop an account's sessions | | `node bin/admin.js sessions revoke <userId\|username>` |

Role rows never hold a username: a grant names the account id, which `GET /system/admin/roles/by-username/{username}` gives on the account's home core (elsewhere it answers 400 with the home core's URL, or from open-pryv.io 2.0.0-rc.101 `503 api-unavailable` when the platform has no usable address for that core). From 2.0.0-rc.95 a grant is written only for an account of the core that answers it (any other id: `404 unknown-resource`, nothing written), so on a multi-core platform send it to the account's home core. Granting a role that the account already holds at the same scope replaces that grant (to change its expiry, for example). `expiresAt` is in milliseconds since the epoch, in the future. A revocation without `role` removes every grant of the account; with `role` (and optionally `scope`) only those. Revoking a grant takes effect at the next request, on every core.

Granting and revoking need `roles:grant` with a recent second factor, or the admin key (granting is refused to the admin key under `break-glass`; revoking, listing and reading one account's grants are break-glass routes, finding an account id by username is not: see [the break-glass routes](/customer-resources/administrators/#the-admin-key-authadminaccesskeyscope)). The last lasting owner grant is protected: see [claim codes](/customer-resources/administrators/#claim-codes).

Every grant, revocation and claim is recorded in the [platform trail](/customer-resources/admin-audit/) of the core that served it, in the acting administrator's own trail and, when that account is on this core, in the grantee's trail (`admin.role.granted`, `admin.role.revoked`).
