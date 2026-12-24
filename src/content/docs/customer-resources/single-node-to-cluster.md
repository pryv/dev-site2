---
title: 'Pryv.io — single-core to multi-core upgrade'
description: How to upgrade a single-core Pryv.io deployment to multi-core with a config-only change, issuing bootstrap bundles so new cores join the cluster over TLS.
---


This guide describes how to upgrade a running single-core Pryv.io deployment to a multi-core setup, where several cores share the same platform and split users among themselves.

> **Since v2 (2026)** there is **no data migration involved**. The platform DB (rqlite) is already in place on the single-core install — going multi-core is a **config-only** change plus issuing a sealed bundle for each new core. No separate register, DNS or static-web machines to provision, and no user data to copy. Users that already existed on the single core stay on that core; new registrations are distributed across all available cores.
>
> **Since v2.0.0** the procedure is driven by the `bin/bootstrap.js` CLI on the existing core: one command per new core produces a passphrase-encrypted bundle, the new core boots in `--bootstrap` mode and joins the cluster over mutually-authenticated TLS automatically. The previous edit-override-YAML-by-hand workflow is preserved as an Appendix for offline-style installs.
>
> This page is the platform-operator narrative around the upstream [SINGLE-TO-MULTIPLE.md](https://github.com/pryv/open-pryv.io/blob/master/SINGLE-TO-MULTIPLE.md), which contains the exact config snippets and verification commands.

## Prerequisites

- A running single-core Pryv.io v2 install with real users and data.
- DNS control for the target shared domain (you need to publish wildcard A records and an `lsc.{domain}` A record; or, for DNSless multi-core, where each core has its own `core.url` and no `dns.domain`, an A record per core URL at your provider and no `lsc.{domain}` record).
- DNSless multi-core only: the existing core's `core.ip`, reachable on its Raft port (4002 by default) from every new core, since the new core joins the platform's cluster through it (see [How a DNSless core joins the Raft cluster](#how-a-dnsless-core-joins-the-raft-cluster)).
- At least one more machine or Dokku app for the second core.
- A base-storage database (PostgreSQL by default, or SQLite) for the second core — separate from the first core's.
- The wildcard (or per-core) SSL certificate covering the new domain.
- `openssl` available on the existing core (used by the bootstrap CLI to mint the cluster CA on first run — already a system dep on any Pryv.io host).
- A synchronized clock on every host (chronyd / ntpd): the join is refused when the new core's clock differs from the existing core's by more than 30 s.


## Outcome at a glance

|                     | Before                         | After                                                                 |
| ------------------- | ------------------------------ | --------------------------------------------------------------------- |
| Cores               | 1 (single node)                | 2+ (one existing + one or more new)                                   |
| Platform DB         | rqlite (single, embedded)      | rqlite (clustered, embedded on every core, joined via DNS discovery, or DNSless through the issuing core's Raft address) |
| Base storage        | 1 (PostgreSQL or SQLite)       | 1 per core — cores never share the base DB                            |
| User routing        | All users on one instance      | Each core hosts a subset; discovery via `/reg/cores?username=`        |
| Public URL          | `https://api.example.com` (dnsLess) or single domain | `{username}.mc.example.com` or per-core URLs (DNSless)  |
| Raft channel        | local only (loopback)          | mutually-authenticated TLS between cores                              |
| Adding a core       | n/a                            | one CLI invocation issues a sealed bundle                             |


## How adding a core works

The existing core (call it `core-a`) keeps a self-signed **cluster CA** in `/etc/pryv/ca/` and a token store in `/var/lib/pryv/bootstrap-tokens.json`. To add a new core (`core-b`):

1. On `core-a`, run `bin/bootstrap.js new-core --id core-b --ip <ip>`. This:
   - generates the cluster CA on first run (one time only — back up `/etc/pryv/ca/`),
   - issues a node cert + key signed by the CA, scoped to `core-b`,
   - mints a one-time join token (24 h TTL by default),
   - pre-registers `core-b` in PlatformDB as `available:false` and publishes its DNS records,
   - bundles everything — identity, platform secrets, TLS material, ack URL, token — into a passphrase-encrypted file.
2. Transfer the bundle file and the passphrase to `core-b` over **separate** secure channels.
3. On `core-b`, run `bin/master.js --bootstrap <bundle> --bootstrap-passphrase-file <pass>`. This:
   - decrypts and validates the bundle,
   - writes `bootstrap-config.yml` in its configuration directory and the TLS files to disk (your own `override-config.yml` is never written),
   - POSTs an ack to `core-a` (TLS pinned to the bundled CA),
   - on success, deletes the bundle file (the join token is one-shot),
   - chains into normal startup — joining the rqlite cluster over mTLS.

Once the ack lands, `core-a` flips `core-b` to `available:true` in PlatformDB. Both cores now serve the cluster.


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

Restart `bin/master.js`. The core identifies itself as `core-a` and is reachable at `https://core-a.mc.example.com/`. The embedded rqlited continues as a single-node cluster — until the first new core joins.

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

On `core-a` (the existing core, which holds the cluster CA):

```bash
node bin/bootstrap.js new-core \
    --id core-b \
    --ip 1.2.3.4 \
    --hosting us-east-1 \
    --out /tmp/core-b.bundle.age
```

The CLI prints something like:

```
[ca] new cluster CA generated at /etc/pryv/ca
[ca] BACK UP THIS DIRECTORY — losing it means you cannot add cores later.

Bundle written:
  file       : /tmp/core-b.bundle.age
  passphrase : AbCd-EfGh-IjKl-MnOp
  expires    : 2026-04-18T08:42:00.000Z
  ack URL    : https://core-a.mc.example.com/system/admin/cores/ack
```

> **Back up `/etc/pryv/ca/` immediately** after the first run. The CA private key never leaves this host. If you lose it, you cannot add or rotate cores without standing up a new cluster.

The CLI:
- generated the cluster CA (only on the very first invocation),
- pre-registered `core-b` in PlatformDB as `available:false`,
- appended `1.2.3.4` to the `lsc.mc.example.com` DNS record,
- added a `core-b.mc.example.com` A record,
- minted a one-time, 24 h-TTL join token.

For DNSless multi-core, add `--url https://api2.example.com` so the explicit URL is included in the bundle. From open-pryv.io 2.0.0-rc.108 the bundle of a core without `dns.domain` also carries that core's Raft address (`core.ip:<raft port>`), which the new core joins the cluster through; `new-core` refuses, before writing anything, when the issuing core has no `core.ip`.

From open-pryv.io 2.0.0-rc.108 bundles are version 6: they carry the [key root](/customer-resources/administrators/#the-key-root-and-rotating-the-admin-key) `auth.keyRoot` when the issuing core has one, and a joining core on an earlier release refuses them: upgrade the joiner first. The bundle then carries every key the stored tokens, TOTP secrets and erasure ledger are derived from: when it may have been exposed, see "If a bundle may have been exposed" in [SINGLE-TO-MULTIPLE.md](https://github.com/pryv/open-pryv.io/blob/master/SINGLE-TO-MULTIPLE.md#if-a-bundle-may-have-been-exposed).

From open-pryv.io 2.0.0-rc.103, `bin/bootstrap.js` refuses (exit code 1) a flag the command does not take, a value flag without its value, and a stray argument; before, a flag such as `--force` placed before the core id took it as its value.


## Step 4 — Transfer bundle + passphrase to the new core

Send the bundle file and the passphrase **on different channels**:

- file via `scp` / `rsync` / managed file transfer,
- passphrase via password manager / Signal / sealed envelope.

The bundle is encrypted with AES-256-GCM keyed off the passphrase via scrypt, but the passphrase is the only thing standing between an attacker who steals the file and full cluster admin access. Don't put both in the same email.

From 2.0.0-rc.110 the bundle also carries the keys pinned with [`bin/keys.js pin`](/customer-resources/administrators/#the-key-root-and-rotating-the-admin-key) and `auth.keyRootPrevious`, when the issuing core has them: the TOTP key `services.mfa.methods.totp.secretsKey`, and the transfer-identity key `account.autoDeletion.transfer.identitySecretsKey`. Such a bundle is version 7, which a joining core of an earlier release refuses: upgrade the joiner first. Without them the bundle stays version 6.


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

If the existing core's API is fronted by a public (Let's Encrypt) certificate, the normal internet-facing case, add `--bootstrap-ack-trust-system-ca`: the ack is then verified against the system CA store instead of the pinned cluster CA, and the one-shot join token remains the authenticator.

**Clock check.** Before the ack, the new core reads the existing core's time (`meta.serverTime` of its API root, else the HTTP `Date` header) and refuses the join when the two clocks differ by more than 30 s: the master exits 1, the join token is not used and the bundle file is kept, so fix the clock and run the same command again. `--bootstrap-clock-skew-seconds <n>` changes the threshold (`0` disables the check).

The master process:
- decrypts and validates the bundle,
- writes `bootstrap-config.yml` to its configuration directory and `/etc/pryv/tls/{ca,node}.{crt,key}` (mode 0600 for the key); the server reads that file just below your own `override-config.yml`, which it never writes and which keeps winning (the join is refused while `override-config.yml` sets a key the bundle provides, unless `--bootstrap-force`),
- checks its clock against the existing core's and refuses the join on more than 30 s of skew,
- POSTs an ack to the URL embedded in the bundle, with TLS pinned to the bundled CA (or, with `--bootstrap-ack-trust-system-ca`, verified against the system CA store),
- on success, deletes the bundle file (the token is single-use; replay attempts get a 401 from the ack endpoint),
- continues into normal startup — `rqlited` joins the cluster over mTLS.

The ack response includes a snapshot of the cluster's cores so you can sanity-check what you've joined before the master proceeds with normal startup.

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

1. **Bootstrap ack fails TLS verification.** The ack POST uses HTTPS with the cluster CA pinned. If the existing core is serving a public CA (Let's Encrypt) cert for its `dns.domain` instead of a cluster-CA-signed cert, the new core will refuse to connect. Pass `--bootstrap-ack-trust-system-ca` to verify the ack against the system CA store (see Step 5). Without it, the other way around this is to run the existing core on **plain HTTP** during the bootstrap window: set `core.url: http://<existing-core-ip>` and `http.port: 80`, remove `http.ssl`, restart, issue the bundle (its `ackUrl` is now `http://…`), run `--bootstrap` on the new core, then revert to 443/HTTPS and restart.
2. **`rqlited` can't start because `lsc.{domain}` is NXDOMAIN.** Master spawns `rqlited` with `-disco-mode dns -disco-config {"name":"lsc.<dns.domain>",...}`. On a zone that is not yet delegated at the registrar, that lookup fails and rqlite never bootstraps — the master times out after 30 s with "rqlited did not become ready". Add an `/etc/hosts` entry on each core pointing `lsc.<domain>` at the first core's IP. It can be removed as soon as the NS change has propagated and `dig lsc.<domain>` resolves publicly.
3. **`bootstrap-tokens.json` permission trap.** `bin/bootstrap.js new-core` must run as the same user that runs `bin/master.js`, **not** as root. The default token store is `/var/lib/pryv/bootstrap-tokens.json` and the default CA dir is `/etc/pryv/ca`. If you ran bootstrap with `sudo` on a first-time install, chown those paths to the master's user (`chown -R pryv: /var/lib/pryv /etc/pryv`) — otherwise the ack endpoint returns HTTP 500 with `EACCES` when it tries to consume the token. (Alternatively, override `cluster.ca.path` and `cluster.tokens.path` to locations under the master's home directory.)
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
- **The cluster CA private key lives only on the issuing core**, in `/etc/pryv/ca/ca.key` (mode 0600). Only this host can issue new node certs. Back up this directory off-host.
- **Join tokens are one-shot.** A token verifies exactly once at the ack endpoint and is then burned; replays return 401. Default TTL 24 h.
- **Bundles are AES-256-GCM encrypted** with a scrypt-derived key. Tampering breaks GCM auth at decrypt time.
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


## Operations: managing in-flight bundles

```bash
# List active (un-consumed, un-expired) tokens
node bin/bootstrap.js list-tokens
# coreId           expiresAt                  issuedAt
# core-c           2026-04-18T08:42:00.000Z   2026-04-17T08:42:00.000Z

# Operator changes their mind — revoke a token AND undo the pre-registration
node bin/bootstrap.js revoke-token core-c --ip 5.6.7.8
# Revoked 1 active token(s) for core-c.
# Cleaned up DNS/PlatformDB: coreInfoDeleted=true, perCoreDeleted=true, lscIpsAfter=[1.2.3.4]
```

If `--ip` is omitted, only the token is revoked; the DNS / PlatformDB pre-registration stays. Pass `--ip <ip>` to fully unwind the issuance: `new-core` can then issue again for that id without `--replace`. Before open-pryv.io 2.0.0-rc.101 the core's pre-registration row stayed (although the output said `coreInfoDeleted=true`), so `new-core` kept refusing the id without `--replace`. From the same release, `new-core --replace` with another `--ip` removes the previous IP from `lsc.<domain>` unless another core has it; the join tokens `--replace` revokes are not given back when issuing fails.


## Nginx / reverse-proxy notes

Each core still needs the same two upstreams as before — API on 3000 and HFS on 4000 — see [INSTALL — Running behind nginx](https://github.com/pryv/open-pryv.io/blob/master/INSTALL.md#running--behind-nginx). Extra items to remember in multi-core:

1. **HFS Host header** — keep `proxy_set_header Host 127.0.0.1:4000;` for the HFS locations.
2. **Socket.IO** — WebSocket-only upgrade handling for `/socket.io/`. In cluster mode the core refuses HTTP long-polling.
3. **Upload size** — `client_max_body_size` matches `uploads.maxSizeMb`.
4. **Raft port (4002)** — not through nginx; a straight TCP path between cores. With mTLS enabled, opening it on the public network is acceptable.


## Rollback

If something goes wrong, you can revert to single-core without losing data:

1. Stop the second core.
2. On the first core, run `node bin/bootstrap.js revoke-token <id> --ip <ip>` for each removed core to clean up DNS + PlatformDB.
3. Put the first core's config back to `dnsLess.isActive: true` with its previous `dnsLess.publicUrl`, and remove `core.id` / `dns.domain`.
4. Restart — the embedded rqlited runs as a standalone node again with the same platform data.

**No data migration in either direction** — rqlite is authoritative throughout and base storage was never shared, so user data stays where it already is.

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
