---
title: 'Recovery and command line'
description: "What a Pryv.io platform operator runs on a core's shell when nobody can sign in to the platform portal, the portal is not reachable or a code expired: a new setup code, an administrator claim code, roles from the shell, the key root and its tools, the OpenID Connect signing keys, the platform configuration from the shell, and the OAuth clients bound to one account."
---


This page is for **platform operators**: the people who hold shell access to the cores of a Pryv.io platform. Use it when the [platform portal](/customer-resources/portal/) cannot help:

- nobody can sign in to the portal (no administrator yet, the last administrator lost its account or its role, a stored setting locks the portal out);
- the portal is not reachable (a core does not start, the portal's site is not served);
- a setup code or a claim code expired before it was used.

Every command below talks to the platform store directly, from a core's shell: it works while the API and the portal are down. **Shell access to a core is the proof of being the operator**: these tools ask for no session and no second factor. How administrators work when the portal is available: [First boot and administrators](/customer-resources/administrators/) and [Roles, scopes and local policy](/customer-resources/admin-roles/).

## Where to run the commands

- **On a core's host, in the open-pryv.io install folder** (the folder that holds `bin/` and `config/`), as the operating-system user the server runs as. A tool that records its act in the core's [platform trail](/customer-resources/admin-audit/) refuses to act when that user cannot write the trail, and says so: "Run this tool as the OS user the server runs as (with docker: docker exec --user &lt;that user&gt; ...)".
- **In the Docker image**, inside the container, as the user `node` (the server's user in the image):

  ```bash
  docker exec --user node <container> node bin/admin.js roles list
  ```

- **With the core's configuration.** Use the same `NODE_ENV` as the core. A core started with `--config <file>` (a host install, a core joined with a bootstrap bundle) runs `bin/admin.js`, `bin/keys.js`, `bin/platform-config.js` and `bin/oauth-client.js` with the same `--config <file>` (`bin/oauth-client.js` takes it on every command from open-pryv.io 2.0.0-rc.113; on 2.0.0-rc.112 give the file through the environment: `config=<file> node bin/oauth-client.js ...`). From 2.0.0-rc.113 the server and every `bin/` tool refuse a file that does not exist, `--config` without a file and a repeated `--config`, before anything is opened:

  ```bash
  NODE_ENV=production node bin/admin.js roles list --config <config-file>
  ```

  A core started without `--config` (the Docker image reads `config/override-config.yml`) runs them without it.
- **Outputs that hold a code or names**: a setup code and a claim code are printed once and never stored (only their SHA-256 is). Keep the output out of shared logs and tickets.
- Every tool prints its usage with `--help`.

## First administrator: the setup code

A fresh platform waits for its first administrator: its first boot prints a **setup code** once, in a marked block of the boot log, with the addresses of the setup page. Only the code's hash is kept, so a restart cannot show it again. When the code is lost or expired:

```bash
node bin/admin.js setup-code
node bin/admin.js setup-code --new
```

- `setup-code` prints the setup state (`pending` or `ready`) and, while setup is pending, when the code was issued and until when it is valid, or `none valid (expired, used or replaced): mint one with --new`.
- `setup-code --new` replaces the code (the previous one stops working) and prints the new one, once:

  ```
  ========================================================================
    PRYV SETUP CODE: one-time, valid until 2026-12-24T10:00:00.000Z

        XXXXX-XXXXX-XXXXX-XXXXX-XXXXXX

    Enter it on the built-in setup page of this core:
        https://<core>/system/setup/
    ...
  ========================================================================
  ```

- Once setup is done, `--new` is refused: there is no setup code to replace; an administrator role is then given with a [claim code](#administrator-claim-code).

**Enter the code** on the core's built-in setup page, `/system/setup/` on any core (also on its bare IP address, `http://<ip>:<port>/system/setup/`), or in the portal's setup page when it is served. The built-in page needs no hosted site, no DNS and no certificate: it is the way in when the portal cannot be reached. What the page does: [The built-in setup page](/customer-resources/administrators/#the-built-in-setup-page).

**Finish setup without a first administrator** (an automated install that provisions with the admin key):

```bash
node bin/admin.js setup finish
```

It prints `Setup finished: the platform is ready (registration opens, the setup code no longer works).`; the first administrator then gets the role from a claim code.

## Administrator claim code

A **claim code** gives an administrator role to the account that redeems it. It is the way back when the platform is set up but nobody holds a usable role: the platform was upgraded from a release without administrators, setup was finished by automation, or the last owner lost its account or its role.

```bash
node bin/admin.js claim-code --role owner --scope platform
node bin/admin.js claim-code [--role <role>] [--scope <scope>] [--ttl 15m]
```

- Without `--role` and `--scope` the code gives `owner` at scope `platform`. Roles: `owner`, `operator`, `support`, `auditor`, `app-reviewer`, `viewer`. Scopes: `platform`, `region:<id>`, `zone:<id>`, `hosting:<id>`, `core:<id>`.
- Valid 15 minutes by default, at most 24 hours (`--ttl`), single use.
- Printed once:

  ```
  ========================================================================
    ADMINISTRATOR CLAIM CODE: one-time, role owner at scope platform, valid until 2026-12-24T10:15:00.000Z

        XXXXX-XXXXX-XXXXX-XXXXX-XXXXXX

    Whoever holds it and signs in gets the role: hand it over directly.
    It is claimed with POST /system/admin/roles/claim (or in the portal),
    signed in on the account's home core.
  ========================================================================
  ```

**Redeem it** in the portal's claim page (sign in with the account, then enter the code), or with [`POST /system/admin/roles/claim`](/reference-admin/#claim-a-role), signed in on the account's home core. The second-factor rule of administrator sessions applies. Details: [Claim codes](/customer-resources/administrators/#claim-codes).

## Roles from the shell

```bash
node bin/admin.js roles list
node bin/admin.js roles grant <userId|username> --role <role> --scope <scope> [--expires <when>] [--force]
node bin/admin.js roles revoke <userId|username> [--role <role>] [--scope <scope>] [--force]
node bin/admin.js sessions revoke <userId|username>
node bin/admin.js tokens list [--json]
node bin/admin.js tokens revoke <tokenId>
node bin/admin.js audit tail [--method <id>] [--account <userId> | --username <name|->] [--since <when>] [--limit <n>]
```

- `roles list` prints every administrator and its grants (`<role> @ <scope> via <how> by <who> at <time>`, `[inactive]` for an expired grant, `[orphan scope]` for a scope the platform does not know), or `No administrator role on this platform.`
- `roles grant` gives a role at a scope, or replaces that grant, to an account of the core the tool runs on (grant an account of another core on its home core). `--expires`: `90m`, `12h`, `30d` from now, a date (read as 00:00 UTC) or an ISO 8601 date-time with its zone. It prints `Granted: <role> @ <scope> to <userId>.`
- `roles revoke` removes the account's grants (or only those of `--role` / `--scope`); its administrator sessions stop at their next request. **The last lasting owner grant** is removed, or replaced by an expiring one, only with `--force`: the platform is then administered with the admin key and a claim code.
- `sessions revoke` refuses every administrator session of the account opened until now (a lost laptop, a session that should end at once); from open-pryv.io 2.0.0-rc.117 also the [script tokens](/customer-resources/administrators/#script-tokens) the account holds, minted until then.
- `tokens list` and `tokens revoke` (from 2.0.0-rc.117) list and revoke the [script tokens](/customer-resources/administrators/#script-tokens) of the platform without a sign-in nor the admin key: a leaked token is revoked from any core's shell (recorded as `admin.cli.token.revoked`).
- `audit tail` prints the last records of this core's platform trail: who did what, from the API or the shell. A name given on the command line lands in the shell history: prefer `--account <userId>`, or `--username -` to read the name from the standard input.

A username is looked up on the core the tool runs on. `roles revoke` and `sessions revoke` also take the user id of an account of another core.

## Key root and derived keys

From open-pryv.io 2.0.0-rc.112 **a core without `auth.keyRoot` refuses to start** (exit code 1, the message names the setting and the steps), and the command-line tools that check the key root refuse to run without it. `bin/keys.js status` still runs, to show the state. The fix is in the configuration of every core, never in the platform store: on the release the platform runs, set `auth.keyRoot` to the current value of `auth.adminAccessKey` on every core and restart, then rotate `auth.adminAccessKey`. The whole procedure: [The key root and rotating the admin key](/customer-resources/administrators/#the-key-root-and-rotating-the-admin-key).

`bin/keys.js` never prints a key:

```bash
node bin/keys.js status [--json] [--pin-file <file>]
node bin/keys.js pin --out <file> [--purposes <list>] [--unverified-root] [--from-previous-root]
node bin/keys.js change-root begin [--ignore-core <id>]...
node bin/keys.js change-root status [--json]
node bin/keys.js change-root finish [--force --ignore-core <id>]...
node bin/keys.js change-root abort [--force --ignore-core <id>]...
node bin/keys.js rekey-envelopes prepare --out <file> [--purposes totp]
node bin/keys.js rekey-envelopes status [--json]
node bin/keys.js rekey-envelopes run [--dry-run] [--accept-unopened]
node bin/keys.js rekey-envelopes forget --purpose totp [--yes [--lose-previous]]
```

- **`status`**, first, when a core refuses to start over its keys: for each purpose, where its key comes from (its dedicated setting, `auth.keyRoot`, or `auth.adminAccessKey`), whether a dedicated key is pinned, and the state of the platform row `key-root/check`: `match`, `mismatch` (this core's root is not the one the platform's data was written under: the core refuses to start), `absent` (recorded by the next core start) or unreadable. Exit code 2 on a mismatch. A core whose root is not the platform's is fixed in its configuration file (the root the other cores hold), never by editing the row.
- **`pin`** writes to a new file (mode 0600, never printed) the dedicated keys that freeze the purposes whose stored data cannot be re-keyed (the TOTP secrets and the erasure ledger among them) at the keys the root derives today. Copy the settings into every core's configuration, restart, check `status`, back them up, then delete the file.
- **`change-root`** (from 2.0.0-rc.111) changes `auth.keyRoot` core by core: [Changing the key root](/customer-resources/administrators/#changing-the-key-root). A refused step exits with code 2 and writes nothing.
- **`rekey-envelopes`** (from 2.0.0-rc.112) moves the stored TOTP secrets to a key of their own without losing an enrolment: [Moving the TOTP secrets to a key of their own](/customer-resources/administrators/#moving-the-totp-secrets-to-a-key-of-their-own).

**A core that refuses to start because its TOTP key changed** (from 2.0.0-rc.112): the dedicated `services.mfa.methods.totp.secretsKey` was edited, or the key the root derives moved, without the former value in `services.mfa.methods.totp.secretsKeyPrevious`. Put the former configuration back (the dedicated key, or the root, it had), start the core, then move to a new key with `rekey-envelopes`. When the former value is lost, `node bin/keys.js rekey-envelopes forget --purpose totp` counts the secrets that no longer open and, with `--yes`, records the key in effect: those users sign in with a recovery code and enrol again. Run `rekey-envelopes` with the core's configuration, as the user the core runs as.

## OpenID Connect signing keys

From open-pryv.io 2.0.0-rc.111 the platform's OpenID Connect signing keys are one sealed row of the platform store, generated and rotated by the core. The portal's wizard does the same acts; from a core's shell:

```bash
node bin/platform-config.js signing-keys status
node bin/platform-config.js signing-keys generate [--force]
node bin/platform-config.js signing-keys promote <kid> [--force]
node bin/platform-config.js signing-keys retire <kid> [--force]
node bin/platform-config.js signing-keys adopt [--force]
```

- **`status`**: the stored keys (kid, thumbprint, which one signs), the waits, whether each core reads the row and loaded the current revision. Never a key.
- **`generate`**: a new RSA-3072 key generated on this core, published but not signing; the first key of an empty platform signs at once and turns OpenID Connect on on every core that applies the row. At most 4 keys.
- **`promote <kid>`**: the key signs. **Refused until it is published everywhere**: 300 seconds plus two polls of the platform store (`platform.configPollSeconds`) after it was generated, and every core on the current revision.
- **`retire <kid>`**: removes a key that no longer signs. **Refused until the id_tokens it signed expired**: `oauth.idTokenTTL` plus two polls plus a minute after it stopped signing, and every core on the current revision. A key that never signed retires at once; the last key only with `--force`.
- **`adopt`**: appends this core's file keys (inline, or read from their `privateKeyFile`) to the stored set, skipping known ones. Run it on every core whose files hold keys, one after the other, within `oauth.idTokenTTL`.
- **`--force`** acts before the waits (a compromised key: generate, promote the new one, retire the exposed one now), and while a change of the key root is declared; it is recorded in this core's platform trail. Generate and promote are also refused while a core of an earlier release is listed; `--force` lifts that too.

More: [OpenID Connect signing keys](/customer-resources/platform-configuration/#openid-connect-signing-keys-one-set-per-platform).

## Platform configuration from the shell

A setting held in the platform store replaces the files' value on every core. When a stored value keeps the portal out (a `portal.site`, `portal.url` or `auth.trustedApps` that no longer accepts the portal, for example), change or remove it from a core's shell: the tool works while the API is down, and running cores pick the change up within `platform.configPollSeconds`.

```bash
node bin/platform-config.js list
node bin/platform-config.js get <key>
node bin/platform-config.js set <key> <value>
node bin/platform-config.js unset <key>
node bin/platform-config.js history
node bin/platform-config.js revert <rev>
node bin/platform-config.js seed [--keys a,b]
node bin/platform-config.js export
node bin/platform-config.js import <file>
node bin/platform-config.js files-report
```

- `list` prints every key the store may hold, its value and where it comes from; `get` one key. `set` takes the value as JSON, or a plain string. `unset` removes the row: the key reads the files again. Removing the row of a key the boot requires (`service.*`, `auth.trustedApps`, the password-reset and verification pages) is refused unless `--force`: the cores whose files lack the line lose the value at once.
- `history` prints the last changes (100 kept), newest first; `revert <rev>` writes back the values that change replaced (never a secret).
- `seed` copies this core's current values where no row exists; `export` prints the rows as JSON (secrets sealed, `--no-secrets` leaves them out); `import` sets every key of an export. Keep an `export` with your backups.
- `files-report` says, for each line of this core's files, whether it is removable, movable into the store, or must stay (no value printed).
- `set`, `import` and `revert` refuse a value the boot checks of its area refuse on this core, as the API does, unless `--force`.

**The rows of one core** (run on that core's shell):

```bash
node bin/platform-config.js core list
node bin/platform-config.js core get <key>
node bin/platform-config.js core set <key> <value>
node bin/platform-config.js core unset <key>
node bin/platform-config.js core history
```

**Secrets** (sealed in the store, never printed back, a fingerprint instead):

```bash
node bin/platform-config.js set --secret <key>
node bin/platform-config.js core set --secret <key> --value-file <file>
node bin/platform-config.js secrets status
```

`set --secret` reads the value from the standard input (a prompt without echo, or a pipe) or from `--value-file <file>` (mode 600), never from an argument. `secrets status` lists every secret of the store: set, fingerprint, whether this core opens and applies it (or why not), and this core's file line.

**The boot cache** of a core (the store values it applied at its last load, read by its processes when they start):

```bash
node bin/platform-config.js cache show
node bin/platform-config.js cache clear
```

`cache show` prints the file, its revision, age, keys and values, and works while the store is down. `cache clear` removes it: the processes started next take their files' values until the store answers; it names the values the boot requires that the files do not hold.

**Check a configuration file** before starting a core with it (no database needed):

```bash
node bin/check-config.js <config-file>
```

More: [Platform configuration](/customer-resources/platform-configuration/), [From a core's shell](/customer-resources/platform-configuration/#from-a-cores-shell), [Secrets from a core's shell](/customer-resources/platform-configuration/#secrets-from-a-cores-shell), [The boot cache](/customer-resources/platform-configuration/#the-boot-cache).

## OAuth clients bound to one account

A registry client registered with `--account-binding` serves one account, which the operator names. **Before upgrading to open-pryv.io 2.0.0-rc.112** (from 2.0.0-rc.111), check each such client and bind every one that is not bound yet: from 2.0.0-rc.112 the first consent no longer binds the client, so an unbound client's consents are refused (`client-not-bound`) and its refresh tokens and codes answer `invalid_grant`, which ends their chains (binding the account afterwards does not bring them back: the account consents again).

```bash
node bin/oauth-client.js show <clientId> [--config <file>]
node bin/oauth-client.js bind <clientId> --username <name> [--config <file>]
node bin/oauth-client.js unbind <clientId> [--force] [--config <file>]
```

`--config <file>`: the core's configuration file, for a core started with one (see [Where to run the commands](#where-to-run-the-commands)); `bind` and `unbind` take it from open-pryv.io 2.0.0-rc.113 (on 2.0.0-rc.112: `config=<file> node bin/oauth-client.js bind <clientId> --username <name>`).

- **`show <clientId>`** prints the client, with the bound account (user id and core), or `not bound yet`.
- **`bind <clientId> --username <name>`**, on the account's home core: names the account the client serves. It is the one way to bind it; no account can consent before. Refused when the client is bound to another account; nothing changes when it is bound to this one.
- **`unbind <clientId>`** releases the account: no account can consent until a `bind` names one. Refused while that account holds a live grant of the client (checked on its home core), unless `--force`: no further `client_credentials` session is issued to it (those issued end within five minutes), its refresh tokens are refused at once, its other sessions end within the client's access-token lifetime, and its grant is left: run `node bin/oauth-client.js purge-grants <clientId> --yes` on its home core next.

After the upgrade, the core logs a warning at boot for each account-bound client still without a binding. More: [Client credentials for a client bound to one account](/customer-resources/auth-oauth2/#client-credentials-for-a-client-bound-to-one-account).
