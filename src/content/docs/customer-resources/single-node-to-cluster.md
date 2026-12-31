---
title: 'Pryv.io — single-core to multi-core upgrade'
description: How to upgrade a single-core Pryv.io deployment to multi-core with a config-only change, issuing bootstrap bundles so new cores join the cluster over TLS.
---


This guide describes how to upgrade a running single-core Pryv.io deployment to a multi-core setup, where several cores share the same platform and split users among themselves.

> **Since v2 (2026)** there is **no data migration involved**. The platform DB (rqlite) is already in place on the single-core install — going multi-core is a **config-only** change plus issuing a sealed bundle for each new core. No separate register, DNS or static-web machines to provision, and no user data to copy. Users that already existed on the single core stay on that core; new registrations are distributed across all available cores.
>
> **Since v2.0.0** the procedure is driven by the `bin/bootstrap.js` CLI on the existing core: one command per new core produces a passphrase-encrypted bundle, the new core boots in `--bootstrap` mode and joins the cluster over mutually-authenticated TLS automatically. The previous edit-override-YAML-by-hand workflow is preserved as an Appendix for offline-style installs.
>
> **From open-pryv.io 2.0.0-rc.114** the bundle (version 8) is a request ticket: it holds no platform secret and no node key. The new core generates its own node key, sends a certificate request to the core that holds the cluster CA, and receives its node certificate and the platform secrets, encrypted to keys only it holds. Node certificates then live 30 days and each core renews its own; `bin/bootstrap.js remove-core` takes a core out of the cluster. A multi-core platform upgrading to this release upgrades the CA holder first: see [Upgrading a multi-core platform to 2.0.0-rc.114](#upgrading-a-multi-core-platform-to-200-rc114).
>
> This page is the platform-operator narrative around the upstream [SINGLE-TO-MULTIPLE.md](https://github.com/pryv/open-pryv.io/blob/master/SINGLE-TO-MULTIPLE.md), which contains the exact config snippets and verification commands.

## Prerequisites

- A running single-core Pryv.io v2 install with real users and data.
- DNS control for the target shared domain (you need to publish wildcard A records and an `lsc.{domain}` A record; or, for DNSless multi-core, where each core has its own `core.url` and no `dns.domain`, an A record per core URL at your provider and no `lsc.{domain}` record).
- DNSless multi-core only: the existing core's `core.ip`, reachable on its Raft port (4002 by default) from every new core, since the new core joins the platform's cluster through it (see [How a DNSless core joins the Raft cluster](#how-a-dnsless-core-joins-the-raft-cluster)).
- At least one more machine or Dokku app for the second core.
- A base-storage database (PostgreSQL by default, or SQLite) for the second core — separate from the first core's.
- The wildcard (or per-core) SSL certificate covering the new domain.
- `openssl` available on the existing core (`init-ca-holder` mints the cluster CA with it, and the core signs node certificates with it) and, from open-pryv.io 2.0.0-rc.114, on every core: each core creates its own node keys and certificate requests with it, at its join and at each renewal. The Docker image ships it.
- A synchronized clock on every host (chronyd / ntpd): the join is refused when the new core's clock differs from the existing core's by more than 30 s.
- The values the boot requires (service fields, the password-reset and email-verification pages, `auth.trustedApps`) in the platform store: the bundle does not carry them, so the new core reads them there. Run **Take over from the files** in the portal (or `node bin/platform-config.js seed`) on the existing core first, see [Before a second core joins](/customer-resources/configuration-without-files/#before-a-second-core-joins). From the release after 2.0.0-rc.114, `bin/bootstrap.js new-core` refuses to issue a bundle while one of these values has no row in the platform store, and names the missing keys (the new core's first boot would fail after its single-use token is spent); `--allow-unseeded-store` issues it anyway, with a warning.


## Outcome at a glance

|                     | Before                         | After                                                                 |
| ------------------- | ------------------------------ | --------------------------------------------------------------------- |
| Cores               | 1 (single node)                | 2+ (one existing + one or more new)                                   |
| Platform DB         | rqlite (single, embedded)      | rqlite (clustered, embedded on every core, joined via DNS discovery, or DNSless through the issuing core's Raft address) |
| Base storage        | 1 (PostgreSQL or SQLite)       | 1 per core — cores never share the base DB                            |
| User routing        | All users on one instance      | Each core hosts a subset; discovery via `/reg/cores?username=`        |
| Public URL          | `https://api.example.com` (dnsLess) or single domain | `{username}.mc.example.com` or per-core URLs (DNSless)  |
| Raft channel        | local only (loopback)          | mutually-authenticated TLS between cores                              |
| Adding a core       | n/a                            | one CLI invocation issues a sealed bundle (from 2.0.0-rc.114 a request ticket, no secret inside) |
| Node certificates   | n/a                            | from 2.0.0-rc.114, 30 days, renewed by each core through the CA holder |


## How adding a core works

The existing core (call it `core-a`) holds a self-signed **cluster CA** in `/etc/pryv/ca/` (created by `bin/bootstrap.js init-ca-holder`, see [Step 2](#step-2--switch-the-existing-core-to-multi-core-mode)), a token store in `/var/lib/pryv/bootstrap-tokens.json` and, from open-pryv.io 2.0.0-rc.114, the **node certificate ledger** `node-certs.json` beside it. It is the platform's **CA holder**. To add a new core (`core-b`), from 2.0.0-rc.114:

1. On `core-a`, run `bin/bootstrap.js new-core --id core-b --ip <ip>`. This:
   - checks that this core holds the cluster CA and that it is the CA its rqlited trusts; it never creates a CA, and refuses to issue on another core,
   - mints a single-use join token (24 h TTL by default); the names of `core-b`'s future node certificate are fixed with it,
   - pre-registers `core-b` in PlatformDB as `available:false` and publishes its DNS records,
   - writes a passphrase-encrypted bundle (version 8): the URL of `core-a`'s join route, the cluster CA certificate, `core-b`'s identity and the token. **No platform secret and no node key.**
2. Transfer the bundle file and the passphrase to `core-b` over **separate** secure channels.
3. On `core-b`, run `bin/master.js --bootstrap <bundle> --bootstrap-passphrase-file <pass>`. This:
   - decrypts and validates the bundle,
   - generates `core-b`'s own node key and a certificate request, in a private staging directory,
   - sends the request to `core-a`'s join route, [`POST /system/admin/cores/join`](/reference-admin/#join-a-core-certificate-request) (TLS pinned to the bundled CA), authenticated by the token, which itself never travels,
   - receives its node certificate and the platform secrets, encrypted to keys only `core-b` holds, checks them (a certificate for its key, from the cluster CA, for `core-b`, valid now) and stages `bootstrap-config.yml` and the TLS files (your own `override-config.yml` is never written),
   - on success, moves the staged files into place and deletes the bundle file (the join token is single-use); on any failure, removes the staged files: no key and no secret is left on disk,
   - chains into normal startup, joining the rqlite cluster over mTLS.

`core-a` must be running and reachable at its join route while `core-b` joins: it sends the platform secrets it runs with at that moment, so a secret rotated after `new-core` is the current one. `core-b` stays `available:false` until it has started (its rqlited joined the cluster) and written its own row in PlatformDB. Both cores now serve the cluster. `core-b`'s node certificate lives `cluster.ca.nodeCertDays` (30 days by default) and `core-b` renews it itself through `core-a`: see [Node certificates: lifetime, renewal and reissue](#node-certificates-lifetime-renewal-and-reissue).

A new core runs 2.0.0-rc.114 or later: an earlier release refuses a version 8 bundle. A core of 2.0.0-rc.114 still joins with a bundle of the earlier form (version 7 or below, issued by a CA holder of an earlier release), through the ack route [`POST /system/admin/cores/ack`](/reference-admin/#acknowledge-a-core-bootstrap) as before. Up to 2.0.0-rc.113, the bundle itself carried the platform secrets and a node certificate and key valid for a year, signed by `core-a` when it issued the bundle, and the new core acknowledged its join with an ack.


## Decide on a DNS strategy

Two shapes of multi-core deployment are supported:

1. **Embedded DNS** — the cores answer DNS queries for `*.mc.example.com`. You publish NS records at the registrar that delegate the Pryv.io subdomain to the cores. The bootstrap CLI publishes the per-core `{core-id}.{domain}` and `lsc.{domain}` records into PlatformDB; you don't maintain them by hand.
2. **Externally-managed DNS (DNSless multi-core)** — an external DNS provider (Cloudflare, Route 53, internal DNS, load balancer) resolves core hostnames. Cores advertise explicit `core.url` values via the platform DB and the client SDK uses the discovery endpoint rather than DNS to find the right core. Use the CLI's `--url <https://…>` flag when issuing the bundle.

With a `dns.domain`, rqlite peers discover each other through an `lsc.{domain}` A record listing every core IP. A DNSless member has no `dns.domain`, so no DNS discovery: from open-pryv.io 2.0.0-rc.108 the bundle carries the issuing core's Raft address and the new core joins the cluster through it (see [How a DNSless core joins the Raft cluster](#how-a-dnsless-core-joins-the-raft-cluster)). Up to 2.0.0-rc.107 a DNSless member could not join the cluster: its rqlited exited at its first start, after the ack.

See [SINGLE-TO-MULTIPLE.md — DNSless multi-core](https://github.com/pryv/open-pryv.io/blob/master/SINGLE-TO-MULTIPLE.md#dnsless-multi-core-externally-managed-dns) for the externally-managed variant.


## Pick a wildcard SSL strategy

- Embedded DNS: one **wildcard** cert for `*.mc.example.com` used by all cores.
- DNSless: per-core plain certs for each `core.url`.

Note: this is the **public-facing** SSL cert — separate from the **cluster CA** the bootstrap CLI creates for the Raft channel. See the [SSL certificate guide](/customer-resources/ssl-certificate/) for the distinction.


## Step 1 — Set up DNS

**Embedded DNS variant** — publish at the registrar:

```
dns1.mc.example.com  3600  IN  A   <core-a-ip>
dns2.mc.example.com  3600  IN  A   <core-b-ip>
mc                   3600  IN  NS  dns1.mc.example.com.
mc                   3600  IN  NS  dns2.mc.example.com.
```

You do **not** need to maintain `lsc.mc.example.com` or per-core records by hand — the bootstrap CLI publishes them into PlatformDB and the embedded DNS server serves them. (You only maintain them by hand in the manual-bootstrap appendix.)

**DNSless variant**: publish A records at your provider for each `core.url`. No `lsc.{domain}` record is used (the cores have no `dns.domain`).


## Step 2 — Switch the existing core to multi-core mode

The existing core is in single-core (dnsLess) mode. Edit its config to identify itself in the cluster:

```yaml
# REMOVE (single-core / dnsLess)
# dnsLess:
#   isActive: true
#   publicUrl: https://old-single-core.example.com

dnsLess:
  isActive: false

core:
  id: core-a              # this core's identifier
  ip: <host-public-ip>
  available: true

dns:
  domain: mc.example.com  # shared domain for all cores
  active: false           # set to true only if the core itself should answer DNS queries
```

With `core.ip` set, the Raft port listens on all interfaces, so the core refuses to start until `storages.engines.rqlite.tls` is set. Before restarting, create the cluster CA and this core's own node certificate; this also writes `storages.engines.rqlite.tls` into its `override-config.yml` and makes `core-a` the CA holder:

```bash
node bin/bootstrap.js init-ca-holder
```

From open-pryv.io 2.0.0-rc.114 it also records `core-a`'s own certificate in the node certificate ledger (`node-certs.json`, beside `cluster.tokens.path`). Run it as the server's user; run as root (in the Docker image, a `docker exec` without `-u node`), it hands the CA directory to the owner of the token store's directory and says so: the server signs the other cores' certificates, so it must read the CA directory.

Restart `bin/master.js`. The core identifies itself as `core-a` and is reachable at `https://core-a.mc.example.com/`. The embedded rqlited continues as a single-node cluster, until the first new core joins.

**DNSless variant**: give the core its own public URL in `core.url` and leave `dns.domain` (and the `dnsLess` block) out; keep `core.ip`, the address the other cores reach its Raft port on. From open-pryv.io 2.0.0-rc.108 `bin/bootstrap.js new-core` refuses to issue a bundle on a core with neither `dns.domain` nor `core.ip`, and such a core derives its service URLs path-style from `core.url`: `service.api` is `<core.url>/{username}/`, `service.register` `<core.url>/reg/` and `service.access` `<core.url>/reg/access/`, unless set under `service:` (or provided by `serviceInfoUrl`). Up to 2.0.0-rc.107 a DNSless member advertised none, and `POST /users` answered 500 after creating the account. A core that has no public URL to derive them from (no `core.url`, no active `dnsLess` with `dnsLess.publicUrl`) and no `service.api` / `register` / `access` set now refuses to boot.

```yaml
core:
  id: core-a
  ip: <address the other cores reach>
  url: https://api1.example.com
  available: true
# no dns.domain, no dnsLess block
```


## Step 3 — Issue a bootstrap bundle for the new core

On `core-a` (the existing core, which holds the cluster CA created by `init-ca-holder` in step 2):

```bash
node bin/bootstrap.js new-core \
    --id core-b \
    --ip 1.2.3.4 \
    --hosting us-east-1 \
    --out /tmp/core-b.bundle.age
```

The CLI prints something like (from open-pryv.io 2.0.0-rc.114; up to 2.0.0-rc.113 it printed an `ack URL` instead of the join URL):

```
Bundle written:
  file       : /tmp/core-b.bundle.age
  passphrase : AbCd-EfGh-IjKl-MnOp
  expires    : 2026-04-18T08:42:00.000Z
  join URL   : https://core-a.mc.example.com/system/admin/cores/join

The bundle carries no platform secret and no node key: the new core
generates its own key and receives its node certificate and the platform
secrets from this core when it joins (this core must be running and
reachable at the join URL). ...
```

> **Back up `/etc/pryv/ca/` immediately** after `init-ca-holder` created it, together with the node certificate ledger `node-certs.json` and the join-token store, both in the directory of `cluster.tokens.path` (default `/var/lib/pryv/`). Back the ledger up regularly: it changes at each join, renewal and removal. The CA private key never leaves this host. If you lose it, you cannot add or rotate cores without standing up a new cluster. A CA restored without its ledger has forgotten every `remove-core` and which certificate of each core is its live one.

The CLI:
- checked that `core-a` holds the cluster CA its rqlited trusts, and that its own platform secrets are well formed (as `core-b` will check them),
- pre-registered `core-b` in PlatformDB as `available:false`,
- appended `1.2.3.4` to the `lsc.mc.example.com` DNS record,
- added a `core-b.mc.example.com` A record,
- minted a single-use, 24 h-TTL join token, with the names of `core-b`'s future node certificate.

From open-pryv.io 2.0.0-rc.114 `core-a`'s server signs `core-b`'s certificate when `core-b` joins, so it reads the CA directory: run `bin/bootstrap.js` as the server's user. Run as root, `new-core` hands the CA directory to the owner of the token store's directory and says so. A CA directory the server cannot read answers the joining core `503 ca-unavailable` (its token stays unused).

`new-core` refuses a name the platform's DNS answers itself (`lsc`, `reg`, `access`, `mfa`), and a core id that has no core-info row but to which accounts are still assigned (left so by `remove-core --force`): a new core under that id would receive their requests without their data. `--keep-accounts` adds it anyway, for a host that holds their data.

For DNSless multi-core, add `--url https://api2.example.com` so the explicit URL is included in the bundle. From open-pryv.io 2.0.0-rc.108 the bundle of a core without `dns.domain` also carries that core's Raft address (`core.ip:<raft port>`), which the new core joins the cluster through; `new-core` refuses, before writing anything, when the issuing core has no `core.ip`.

From open-pryv.io 2.0.0-rc.108 bundles are version 6: they carry the [key root](/customer-resources/administrators/#the-key-root-and-rotating-the-admin-key) `auth.keyRoot` when the issuing core has one, and a joining core on an earlier release refuses them: upgrade the joiner first. The bundle then carries every key the stored tokens, TOTP secrets and erasure ledger are derived from: when it may have been exposed, see "If a bundle may have been exposed" in [SINGLE-TO-MULTIPLE.md](https://github.com/pryv/open-pryv.io/blob/master/SINGLE-TO-MULTIPLE.md#if-a-bundle-may-have-been-exposed).

From open-pryv.io 2.0.0-rc.103, `bin/bootstrap.js` refuses (exit code 1) a flag the command does not take, a value flag without its value, and a stray argument; before, a flag such as `--force` placed before the core id took it as its value.


## Step 4 — Transfer bundle + passphrase to the new core

Send the bundle file and the passphrase **on different channels**:

- file via `scp` / `rsync` / managed file transfer,
- passphrase via password manager / Signal / sealed envelope.

The bundle is encrypted with AES-256-GCM keyed off the passphrase via scrypt. From open-pryv.io 2.0.0-rc.114 it holds no secret and no key, but until its token is used, revoked or expired, whoever holds both halves and reaches `core-a`'s join route can join in `core-b`'s place and receive the platform secrets. Don't put both in the same email, and delete both copies once the new core has joined. If either may have been read by someone else before the join, run `node bin/bootstrap.js revoke-token core-b` on `core-a`: the bundle is then worth nothing (issue a new one). A bundle of the earlier form (version 7 or below) carries the platform secrets and a node certificate itself: the passphrase is the only thing standing between whoever steals the file and full cluster admin access.

From 2.0.0-rc.110 the bundle also carries the keys pinned with [`bin/keys.js pin`](/customer-resources/administrators/#the-key-root-and-rotating-the-admin-key) and `auth.keyRootPrevious`, when the issuing core has them: the TOTP key `services.mfa.methods.totp.secretsKey`, and the transfer-identity key `account.autoDeletion.transfer.identitySecretsKey`. Such a bundle is version 7, which a joining core of an earlier release refuses: upgrade the joiner first. Without them the bundle stays version 6. From 2.0.0-rc.114 these keys, and `letsEncrypt.atRestKeyPrevious` while it is set, come with the other platform secrets in the answer to the join, not in the bundle.


## Step 5 — Boot the new core in `--bootstrap` mode

On `core-b` (a fresh host with a base storage already provisioned and `bin/master.js` installed):

```bash
# Write the passphrase to a file readable only by the master process
echo "AbCd-EfGh-IjKl-MnOp" > /root/core-b.pass
chmod 600 /root/core-b.pass

node bin/master.js \
    --bootstrap /root/core-b.bundle.age \
    --bootstrap-passphrase-file /root/core-b.pass
```

If the existing core's API is fronted by a public (Let's Encrypt) certificate, the normal internet-facing case, add `--bootstrap-ack-trust-system-ca`: the join request (the ack, for a bundle of the earlier form) is then verified against the system CA store instead of the pinned cluster CA, and the single-use join token remains the authenticator. From 2.0.0-rc.114 the answer is encrypted to the new core's keys, so a proxy ending TLS in front of the existing core sees no token and no secret, and cannot swap the request.

**Clock check.** Before the join request, the new core reads the existing core's time (`meta.serverTime` of its API root, else the HTTP `Date` header) and refuses the join when the two clocks differ by more than 30 s: the master exits 1, the join token is not used, nothing from the bundle is written and the bundle file is kept, so fix the clock and run the same command again. `--bootstrap-clock-skew-seconds <n>` changes the threshold (`0` disables the check).

The master process, from open-pryv.io 2.0.0-rc.114 (bundle version 8):
- decrypts and validates the bundle,
- refuses the join while its own `override-config.yml` sets a key the join provides (`core.id`, `auth.adminAccessKey`, `storages.engines.rqlite.tls`, any platform secret the existing core may send, ...), unless `--bootstrap-force`: that file would keep winning,
- generates its node key (P-256, mode 0600) and a certificate request in a private directory (`.bootstrap-staging-*`) inside its configuration directory,
- checks its clock against the existing core's and refuses the join on more than 30 s of skew,
- POSTs the certificate request to the join URL embedded in the bundle, with TLS pinned to the bundled CA (or, with `--bootstrap-ack-trust-system-ca`, verified against the system CA store); after a network error, or a `502` / `504` from a gateway in front of the existing core, it sends the same request again, up to 3 times (the existing core answers the same request again for 10 minutes); a `500` gave the token back (run the same command again),
- opens and checks the answer (its node certificate and the platform secrets), then stages `bootstrap-config.yml` and the TLS files beside the key,
- on success, moves `bootstrap-config.yml` into its configuration directory and the TLS files into `/etc/pryv/tls/` (mode 0600 for the key), with `renewals.json` (the record of its own key and of its certificates); the server reads `bootstrap-config.yml` just below your own `override-config.yml`, which it never writes. The existing core's URL from the answer goes into `bootstrap-config.yml` as `cluster.ca.url`, where the core renews its certificate. Then it deletes the bundle file (the token is single-use; another request with it gets a 401),
- on any failure before that (a refused request, a network error, an answer that fails the checks), removes the staged files and exits 1: no node key and no platform secret stays on disk. When the existing core answered and the answer was refused, or no answer came back after the retries, the token may be used: issue a new bundle with `new-core --replace`,
- continues into normal startup: `rqlited` joins the cluster over mTLS.

Every refused join request gets the same `401 join-refused`; the existing core logs the reason (an unknown, expired, revoked or used token, a request that does not verify, a token issued for another core id, a core not pre-registered). A refused request does not use up the token. `503 ca-unavailable` means the existing core cannot sign now (its CA directory unreadable by its server, say): the token is not used either. An address with 20 refused requests within 10 minutes gets `429 too-many-attempts` until that window ends.

A bundle of the earlier form (version 7 or below) is joined as before: its files are written and an ack is POSTed to its ack URL; the ack response includes a snapshot of the cluster's cores.

**The core's own `core.secretsKey`** (from open-pryv.io 2.0.0-rc.109): the join generates one for the new core into its `bootstrap-config.yml` (it is never in the bundle; a later join of the same core keeps it; none is written when your `override-config.yml` sets one). It seals the core's own [secrets in the platform store](/customer-resources/platform-configuration/#coresecretskey-the-key-of-a-cores-own-secrets), such as its SMTP credential: **back it up with the core's configuration, and never copy it to another core** (two cores holding the same key open each other's secrets; [`GET /system/admin/cores`](/reference-admin/#list-cores) names them in `secretsKeySharedWith`). A core joined with an earlier release has none: add a line (a random value of at least 32 characters) before writing its own secrets.

**A voting core with an empty Raft data dir** (a core joined with `--bootstrap-as-voter`, a promoted core, a voter whose data dir was cleared) joins the running cluster from open-pryv.io 2.0.0-rc.103: rqlited gets `-join` with the other cores' Raft addresses that `lsc.<domain>` lists, and never bootstraps a cluster of its own. When none of them can be reached (or `lsc.<domain>` does not resolve), the core does not start and its message names the setting below; start it again once the cluster is reachable. Before, such a core bootstrapped a separate one-node cluster whenever the platform's cluster was unreachable at that moment. Non-voters (the default join) and cores that hold Raft state (every restart, and the first core moved from single-core here) are not affected. Only the first start of a **new** multi-core platform's first core, with an empty data dir, may bootstrap the cluster: set `storages.engines.rqlite.bootstrapCluster: true` on that core for that start, then remove it. See [SINGLE-TO-MULTIPLE.md, "Changing a core's role"](https://github.com/pryv/open-pryv.io/blob/master/SINGLE-TO-MULTIPLE.md#changing-a-cores-role-voter--non-voter).

**Configuration directory.** `--bootstrap-config-dir` can only name the server's configuration directory (`config/`, `/app/config` in the Docker image): the server reads `bootstrap-config.yml` and `override-config.yml` there only. From open-pryv.io 2.0.0-rc.103 another directory is refused before the bundle is read, and the join token stays unused (up to 2.0.0-rc.102 such a join spent the token and started without the bundle's settings).

**Docker.** In the image the server runs as the unprivileged user `node`, and `/app/config` belongs to root. The entrypoint prepares `/app/config/bootstrap-config.yml` for every `--bootstrap` start. From 2.0.0-rc.103 the bundle is staged in a private temporary directory and `bootstrap-config.yml` is written in place into that prepared file; a target the server user cannot write is refused before the ack, with the join token unused. Up to 2.0.0-rc.102 such a join failed on a permission error while staging the bundle. With `--bootstrap-tls-dir` pointing elsewhere, that directory must be writable by the server user (uid 1000).

### How a DNSless core joins the Raft cluster

From open-pryv.io 2.0.0-rc.108. Without `dns.domain` there is no DNS discovery (`lsc.<domain>`). The issuing core therefore puts its own Raft address, `core.ip:<raft port>` (`storages.engines.rqlite.raftPort`, 4002 by default), into the bundle, and `--bootstrap` writes it to the new core's `bootstrap-config.yml` as **`storages.engines.rqlite.joinAddresses`** (per core, default `[]`: a list of `host:port` Raft addresses of running cores). At its first start, with an empty Raft data dir, the new core's rqlited joins through that address (`-join`, over the same mTLS as any Raft traffic, presenting the cluster credentials when `storages.engines.rqlite.auth` is enforced), as a non-voter unless `--bootstrap-as-voter`. Once it holds Raft state it restarts from it and the setting is not used.

- The issuing core needs `core.ip`, and that address must reach its Raft port from every other core (firewalls, security groups, Docker networks), as each core's own `core.ip` must for the others.
- `--bootstrap` refuses a bundle that gives no way to join (one issued by an earlier release, or without `core.ip`) **before the ack**: nothing is written and the join token is not spent. Issue a new bundle, or set `storages.engines.rqlite.joinAddresses` yourself in the new core's `override-config.yml` (any running core of the platform).
- A non-voter that starts with an empty data dir and no way to join refuses to start and says why. A core with `joinAddresses` and no `core.ip`, or with a malformed list, refuses to start too.
- A first start whose join fails (issuing core down, Raft port closed, certificate refused) leaves a `join-pending` marker in the rqlite data dir. The next start removes what that attempt left (rqlited's own files only) and joins again: fix the cause and restart (a supervisor restarting the container does the same). This also applies to a join through DNS discovery, where a voter used to bootstrap a separate cluster on the restart after a failed join.
- The Raft address is an optional field of bundle version 6: issue and consume such bundles with 2.0.0-rc.108 or later on both sides. For a core joined with a bundle of an earlier release, set `storages.engines.rqlite.joinAddresses` by hand.

Known limits:

- The bundle carries the **issuing core's** Raft address only: that core must be running and reachable on its Raft port when the new core starts for the first time. To give more cores to join through, set `storages.engines.rqlite.joinAddresses` in the new core's `override-config.yml` after the join (it then wins over `bootstrap-config.yml`; set before `--bootstrap`, the join refuses it as a key the bundle provides, unless `--bootstrap-force`).
- The check `--bootstrap` makes before the ack reads the bundle and `override-config.yml` only: a join path given by an environment variable or a `--config` file is not seen, and such a bundle is refused. Put the setting in `override-config.yml` for the join.

See [SINGLE-TO-MULTIPLE.md, DNSless multi-core](https://github.com/pryv/open-pryv.io/blob/master/SINGLE-TO-MULTIPLE.md#dnsless-multi-core-externally-managed-dns).

### Common pitfalls when bringing up a fresh cluster on a freshly-delegated domain

Most single-to-multi-core runs on an **existing** zone with a **valid wildcard cert** are uneventful. The gotchas below tend to bite the operator once, when the cluster is being brought up on a **new** domain before DNS delegation has reached the registrar and before Let's Encrypt has issued the new wildcard:

1. **Bootstrap join request (or ack) fails TLS verification.** The join request (the ack, for a bundle of the earlier form) uses HTTPS with the cluster CA pinned. If the existing core is serving a public CA (Let's Encrypt) cert for its `dns.domain` instead of a cluster-CA-signed cert, the new core will refuse to connect. Pass `--bootstrap-ack-trust-system-ca` to verify the ack against the system CA store (see Step 5). Without it, the other way around this is to run the existing core on **plain HTTP** during the bootstrap window: set `core.url: http://<existing-core-ip>` and `http.port: 80`, remove `http.ssl`, restart, issue the bundle (its `ackUrl` is now `http://…`), run `--bootstrap` on the new core, then revert to 443/HTTPS and restart.
2. **`rqlited` can't start because `lsc.{domain}` is NXDOMAIN.** Master spawns `rqlited` with `-disco-mode dns -disco-config {"name":"lsc.<dns.domain>",...}`. On a zone that is not yet delegated at the registrar, that lookup fails and rqlite never bootstraps — the master times out after 30 s with "rqlited did not become ready". Add an `/etc/hosts` entry on each core pointing `lsc.<domain>` at the first core's IP. It can be removed as soon as the NS change has propagated and `dig lsc.<domain>` resolves publicly.
3. **`bootstrap-tokens.json` permission trap.** `bin/bootstrap.js new-core` must run as the same user that runs `bin/master.js`, **not** as root. The default token store is `/var/lib/pryv/bootstrap-tokens.json` and the default CA dir is `/etc/pryv/ca`. If you ran bootstrap with `sudo` on a first-time install, chown those paths to the master's user (`chown -R pryv: /var/lib/pryv /etc/pryv`): otherwise the ack endpoint returns HTTP 500 with `EACCES` when it tries to consume the token. (Alternatively, override `cluster.ca.path` and `cluster.tokens.path` to locations under the master's home directory.) From open-pryv.io 2.0.0-rc.114 the server also signs the joining cores' certificates and the renewals, so it must read the CA directory: run as root, `new-core`, `init-ca-holder` and `reissue-cert` hand it to the owner of the token store's directory and say so; a CA directory the server cannot read is a `[node-cert]` error at each start of the CA holder and a problem in `node bin/check-config.js` (`cluster.ca.path: ... cannot read the cluster CA`), both naming the fix.
4. **`pkill -f "node bin/master"` self-match over SSH.** When you run a remote kill command inside `ssh host bash -c '…'`, the remote `bash -c` cmdline contains the pattern text and pkill kills the shell itself mid-script. Use `killall <binary>` (matches on binary name only) or put the kill in a script file on the remote.


## Step 6 — Verify cross-core operation

Upstream gives the exact curl sequence — [SINGLE-TO-MULTIPLE.md — Verify cross-core operation](https://github.com/pryv/open-pryv.io/blob/master/SINGLE-TO-MULTIPLE.md#6-verify-cross-core-operation). The essentials:

```bash
# Both cores listed, both available
curl -s https://core-a.mc.example.com/system/admin/cores -H 'Authorization: <admin-key>'
# → { cores: [
#       { id: "core-a", available: true, userCount: N },
#       { id: "core-b", available: true, userCount: 0 }
#   ]}

# Register a user on core-b: `hosting` names core-b's hosting (the --hosting of new-core)
curl -s https://core-b.mc.example.com/users -X POST \
  -H 'Content-Type: application/json' \
  -d '{"appId":"test","username":"newuser","password":"pass","email":"new@test.com","invitationtoken":"enjoy","languageCode":"en","hosting":"us-east-1"}'

# Discover from core-a — should return core-b's URL
curl -s 'https://core-a.mc.example.com/reg/cores?username=newuser'
# → { core: { url: "https://core-b.mc.example.com" } }
```

Then run the [platform validation checklist](/customer-resources/platform-validation/) and the [healthchecks](/customer-resources/healthchecks/) — once against each core.

A registration without `hosting` goes to the available core with the fewest accounts, whichever core received it (here core-b). When your cores belong to different hostings (`core:hosting`, for instance one per jurisdiction), a registration that names a `hosting` is created on a core of that hosting; from open-pryv.io 2.0.0-rc.90, a hosting no available core serves is refused with `400 invalid-parameters-format` (`data.reason`: `hosting-unknown` or `hosting-unavailable`) instead of being created on the core that received it. A core without `core:hosting` is in the hosting `default`. See [Create user](/reference-system/#create-user) and [Get hostings](/reference-system/#get-hostings).

**Right after a join, on a DNSless platform** (from open-pryv.io 2.0.0-rc.108): a core that has not read the new core's row yet (the rows are re-read every 30 s, and on a miss) answers 503 rather than a wrong URL. A registration for the new core's hosting answers `503 cross-core-registration-failed` and is not created, `/reg/cores` (by username or email) and the external-id core lookup answer `503 api-unavailable`, and `/reg/hostings` lists a hosting none of whose cores has a known URL as `available: false`: retry. `/system/admin/cores` lists the new core with its URL at once. Up to 2.0.0-rc.107, for up to 30 s after a join, the other cores answered their own URL for the new core: a registration asked for its hosting was created for good on the core that received it, and `/reg/cores` pointed at the wrong core. Platforms with `dns.domain` derive `https://<id>.<domain>` and are not affected.


## Cluster security at a glance

- **Raft channel uses mTLS.** Bootstrap-issued cores ship with TLS material wired into `bootstrap-config.yml`. Both ends of every Raft connection verify the peer's cert against the cluster CA: a stranger on the network cannot join or impersonate a peer.
- **The cluster CA private key lives only on the issuing core**, in `/etc/pryv/ca/ca.key` (mode 0600). Only this host can issue new node certs. Back up this directory off-host, with `node-certs.json` and the token store beside `cluster.tokens.path`. Keep one CA holder at a time: a copy of the CA directory on a second core makes it a holder too, with a ledger of its own that does not know the removals done on the first.
- **Join tokens are single-use.** From open-pryv.io 2.0.0-rc.114 a token serves one join request (the same request is answered again for 10 minutes, 4 answers in all, so a joining core can retry a lost answer); any other request with it returns 401. Default TTL 24 h. The token never travels: it keys a MAC on the request and the encryption of the answer. The names in the node certificate are fixed when the token is issued, never taken from the request. (The ack token of a bundle of the earlier form verifies once at the ack endpoint.)
- **Bundles are AES-256-GCM encrypted** with a scrypt-derived key. Tampering breaks GCM auth at decrypt time. From 2.0.0-rc.114 a bundle (version 8) is a request ticket, not a credential: no platform secret, no node key. Once its token is used, revoked or expired it is worth nothing. A joined core holds every platform secret: a core that leaves untrusted still means rotating them (see "If a bundle may have been exposed" in [SINGLE-TO-MULTIPLE.md](https://github.com/pryv/open-pryv.io/blob/master/SINGLE-TO-MULTIPLE.md#if-a-bundle-may-have-been-exposed)).
- **Short-lived node certificates, no revocation list.** rqlite has no certificate revocation list: a node certificate stays valid until it expires or the cluster CA changes. From 2.0.0-rc.114 they live `cluster.ca.nodeCertDays` (30 days by default) and each core renews its own; `remove-core` stops a core's renewals. A certificate issued by an earlier release stays valid for its year unless the CA changes. Restrict the Raft port to the known peer IPs in your firewall.
- **The Raft port (default 4002) does not need to be VPN-protected** between cores by default — `verifyClient: true` rejects plain TCP.
- **Credentials on the rqlite HTTP API.** With `storages.engines.rqlite.auth.password` set (the same on every core), the core sends HTTP basic credentials on every call to its platform database and starts the embedded `rqlited` with an authentication file: a request without them gets `401`, and a node without them cannot join. Without it the HTTP API (port 4001, on loopback) takes calls from whoever reaches its port, another local user or a request a server-side bug aims at it.
- **Signed core-to-core calls.** The calls one core makes to another authenticate with the admin key by default (`cluster.peerAuth: adminKey`). With `cluster.peerKey` (the same random key on every core) and `cluster.peerAuth: signed`, they carry a signature instead and the admin key no longer travels; `signed-only` also refuses the admin key on those routes.

Installs created by `bin/init.js` have both; a platform created earlier turns them on with rolling restarts as described in [INSTALL.md, "Turning on the cluster credentials"](https://github.com/pryv/open-pryv.io/blob/master/INSTALL.md#turning-on-the-cluster-credentials-existing-platforms).

### Cluster credentials warnings

From open-pryv.io 2.0.0-rc.113 a core says when either is off. Nothing is refused:

- **An rqlite HTTP API without credentials:** a core whose platform database is rqlite (embedded or an external `rqlited`) and whose `storages.engines.rqlite.auth.password` is not set is warned at boot and by `node bin/check-config.js`: `storages.engines.rqlite.auth.password is not set: the HTTP API of the platform database (rqlite) takes calls without credentials ...`. Single cores included.
- **Core-to-core calls with the admin key:** a node of a multi-core platform still on `cluster.peerAuth: adminKey` (the default) is warned by `node bin/check-config.js` too, as the boot already did: `core-to-core calls authenticate with the admin key (cluster.peerAuth: adminKey, the default): set cluster.peerKey and cluster.peerAuth on every core ...`. A single core makes no core-to-core calls and gets no such warning.
- **The setup check `cluster-credentials`** ([`GET /system/setup/checks`](/reference-admin/#setup), also read by the [built-in setup page](/customer-resources/administrators/#the-built-in-setup-page)) is `warn` with either gap, `ok` when the rqlite credentials are set and the calls are signed (or the core is a single core), and not listed otherwise (with the PostgreSQL platform engine, for example).

See [INSTALL.md — Cluster security](https://github.com/pryv/open-pryv.io/blob/master/INSTALL.md#cluster-security) for the full operator-level reference.


## Node certificates: lifetime, renewal and reissue

From open-pryv.io 2.0.0-rc.114. Each core's Raft identity is a node certificate from the cluster CA for a key generated on that core (`CN=<core id>`, the names fixed when its join token was issued). The files are `ca.crt`, `node.crt` and `node.key` in `/etc/pryv/tls/` (`storages.engines.rqlite.tls`), with `renewals.json`, the record of this core's key and of its certificates.

- **Lifetime.** `cluster.ca.nodeCertDays` on the CA holder: 30 days by default (365 up to 2.0.0-rc.113), a whole number from 1 to 3650. A new value applies to the certificates signed once the CA holder restarted with it; each core moves to it at its next renewal.
- **Renewal, by each core.** The master checks its core's certificate 15 to 30 seconds after its start and then every 12 hours, and renews it once a third of its lifetime has passed (10 days by default), with a **new key** generated on the core. A core whose key was not generated on it (every core joined before 2.0.0-rc.114: its key came from the CA holder) renews at its first start on this release. The CA holder signs its own renewal locally; any other core sends [`POST /system/admin/cores/cert`](/reference-admin/#renew-a-node-certificate) to the CA holder, signed with its current node key (proof of possession: no admin key, no token). It tries `cluster.ca.url` (written into `bootstrap-config.yml` at a join by certificate request), then each core whose core-info row is marked `caHolder`, so cores joined earlier need no configuration step.
- **No restart.** The renewed key and certificate are written new and renamed in place; rqlited loads them at its next TLS handshake. The core then reads back the certificate served on its Raft port and logs an error naming a restart if rqlited still serves the earlier one. Never copy renewed files in place with their earlier modification time (`cp -p`, `rsync -t`, an archive): rqlited reloads only files newer than the ones it holds. Only a core whose `storages.engines.rqlite.tls` names `ca.crt`, `node.crt` and `node.key` of one directory (what `--bootstrap` and `init-ca-holder` write) renews; another layout is left to you (said at boot).
- **What you see.** One `[node-cert]` log line per attempt; a warning once a third of the lifetime is left (a refused renewal, or no CA holder known, at once); an error each day under 7 days. `node bin/check-config.js` says the same, and reports an expired certificate, or a key that is not the certificate's, as a problem. [`GET /system/admin/cores`](/reference-admin/#list-cores) lists each core's `nodeCertNotAfter` and marks the CA holder `caHolder: true`. In the CA holder's log, `node-cert-fork` (a second key asked for one certificate: two hosts hold the same node key) and `node-cert-superseded` (a certificate of a line a later join or reissue replaced) are errors to investigate.
- **The CA holder is the single point for renewals.** Down longer than two thirds of the lifetime (20 days by default), the other cores' certificates start to expire: their rqlited can no longer reach the others (user data is untouched). To move the CA, restore the backup of its directory, with `node-certs.json` and the token store, on another core, then change or remove `cluster.ca.url` on the cores joined through the former one. Keep one CA holder at a time.
- **An expired certificate, or a renewal refused: `reissue-cert` / `request-cert`**, no new bundle. On the CA holder:

  ```bash
  node bin/bootstrap.js reissue-cert core-b
  ```

  writes `reissue-core-b.json` (mode 0600, `--out <file>` to choose), a one-hour token in clear: alone, it obtains `core-b`'s node certificate until it is used or expires, so move it on a private channel (`revoke-token core-b` cancels it). On `core-b`, as the server's user:

  ```bash
  node bin/bootstrap.js request-cert --token-file reissue-core-b.json
  ```

  (add `--trust-system-ca` when the CA holder's API has a public certificate) generates a new key, receives a certificate only (no platform secret) through the join route, installs it and deletes the file. The certificates issued to `core-b` before it are never renewed again. Refused for a core without a core-info row or removed from the cluster.
- **The CA certificate is not reloaded.** rqlited reads `ca.crt` once, at its start: a new cluster CA takes effect on a core only when it restarts, so a CA rotation ends with a restart of every core.

See [SINGLE-TO-MULTIPLE.md, "Node certificates: lifetime, renewal and reissue"](https://github.com/pryv/open-pryv.io/blob/master/SINGLE-TO-MULTIPLE.md#node-certificates-lifetime-renewal-and-reissue).


## Upgrading a multi-core platform to 2.0.0-rc.114

**BREAKING for multi-core platforms.** `new-core` writes bundles of version 8 only, which a core of an earlier release refuses: a new core runs 2.0.0-rc.114 or later. The order matters:

1. **Upgrade the CA holder first**, then the other cores one at a time. A core of this release asks the CA holder for its renewals: until the CA holder runs this release, those requests get `404` and are retried at the next run (a warning only once inside the warning window); the one-year certificates stay valid meanwhile.
2. **On the CA holder, before the other cores are upgraded, give the CA directory to the server's user.** Its server now signs every node certificate (the joins and the renewals, its own included). An earlier release's `bin/bootstrap.js` run as root left the directory to root (mode 0700), and the Docker image does not hand `/etc/pryv/ca` over at start. As root on that host, with the default `cluster.ca.path`, in the Docker image (the server's user is `node`):

   ```bash
   docker exec <container> chown -R node:node /etc/pryv/ca
   ```

   On a native install, `chown -R` the directory to the user and group the server runs as. Check it with `node bin/check-config.js` on that core: it reports `cluster.ca.path: ... cannot read the cluster CA` as a problem while the server's user cannot read it, and the CA holder logs the same line as a `[node-cert]` error at each start. Until then the CA holder signs nothing: the other cores' renewals get `503 ca-unavailable` or find no CA holder, a joining core gets `503 ca-unavailable`, and no core replaces its one-year certificate.
3. **`openssl` on every core**: each one creates its own keys and certificate requests with it (the Docker image ships it).
4. **Each core joined by an earlier release replaces its key and certificate** at its first start on this release; the new certificate lives `cluster.ca.nodeCertDays`. Check [`GET /system/admin/cores`](/reference-admin/#list-cores): every `nodeCertNotAfter` within that lifetime. The one-year certificates issued before stay valid until their end: to close that window sooner, rotate the cluster CA once every core has renewed.
5. **Back up `node-certs.json` and the token store** (the directory of `cluster.tokens.path`) with the CA directory from now on.

A CA rotation needs a restart of every core (rqlited reads the CA certificate file only at its start). See [SINGLE-TO-MULTIPLE.md, "Upgrading a multi-core platform to this release"](https://github.com/pryv/open-pryv.io/blob/master/SINGLE-TO-MULTIPLE.md#upgrading-a-multi-core-platform-to-this-release).


## Operations: managing in-flight bundles

```bash
# List active (un-consumed, un-expired) tokens
node bin/bootstrap.js list-tokens
# coreId           expiresAt                  issuedAt
# core-c           2026-04-18T08:42:00.000Z   2026-04-17T08:42:00.000Z

# Operator changes their mind: revoke a token AND undo the pre-registration
node bin/bootstrap.js revoke-token core-c --ip 5.6.7.8
# Revoked 1 unused token(s) for core-c.
# Cleaned up DNS/PlatformDB: coreInfoDeleted=true, perCoreDeleted=true, lscIpsAfter=[1.2.3.4]
#
# Back-out complete: the revoked bundle carried no platform secret and no node key, and its join
# token is revoked: it is worth nothing now (delete it anyway).
```

If `--ip` is omitted, only the token is revoked; the DNS / PlatformDB pre-registration stays. Pass `--ip <ip>` to fully unwind the issuance: `new-core` can then issue again for that id without `--replace`. Before open-pryv.io 2.0.0-rc.101 the core's pre-registration row stayed (although the output said `coreInfoDeleted=true`), so `new-core` kept refusing the id without `--replace`. From the same release, `new-core --replace` with another `--ip` removes the previous IP from `lsc.<domain>` unless another core has it; the join tokens `--replace` revokes are not given back when issuing fails.

**What revoking undoes** (from open-pryv.io 2.0.0-rc.114 the output says which case applies; it reads "Revoked N unused token(s)", up to 2.0.0-rc.113 "Revoked N active token(s)"):

- A version 8 bundle whose token was not used: revoking is the whole back-out. The bundle carries nothing else of value.
- A token of that core id already used: revoking does not undo the join. The core that used it holds a node certificate and the platform secrets: take it out with `remove-core` (below), and if its host is not under your control, rotate the platform secrets.
- A bundle of the earlier form (version 7 or below): revoking stops its ack, so `--bootstrap` with it fails and installs nothing, but the admin key, the other platform secrets and the node certificate inside it stay valid. If it was only ever on hosts you trust and was deleted, revoking is enough; otherwise rotate the platform secrets.

### Removing a core (`remove-core`)

From open-pryv.io 2.0.0-rc.114. When the host of `core-c` is under your control, stop that core first: a removed rqlited that keeps running stays outside the cluster but holds a valid certificate. Then, on the CA holder, as the server's user, for a core that joined or not:

```bash
node bin/bootstrap.js remove-core core-c
```

Each step is reported, in this order:

1. the node certificate ledger denies `core-c`: no renewal, no reissue, no join request answered again;
2. its unused join tokens are revoked and its used ones closed;
3. its Raft node is removed through this core's rqlite, which passes the removal to the leader when this core is a follower. When that cannot be done (rqlite or the leader not reachable, a refusal), the other steps are done all the same, the output names the leader and the removal to ask of its rqlite, and the command exits with status 2: run it again (it is idempotent);
4. its core-info row, its DNS name and its IP in `lsc` (unless another core's row has that IP) are removed, only for a core the platform knows.

The removal is recorded in the platform trail (`admin.cli.cores.removed`, with the core id and what each step did; never a token nor an address); nothing is done when this process cannot write the trail, and exit status 3 means every step is done but the record could not be written. It is refused for the CA holder itself, for a name the DNS answers itself (`lsc`, `reg`, `access`, `mfa`), and for a core to which accounts are still assigned unless `--force` (their routing rows and unique fields stay, and a later `new-core` for that id then needs `--keep-accounts`). `--ip <ip>` takes another IP out of `lsc`. The core's per-core configuration rows stay: `node bin/platform-config.js core prune core-c`.

What `remove-core` does not undo (its output says so):

- the removed host received the platform secrets, the admin key among them: unless it is wiped under your control, rotate them;
- its node certificate stays valid until its end (at most `cluster.ca.nodeCertDays`, up to a year for a certificate issued by an earlier release): stop the core and close the Raft port to its address;
- the removal is known to this CA holder's ledger only: run it too on any other core that holds the CA (the output names them).

A later `new-core` for the same id adds the core again: its first join, with a token minted after the removal, lifts the removal (logged, and recorded with the join as `liftedRemovalAt`).

See [SINGLE-TO-MULTIPLE.md, "Removing a core"](https://github.com/pryv/open-pryv.io/blob/master/SINGLE-TO-MULTIPLE.md#removing-a-core-remove-core).


## Nginx / reverse-proxy notes

Each core still needs the same two upstreams as before — API on 3000 and HFS on 4000 — see [INSTALL — Running behind nginx](https://github.com/pryv/open-pryv.io/blob/master/INSTALL.md#running--behind-nginx). Extra items to remember in multi-core:

1. **HFS Host header** — keep `proxy_set_header Host 127.0.0.1:4000;` for the HFS locations.
2. **Socket.IO** — WebSocket-only upgrade handling for `/socket.io/`. In cluster mode the core refuses HTTP long-polling.
3. **Upload size** — `client_max_body_size` matches `uploads.maxSizeMb`.
4. **Raft port (4002)** — not through nginx; a straight TCP path between cores. With mTLS enabled, opening it on the public network is acceptable.


## Rollback

If something goes wrong, you can revert to single-core without losing data:

1. Stop the second core.
2. On the first core (the CA holder), from open-pryv.io 2.0.0-rc.114, run `node bin/bootstrap.js remove-core <id>` for each removed core: it removes its Raft node, its rows and DNS entries, and stops its certificate renewals. It does not invalidate the secrets and the node certificate the removed cores received: if those hosts are not decommissioned under your control, rotate the platform secrets. (Up to 2.0.0-rc.113: `node bin/bootstrap.js revoke-token <id> --ip <ip>`, which cleans up DNS + PlatformDB.)
3. Put the first core's config back to `dnsLess.isActive: true` with its previous `dnsLess.publicUrl`, and remove `core.id` / `dns.domain`.
4. Restart: the embedded rqlited runs as a standalone node again with the same platform data.

**No data migration in either direction**: rqlite is authoritative throughout and base storage was never shared, so user data stays where it already is.

### Rolling back to a release before 2.0.0-rc.114

An earlier release reads the token store, runs on the node certificates in place and accepts no bundle of version 8, but renews no certificate: each core's certificate ends at most `cluster.ca.nodeCertDays` (30 days by default) after its last renewal, and a core whose certificate expired can no longer reach the others. Before rolling back for longer than that:

1. On the CA holder, set `cluster.ca.nodeCertDays: 365` and restart it.
2. Give every core a one-year certificate, the CA holder included (with its own core id): `reissue-cert <coreId>` on the CA holder, then `request-cert --token-file <file>` on that core (its own renewal would only come once a third of its current certificate has passed, up to 10 days).
3. Roll back, the CA holder last. Join no core meanwhile (an earlier release refuses the bundles `new-core` of this release writes).

Upgrading again later: the node certificate ledger (`node-certs.json`) is still there, untouched by the earlier release; a core whose certificate the earlier release issued replaces it at its first start, as at the first upgrade.

If you were running on Pryv.io v1 and still need the legacy procedure, it is archived as the [v1 register migration reference](/customer-resources/register-migration/). None of the v1 steps apply to a v2 install.


## Appendix — manual bootstrap (no CLI)

The `bin/bootstrap.js` CLI is the recommended path for every multi-core install. The manual flow is preserved for two cases:

- **Offline-style installs** where the new core can never reach the existing core to ack (air-gapped tenant, maintenance window where the existing core is intentionally unavailable, etc.).
- **Operators who want full control** over each step (e.g. integrating an existing internal PKI in place of the self-signed cluster CA).

Upstream documents the five manual steps in [SINGLE-TO-MULTIPLE.md — Appendix — manual bootstrap (no CLI)](https://github.com/pryv/open-pryv.io/blob/master/SINGLE-TO-MULTIPLE.md#appendix--manual-bootstrap-no-cli):

1. Generate a cluster CA (or supply your own).
2. Issue a node cert for the new core.
3. Pre-register the new core in PlatformDB (`bin/dns-records.js` for DNS, plus the cores table).
4. Hand-write `override-config.yml` on the new core, copying platform secrets from the existing core (`auth.keyRoot` included when it is set: a core with another key root refuses to start), but **not** `core.secretsKey` (from 2.0.0-rc.109): generate a new one for each core (`openssl rand -base64 48`).
5. Start the new core; `Platform.registerSelf()` writes its entry as `available:true`.

The CLI path collapses these into two operator commands and removes the race in step 3 plus the secret-copying mistake in step 4. **Use the CLI unless you specifically can't.**
