---
title: 'Configuration without files'
description: "From open-pryv.io 2.0.0-rc.115 the install wizard can write only the floor of a core's configuration file and leave the rest to the administration portal: what the floor holds and why, what a joining core needs, bin/init.js --files=floor|full with its defaults per run and profile and its refusals, the after-setup checklist of the portal, the setup check sign-in-pages, what bin/check-config.js says about the lines the platform store can hold, running on an env file, the escape hatches and how to slim an existing file."
---

From open-pryv.io 2.0.0-rc.115, an install made with the wizard (`init` in the image, `bin/init.js` in a native install) with an administration portal can write only the **floor** of the core's configuration file (`files: floor`: the production profiles, or the first choice of an interactive run, see [the defaults](#defaults-per-run-and-profile)): what the core needs before the [platform store](/customer-resources/platform-configuration/) answers, and the values its first boot requires. The settings an operator changes during the life of the platform (sign-in pages, mail, this core's workers and proxies...) are not asked for: they are set in the [platform portal](/customer-resources/portal/) after setup, where a row of the platform store applies on every core (or on one core, for its [per-core rows](/customer-resources/platform-configuration/#per-core-rows-values-of-one-core)).

The goal is a file nobody opens: written once by the wizard (a core that joins the platform later gets its own from the join, see [Before a second core joins](#before-a-second-core-joins)), never edited by hand. A file cannot disappear completely: a core cannot learn from the platform store where its database and the platform store are. It can be replaced by [an env file](#without-any-file-an-env-file) holding the same lines.

Earlier releases, `--files=full`, and a scripted run that gives no `files` answer write every setting the wizard knows to the file, as before; everything in this page then still applies to a platform that wants to move those settings to the portal later ([Slimming an existing file](#slimming-an-existing-file)).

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

### Before a second core joins

A core that [joins the platform](/customer-resources/single-node-to-cluster/) gets the cluster identity and the platform secrets from its bootstrap bundle, and nothing else: no service field, no page address, no `auth.trustedApps` (the wizard writes nothing on a joining host). It finds those values in the platform store only. Its boot checks wait for the store to load, then stop the start with "Configuration is invalid: ... and the platform store holds no value for it" when the store has no row for them.

So, **before a second core joins**, take these values over on the first core: **Take over from the files** in the portal (the after-setup checklist's second entry), or `node bin/platform-config.js seed` on the first core. This holds whatever the first core's file holds (floor or full): the store has rows only for what was taken over or set in the portal. The alternative is to write the same lines in the joining core's own `override-config.yml` before its first start.

## The wizard: `--files=floor|full`

`--files=<floor|full>` (answer key `files`, env form `PRYV_INIT_FILES`) says what the file holds:

- **`floor`**: the table above, when the wizard writes a portal entry.
- **`full`**: every setting the wizard knows, the file of earlier releases. For operators who manage files (gitops, [`platform.configStore.ignore`](/customer-resources/platform-configuration/#pinning-keys-to-a-cores-files-platformconfigstore)) and scripts that expect the previous file.

**An answer is never dropped.** A setting the floor leaves out is still written when an answer gives it (a `--config-from` file, a `PRYV_INIT_<KEY>` variable, a profile): `floor` only stops asking. An empty value is no answer. `access.defaultAuthUrl` and `service.account` have no answer key (they are derived from the auth UI address): with `floor` they come from the portal, or `--files=full` writes them.

### Defaults per run and profile

Only an explicit `floor` writes the floor; a scripted run that says nothing keeps the complete file.

| Run | Files |
|---|---|
| Interactive | asked ("What should the config file hold?"), `floor` first |
| `--non-interactive` without a `files` answer (an answers file, `PRYV_INIT_*` variables), for example the first-boot answers of a cloud image | `full`, as before |
| `--profile=dev` | `full` (a development core gets a working sign-in and OAuth flow from its first boot, without a portal step) |
| `--profile=ci` | `full` (no portal) |
| `--profile=production-dnsless`, `--profile=production-subdomains` | `floor` (the profiles say `files: floor`) |
| `--files=floor`, the answer `files: floor`, `PRYV_INIT_FILES=floor` | `floor` |

A profile's value is a default: `--files=full`, `files: full` in a `--config-from` file or `PRYV_INIT_FILES=full` keep the complete file with a production profile. `--files` and a `files` answer of the answers file or the environment that say different things are refused (exit code 2).

**Refusals.** `full` is imposed, and `--files=floor` or a `files: floor` answer (answers file, environment) refused (exit code 2, with the reason), when the following holds; a profile's `files: floor` then gives way to the full file:

- no portal is written (`portal.mode: none`): there is nowhere to continue;
- the [lockdown profile](/customer-resources/platform-configuration/#profiles) refuses the portal a write of `access.defaultAuthUrl`, `oauth.consentUrl`, `service.account` or `service.assets.definitions` (the key read-only, or its capability, `config` or `oauthClients`, not editable; `gitops`): those settings can only live in the files. The message names the keys. A profile that pins other keys only (`service.name`, say) keeps `floor`, as `dokku`, `air-gap` and `behind-cloudflare` do.

**BREAKING in 2.0.0-rc.115, for the production profiles.** A run with `--profile=production-dnsless` or `--profile=production-subdomains` now writes the floor (with or without `--non-interactive`): add `--files=full` (or `files: full` to the answers file, or `PRYV_INIT_FILES=full`) to keep the previous file. A scripted run without a profile and without `files` is unchanged. An existing configuration file is never rewritten: init refuses it unless `--force`.

**"Continue in the portal".** With `floor`, the wizard's next steps end with the portal's address, what to do after the setup (setup code, first administrator, then the after-setup checklist), and the settings left to the portal with the values the answers suggest. From a `--profile=production-dnsless` run (shortened):

```
Continue in the portal:
  https://admin.example.org/
  This file holds what the core needs before the platform store answers. After the setup
  (setup code, first administrator), open Platform configuration, section Sign-in pages and apps
  (the setup check sign-in-pages tells what is missing; a portal with the after-setup checklist
  lists it first, as Sign-in pages):
    Sign-in pages and apps:
      oauth.consentUrl            https://account.example.org/oauth2-authorize   (the OAuth authorization flow is off until set)
      access.defaultAuthUrl       https://account.example.org/auth   (the sign-in popup of apps has no address until set)
      service.account             https://account.example.org   (the account app the portal and the mails link to)
    Service identity: service.assets.definitions (default: ...)
    Mail: the mail server of each core (its SMTP credential is sealed for that core)
    This core: workers, trusted proxies, log levels (defaults apply until set)
  init --files=full writes these settings to this file instead.
```

The `oauth.consentUrl` line is left out when an answer wrote it.

## What the portal checklist walks

Once setup is finished, the portal's **After setup** page lists what to review next. From platform portal 0.18.0 (the default from open-pryv.io 2.0.0-rc.115), its first entries walk what the floor left to the portal, in this order. Each entry opens the page that sets it and shows **Done**, **To do**, **To review** or **Optional**, read from the core when the page is shown. An entry whose check or report the core does not answer is listed without a state: on 2.0.0-rc.114 and earlier, Sign-in pages; Portal then shows To review, as those releases answer `info` for it either way.

| Entry | Opens | Sets | State from |
|---|---|---|---|
| Sign-in pages | Platform configuration, Sign-in pages and apps | `access.defaultAuthUrl`, `oauth.consentUrl`, `service.account` | the setup check [`sign-in-pages`](#the-setup-check-sign-in-pages); while not done, the values the auth UI suggests for the pages not set (its base is `auth.passwordResetPageURL` without `/reset-password`: `<base>/auth`, `<base>/oauth2-authorize`, `<base>`) |
| Take over from the files | Platform configuration, every section | the lines the first boot needed (service fields, page addresses, trusted apps...), copied to the store by "Take over from the files" in each section ([`POST /system/admin/platform-config/seed`](/customer-resources/platform-configuration/#sign-in-pages-allow-lists-and-the-portals-address)); do it [before a second core joins](#before-a-second-core-joins) | the files report: to do while this core's files hold a line the button would copy (a store key without a store value, not empty; never a secret, a merged key `hostedSites` or `adapterRoutes`, a key locked by the core's lockdown or pinned to its files) |
| Identity of the platform | Platform configuration, Identity | `service.assets.definitions` (branding) | optional; done once the store holds it |
| Mail delivery | Platform configuration, Mail, and Per core, Mail delivery | `services.email.from.*` and the switches; each core's SMTP host, port and credential (sealed for that core) | optional when mail is off; to do while this core has no mail server or no sender address |
| This core | Platform configuration, Per core | `cluster.apiWorkers`, `cluster.hfsWorkers`, `cluster.previewsWorker` (applied when the service restarts on its host), `http.trustedProxies`, `logs.console.level`, `logs.file.level` | optional; done once a row of this core sets one |
| Certificates | Platform configuration, Certificates | `letsEncrypt.*` (in the file; the store may take over) | the setup checks `certificates` and `certificates-key` |
| Portal | Platform configuration, Portal | `portal.*` | the setup check `portal`: done when a portal is configured (`portal.url`, or `portal.site` with an address) |

The registration policy, the mail templates, the account policy and the apps follow, as before.

## The setup check `sign-in-pages`

From open-pryv.io 2.0.0-rc.115, [`GET /system/setup/checks`](/reference-admin/#get-the-setup-checks) (also on the [built-in setup page](/customer-resources/administrators/#the-built-in-setup-page)) has a check `sign-in-pages`. It reads the configuration the core runs with, platform store rows included:

| Status | When | What breaks |
|---|---|---|
| `warn` | `access.defaultAuthUrl` is not set, or `oauth.consentUrl` is not set while OAuth is in use (an OAuth client is registered, or `oauth.clientMetadataDocuments.mode` is `allowList` or `any`; also when the clients cannot be counted) | access requests answer no sign-in page (`authUrl: null`): apps cannot open the sign-in popup; the OAuth authorization flow answers `500` (no consent page) |
| `info` | only `service.account` is not set, or `oauth.consentUrl` is not set while OAuth is unused | the portal, the apps and the mails have no account app to link to; an empty consent page keeps the OAuth authorization flow off, which a platform without OAuth apps may want |
| `ok` | all three are set | |

Its `detail` names each missing key and what it breaks, and says where to set it (Platform configuration, Sign-in pages and apps, with the pages of your auth UI: `/auth`, `/oauth2-authorize` and its base address for app-web-user-account).

From the same release the check `portal` is `ok` when a portal is configured (`portal.url`, or `portal.site` with an address) and `info` without one; earlier releases answer `info` either way.

## What `bin/check-config.js` says

From open-pryv.io 2.0.0-rc.115, `bin/check-config.js` (`check-config` in the image) lists the lines of your files and environment that hold a key the platform store can hold too ("N key(s) set here that the platform store holds too"), **by name only, never their value**, grouped by what a row does to each line on a running core:

- a platform row replaces the line on every core that applies it (the line is the fallback); a key that may also have a row of one core is marked "(a row of this core too)";
- required at boot, a platform row replaces the line: keep it on the first core of a new platform (no row yet), removable once the row exists;
- per core: a row of this core replaces the line;
- merged by name with the rows, one note per key: `hostedSites`, a row adds sites of other names, a site of the line stays as written (a row site of the same name is not applied on this core); `adapterRoutes`, a row gives the names and paths of routes, their upstream and limits stay in the line;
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
- **The floor always boots:** a line is removed from the file only when the files report says `removable` (equal to the default, or to the row this core applies; for a value the boot requires, see [The values required at boot](#what-the-floor-holds)).

## Slimming an existing file

A platform installed with an earlier release (or with `--files=full`) moves to the same shape at its own pace:

1. In the portal, use **Take over from the files** in each section of Platform configuration (or `node bin/platform-config.js seed` on a core): this core's values are copied to the store where no row exists yet.
2. On each core, run `node bin/platform-config.js files-report` (the portal's effective configuration page shows the same report): remove the `removable` lines, restart, and run it again. Each core has its own files: remove a line only on the core whose report says so.
3. Keep the `floor` lines, and the boot-required lines on a core that may be rolled back to an earlier release.

Details: [Slimming a core's files](/customer-resources/platform-configuration/#slimming-a-cores-files), [Removing the row of a value the boot requires](/customer-resources/platform-configuration/#removing-the-row-of-a-value-the-boot-requires).
