---
title: 'Pryv.io DNS zone configuration'
description: How to declare DNS records for Pryv.io's embedded DNS server, covering the bare domain held in the platform store, MX and CAA records, generated NS and SOA, static YAML entries, and runtime records managed via CLI and admin endpoints.
---


This guide describes how to declare DNS records that Pryv.io's embedded DNS server will answer for your associated domain.

> **Since v2 (2026)** DNS is served by the core binary's **embedded DNS server** (module `components/dns-server/`), not by a dedicated container. Records come from **two places**:
>
> - **The platform store** (PlatformDB, rqlite, replicated to every core): runtime records, and from open-pryv.io 2.0.0-rc.98 the bare domain's records (the reserved name `@`). Every core picks them up on its periodic refresh (30 s). Written by the ACME orchestrator (transient `_acme-challenge.*` TXT records) and by operators with the administration portal, the `/system/admin/dns/*` routes, the `bin/dns-records.js` CLI or the admin-key routes `POST /reg/records` / `DELETE /reg/records/:subdomain`.
> - **Each core's files**: `dns.staticEntries` and `dns.records.root` in `override-config.yml`, read at boot. A static entry wins over a store record of the same name, on the core whose files hold it. For the bare domain, the store's `@` row wins over the files, type by type.
>
> There is no `service-config-leader` / admin-panel GUI.

## When do I need this?

This page is for operators whose Pryv.io deployment runs in **DNS-active** mode, i.e. the embedded DNS server answers for the domain (`dns.active: true`). It is **not** needed if your deployment runs in **DNSless** mode (`dnsLess.isActive: true`) or if you delegate DNS to a third party (Route 53, Cloudflare, Gandi, Infomaniak…).

Typical reasons to add records:

- Publish operator-owned subdomains (`sw.${DOMAIN}`, `mail.${DOMAIN}`, `my-service.${DOMAIN}`).
- Publish records of the bare domain (`A`, `MX`, `TXT`, `CAA`, `NS`, `SOA`).
- Satisfy DNS-based validation challenges (ACME DNS-01: in v2 the built-in ACME orchestrator handles this automatically; you only write TXT records manually if you run ACME externally).


## Topology prerequisites

Before any record is served, the core must be configured to run the embedded DNS server:

```yaml
dnsLess:
  isActive: false         # required with dns.domain: per-user subdomains under the domain
dns:
  domain: example.com     # your primary domain, without a leading dot
  active: true            # start the embedded DNS server
  port: 53                # UDP and TCP; in prod bind to 53 (docker maps host 53/udp and 53/tcp to the container)
  ip: '0.0.0.0'           # bind address
  defaultTTL: 300         # seconds
```

In multi-core, the DNS server on each core reads from the same PlatformDB and returns consistent answers cluster-wide, for what comes from the store. What comes from a core's files (`dns.staticEntries`, the `dns.records.root` types the store's `@` row does not carry) is that core's own: keep it identical on every core that runs the DNS server, or move it to the store (see [The bare domain in the platform store](#the-bare-domain-in-the-platform-store) and [Moving static entries to the platform](#moving-static-entries-to-the-platform)).

Set `dns.publicIp` too (the public address the zone gives for `core.<domain>`): without it the core does not publish `core.<domain>` nor start certificate issuance. From open-pryv.io 2.0.0-rc.101 the setup checks of the administration portal report the embedded DNS without `dns.publicIp` as blocking, even when `core.ip` is set (before, as information, with `core.ip` as the glue address).

The first core of a platform records the platform's domain in the store. From 2.0.0-rc.98 a core whose `dns.domain` differs logs an error at boot and reports `domainMismatch: true` in [its zone view](#checking-that-every-core-serves-a-change) (it still boots).

### Delegation and glue stay at the registrar

The embedded DNS server answers for your zone, but the **delegation** of the zone is set in the parent zone, at your registrar or parent DNS provider: the NS records of your domain there, and a glue record (the A record of each nameserver name inside your zone). Nothing in Pryv.io changes them. When you change the NS set the zone serves (with `ns` in the `@` row or in `dns.records.root`), make the same change at the registrar, with glue records for nameserver names under your own domain:

```
example.com.        IN NS  core-a.example.com.
example.com.        IN NS  core-b.example.com.
core-a.example.com. IN A   192.0.2.10    ; glue, at the parent
core-b.example.com. IN A   192.0.2.11    ; glue, at the parent
```

Delegate the zone to at least two cores running the DNS server: with a single nameserver, the zone has no authoritative server while that core restarts. The embedded server does not do zone transfers (AXFR), so a secondary at an external provider cannot copy the zone.

### Upgrading from 2.0.0-rc.65 or earlier: set `dnsLess.isActive` explicitly

**BREAKING (configuration).** From 2.0.0-rc.66, a configuration that sets `dns.domain` but leaves `dnsLess.isActive` out **refuses to boot**, with or without `core.url`, and `bin/check-config.js` reports it as a problem. Such a core was silently broken: it was treated as multi-core under the domain (without `core.url`, its own URL became `https://<core.id>.<dns.domain>`) and `/service/info` advertised `https://{username}.<domain>/`, `reg.<domain>` and `access.<domain>` in place of your own `service.*` URLs, while requests were routed path-style under the shipped default `dnsLess.isActive: true`.

Before restarting a core on 2.0.0-rc.66 or later:

- Set `dnsLess.isActive` explicitly: `false` for a deployment with per-user subdomains under `dns.domain` (as in the snippet above), `true` for a single core with path-style routing (`dnsLess.publicUrl` then sets its URLs).
- A DNSless multi-core member (its own `core.url`, path-style routing) should drop `dns.domain`: such a member with no `dns.domain` and no `dnsLess` key is accepted as before.
- Run `node bin/check-config.js <your config file>` on the new release (2.0.0-rc.66 or later) and fix what it reports before restarting.

Configurations written by `bin/init.js` or `bin/bootstrap.js` already set the key. A core without `dns.domain` is not affected.

Per-account names (usernames, access aliases, former usernames) are answered from the name to core rows of PlatformDB, on a single core too. A single core upgraded from 2.0.0-rc.65 or earlier needs one run of `bin/reconcile-user-cores.js` for its aliases and changed usernames to resolve: see [aliases and username changes](/customer-resources/aliases-and-username-changes/#1-single-core-serving-its-own-dns-binreconcile-user-coresjs).


## The bare domain in the platform store

From open-pryv.io 2.0.0-rc.98 the records of the bare domain (`example.com` itself) can be held in the platform store, in the reserved row `@`, so that every core serves the same values without an edit of each core's files.

The `@` row may carry `a`, `aaaa`, `txt`, `mx`, `caa`, `ns` and `soa` (the SOA fields `admin`, `refresh`, `retry`, `expiration`, `minimum`; `primary` and `serial` are always generated). It holds no `cname`.

### Which value is served

Each core resolves the bare domain **type by type**:

1. the `@` row's value, when the row carries that type (an empty list is a value: "none", for `a`, `aaaa`, `txt`, `mx`, `caa`);
2. else `dns.records.root.<type>` of this core's files;
3. else, for NS and SOA, a [generated value](#generated-ns-and-soa).

A type the `@` row does not carry stays as the files give it, so nothing changes at the upgrade: until `@` is written, every core serves its files as before.

### Taking over from the files

Write the `@` row with the types you want the platform to hold. For example, to hold the mail and the certificate authorities of the bare domain in the store, and leave `a` and `txt` to the files:

```bash
curl -X POST "https://<core>.example.com/system/admin/dns/records" \
  -H "Authorization: AdminSession <token>" \
  -H "Content-Type: application/json" \
  -d '{
    "subdomain": "@",
    "records": {
      "mx": [{ "priority": 10, "exchange": "mail.example.net" }],
      "caa": [{ "flags": 0, "tag": "issue", "value": "letsencrypt.org" }]
    }
  }'
```

A write replaces the whole `@` row: send every type the row should keep. To give one type back to the files, write `@` again without it.

From an administrator session, writing or deleting `@` needs the permission **`dns:zone`** (held by the `owner` role only, from a grant at scope `platform`) and a recent second factor: these records decide the mail, the certificate authorities and the delegation of every name of the platform. The `updatedAt` field of the row is set by the server at each write (it is the SOA serial); a value sent by a client is dropped. The platform trail records the bare domain's values before and after each write (public DNS data).

The core that handled the request serves the change at once; the other cores within their 30 s refresh, or at once after [`POST /system/admin/dns/refresh`](#checking-that-every-core-serves-a-change) on each of them.

### Back to the files

Delete the `@` row: every type goes back to each core's `dns.records.root`, and NS and SOA to their generated values when the files do not give them.

```bash
curl -X DELETE "https://<core>.example.com/system/admin/dns/records/@" \
  -H "Authorization: AdminSession <token>"
```

or, from a core's shell, `node bin/dns-records.js delete @`. The same `dns:zone` permission and second factor apply.

### Generated NS and SOA

When neither the `@` row nor `dns.records.root` gives them, the DNS server generates:

- **NS**: `<coreId>.<domain>` for every core running the DNS server and not marked unavailable, in core-id order. A core that joins the platform with `dns.active: true` enters the set without an edit.
- **SOA**: primary the first of those names; admin `letsEncrypt.email`, else `hostmaster@<domain>`; refresh 3600, retry 600, expiration 604800, minimum 60; serial the time of the last write of `@` (1 until `@` is first written).

`@` may override `ns` (1 to 16 host names) and the SOA fields `admin`, `refresh`, `retry`, `expiration`, `minimum`:

```json
{
  "subdomain": "@",
  "records": {
    "ns": ["core-a.example.com", "core-b.example.com"],
    "soa": { "admin": "hostmaster@example.com", "minimum": 300 }
  }
}
```

The generated set follows the core-info rows: a core that no longer runs stays in it while its row says it runs a DNS server, and resolvers then meet a nameserver that does not answer. No tool removes a core-info row yet: set `ns` in `@` to keep the set to the cores you run.

### Upgrade note: the NS names

Up to 2.0.0-rc.97, a DNS core without `dns.records.root.ns` served the NS `core.<domain>`. From 2.0.0-rc.98 it serves `<coreId>.<domain>` of every DNS core.

- An install made by `bin/init.js` uses `core.id: core`, so a single-core install serves the same name as before.
- Otherwise, if your registrar's delegation names `core.<domain>`, keep it: set `ns` in `dns.records.root` or write it to `@` (`"ns": ["core.<domain>"]`), or change the delegation at the registrar to the new names first. `core.<domain>` still resolves through the `A core.<domain>` record written from `dns.publicIp`.
- The generated SOA serial is 1 until `@` is first written (it was the boot time). This is harmless without zone transfers, but a zone checker that compares serials sees it go down once.


## MX and CAA records

From open-pryv.io 2.0.0-rc.98, runtime records (store rows: any name, and `@`) hold MX and CAA records too, written through `POST /system/admin/dns/records`, `POST /reg/records` or `bin/dns-records.js` (`dns:write` from a session, as for other records; `dns:zone` too at `@`).

**MX**: `mx: [{ priority, exchange }]`, at most 16 records:

- `priority`: a whole number from 0 to 65535;
- `exchange`: a host name (not an IP address). An exchange under your domain whose own record is a CNAME is refused (an MX must name a host with an address);
- the **null MX** `[{ "priority": 0, "exchange": "." }]`, alone, says "this name receives no mail" (RFC 7505).

**CAA**: `caa: [{ flags, tag, value }]`, at most 16 records:

- `flags`: 0, or 128 (issuer critical); absent means 0;
- `tag`: `issue`, `issuewild` or `iodef`;
- `value`: at most 255 characters of printable ASCII. For `issue` and `issuewild`, an issuer domain with optional `; name=value` parameters (`letsencrypt.org`, `letsencrypt.org; validationmethods=dns-01`), or `;` alone (no CA may issue). For `iodef`, a `mailto:` or `https:` URL.

On a name, a list holds at least one record (an empty list is accepted at `@` only, where it means "none"), and a name with a `cname` holds neither MX nor CAA.

```yaml
records:
  - subdomain: "@"
    records:
      mx:
        - { priority: 10, exchange: mail.example.net }
        - { priority: 50, exchange: mail-fallback.example.net }
      caa:
        - { flags: 0, tag: issue, value: letsencrypt.org }
        - { flags: 0, tag: iodef, value: "mailto:security@example.com" }
  - subdomain: newsletter
    records:
      mx: [{ priority: 0, exchange: "." }]
```

### The certificate guard

When the platform issues its certificates itself (`letsEncrypt.enabled: true`), a CAA set that does not allow `letsencrypt.org` would stop their renewal. A write is refused with `409 dns-caa-blocks-certificates` when it changes the CAA set, at `@` or at a name the platform serves over TLS itself (a core id, `reg`, `access`, `mfa`, a hosted site, the OAuth issuer label), to one whose `issue` set or `issuewild` set does not name `letsencrypt.org`.

- To keep renewing, add `{ "tag": "issue", "value": "letsencrypt.org" }` (and the same with `issuewild` when the set has `issuewild` records).
- If you mean it (the platform's certificates come from another CA from now on), repeat the write with `"acknowledge": ["caa-blocks-certificates"]`. The acknowledgement is recorded in the platform trail.
- A write that keeps the name's stored CAA set unchanged is not asked again.
- From the open-pryv.io release after 2.0.0-rc.114, a `letsencrypt.org` record that pins an ACME account (`accounturi`, RFC 8657) allows the renewal only when it pins the account the platform has stored for the ACME directory in use (`node bin/certificates.js status` prints its URL): a set whose `letsencrypt.org` records all pin other accounts is refused the same way, the message and `data` naming the pinned URLs (`pinned`) and the stored one (`accounts`). While no account is stored for that directory (before the first issuance, or after `bin/certificates.js drop --account`), the CA name alone is judged, so the account-change procedure of [SINGLE-TO-MULTIPLE.md](https://github.com/pryv/open-pryv.io/blob/master/SINGLE-TO-MULTIPLE.md#pinning-issuance-to-the-platforms-acme-account-caa-accounturi) keeps working.
- With another ACME directory than Let's Encrypt's (`letsEncrypt.directoryUrl`), the write is accepted with a warning in the answer (`warnings`): check that the set names that CA.

### CAA and MX in the files

`dns.records.root.mx` and `dns.records.root.caa` use the same shapes (see [Record type reference](#record-type-reference)). From 2.0.0-rc.98 an MX of priority 0 in the files is served as 0 (earlier releases served 10); an MX without a priority is still served as 10. MX exchanges are normalised as store rows are (lowercase, one trailing dot removed). Every `dns.records.root.caa` record earlier releases served is still served (any tag such as `issuemail`, any flags octet); one the platform store would refuse is logged at boot, since it cannot be moved to `@` as is.


## Moving static entries to the platform

From open-pryv.io 2.0.0-rc.98 an owner (`dns:zone`) may write a store record under a name held by a core's `dns.staticEntries` (refused as `dns-name-reserved` before). The answer carries `adopted: true`, and the platform trail records the move.

1. Write the record with the entry's values (`POST /system/admin/dns/records`, or `bin/dns-records.js load`).
2. The other cores serve it within their refresh. **The file entry still wins on the core whose files hold it**, until it is removed from that file.
3. Check with [`GET /system/admin/dns/zone`](#checking-that-every-core-serves-a-change) on that core: its `staticEntries` lists each entry with `inStore`: `same` (the store holds the same records), `different` or `absent`.
4. Once it reads `same`, remove the entry from the core's `dns.staticEntries` and restart the core: later edits made in the store then apply there too.


## Guards

A write of the zone is checked before it is stored. Besides the shape checks (`400`), these refusals answer `409`:

| Error id | When | What to do |
|---|---|---|
| `dns-cores-not-ready` | a write of `@`, or of a record holding MX or CAA, while a core-info row carries no `release` (`data.cores` lists them) | see below |
| `dns-caa-blocks-certificates` | a CAA set that stops the platform's Let's Encrypt renewal | see [The certificate guard](#the-certificate-guard); acknowledgement `caa-blocks-certificates` |
| `would-lock-out` | an `@` NS set none of whose names resolves, through the platform's own records, to a core running the DNS server: the zone would be delegated away from the platform | point a name at a DNS core first (its core name `<coreId>.<domain>` does), or repeat with `"acknowledge": ["ns-delegates-away"]` |
| `dns-name-reserved` | from a session, a new record under a name the platform answers itself (other than a static entry, see above), or an ACME challenge record | use `bin/dns-records.js` or `/reg/records` with the admin key |

An acknowledgement name that is not one of `caa-blocks-certificates` and `ns-delegates-away` answers `400`: a typo does not repeat the same refusal.

### `dns-cores-not-ready`

Every core of 2.0.0-rc.98 or later writes its `release` in its core-info row when it starts. A core of an earlier release does not, and it would drop the `@` row and any whole row holding MX or CAA: those names would stop resolving on that core. So these writes are refused while a core-info row has no `release`:

- **A core of an earlier release**: upgrade it. **A core that has not started since the upgrade**: start it once on the new release. Then repeat the write.
- **A core that was pre-registered and never joined, or one that no longer exists**: it keeps its row, and has no `release`. A core-info row cannot be deleted with any tool yet; a core marked unavailable leaves the generated NS set, but still counts here. Write the record from a core's shell with `node bin/dns-records.js load <file> --force`, once you are sure no core of an earlier release still serves the zone.

[`GET /system/admin/dns/zone`](#checking-that-every-core-serves-a-change) lists these cores under `coresNotReady`.


## Checking that every core serves a change

From open-pryv.io 2.0.0-rc.98, [`GET /system/admin/dns/zone`](/reference-admin/#get-the-dns-zone) (`dns:read`) answers what **this core's** DNS server serves:

- `apex`: the bare domain type by type, each with its `value` and its `source` (`store`, `files`, `generated`, or `null` when nothing is served);
- `staticEntries`: this core's static entries, each compared with the store (`inStore`: `same`, `different`, `absent`);
- `generated`: the names the platform answers itself (cores, services, hosted sites, the OAuth issuer label);
- `coresNotReady`: the cores without a `release`;
- `digest`: a SHA-256 of the store rows this core loaded at its last read, with `loadedAt`.

[`POST /system/admin/dns/refresh`](/reference-admin/#refresh-the-dns-zone) makes the core reload the store rows first (at most once per second per core: a call within a second of the last reload answers without reloading, `refreshed: false`).

After a write, call `POST /system/admin/dns/refresh` on each core (send it to `https://<coreId>.<domain>/system/admin/dns/refresh`), and compare the `digest` values: equal digests mean the cores serve the same store rows. Read the case each answer reports:

- `dnsServer: true`: this core's DNS server answered; the view is what it serves.
- `dnsServer: false`, `noAnswer: false`: this core runs no DNS server; the zone is computed from the configuration and the store (what a DNS server of this core would serve).
- `dnsServer: false`, `noAnswer: true` (and `refreshed: false`): this core runs a DNS server that did not answer in time. The view is computed for display only and **confirms nothing**: do not read its digest as a confirmation; try again.

You can also query each nameserver directly, for example `dig @core-a.example.com example.com MX +norecurse`.


## Static records (YAML)

### Static subdomains: `dns.staticEntries`

`dns.staticEntries` is a map from subdomain to record type(s). Each entry replaces the subdomain-level answer served by the DNS server of the core whose files hold it: a store record of the same name is shadowed on that core (a drift warning is logged on startup if both exist) and served by the other cores. To hold such a name on every core, [move it to the platform](#moving-static-entries-to-the-platform).

```yaml
dns:
  staticEntries:
    sw:
      a: ['192.0.2.10', '192.0.2.11']           # two cores behind a round-robin
    mail:
      a: ['192.0.2.10']
    www:
      cname: 'my-site.example.com'
    txt-demo:
      txt: ['hello from pryv']
```

Entries take `a`, `aaaa`, `cname`, `txt`, and `mx` / `caa` in the shapes of [MX and CAA records](#mx-and-caa-records).

### Root records: `dns.records.root`

The bare domain's records in a core's files live under `dns.records.root`. A type the store's [`@` row](#the-bare-domain-in-the-platform-store) carries replaces the one given here; an empty list here gives nothing (the type falls through to its generated value, or is not served).

```yaml
dns:
  records:
    root:
      a: ['192.0.2.10', '192.0.2.11']
      aaaa: []
      ns: ['ns1.example.com', 'ns2.example.com']
      mx:
        - { priority: 10, exchange: 'mail.example.com' }
        - { priority: 50, exchange: 'mail-fallback.example.com' }
      txt: ['v=spf1 include:_mailcust.example.com ?all']
      caa:
        - { flags: 0, tag: 'issue', value: 'letsencrypt.org' }
      soa: null                                   # null = generated
```

### Reserved subdomains

`reg`, `access`, and `mfa` are **reserved** by the distribution. Every core answers those routes itself, so the embedded DNS resolves them to all available cores' IPs automatically. Do not list them in `staticEntries`: any entry is ignored in favour of the auto-resolution.


## Runtime records (PlatformDB)

Runtime records live in the cluster-wide PlatformDB (rqlite) and are served by every core's DNS server. They are the right place for:

- **The bare domain's records** (`@`), see [above](#the-bare-domain-in-the-platform-store).
- **Transient validation records**: the built-in ACME orchestrator writes `_acme-challenge.<hostname>` TXT records here automatically during DNS-01 challenges.
- **Operator-owned entries** that you want to add or remove without restarting a core, the same on every core.

Records hold `a`, `aaaa`, `cname`, `txt`, `mx` and `caa`; `@` holds `a`, `aaaa`, `txt`, `mx`, `caa`, `ns` and `soa`.

### `bin/dns-records.js` CLI

Run from the core's repository root. The CLI talks to PlatformDB directly and works whether `master` is running or not: the DNS servers pick up changes on their next periodic refresh (30 s by default). Run it as the server's OS user: a write is recorded in the platform trail, and refused when the tool cannot write it, as when run as root. In the Docker image: `docker exec --user node <container> node bin/dns-records.js load records.yaml` ([Where to run the commands](/customer-resources/admin-recovery/#where-to-run-the-commands)).

```bash
node bin/dns-records.js list
node bin/dns-records.js load records.yaml
node bin/dns-records.js load records.yaml --dry-run
node bin/dns-records.js load records.yaml --replace
node bin/dns-records.js load records.yaml --replace --replace-apex
node bin/dns-records.js load records.yaml --force
node bin/dns-records.js delete <subdomain>
node bin/dns-records.js delete <subdomain> --dry-run
node bin/dns-records.js delete @
node bin/dns-records.js export [file.yaml]
```

- `list` prints every runtime record; `export` writes them as a YAML file for `load` (the zone the platform does not generate).
- `load` adds or replaces the records of the file; `--dry-run` shows what would change without writing.
- `--replace` also deletes the store records the file does not hold, **except `@`**: a file exported before `@` existed must not remove it (the CLI says it kept it). Add `--replace-apex` to delete `@` too when the file has none.
- `--force` writes `@`, MX or CAA records although a core-info row without a `release` is listed (see [`dns-cores-not-ready`](#dns-cores-not-ready)); it prints a warning.
- `delete @` gives the bare domain back to the files.
- `delete --dry-run` prints what would be removed and writes nothing (up to open-pryv.io 2.0.0-rc.102 it deleted the record).
- From 2.0.0-rc.103, an option the command does not take stops the CLI with exit code 1 before it does anything.
- Every write or removal of `@` prints its values before and after.

The CLI applies the same record checks as the routes. It is also the way to write the records the session routes refuse (names the platform answers itself, ACME challenge records).

YAML shape for `load`:

```yaml
records:
  - subdomain: "@"
    records:
      mx: [{ priority: 10, exchange: mail.example.net }]
      caa: [{ flags: 0, tag: issue, value: letsencrypt.org }]
  - subdomain: _acme-challenge
    records:
      txt: ['validation-token-from-acme-client']
  - subdomain: www
    records:
      a: ['192.0.2.10']
```

### Admin HTTP endpoints

Admin-key routes on `reg/records` (auth via `auth.adminAccessKey`):

- `POST /reg/records`: create or replace a subdomain's records (body `{ subdomain, records, acknowledge? }`, `records` as one entry of the YAML above). From 2.0.0-rc.98 it takes `@`, `mx` and `caa`, applies the [guards](#guards) and takes `acknowledge`.
- `DELETE /reg/records/:subdomain`: remove a subdomain (`@` included).

These are the surfaces used by integrations that manage DNS programmatically (e.g. an external ACME client pushing TXT challenges). They are out of reach of the key under `auth.adminAccessKeyScope: break-glass`.

From open-pryv.io 2.0.0-rc.93 an administrator session (and so the administration portal) manages runtime records too, through [`/system/admin/dns/records`](/reference-admin/#dns-records) (`dns:read`, `dns:write` from a grant at scope `platform`, a recent second factor for a write; from 2.0.0-rc.98 `dns:zone` too for `@` and for moving a static entry). These routes refuse, with `409 dns-name-reserved` and before any second factor is asked for, a **new** record under a name the platform answers itself (a core id, `reg`, `access`, `mfa`, `lsc`, a hosted-site name, the OAuth issuer label; a static entry before 2.0.0-rc.98) and any ACME challenge record (`_acme-challenge[.<name>]`), written or deleted: use `bin/dns-records.js` or `/reg/records` with the admin key for those.

### Backups of the runtime records

From open-pryv.io 2.0.0-rc.99 a whole-core `bin/backup.js` run carries the runtime records, `@` included and the ACME challenge records left out, and a restore of the whole backup writes the ones the platform store does not hold: see [DNS records in the backup](/customer-resources/backup/#dns-records-in-the-backup). Backups of earlier releases hold none: keep the output of `node bin/dns-records.js export dns-records.yaml` next to them.

Record names are stored in clear, also with `platform.piiMode: hashed`: do not put personal data (an account holder's name, an email address) in a record name.

### When PlatformDB does not answer

From open-pryv.io 2.0.0-rc.90, a lookup that needs PlatformDB while it changes leader (or while the core cannot reach its local `rqlited`) waits up to `storages.engines.rqlite.readWaitMs` (3 s by default), then answers `SERVFAIL`, with no SOA, so that no resolver caches it as a negative answer. The periodic refresh keeps the records the server already holds when a refresh gets no answer. A DNS server that starts while PlatformDB does not answer retries every second and answers `SERVFAIL`, not `NXDOMAIN`, for a name it cannot place until it has read its records. Earlier releases could answer `NXDOMAIN` for a user's name in these moments. See [What do clients see while the platform DB changes leader?](/faq-infra/#what-do-clients-see-while-the-platform-db-changes-leader).


## Record type reference

### A / AAAA

IPv4 / IPv6 host records. Lists.

```yaml
# static
dns:
  staticEntries:
    my-service:
      a: ['192.0.2.10']
      aaaa: ['2001:db8::10']
```

### CNAME

Alias. Single string. A name with a `cname` holds no MX nor CAA.

```yaml
dns:
  staticEntries:
    www:
      cname: 'my-site.example.com'
```

### TXT

Array of strings. One entry = one TXT RR; multiple entries = multiple TXT RRs for the same name.

```yaml
dns:
  staticEntries:
    challenge:
      txt: ['hi there', 'my-dns-challenge']
```

### SPF

SPF records are TXT records of the bare domain: place them under `dns.records.root.txt`, or in the `txt` of the `@` row.

```yaml
dns:
  records:
    root:
      txt: ['v=spf1 include:_mailcust.example.com ?all']
```

### MX

Array of objects `{ priority, exchange }`; the null MX `{ priority: 0, exchange: "." }` alone. See [MX and CAA records](#mx-and-caa-records).

```yaml
dns:
  records:
    root:
      mx:
        - { priority: 10, exchange: 'mail.example.com' }
        - { priority: 50, exchange: 'mail-fallback.example.com' }
```

### CAA

Array of objects `{ flags, tag, value }`. See [MX and CAA records](#mx-and-caa-records).

```yaml
dns:
  records:
    root:
      caa:
        - { flags: 0, tag: 'issue', value: 'letsencrypt.org' }
```

### NS / SOA

In the files, `dns.records.root.ns` is an array of host names and `dns.records.root.soa` is `null` (generated) or a full record (`primary`, `admin`, `serial`, `refresh`, `retry`, `expiration`, `minimum`). In the `@` row, `ns` is 1 to 16 host names and `soa` holds only the fields `admin`, `refresh`, `retry`, `expiration`, `minimum`. See [Generated NS and SOA](#generated-ns-and-soa).


## v1 procedure (legacy)

Operators still running Pryv.io v1 used `service-config-leader` to edit `config-leader/conf/platform.yml` under `DNS_SETTINGS`. That mechanism **does not exist in v2**: the table below maps each v1 variable to its v2 equivalent for convenience when migrating:

| v1 `platform.yml` variable | v2 equivalent |
|---|---|
| `DNS_SETTINGS.settings.DNS_CUSTOM_ENTRIES.value.<sub>.ip` | `dns.staticEntries.<sub>.a[]` |
| `DNS_SETTINGS.settings.DNS_CUSTOM_ENTRIES.value.<sub>.alias.name` | `dns.staticEntries.<sub>.cname` |
| `DNS_SETTINGS.settings.DNS_CUSTOM_ENTRIES.value.<sub>.description` | `dns.staticEntries.<sub>.txt[]` |
| `DNS_SETTINGS.settings.DNS_ROOT_DOMAIN_A_RECORD.value` | `dns.records.root.a[]` |
| `DNS_SETTINGS.settings.DNS_ROOT_TXT_ARRAY.value` | `dns.records.root.txt[]` |
| `DNS_SETTINGS.settings.DNS_MX_RECORDS.value[]` | `dns.records.root.mx[]` (`{ priority, exchange }`) |

Each of these also has its place in the platform store: a store record of the same subdomain, or a type of the `@` row.

### Older v1 (`dns.json`)

Pryv.io v1 deployments older than the `service-config-leader` switch stored DNS records as JSON in `pryv/dns/conf/dns.json` (single-node) or `reg-master/dns/conf/dns.json` and `reg-slave/dns/conf/dns.json` (cluster). All keys lived under a top-level `dns` property. v2 equivalent:

| v1 `dns.json` key | v2 equivalent |
|---|---|
| `dns.staticDataInDomain.<sub>.ip` | `dns.staticEntries.<sub>.a[]` |
| `dns.staticDataInDomain.<sub>.alias.name` | `dns.staticEntries.<sub>.cname` (string) |
| `dns.staticDataInDomain.<sub>.description` (string **or** array) | `dns.staticEntries.<sub>.txt[]` |
| `dns.domain_A` | `dns.records.root.a[]` |
| `dns.rootTXT.description[]` | `dns.records.root.txt[]` |
| `dns.mail[]` (`{name, ip, ttl, priority}`) | `dns.records.root.mx[]` (`{ priority, exchange }`, `exchange` the v1 `name`): `ip` and `ttl` are no longer carried; resolve the MX target's A/AAAA via its own zone entry |

Notes when porting:

- **Lower-case keys.** The v1 server lower-cased subdomains; v2's YAML keys must already be lower-case (no implicit normalisation).
- **JSON to YAML.** v1's JSON was edit-fragile (a stray comma stopped the DNS server from booting). The v2 YAML loader is more permissive but still validated on startup; bad shape fails fast with a logged error from `components/dns-server/`.
- **SPF.** v1 documented SPF as a `rootTXT` entry, which is correct in v2 too: place the `v=spf1 …` string in `dns.records.root.txt[]`.
