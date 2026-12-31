---
title: 'Pryv.io SSL Certificate'
description: How to obtain and install the SSL certificate for a Pryv.io deployment, comparing built-in auto-renewal, reverse-proxy ACME and manual certbot strategies.
---


This document describes how to obtain and install the SSL certificate used by a Pryv.io deployment.

> **Since v2 (2026)** the core no longer ships its own `renew-ssl-certificate` helper. You provide the certificate from a source of your choice — [Let's Encrypt](https://letsencrypt.org/) / [certbot](https://certbot.eff.org/), your internal CA, a commercial CA, or your reverse-proxy's auto-renewal (Caddy, Traefik, `nginx-proxy-manager`, …) — and point the core at the resulting files.

Prerequisite: you have [obtained a domain name](/customer-resources/pryv.io-setup/#obtain-a-domain-name) and installed the core ([INSTALL](https://github.com/pryv/open-pryv.io/blob/master/INSTALL.md)).

## Which certificate do I need?

| Deployment                                 | Certificate                                                         |
| ------------------------------------------ | ------------------------------------------------------------------- |
| Single-core with `dnsLess.isActive: true`  | Plain cert for `your-domain.com` (one hostname)                     |
| Multi-core using embedded DNS              | **Wildcard** cert for `*.mc.example.com` (every user gets a subdomain) |
| Multi-core with DNSless overrides          | Per-core plain certs (one cert per `core.url`)                      |

A wildcard certificate requires the **DNS-01** ACME challenge.

> **Public-facing TLS vs cluster CA.** This page is about the **public-facing** SSL cert that clients (apps, browsers, SDKs) see when they hit `https://{username}.{domain}/`. In multi-core deployments, the `bin/bootstrap.js` CLI also creates a **separate, internal cluster CA** (`/etc/pryv/ca/`) used only for mutually-authenticated TLS on the rqlite Raft channel between cores. The two are independent: you still need a publicly-trusted cert for the API. The cluster CA is self-signed by design (it never sees the public internet) and is managed entirely by the bootstrap CLI and, from open-pryv.io 2.0.0-rc.114, by the cores themselves, which renew their 30-day node certificates through the CA holder. See [single-node to cluster, Cluster security at a glance](/customer-resources/single-node-to-cluster/#cluster-security-at-a-glance).


## Choose an issuance strategy

Three practical paths, in order of operational effort (lowest first):

| Strategy | When | Operator work |
|---|---|---|
| **A — built-in auto-renewal** | You want the simplest setup; the core can reach Let's Encrypt itself; there's no reverse proxy already handling ACME. | One-time config block, then nothing. |
| **B — reverse proxy handles ACME** | You already run Caddy / Traefik / nginx-proxy-manager / similar with built-in ACME. | Unchanged — keep doing that. |
| **C — manual certbot + file paths** | You need offline-style installs, custom CAs, or another bespoke issuance path. | Issue + copy on each renewal, or wire a certbot cron. |

Strategies A and B are mutually exclusive (you'd run two ACME clients racing for the same hostname). Strategy C works alongside either — it's what the core falls back to when `letsEncrypt.enabled: false`.


## Strategy A — built-in auto-renewal (recommended)

Opt-in via the `letsEncrypt` config block. The core runs the ACME flow itself, renews well before expiry, replicates the cert to every node in a multi-core deployment via PlatformDB, and hot-swaps the running HTTPS server's TLS context (`https.Server.setSecureContext`) so there's no restart.

Minimum config on a single-core host:

```yaml
http:
  ip: 0.0.0.0
  port: 443
  ssl:
    keyFile: var-pryv/tls/your-domain.com/privkey.pem
    certFile: var-pryv/tls/your-domain.com/fullchain.pem
dnsLess:
  isActive: true
  publicUrl: https://your-domain.com
letsEncrypt:
  enabled: true
  email: ops@your-domain.com
  atRestKey: '<base64 of 32 random bytes>'
  certRenewer: true
```

Generate the `atRestKey` once:

```bash
node -e "console.log(require('crypto').randomBytes(32).toString('base64'))"
```

From open-pryv.io 2.0.0-rc.99 a production core with Let's Encrypt on refuses to start with an `atRestKey` published for development or shorter than 16 characters; a key generated as above passes.

Multi-core: every core must have the **same** `atRestKey` in its override YAML; `certRenewer: true` is set on exactly **one** core — typically the cluster CA holder (the node that ran `bin/bootstrap.js new-core` for the others). The renewer does the ACME work; every other core polls PlatformDB and materialises the rotated cert to disk on its next tick. See [single-node to cluster](/customer-resources/single-node-to-cluster/) for the multi-core walkthrough.

**From the platform store** (from open-pryv.io 2.0.0-rc.103): `letsEncrypt.enabled`, `staging` (owner only), `email` and `renewBeforeDays` (7 to 60) can be held once for every core, through the portal, the API or `bin/platform-config.js`, and apply without a restart: the master starts, stops or rebuilds its orchestrator at its next check of the store. The files are a floor for `enabled`: a row `true` does not apply on a core without a usable `atRestKey`, and a row `false` does not apply on a core whose files say `true` (it keeps renewing). `atRestKey`, `certRenewer`, `tlsDir`, `onRotateScript` and `directoryUrl` stay in each core's files. The CA account is kept per ACME directory (staging and production each have their own), and a change of `email` updates the account's contact at the CA. See [Platform configuration, Let's Encrypt](/customer-resources/platform-configuration/#lets-encrypt).

Hostnames + challenge type are **derived from topology**:

| Topology config       | Hostnames covered     | ACME challenge |
| --------------------- | --------------------- | -------------- |
| `dnsLess.publicUrl`   | the host in that URL  | HTTP-01        |
| `core.url`            | the host in that URL  | HTTP-01        |
| `dns.domain`          | `*.{domain}` + apex   | DNS-01         |

There is intentionally no `letsEncrypt.hostnames` field — the two could drift. If none of the three are set, the core refuses to start the letsEncrypt block with a loud error; fix your topology config.

**DNS-01 with the embedded DNS server** (multi-core wildcard case) has been validated end-to-end against Let's Encrypt staging. The core publishes the `_acme-challenge` TXT record through rqlite → every core's embedded DNS server → LE's 5+ geo-distributed validators.

**Reverse-proxy reload hook** — optional. If you terminate TLS in nginx / Caddy / HAProxy instead of the core, point the core at those same cert paths and give it a script to nudge the proxy on rotation:

```yaml
letsEncrypt:
  enabled: true
  # ...
  onRotateScript: /etc/pryv/hooks/reload-nginx.sh
```

```bash
# /etc/pryv/hooks/reload-nginx.sh
#!/usr/bin/env bash
nginx -t && nginx -s reload
```

Env vars passed: `PRYV_CERT_HOSTNAME`, `PRYV_CERT_PATH`, `PRYV_CERT_KEYPATH`. Non-zero exit is logged and moved past — no retry, no rollback.

**Admin visibility:** [`GET /system/admin/certs`](/reference-admin/#list-certificates) (admin-key protected) returns hostname / issuedAt / expiresAt / daysUntilExpiry for every cert the cluster is managing. From the open-pryv.io release after 2.0.0-rc.115 it also returns `renewal`, the state of the last or current [forced renewal](/reference-admin/#force-certificate-renewal), the same on every core: `null` when none ever ran, else running, done (`ok: true`), failed (`error` holds a short reason, to show as text), interrupted by a shutdown of the core (`error: "interrupted"`: request it again), or stale (`error: "stale"`: no end was written within 20 minutes; the outcome is unknown, not failed, and may still come, so trust the certificate dates and the `certRenewer` core's log). A core of an earlier release has no `renewal` key.

### Rotating the at-rest key (`letsEncrypt.atRestKeyPrevious`)

`letsEncrypt.atRestKey` seals, in the platform store, the private key of each certificate (rows `tls-cert/<hostname>`) and the ACME account keys (row `tls-acme-account`). Up to open-pryv.io 2.0.0-rc.113 a new key left every core unable to read these rows, and renewals stopped. From 2.0.0-rc.114 the key changes without a gap:

1. Generate the new key as above.
2. On every core, set `letsEncrypt.atRestKeyPrevious` to the current value of `letsEncrypt.atRestKey`, and `letsEncrypt.atRestKey` to the new key, each copied as is. `atRestKeyPrevious` is a secret like `atRestKey` (base64 of 32 bytes, the same on every core, different from the key in effect): the boot and `node bin/check-config.js` refuse another value. Restart the cores one by one, **the `certRenewer` core last**. A core with both keys reads the rows under either; the `certRenewer` core rewrites every row still under the previous key under the new one at its start (one log line per row, never a value).
3. On the `certRenewer` core, check its start log for the rewrites, then run:

   ```bash
   node bin/certificates.js status
   ```

   It says under which key each row opens (the key in effect, the previous key, neither, unreadable; exit 2 for neither or unreadable) and when `letsEncrypt.atRestKeyPrevious` can be removed.
4. Remove `letsEncrypt.atRestKeyPrevious` from every core; restart when convenient.

Run `bin/certificates.js` on a core's shell as the server's OS user: `drop` and `retire` (below) are recorded in the platform trail and refused when the tool cannot write it, as when run as root. In the Docker image: `docker exec --user node <container> node bin/certificates.js <command>` ([Where to run the commands](/customer-resources/admin-recovery/#where-to-run-the-commands)).

Each core publishes the fingerprint of `atRestKeyPrevious` with the other shared secrets (`secretFingerprints` in [`GET /system/admin/cores`](/reference-admin/#list-cores)). A core joining during a rotation with a bundle of 2.0.0-rc.114 receives `atRestKeyPrevious` with the other platform secrets, when the core that answers its join has it set; a bundle of the earlier form does not carry it: add no core during the rotation, or set it by hand on the new core before its first start.

A row that opens under neither key is logged once, at the start of the core, as an error naming the row and the fix (set `atRestKeyPrevious` to the key it was sealed under, or remove the row), then a short reminder at most once an hour; it is no longer logged every minute as a decryption failure. Such a row still stops its certificate from being written to disk and renewed. Nothing is removed automatically.

**After an exposure of the at-rest key**, or when the former key is lost, never set the exposed key as `atRestKeyPrevious`. Removing the rows is not the whole response to an exposure: the former certificates stay valid until revoked (their private keys were readable with the key) and the former ACME account stays active at the CA. From the open-pryv.io release after 2.0.0-rc.114, `bin/certificates.js retire` deactivates the account and revokes the certificates. The order:

1. Copy the former certificate files aside (`fullchain.pem` and `privkey.pem` under `letsEncrypt.tlsDir`, one subfolder per hostname) into a folder only you read, for example `former-certs/`.
2. Deactivate the former ACME account, while the at-rest key in effect still opens its row. The first command lists the stored accounts (URL and ACME directory) and does nothing; the second deactivates the one named (repeat `--account <URL>` for each):

   ```bash
   node bin/certificates.js retire --account
   node bin/certificates.js retire --account <account URL> --yes
   ```

   A bare `--account` with `--yes` is refused, and so is a URL that is not stored, so that a later run cannot deactivate the account registered afterwards. The deactivation is for good: the CA then refuses every request signed with the account's key (RFC 8555, section 7.3.6). **Do not go on to step 3 until it reports `Deactivated` or `Already deactivated` for every account (exit code 0):** removing the rows deletes the only copy of the key, and a failed run (a CA timeout, exit code 1) can no longer be repeated after that. The cores keep serving their certificates; the renewer cannot issue with that account any more, which the next steps replace.
3. Set a new `atRestKey` alone on every core and restart them, then remove the rows so that the renewer issues afresh, with a new private key and a new ACME account:

   ```bash
   node bin/certificates.js drop --yes --account
   ```

   Without `--yes` it lists the rows and removes nothing; without `--account` the ACME account row is kept; `--hostname '<name>'` removes one certificate row, `--account-only` the account row alone (the certificate rows are kept and served). The removal is recorded in the platform trail (`admin.cli.certificates.delete`).
4. Force the issuance with [`POST /system/admin/certs/force-renew`](/reference-admin/#force-certificate-renewal) on the `certRenewer` core. From the open-pryv.io release after 2.0.0-rc.115 the call answers `202` at once, with the `startedAt` of the renewal, and the issuance goes on in the background (with DNS-01 it takes minutes). Follow it with [`GET /system/admin/certs`](/reference-admin/#list-certificates): wait until `renewal.startedAt` is that `startedAt` and `renewal.running` is `false`, then read `renewal.ok`; `certs` shows the new dates once the certificate is stored, and the `certRenewer` core logs `[acme] force-renew of <name> done: ...` or `... failed: ...`. Go on to step 5 only once the issuance is done. Up to 2.0.0-rc.115 the call answers once the certificate is issued.
5. Once **every core serves the new certificate**, revoke the former ones:

   ```bash
   node bin/certificates.js retire --certificates former-certs --yes
   ```

   Reason `keyCompromise`, each request signed with the certificate's own key, at the ACME directory in use. Run it on a core that serves the certificate. It refuses, and does nothing, when a certificate of the folder is the one now stored for its hostname, one this core serves (under `letsEncrypt.tlsDir` or from `http.ssl.certFile`), one for which this core has no served file, or one whose hostname has no new certificate yet (a core serves the certificate of one hostname: when the folder holds certificates of several hostnames served by different cores, split it and run the tool on each core with the folders of the hostname it serves): revoking those would make clients that check revocation refuse the platform, with no way back if the new issuance fails. Run again, it reports what is already revoked. Both acts are recorded in the platform trail (`admin.cli.certificates.deactivate`, `admin.cli.certificates.revoke`).

`node bin/certificates.js status` prints the URL of each stored ACME account and the fingerprint of each at-rest key. From the same release the fingerprint of `atRestKey` and `atRestKeyPrevious` (here and in `secretFingerprints`) is computed on the decoded key, so two spellings of one key (base64, base64url) show the same value; during the upgrade, a core of an earlier release shows another value for the same key.

**Pinning issuance to the platform's account.** A CAA record with the `accounturi` parameter (RFC 8657), for example `issue` and `issuewild` set to `letsencrypt.org; accounturi=<the account URL status prints>` at the bare domain, lets only that ACME account obtain certificates for the platform's names. When the account changes (after an exposure, or `drop --account`), the first issuance with the new account fails on the pin, but registers the account: read its URL with `status`, add records for it beside the former ones, force the issuance again, then remove the former account's records.

The full procedure: [SINGLE-TO-MULTIPLE.md, "Rotating `letsEncrypt.atRestKey`"](https://github.com/pryv/open-pryv.io/blob/master/SINGLE-TO-MULTIPLE.md#rotating-letsencryptatrestkey).


## Strategy B — reverse proxy handles ACME

Terminate TLS in your proxy (Caddy has native ACME; Traefik / nginx-proxy-manager offer plugins) and forward plain HTTP to the core on port 3000 (API) and port 4000 (HFS). Sample nginx block: [INSTALL — Running behind nginx](https://github.com/pryv/open-pryv.io/blob/master/INSTALL.md#running--behind-nginx). Leave `letsEncrypt.enabled: false` on the core. The proxy handles everything; the core doesn't even see a certificate.


## Strategy C — manual certbot + file paths

Only needed for offline-style installs, custom CAs, or other bespoke issuance paths. Install certbot from [the project instructions](https://certbot.eff.org/instructions).

### HTTP-01 challenge (single-core, public host)

The core (or your reverse proxy) must serve `/.well-known/acme-challenge/` on port 80 during the challenge. With certbot's standalone mode:

```bash
sudo certbot certonly --standalone -d your-domain.com
# → certs land in /etc/letsencrypt/live/your-domain.com/
```

Then point `http.ssl` at `/etc/letsencrypt/live/your-domain.com/fullchain.pem` and `privkey.pem`, or copy them into the path your reverse proxy expects.

### DNS-01 challenge (required for wildcards)

```bash
sudo certbot certonly --manual --preferred-challenges dns \
    -d "*.mc.example.com" -d "mc.example.com"
```

Certbot prompts you for a `_acme-challenge.mc.example.com` TXT record. Publish it in whichever DNS system answers for that domain (your registrar's zone, the core's embedded DNS if `dns.active: true`, an external provider, …) and wait for propagation:

```bash
dig TXT _acme-challenge.mc.example.com
```

When the right value comes back, continue the certbot prompt.

For a non-interactive pipeline, certbot has DNS plugins for common providers (Route 53, Cloudflare, OVH, …) — see [certbot plugins](https://eff-certbot.readthedocs.io/en/stable/using.html#dns-plugins). An API-driven plugin is the only practical way to run fully-automated wildcard renewal.

### Renewal in Strategy C

- **certbot** auto-registers a systemd timer/cron job (`certbot renew`) that runs twice a day. Reload the core (or your reverse proxy) after each successful renewal:

  ```bash
  # /etc/letsencrypt/renewal-hooks/post/reload-pryv.sh
  #!/usr/bin/env bash
  systemctl reload nginx          # or: systemctl restart pryv-core
  ```

- With Strategy A you get the same outcome (auto-renew + reload) without running certbot at all.


## v1 procedure (legacy)

Operators still running Pryv.io v1 can use the procedure shipped with the [v1 config template](https://pryv.github.io/config-template-pryv.io/):

- From 1.7.4 onward, run `./renew-ssl-certificate`. Make sure `config-leader/ssl/conf/ssl-certificate.yml` has a valid email address (mandatory since 1.9.0).
- If the pre-check fails with *"Servers are not reachable"* (the `pryvio_ssl_certificate` container cannot reach `pryvio_dns`), flip `acme.skipDnsChecks` to `true` in the same file, or raise `acme.dnsRebootWaitMs` to give DNS containers more time to start.
- Certificate files end up in `${PRYV_CONF_ROOT}/pryv/nginx/conf/secret/` as `${DOMAIN}-bundle.crt` and `${DOMAIN}-key.pem`. Run `./ensure-permissions --ignore-redis` and reboot (`./restart-config-follower && ./restart-pryv`, or *Update* from the admin panel).

None of the paths or scripts above exist in v2 — use the v2 procedures earlier on this page instead.
