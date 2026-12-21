---
title: 'Observability'
description: How to enable Open Pryv.io's optional observability layer, reporting anonymous per-method usage metrics and server-side error reports over OTLP.
---


Open Pryv.io v2 ships an **optional** observability layer that reports per-method usage metrics and server-side error reports to a monitoring backend of your choice, over **OTLP/HTTP**. It is **off by default**.

No third-party monitoring agent runs inside the process, and nothing is auto-instrumented. Telemetry is **constructed by the platform from a fixed allow-list** and then sent. That distinction is the whole design: what can leave your deployment is a property of the platform's source code, not of an external agent's defaults, so it does not change when a dependency is upgraded.

> **Data handling note.** Enabling observability means performance metadata leaves your deployment for wherever you point it. The emitted surface is enumerated below and is deliberately anonymous, but you own the decision and — unless you point it at a collector you host yourself — it is a processing arrangement with a third party. Read [What is sent](#what-is-sent) before enabling this on a deployment holding personal data.

## Overview

A single emitter inside the core builds every datapoint from a compile-time vocabulary, validates it, aggregates it in memory, and posts it to your OTLP endpoint on a timer. Anything that does not match the vocabulary is dropped and counted, never sent.

Configuration is cluster-wide, stored in PlatformDB, and managed with `bin/observability.js`. Credentials are encrypted at rest. Changes require a rolling restart of your cores: workers receive the resolved configuration from the master process when they start.

From open-pryv.io 2.0.0-rc.93 the settings other than the OTLP headers (enabled, endpoint, reporting interval, application name, log level) can also be changed from an administrator session, and so from the administration portal: [`PUT /system/admin/observability`](/reference-admin/#set-the-observability-settings) (`observability:write`, a grant at scope `platform`, a recent second factor). The OTLP headers, the backend's credential, stay with `bin/observability.js set-header`: the API never answers nor accepts them. A new endpoint while headers are stored needs `clearHeaders: true`, so that the old backend's credential never reaches a new one. If a core sets OTLP headers in its own files without an endpoint, set the endpoint there too: otherwise, after its restart, its headers go to whatever endpoint the platform store holds. Telemetry sends no longer follow HTTP redirects (from 2.0.0-rc.93): a configured endpoint answering with a redirect cannot relay the credential headers to another host.

**Headers bound to their endpoint** (from the release after 2.0.0-rc.109). The OTLP headers can also be set by an owner, with a recent second factor, from the administration portal (0.15.0) or [`PUT /system/admin/observability/headers`](/reference-admin/#set-the-otlp-headers) (write-only: the API answers a count and a fingerprint, never a name nor a value). Headers written by the API or by `set-header` are sealed with the stored endpoint they were entered for: a core whose endpoint in effect is another one sends none of them, and warns once. Set them from the portal or the API **only once every core runs this release** (an earlier release cannot open the new form and sends no header); after a rollback, run `set-header` from the rolled-back core. Headers stored by an earlier release still apply, unbound, until they are set again. See [Telemetry headers bound to their endpoint](/customer-resources/platform-configuration/#telemetry-headers-bound-to-their-endpoint).

## What is sent

This is the complete list. There is no "and other diagnostic data".

**Metrics**, aggregated per reporting interval:

| Metric | Labels |
|---|---|
| `api.method.calls` | `method.id`, `status.class` |
| `api.method.duration` (histogram, ms) | `method.id`, `status.class` |
| `api.method.errors` | `method.id`, `error.code` |
| `audit.records.lost` (from 2.0.0-rc.90) | `audit.record.kind`, `audit.loss.reason` |
| `telemetry.dropped` | `reason` |

- `method.id` is an API method identifier taken from the core's own method registry (for example `events.get`, `auth.login`). It is re-checked against that registry before every emission, so a value that is not a registered method id cannot be sent.
- `status.class` is one of `2xx`, `3xx`, `4xx`, `5xx`.
- `error.code` is one of the API's documented error ids (for example `invalid-access-token`), or `unknown`.
- `audit.records.lost` counts [audit records that could not be written](/customer-resources/audit-setup/#records-that-could-not-be-written). `audit.record.kind` is one of `valid` (record of a call that succeeded), `error` (of a call that failed), `event` (any other record); `audit.loss.reason` is one of `storage-write-failed`, `storage-unavailable`, `invalid-record`, `syslog-failed`. It does not say which method or account. Nothing is sent when nothing was lost, so alert on any value above zero.
- `telemetry.dropped` counts datapoints the emitter refused. A non-zero value means something tried to emit outside the vocabulary and was stopped; it is worth alerting on.

**Process identity**, attached to every batch: service name (the label you set), service version, the **machine hostname**, and a worker index.

**Error reports**, for server-side faults only (5xx, unexpected and unclassifiable errors; client mistakes such as a rejected token are counted, not reported):

- the error code, and a **hard-coded message** looked up from the platform's own message catalogue by that code;
- the error class name (for example `Error`, `APIError`);
- the API method it occurred in;
- a **stack trace rebuilt from repository-relative frames**, plus a count of how many times that identical fault occurred in the interval.

## What cannot be sent

Request URLs, query parameters, route parameters, request and response bodies, HTTP headers of any kind, usernames, stream / event / attachment identifiers, application log records, and **error message text**.

None of these has a key in the emitted vocabulary, so no code path can emit them.

Error messages are excluded permanently and on purpose. Messages routinely interpolate whatever failed — `ENOENT: ... open '/var-pryv/users/<id>/...'`, "user &lt;email&gt; not found", validation errors quoting the submitted value. The error *code* travels; the message stays in your own logs, where identifying data belongs.

Stack frames are rebuilt rather than filtered. Each frame is decomposed into a function name and a source location, both checked against an allow-list, then reassembled. A frame that is not a repository-relative location or a Node internal is replaced by `at <external>`, so paths from outside the installation — a global module directory, an operator's own plugin folder, a home directory — are never emitted even in part.

## How anonymous is it, exactly

The claim is: **anonymous by construction, with a residual correlation risk at very low traffic volumes.** We state it that way rather than as an unqualified guarantee, because the qualification is real.

Two design choices carry it beyond simply omitting identifiers:

- **Error reports are aggregated by fault and stamped at the reporting interval**, not at the instant of failure. A precise timestamp is a re-identification handle even when the content is clean: "this method failed at 14:32:07.123 on this instance" singles out one action to anyone holding a second timestamped signal — your own audit log, for instance. The deliberate cost is that sub-interval ordering and exact error times are not available from telemetry.
- **The instance identifier is the machine hostname**, never derived from your service URL or DNS domain. In DNS-based deployments user-facing hosts are `<username>.<domain>`, so a URL-derived hostname would have attached a username to every datapoint.

**The residual**: on a very low-traffic instance, "one error in this interval" can still correlate to the only active user. That follows from traffic volume rather than from what is emitted, so no schema change removes it. Widening [the reporting interval](#the-reporting-interval) reduces it.

If your deployment cannot accept even that, point the endpoint at a collector inside your own infrastructure — then no third party is involved at all.

## Choosing a backend

Any service that ingests OTLP/HTTP works: New Relic, Grafana, Datadog, Honeycomb, Elastic, or an OpenTelemetry Collector you run yourself. The platform sends the same payload to all of them, so the data-protection posture does not vary by vendor.

A backend that only speaks gRPC or a proprietary protocol can be reached by putting an OpenTelemetry Collector in front of it. Running that collector inside your own trust boundary is also the recommended pattern when you want monitoring without a third-party processor.

## Enabling it

From any core, with PlatformDB reachable:

```bash
# 1. where telemetry goes (the standard OTLP paths /v1/metrics and
#    /v1/logs are appended to this base URL)
node bin/observability.js set-endpoint https://otlp.eu01.nr-data.net

# 2. whatever auth header that backend expects, stored encrypted at rest
node bin/observability.js set-header api-key YOUR-KEY-HERE

# 3. a label to tell your deployments apart in the backend's UI
node bin/observability.js set-app-name 'open-pryv.io (example.com)'

# 4. turn it on, then rolling-restart every core
node bin/observability.js enable
```

Plain `http://` is accepted when the collector is host-local: loopback, private (RFC1918) or link-local space, so a collector running as a sidecar container reached on the bridge gateway (`http://172.17.0.1:4318`, say) needs no certificate for a hop that never crosses a network. Cleartext to any routable address is refused, and the same rule is applied by the emitter at startup, not only by this command, so writing the value straight into PlatformDB or exporting it in the environment cannot get plaintext telemetry onto the wire. From open-pryv.io 2.0.0-rc.101 an IPv4-mapped IPv6 address of host-local space (`http://[::ffff:127.0.0.1]:4318`) is accepted as its IPv4 address is (it was refused); only a real IPv4-mapped address is read so, and `[::ffff:fe80:1]` or a three-group tail such as `[::ffff:fe80:0:1]` are refused (they were accepted as link-local).

Check the effective configuration at any time — credential values are never echoed:

```bash
node bin/observability.js show
```

`show` also prints the emitted surface, so an operator can answer "what does my backend see?" without reading source. From the release after 2.0.0-rc.109 it prints the stored headers as a count and a fingerprint, whether they are bound to their endpoint and whether that endpoint is the one in effect on this core: never a header name (it printed the names before).

A value set in a core's own configuration files keeps winning over the platform store on that core. From open-pryv.io 2.0.0-rc.103, `bin/observability.js` warns when this core's files set the value it writes, and takes `--config <file>` (on a multi-core joiner, the host configuration file) as the other tools do.

> Keep the app name free of anything identifying. It is the one label you choose rather than the platform, it is validated only for shape, and it is attached to every batch.

## The reporting interval

```bash
node bin/observability.js set-interval 600     # seconds; 60-3600, default 300
```

This is a **privacy control**, not only a tuning knob. It sets the granularity at which activity is observable, and it is the only lever on the low-traffic residual described above. Longer intervals weaken correlation and slow alerting; shorter intervals do the reverse. Values outside 60-3600 are clamped.

## Verifying what your backend holds

Do not take this page's word for it. After enabling and restarting, ask the backend to enumerate what it actually received, and scope the query to a time window that starts after your restart — older data will otherwise answer for the previous configuration.

With New Relic, for example:

```sql
-- every metric name the account holds for this deployment
SELECT uniques(metricName) FROM Metric
WHERE service.name = 'open-pryv.io (example.com)' SINCE '<restart time>'

-- every attribute key present on those metrics
SELECT keyset() FROM Metric
WHERE service.name = 'open-pryv.io (example.com)' SINCE '<restart time>'
```

Enumerate rather than spot-check for absence: a query for a specific identifier returning zero proves only that you guessed the identifier's shape correctly, whereas listing every key present proves the surface. The result should contain only the metric names and label keys listed under [What is sent](#what-is-sent).

Watch `telemetry.dropped` as well. It should normally be zero or near it; a rising count means datapoints are being refused, and the `reason` label says why.

## Rotating credentials

```bash
node bin/observability.js set-header api-key NEW-KEY      # overwrite
node bin/observability.js clear-headers                   # remove all
```

Then rolling-restart every core. Headers are stored AES-256-GCM encrypted at rest, with key material derived from the platform [key root](/customer-resources/administrators/#the-key-root-and-rotating-the-admin-key) (`auth.keyRoot` from open-pryv.io 2.0.0-rc.108, else the admin key `auth.adminAccessKey`). When the key root may be known to someone else, rotate the credential at the backend and store it again with `set-header`.

**After a change of endpoint** (from the release after 2.0.0-rc.109), set again each header the new backend needs: `set-header` keeps the stored headers only when they were entered for the stored endpoint (or are unbound while no endpoint is stored) and drops the others, printing how many; `set-endpoint` warns when stored headers were entered for another endpoint, or are unbound. Up to 2.0.0-rc.109, `set-header` carried the former backend's headers over to the new one. After a change of key root, `node bin/platform-config.js secrets rekey --old-root-file <file>` seals the stored headers again with the platform's other secrets ([Sealing the secrets again after a change of key](/customer-resources/platform-configuration/#sealing-the-secrets-again-after-a-change-of-key)).

**Headers from a core's own files.** Up to open-pryv.io 2.0.0-rc.102, `set-header` started from the headers in force on the core it ran on: on a core whose configuration files set `observability.otlp.headers`, it copied them into the platform store, readable by every core. From 2.0.0-rc.103 it starts from the stored headers only, but headers copied by an earlier run stay in the store. On each core whose files set headers, run `node bin/observability.js show`: it flags a stored header whose value equals the core's local one (values are never printed). If that header is not meant to be shared, run `clear-headers`, then `set-header` again for the headers that are, and rotate that credential at the backend if the other cores should not have held it.

## Disabling

```bash
node bin/observability.js disable
```

Then rolling-restart. For an immediate local kill switch that does not depend on PlatformDB, set `observability.enabled: false` in a core's own configuration — a local `false` always wins, on that core, at its next start.

## Caveats

- **Changes need a rolling restart.** Workers receive the resolved configuration at fork time; there is no live reconfiguration.
- **Coverage is the API method surface.** Requests are measured where the core dispatches API methods, which covers HTTP and socket calls alike. Background work (certificate renewal, webhook delivery, mail) is not instrumented yet.
- **Metrics are delta-reported per interval**, so a backend configured to expect cumulative values will need its usual OTLP delta handling.
- **Aggregation trades detail for privacy**, by decision. If you need the exact sequence of an incident, the source is your own logs, not this telemetry.
- **A failing backend never affects the API.** A send is abandoned after 10 seconds (from 2.0.0-rc.90). Send failures are counted and logged locally; buffers are bounded and drop rather than grow.
- **Telemetry is sent when a core stops** (from 2.0.0-rc.90). On a normal stop each API worker sends what it has aggregated, within 2 seconds. Still lost: up to one reporting interval when a worker is killed or crashes, or when the endpoint does not answer in that time. Earlier releases lost that interval at every restart.
- **Third-party processing.** Understand your jurisdiction's requirements before shipping metadata to a vendor cloud, and prefer a self-hosted collector if you would rather not add a processor at all.
- **Ingested telemetry usually cannot be deleted on demand.** Most vendors have no self-service purge; data expires with the account's retention window. Worth knowing before enabling, because a misconfiguration cannot be taken back.
- **Earlier versions behaved differently.** Releases before this one used an in-process vendor agent, and a configuration defect meant that agent ran on its own defaults: request URLs, the `Host` header, route parameters carrying the username, and forwarded application log records all reached the vendor. If you enabled observability on an earlier version, assume that was the case for as long as it was on, and check what your account holds.
