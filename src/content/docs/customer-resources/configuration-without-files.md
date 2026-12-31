---
title: 'Configuration without files'
description: "From open-pryv.io 2.0.0-rc.115 the install wizard writes only the floor of a core's configuration file and the rest is set in the administration portal: what the floor holds and why, bin/init.js --files=floor|full with its defaults per profile and its refusals, the after-setup checklist of the portal, the setup check sign-in-pages, what bin/check-config.js says about the lines the platform store can hold, running on an env file, the escape hatches and how to slim an existing file."
---

From open-pryv.io 2.0.0-rc.115, an install made with the wizard (`init` in the image, `bin/init.js` in a native install) with an administration portal writes only the **floor** of the core's configuration file: what the core needs before the [platform store](/customer-resources/platform-configuration/) answers, and the values its first boot requires. The settings an operator changes during the life of the platform (sign-in pages, mail, this core's workers and proxies...) are not asked for: they are set in the [platform portal](/customer-resources/portal/) after setup, where a row of the platform store applies on every core (or on one core, for its [per-core rows](/customer-resources/platform-configuration/#per-core-rows-values-of-one-core)).

The goal is a file nobody opens: written once by the wizard (or by the join of a core), never edited by hand. A file cannot disappear completely: a core cannot learn from the platform store where its database and the platform store are. It can be replaced by [an env file](#without-any-file-an-env-file) holding the same lines.

Earlier releases, and `--files=full`, write every setting the wizard knows to the file, as before; everything in this page then still applies to a platform that wants to move those settings to the portal later ([Slimming an existing file](#slimming-an-existing-file)).

## What the floor holds

| Section | Keys | Why it stays in the file |
|---|---|---|
| Service identity | `service.name`, `serial`, `eventTypes`, `home`, `support`, `terms` | required at boot (`serial` is not a key of the store) |
| Topology | `dnsLess.isActive`, `dnsLess.publicUrl`; with subdomains `dns.{active, domain, port, publicIp}`, `core.id` | read before the defaults |
| This core's secrets key | `core.secretsKey` | opens this core's own [secrets](/customer-resources/platform-configuration/#coresecretskey-the-key-of-a-cores-own-secrets) |
| HTTP and TLS | `http.ip`, `http.port`, `http.ssl.{keyFile, certFile}` | listening sockets and local files |
| Let's Encrypt | `letsEncrypt.{enabled, email, atRestKey, certRenewer, staging, tlsDir}` | the first boot needs the certificate to serve the portal; `atRestKey` opens what the store holds encrypted |
| Personal data | `platform.{piiMode, piiHmacKey, piiAlgorithm}` | without them the hashed rows of the store cannot be read |
| Erasure ledger | `accountErasure.ledger.hmacKey` | a secret |
| Auth | `auth.{adminAccessKey, adminAccessKeyScope, keyRoot, filesReadTokenSecret}` | secrets that work with the store down, and the core's defence against the store |
| Auth (required at boot) | `auth.{passwordResetPageURL, emailVerificationPageURL, trustedApps}` (the portal's entry included) | required at boot |
| OAuth, third-party sign-in | `oauth.stateKey`, `sso.stateKey` | generated secrets of this core |
| Cluster | `cluster.{peerKey, peerAuth}`; with a new platform `cluster.ca.path`, `cluster.tokens.path`, `storages.engines.rqlite.tls.*` | core-to-core calls |
| Storages | `storages.*` (engines, paths, the rqlite address, Raft port, data folder and password) | how the core reaches its data and the platform store |
| Logs | `logs.console.{active, level, format}`, `logs.file.{active, level, path}` | logs must work before the store answers |
| Portal | `hostedSites.<site>`, `portal.site` | the first boot serves the portal |
| Optional | `setup.codeHash`, `admin.lockdown` | given by an answer or a [lockdown profile](/customer-resources/platform-configuration/#profiles) |

**The values required at boot.** A core checks the service fields, `auth.trustedApps` and the two page addresses at start. On the first core of a new platform the store holds no row yet, so these lines must be in the file. Once the portal has [taken them over](#what-the-portal-checklist-walks), the [files report](/customer-resources/platform-configuration/#slimming-a-cores-files) shows them `removable` (keep them on a core that may be rolled back to an earlier release, or whose boot cache may be cleared while the store does not answer).

**No longer written nor asked** with `--files=floor`: `access.defaultAuthUrl`, `oauth.consentUrl`, `service.account`, `service.assets.definitions`, `http.trustedProxies`, `cluster.apiWorkers`, `cluster.hfsWorkers`, `cluster.previewsWorker`, and the mail service. Until they are set, the defaults apply: 2 API workers, 1 HFS worker, the previews worker, `http.trustedProxies: ['loopback']`, the public Pryv assets, in-process mail without a server; `/reg/access` answers `authUrl: null` and `GET /oauth2/authorize` answers `500`, as on any core without them. The wizard still asks for the topology, the domain or address, the engines, the service name, the secrets, the auth UI address (it gives the two boot-required pages), TLS, the portal, what the file holds and the admin key scope.

The file starts with a paragraph saying which lines the store holds, and each section says so.

## The wizard: `--files=floor|full`

`--files=<floor|full>` (answer key `files`, env form `PRYV_INIT_FILES`) says what the file holds:

- **`floor`**, the default when the wizard writes a portal entry: the table above. An interactive run asks ("What should the config file hold?"), `floor` first.
- **`full`**: every setting the wizard knows, the file of earlier releases. For operators who manage files (gitops, [`platform.configStore.ignore`](/customer-resources/platform-configuration/#pinning-keys-to-a-cores-files-platformconfigstore)) and scripts that expect the previous file.

**An answer is never dropped.** A setting the floor leaves out is still written when an answer gives it (a `--config-from` file, a `PRYV_INIT_<KEY>` variable, a profile): `floor` only stops asking.

**Defaults per profile.**

| Profile | Files |
|---|---|
| `dev` | `full` (a development core gets a working sign-in and OAuth flow from its first boot, without a portal step) |
| `ci` | `full` (no portal) |
| `production-dnsless`, `production-subdomains` | `floor` |

**Refusals.** `full` is imposed, and `--files=floor` refused (exit code 2, with the reason), when:

- no portal is written (`portal.mode: none`): there is nowhere to continue;
- the [lockdown profile](/customer-resources/platform-configuration/#profiles) makes platform configuration keys read-only on the core (`gitops`): those keys can only live in the files. `dokku`, `air-gap` and `behind-cloudflare` keep `floor`.

**Scripted installs (BREAKING in 2.0.0-rc.115).** A scripted run with a portal and without `files` now writes the floor: pass `--files=full` (or the answer `files: full`) to keep the previous file. An existing configuration file is never rewritten: init refuses it unless `--force`.

**"Continue in the portal".** The wizard's next steps end with the portal's address, the setup flow (setup code, first administrator, then the after-setup checklist), and the settings left to the portal with the values the answers suggest:

```
Continue in the portal:
  https://admin.example.org/
  ...
    Sign-in pages and apps (setup check sign-in-pages):
      oauth.consentUrl            https://account.example.org/oauth2-authorize
      access.defaultAuthUrl       https://account.example.org/auth
      service.account             https://account.example.org
    Service identity: service.assets.definitions (default: ...)
    Mail: the mail server of each core (its SMTP credential is sealed for that core)
    This core: workers, trusted proxies, log levels (defaults apply until set)
  init --files=full writes these settings to this file instead.
```

## What the portal checklist walks

Once setup is finished, the portal's **After setup** page lists what to review next. With the portal release that follows app-web-platform-portal 0.17.1, its first entries walk what the floor left to the portal, in this order. Each entry opens the page that sets it and shows **Done**, **To do**, **To review** or **Optional**, read from the core when the page is shown; a core of an earlier release (no such check, no files report) lists the entries without a state.

| Entry | Opens | Sets | State from |
|---|---|---|---|
| Sign-in pages | Platform configuration, Sign-in pages and apps | `access.defaultAuthUrl`, `oauth.consentUrl`, `service.account` | the setup check [`sign-in-pages`](#the-setup-check-sign-in-pages); while not done, the values the auth UI suggests (its base is `auth.passwordResetPageURL` without `/reset-password`: `<base>/auth`, `<base>/oauth2-authorize`, `<base>`) |
| Take over from the files | Platform configuration, every section | the lines the first boot needed (service fields, page addresses, trusted apps...), copied to the store by "Take over from the files" in each section ([`POST /system/admin/platform-config/seed`](/customer-resources/platform-configuration/#sign-in-pages-allow-lists-and-the-portals-address)) | the files report: to do while this core's files hold a line of a store key without a store value (secrets and the merged keys `hostedSites`, `adapterRoutes` are never copied this way) |
| Identity of the platform | Platform configuration, Identity | `service.assets.definitions` (branding) | optional; done once the store holds it |
| Mail delivery | Platform configuration, Mail, and Per core, Mail delivery | `services.email.from.*` and the switches; each core's SMTP host, port and credential (sealed for that core) | optional when mail is off; to do while this core has no mail server or no sender address |
| This core | Platform configuration, Per core | `cluster.apiWorkers`, `cluster.hfsWorkers`, `cluster.previewsWorker` (applied when the service restarts on its host), `http.trustedProxies`, `logs.console.level`, `logs.file.level` | optional; done once a row of this core sets one |
| Certificates | Platform configuration, Certificates | `letsEncrypt.*` (in the file; the store may take over) | the setup checks `certificates` and `certificates-key` |
| Portal | Platform configuration, Portal | `portal.*` | the setup check `portal` |

The registration policy, the mail templates, the account policy and the apps follow, as before.

## The setup check `sign-in-pages`

From open-pryv.io 2.0.0-rc.115, [`GET /system/setup/checks`](/reference-admin/#get-the-setup-checks) (also on the [built-in setup page](/customer-resources/administrators/#the-built-in-setup-page)) has a check `sign-in-pages`. It reads the configuration the core runs with, platform store rows included:

| Status | When | What breaks |
|---|---|---|
| `warn` | `access.defaultAuthUrl` or `oauth.consentUrl` is not set | access requests answer no sign-in page (`authUrl: null`): apps cannot open the sign-in popup; the OAuth authorization flow answers `500` (no consent page) |
| `info` | only `service.account` is not set | the portal, the apps and the mails have no account app to link to |
| `ok` | all three are set | |

Its `detail` names each missing key and what it breaks, and says where to set it (Platform configuration, Sign-in pages and apps, with the pages of your auth UI: `/auth`, `/oauth2-authorize` and its base address for app-web-user-account).

## What `bin/check-config.js` says

From open-pryv.io 2.0.0-rc.115, `bin/check-config.js` (`check-config` in the image) lists the lines of your files and environment that hold a key the platform store can hold too, **by name only, never their value**, grouped by what a row does to each line on a running core:

- a platform row replaces the line on every core that applies it (the line is the fallback);
- required at boot, a platform row replaces the line: keep it on the first core of a new platform (no row yet), removable once the row exists;
- per core: a row of this core replaces the line;
- merged by name with the rows (`hostedSites`, `adapterRoutes`): a row adds or changes an entry, the entries of the line stay;
- this core's minimum ([a sign-in policy key](/customer-resources/platform-configuration/#a-cores-own-minimum), the erasure ledger's retention, `letsEncrypt.enabled: true`): a row applies here only when stricter;
- pinned to the files (`platform.configStore.localOnly`): no row applies on this core.

Under `platform.configStore.ignore: true` it prints one note instead: the lines apply as written. The script does not read the store: to compare each line with the rows, run [`node bin/platform-config.js files-report`](/customer-resources/platform-configuration/#slimming-a-cores-files) on the core.

A missing `access.defaultAuthUrl`, `service.account` or `oauth.consentUrl` is a **note** saying the platform store may hold it (set in the portal), no longer a warning; it stays a **warning** on a core that ignores the store or pins the key to its files.

## Without any file: an env file

The floor can be given as environment variables instead of a file: `bin/config-to-env.js` (`config-to-env` in the image, `./config-to-env.sh` beside `run-pryv.sh`) converts the file into an env file for `docker run --env-file`. It holds the same lines, secrets included: protect it as the file. Note that the environment is read **below** `override-config.yml`, and that a row of the platform store replaces both.

## Escape hatches

A harmful value in the platform store never needs a file edit to undo, and never stops a core from booting (a row a core cannot apply is skipped, with a warning, and the core keeps its local value):

- **From a core's shell, with the API down:** `node bin/platform-config.js unset <key>` deletes the row (every core reads its files again), `revert <rev>` writes back what a change replaced ([History and reverting a change](/customer-resources/platform-configuration/#history-and-reverting-a-change)).
- **On one core:** `platform.configStore.ignore: true` (one line, or the environment variable `platform__configStore__ignore=true`): the core boots on its files only, skips its boot cache, and still serves the platform configuration routes, so the row can be removed through it. `platform.configStore.localOnly` pins chosen keys to the files. See [Pinning keys to a core's files](/customer-resources/platform-configuration/#pinning-keys-to-a-cores-files-platformconfigstore).
- **The floor always boots:** a line is removed from the file only when its default boots too, which is what the files report checks.

## Slimming an existing file

A platform installed with an earlier release (or with `--files=full`) moves to the same shape at its own pace:

1. In the portal, use **Take over from the files** in each section of Platform configuration (or `node bin/platform-config.js seed` on a core): this core's values are copied to the store where no row exists yet.
2. On each core, run `node bin/platform-config.js files-report` (the portal's effective configuration page shows the same report): remove the `removable` lines, restart, and run it again. Each core has its own files: remove a line only on the core whose report says so.
3. Keep the `floor` lines, and the boot-required lines on a core that may be rolled back to an earlier release.

Details: [Slimming a core's files](/customer-resources/platform-configuration/#slimming-a-cores-files), [Removing the row of a value the boot requires](/customer-resources/platform-configuration/#removing-the-row-of-a-value-the-boot-requires).
