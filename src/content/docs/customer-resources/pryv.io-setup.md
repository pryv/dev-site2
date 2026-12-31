---
title: 'Pryv.io platform setup guide'
description: A step-by-step guide for IT operators to set up a Pryv.io platform from scratch, from provisioning and domains to certificates, install and customization.
slug: customer-resources/pryv.io-setup
---


This guide, addressed to IT operators, walks through the steps to set up a Pryv.io platform from scratch.

> **Since v2 (2026)** Pryv.io is a single binary / single Docker image — `pryvio/open-pryv.io`. The authoritative install document is [INSTALL](https://github.com/pryv/open-pryv.io/blob/master/INSTALL.md) in the repository: it covers prerequisites, config skeleton, data directories, running standalone with built-in HTTPS, and running behind nginx. The guide below is the higher-level platform perspective — procurement, domain, certificate, validation, customization — and links out to INSTALL for the install-time specifics.

## Provision the machine(s)

Decide whether you need a **single-core** install (most deployments) or a **multi-core** install (scale-out or geographical compliance). The [infrastructure procurement guide](/customer-resources/infrastructure-procurement/) covers sizing tables, OS/Docker requirements and the network ports to open.


## Obtain a domain name

Register a domain with a provider that lets you edit A records (and, for multi-core, NS records). The DNS setup differs depending on the topology.

### Single-core (`dnsLess`)

The core sits on a single public URL (e.g. `https://api.example.com`) and does not run its own DNS. You only need:

```
api.example.com   3600  IN  A  <core-ip>
```

Set the matching `dnsLess.publicUrl: https://api.example.com` in your override YAML.

### Multi-core with embedded DNS

Every core runs a small DNS server that resolves `{username}.{domain}` to the user's home core. At the registrar, delegate the Pryv.io subdomain's NS records to the cores:

```
# at your top-domain registrar:
dns1.mc.example.com  3600  IN  A   <core-a-ip>
dns2.mc.example.com  3600  IN  A   <core-b-ip>
mc                   3600  IN  NS  dns1.mc.example.com.
mc                   3600  IN  NS  dns2.mc.example.com.
```

You do **not** publish `lsc.mc.example.com` or per-core (`{core-id}.mc.example.com`) records by hand — the `bin/bootstrap.js` CLI on the existing core writes them into PlatformDB and the embedded DNS server serves them. See [single-node to cluster](/customer-resources/single-node-to-cluster/) for the procedure.

If you have a single machine in this mode, use the same IP for both `dns1` and `dns2` entries.

### Multi-core with externally-managed DNS

Use this when DNS is managed by an external provider (Cloudflare, Route 53, an internal DNS server, a load balancer) rather than the core. Set an explicit `core.url` per core in the override YAML (see [SINGLE-TO-MULTIPLE, DNSless multi-core](https://github.com/pryv/open-pryv.io/blob/master/SINGLE-TO-MULTIPLE.md#dnsless-multi-core-externally-managed-dns)). A DNSless member has no `dns.domain`, so no `lsc.{domain}` record: from open-pryv.io 2.0.0-rc.108 a new core joins the platform's Raft cluster through the issuing core's Raft address carried in its join bundle (`core.ip` of the issuing core, reachable on its Raft port), and each core derives its service URLs path-style from its `core.url`. See [How a DNSless core joins the Raft cluster](/customer-resources/single-node-to-cluster/#how-a-dnsless-core-joins-the-raft-cluster).


## Install and configure the core

See [INSTALL](https://github.com/pryv/open-pryv.io/blob/master/INSTALL.md). The short story:

1. **Choose a base storage engine** (`storages.base.engine`). PostgreSQL 14+ (`postgresql`, the default and recommended) or SQLite (`sqlite`, per-user database files, for low-volume single-node deployments). The Docker image bundles `rqlited` (platform DB) and SQLite (audit + per-user account/index), but **not** PostgreSQL, which is an external dependency. For Docker installs, run the database as a sidecar container on a shared network; for native installs, point the config at your existing instance.

   **High-frequency series follow the base engine.** The series engine (`storages.series.engine`) defaults to `postgresql`, which runs on the base engine's PostgreSQL connection and therefore requires `storages.base.engine: postgresql`. A SQLite deployment must set `storages.series.engine: sqlite` (or `influxdb`, with a running InfluxDB); otherwise the core refuses to boot, and `bin/check-config.js` reports it.
2. `docker pull pryvio/open-pryv.io` (or clone the repo and `just setup-dev-env && just install` for a native install).
3. Write a minimal `override-config.yml`: start from the template in [INSTALL, Minimal production config](https://github.com/pryv/open-pryv.io/blob/master/INSTALL.md#minimal-production-config). **Use literal paths**, not `${ENV_VAR}` placeholders: env-var expansion in config is not supported and the core will refuse to start if it sees any unresolved `${...}` value. Required `storages.engines.*` keys: the `postgresql` block when PostgreSQL is used, plus `filesystem.{attachmentsDirPath,previewsDirPath}`, `sqlite.path`, and `rqlite.{url,raftPort,dataDir}`. All are required at boot.
4. **Check it without booting:** `node bin/check-config.js <your config file>`, or in the image `docker run --rm -v "$(pwd):/app/pryv" pryvio/open-pryv.io check-config /app/pryv/pryv-config.yml` (mount your file or its folder elsewhere than `/app/config`: a directory mounted over `/app/config` hides the image's own configuration files). It runs the boot's configuration checks: exit 0 when no problem is found, exit 1 when there is at least one (printed); warnings are printed and do not fail. From open-pryv.io 2.0.0-rc.103 it also runs the boot checks it lacked (`audit.onUserDelete`, `webhooks`, `managedStorage.onUserDelete` / `retentionDays`, `auth.accessTokensKey`, the rqlite password, a `REPLACE` or `${VAR}` placeholder left in a block that is switched on), so a configuration an earlier release passed may now fail, as the boot would. Where the boot only warns (the Node version, an `oauth.issuer` host that may not resolve), it now warns and exits 0 (it exited 1). An `oauth.issuer` that can never work (not a URL, or a host label the core routes elsewhere) stays a problem, stricter than the boot. Pass only your own files (the `--config` file your core starts with, then `override-config.yml`), never `config/default-config.yml`: the defaults are always read below them. Up to 2.0.0-rc.103, `default-config.yml` given as an argument was read as a base layer above the default paths, so its placeholders came back (for example `customExtensions.defaultFolder: field content should be replaced`); from 2.0.0-rc.104 it is left out with a note, and a placeholder problem names the file that holds the value.
5. Start `bin/master.js` (or the Docker image) with `NODE_ENV=production` and your override file.
6. **Smoke-test it:** `curl https://your-domain.com/reg/service/info` should return a JSON descriptor including your configured `name` and `serial`. If the response is correct, proceed to [validate the installation](#validate-the-installation).

**Install wizard.** Instead of writing the file by hand you can run the wizard (`init` in the image, `bin/init.js` in a native install, see INSTALL). It generates the secrets (administrator key, files token secret, PII and at-rest keys, rqlite password, from open-pryv.io 2.0.0-rc.108 the [key root](/customer-resources/administrators/#the-key-root-and-rotating-the-admin-key) `auth.keyRoot`, from 2.0.0-rc.109 the core's own [`core.secretsKey`](/customer-resources/platform-configuration/#coresecretskey-the-key-of-a-cores-own-secrets), ...): back them up from the configuration file it writes. `core.secretsKey` belongs to this core only: never copy it to another core. From open-pryv.io 2.0.0-rc.103 their values are printed only in a fully interactive run (answers typed, no `--config-from` nor `--profile`, input and output on a terminal); otherwise only their names and the configuration file holding them are printed. Up to 2.0.0-rc.102 a scripted run without `--non-interactive` (`--config-from` or `--profile`, its output piped or under a pseudo-terminal such as `docker run -t` in CI) printed the values into the job log: rotate the secrets of an installation set up that way if its log is kept.

**What the wizard's file holds.** From open-pryv.io 2.0.0-rc.115, with an administration portal the wizard can write only the file's floor (`files: floor`: the production profiles, `--files=floor`, or the first choice of an interactive run): what the core needs before the platform store answers and the values its first boot requires. The sign-in pages, the mail, the worker counts and the trusted proxies are then set in the portal after setup, walked by its after-setup checklist. `--files=full`, and a scripted run without a `files` answer, write them to the file as before. See [Configuration without files](/customer-resources/configuration-without-files/).

### The PostgreSQL role (least privilege)

The core needs no superuser. Run it as a role that owns its database and the schema its tables go in, and holds nothing else: `NOSUPERUSER` and `NOBYPASSRLS` (the defaults of `CREATE ROLE`), no `CREATEROLE`, no `CREATEDB`. As a superuser, once:

```sql
CREATE ROLE pryv LOGIN PASSWORD '<db-password>';
CREATE DATABASE pryv_db OWNER pryv;
```

Then set `storages.engines.postgresql.user: pryv` (and its password) in the core's configuration, as the minimal production config of INSTALL does.

- **PostgreSQL 15 and later:** the `public` schema of a database belongs to the database's owner: nothing more to do.
- **PostgreSQL 14:** `public` belongs to the bootstrap superuser (with `CREATE` granted to everyone). The core works, but give the schema to the role once, as a superuser connected to `pryv_db`: `ALTER SCHEMA public OWNER TO pryv;`. Or create a schema owned by the role and put it first in the role's `search_path`: the core creates its tables in the connection's current schema.
- **What the core runs**, at boot and in its migrations: `CREATE TABLE` and `CREATE INDEX` (also `CONCURRENTLY`), `ALTER TABLE`, PL/pgSQL trigger functions and triggers on its own tables, `TRUNCATE`, `VACUUM` and `ANALYZE` of its own tables, advisory locks, and session settings any role may change. No extension, no `ALTER SYSTEM`, no role change. The open-pryv.io CI runs the PostgreSQL test suites as such a role.
- **Loading data by hand before its index** (a data-only `pg_restore` into an existing schema): pass the [guard's escape](/customer-resources/backup/#postgresql-no-row-for-an-id-the-users-index-does-not-hold) through the environment, `PGOPTIONS='-c pryv.unindexed_writes=allow' pg_restore ...`, which this role may set; `pg_restore --disable-triggers` needs a superuser in general.
- `bin/backup.js`, `bin/erasures.js` and the other tools connect with the core's own configuration and role.

Upstream: [INSTALL.md, "The PostgreSQL role (least privilege)"](https://github.com/pryv/open-pryv.io/blob/master/INSTALL.md#the-postgresql-role-least-privilege).

For multi-core, the upgrade path from an existing single-core install is documented in [single-node to cluster](/customer-resources/single-node-to-cluster/) and upstream in [SINGLE-TO-MULTIPLE.md](https://github.com/pryv/open-pryv.io/blob/master/SINGLE-TO-MULTIPLE.md). Adding each new core is one CLI invocation on the existing core (`bin/bootstrap.js new-core ...`) followed by booting the new core in `--bootstrap` mode — the CLI handles cluster CA, mTLS material, platform-secret transfer, DNS publishing and pre-registration in PlatformDB.

**Upgrading from v1?** If you already run Pryv.io 1.x and want to move its user data into a fresh v2 install, use the [`dev-migrate-v1-v2`](https://github.com/pryv/dev-migrate-v1-v2) toolkit — it exports from a v1 MongoDB and writes a v2-compatible backup that `bin/backup.js --restore` can import. See the toolkit's README for the current source/target matrix (MongoDB v1 source → MongoDB v2 target is supported; PostgreSQL v2 target is not yet).


## Obtain an SSL certificate

What type of certificate you need depends on the topology — see the [SSL certificate guide](/customer-resources/ssl-certificate/). Briefly:

- Single-core: a plain cert for `your-domain.com`.
- Multi-core with embedded DNS: a **wildcard** cert for `*.mc.example.com`.
- Multi-core DNSless: per-core plain certs.

You can let the core terminate TLS (`http.ssl.keyFile` / `http.ssl.certFile`) or put a reverse proxy in front; INSTALL covers both.


## Validate the installation

Run the [platform validation guide](/customer-resources/platform-validation/) — a short checklist covering process status, registration round-trip, DNS resolution (multi-core), base storage reachability and HFS.


## Set up health monitoring

Wire the endpoints from the [healthchecks guide](/customer-resources/healthchecks/) into your monitoring system. In multi-core, run the checks against each core.


## Customize authentication / registration / password-reset pages

The default auth web app is [`pryv/app-web-user-account`](https://github.com/pryv/app-web-user-account) (formerly `app-web-auth3`). To customize:

1. Fork the repo and host your fork (GitHub Pages or your own server).
2. Override these keys in your config (exact YAML shape — see INSTALL / the default config):
   - `auth.trustedApps` — allow your fork's origin(s) to act as a trusted app.
   - `services.register.authUrl` — default URL used by the auth redirect flow.
   - `services.register.passwordResetUrl` — where users land when clicking a reset link.
3. If you still want to serve the auth pages under `https://${DOMAIN}/access/`, point that path in your reverse proxy at your fork (see [FAQ — customize registration pages](/faq-infra/#customize-registration-login-password-reset-pages)).

Make sure to apply the [fork change for GitHub Pages](https://github.com/pryv/app-web-user-account/blob/master/README.md#fork-repository-for-github-pages).

### Restrict where access requests return (optional)

An app creating an access request (`POST /reg/access`) may give a `returnURL`, where the auth page sends the user once they accept or refuse. The core always refuses a `returnURL` that is not an absolute URL, carries a `user:password@` part, or uses a `javascript:`, `data:`, `vbscript:` or `blob:` scheme. To also bind apps to their own origins, list them in `access.returnOrigins`, with the grammar of `auth.trustedApps`:

```yaml
access:
  returnOrigins: "my-app@https://app.example.com, my-app@https://*.example.org, dev-app@http://localhost:*"
```

- An app id is bound when an entry names it; a `*@...` entry binds every app id, and `<appId>@*` exempts one. A bound app's request whose `returnURL` is on no listed origin (scheme, host and port; the path is free) is refused with `400 invalid-parameters` before anyone signs in. Unbound apps, and every app when the key is unset, are not restricted: app ids are matched exactly, so only a `*@...` entry closes the registry to ids you did not list. Only the origin of an entry counts (a path in it is ignored). A malformed entry stops the core at boot (`bin/check-config.js` reports it beforehand).
- Set the same value on every core: access requests are created on the core that answers.
- A mobile app may register a custom scheme as `<scheme>://<host>` (e.g. `mobile-app@myapp://callback`); write the host exactly as the app sends it (its case counts).
- Migration: list each app with the origins it is served from (apps built on `lib-js` return to their own page, so the app's origin is the value), including development origins such as `http://localhost:*`; add a `*@...` entry only once every app id in use is covered.

This is redirect hygiene, not client authentication: whoever creates a request can still read its outcome by polling, whatever the `returnURL` (and with the request's key alone, unless the request carries a poll challenge: see [Require a poll proof on access requests](#require-a-poll-proof-on-access-requests-optional)). `access.returnOrigins` restricts where a request may send the user back; it does not prove who created it, and it plays no part in the name the auth page shows (the account app's catalog `origins` do, see below). Apps that need their redirect bound to the client should use the [OAuth2 flow](/customer-resources/auth-oauth2/).

### Require a poll proof on access requests (optional)

The key of an access request travels in URLs: the auth page address (often served from static hosting, with its own access logs), the app's return URL, browser history, and the logs of a proxy or CDN in front of the core. From open-pryv.io 2.0.0-rc.106 an app can send a poll proof with its request (`pollChallenge`, the SHA-256 of a verifier it keeps, as in OAuth PKCE): the granted token is then delivered only to a poll that shows the verifier in the `Pryv-Poll-Verifier` header, never to the key alone (see [Poll access request](/reference-system/#poll-access-request)). [lib-js](/libraries/lib-js/) sends one by default from its sign-in button only (see below for the other cases). Requests without a challenge work as before, so the proof is opt-in per request until you require it:

```yaml
access:
  requirePollChallenge: true
```

- `access.requirePollChallenge` (default `false`): when `true`, `POST /reg/access` refuses a request without `pollChallenge` with `400 poll-challenge-required` (`data.param: "pollChallenge"`), before anything is created. Turn it on only once every app of the platform sends a challenge; an app that does not gets the error and can no longer sign users in. Which apps send one:
  - lib-js's sign-in button and `AuthController` (popup and redirect) send one by default, from the lib-js release that ships the poll proof, except on a page served over plain `http` (other than `localhost`), which has no Web Crypto and sends none, and except where the app set `authRequest.pollProof: 'none'`;
  - apps calling lib-js's `Service.startAccessRequest` send one only when they opt in (`{ pollProof: true }`);
  - apps posting `/reg/access` themselves (any other language or library) must add `pollChallenge` to their request and the verifier header to their polls;
  - apps on an older lib-js send none.
- Service info advertises it: `features.accessRequestPollChallenge` is `{ "methods": ["S256"], "required": <the setting> }`.
- Set the same value on every core: access requests are created on the core that answers.
- What it does not cover: deciding a request (that is the auth page's role: with the key alone, a key holder can refuse a request, or accept it with an account of their own, unless the auth page claimed it, see [Require a decide proof on access requests](#require-a-decide-proof-on-access-requests-optional)); a `token` an app chooses and an `externalId` blinded value stay readable in the pending poll with the key; the one-time hand-off secret is redeemed with its own key, which leaves the core only in a verified poll; and code running in the app's page or the auth page, or a request an attacker started and lured a user into approving.

### Require a decide proof on access requests (optional)

The same key also decides the request: whoever holds it can post the auth page's answer, accepting it with an account of their own (the app is then signed into that account, and what the user records lands there) or refusing it. From open-pryv.io 2.0.0-rc.106 an auth page can **claim** a request on its first read: it sends the SHA-256 of a verifier it keeps in the `Pryv-Decide-Challenge` header, the core binds the request to it and echoes `decideChallengeMethod: 'S256'`, and from then on only a decision that shows the verifier in `Pryv-Decide-Verifier` is taken (`401 invalid-decide-verifier` otherwise); another page that tries to claim it gets `409 access-request-claimed` (see [Poll access request](/reference-system/#poll-access-request) and [Accept/Refuse access request](/reference-system/#acceptrefuse-access-request)). A claim needs no setting: an auth page that claims protects every request it opens. Requests no page claims are decided with the key alone, as before, until you require the proof:

```yaml
access:
  requireDecideProof: true
```

- `access.requireDecideProof` (default `false`): when `true`, `POST /reg/access/{key}` refuses a decision (`ACCEPTED`, `REFUSED` or `ERROR`) on a request no auth page claimed with `400 decide-proof-required` (`data.param: "Pryv-Decide-Challenge"`). A claimed request needs the page's verifier whatever this says. Turn it on only once **every auth page of the platform** claims requests; a page that does not can then no longer complete any sign-in. Which pages claim:
  - the reference auth page of [app-web-user-account](https://github.com/pryv/app-web-user-account), from its release that ships the claim (a fork must merge it);
  - app-web-auth3 never will;
  - each page listed in `access.trustedAuthUrls`, and any third-party auth page: check with its maintainer.
- Service info advertises it: `features.accessRequestDecideProof` is `{ "methods": ["S256"], "required": <the setting> }`.
- Set the same value on every core: access requests are decided on the core that created them.
- What it does not cover: whoever opens the auth URL first claims the request, so a key read before the user's page loads (live from the logs of a proxy or CDN in front of the core, or from a link sent to another device and intercepted) still lets its holder claim and decide; a request can still be refused, or claimed and left, before the user's page claims it (the user starts again from the app); a link scanner or preview service that runs the page's script spends the link; a claim protects the decision, not the reads (a key holder still reads the pending request, and the credential of an accepted one unless the app sent a poll proof); and code running in the auth page's origin.

### Check the endpoint an auth page posts (optional)

When an auth page accepts a request, it posts the account's `apiEndpoint`, which the poll serves to the app; the app then talks to that address. From open-pryv.io 2.0.0-rc.106 the core compares it with the account's endpoint built from `service.api` for the posted `username` (protocol, host and path; the token part, a lone `auth=` query holding a plain token, a trailing slash and the host's case aside; any other query, an `auth=` value carrying `@`, `/`, `?`, `#`, `:`, `\` or `%`, a fragment, or a `username` that is not a plain account name is a mismatch):

```yaml
access:
  checkApiEndpoint: enforce
```

- `access.checkApiEndpoint`: `log` (default) stores a mismatching endpoint as posted and logs a warning that names the request by reference and the part that differs (never the value); `enforce` refuses it with `400 invalid-parameters` (`data.param: "apiEndpoint"`) and leaves the request pending. Any other value counts as `log`. A platform whose `service.api` holds no `{username}` is not checked.
- Keep `log` while an auth page of the platform posts another legitimate form: an endpoint built from an access alias in place of the username, a core-specific or hosting-specific address (a dnsLess multi-core platform, a hosting with its own API address), or a third-party page's own form. Read the warnings, then switch to `enforce`.
- Set the same value on every core.

### Names and logos that apps declare (optional)

The account app's catalog names apps listed in its `apps` and `partnerApps` lists. On the auth page it vouches for an entry only when the entry lists `origins` (exact `https://host[:port]` values, or `https://*.example.com` for any subdomain) and the user arrived from one of them; list only origins the app fully controls (never an origin several apps share, such as an organisation's `https://<org>.github.io`: an origin cannot tell paths apart). A native app opening the auth page in a system browser sheet sends no referrer and is shown by its declared name or identifier; use OAuth2 to have such an app named. An entry without `origins` is shown by its identifier there (it still names the app on the OAuth2 consent page).

An access request may carry a `requesterDisplay` object (name, logo, one-line purpose) that the auth page uses to name an app the catalog does not vouch for. The request is not authenticated, so the page always shows that name as unverified, next to the raw app id, and a vouched catalog entry wins over it, purpose line included (see [How your app is named on the sign-in page](/guides/consent/#how-your-app-is-named-on-the-sign-in-page)). Two per-core keys control it:

```yaml
access:
  requesterDisplay: declared
  logoHosts: ["cdn.example.com", "assets.example.org:8443"]
```

- `access.requesterDisplay`: `declared` (default, also when unset) stores the value and passes it to the auth page; `off` accepts it and ignores it (nothing stored or echoed, the page shows the app id; a malformed value is still refused). Any other value counts as `off`, with a warning at boot.
- `access.logoHosts`: the hosts a declared logo may come from, default empty, so no declared logo is shown until you list one. Write each entry as a URL host, the way a browser writes it: lowercase, an international name in its `xn--` form, `host:port` only for a port other than 443, no scheme, no path, no trailing dot. The core matches it against the host of the logo's canonical URL; an entry written otherwise (or a value that is not a list) gets a warning at boot and matches nothing. A logo on another host is dropped; the request still succeeds. The user's browser fetches the logo from that host, which then sees the user's address: list only hosts you trust, and if your auth page sends a `Content-Security-Policy`, add the same hosts to its `img-src`. Unlike `oauth.logoHosts`, which serves logos of registered OAuth clients, anyone can create an access request: a shared host such as a public CDN would let anyone show any image.

Set the same values on every core. Requires open-pryv.io 2.0.0-rc.94 or later. From 2.0.0-rc.100, `access.returnOrigins`, `access.logoHosts` and the sign-in page keys can instead be held once for every core in the platform store, by an owner: see [Sign-in pages, allow-lists and the portal's address](/customer-resources/platform-configuration/#sign-in-pages-allow-lists-and-the-portals-address).


## Set up email sending

Pryv.io can send transactional emails for account creation and password reset. v2 supports two delivery paths: **`in-process`** (recommended — runs inside the api-server worker, no extra process, templates in PlatformDB) and **`microservice`** (legacy `pryv/service-mail` for existing deployments). Pick one via `services.email.method` and configure SMTP, sender identity and templates per the [email configuration guide](/customer-resources/emails-setup/).


## Define your data model

With the platform running, design the streams/events structure your apps will use. Start with the [data modelling guide](/guides/data-modelling/).


## Customize event-type validation

The core validates event content against published type definitions. Point `service.eventTypes` (in the override YAML) at the definitions JSON:

```yaml
service:
  eventTypes: https://pryv.github.io/event-types/flat.json
```

Host your own file and set the URL here to extend or constrain the type catalog. See [Event Types](/event-types/) for the format.


## Other documents

More resources are on the [customer resources index](/customer-resources/) and the [FAQ](/faq-infra/).
