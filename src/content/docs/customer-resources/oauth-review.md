---
title: 'Review apps and publishers'
description: "How Pryv.io operators review OAuth apps and decide about app publishers: the review queue, approving, withdrawing, suspending and resuming a client, developers' submissions, publisher decisions, the notices and mail developers get, the audiences offered to developers, and the audit of every act."
---


An app's badge on the consent screen says who vouches for it ([validation levels](/customer-resources/oauth-app-review/#validation-levels-and-badges)). Reviewers give and withdraw that trust: they review apps, and decide whether an account is a validated **publisher**. This page is for operators and reviewers; developers publish with the [developer API](/guides/publish-an-app/). Every route is in the [Admin API reference](/reference-admin/#oauth-app-review).

**Versions.** The review of clients and the publisher decisions over HTTP come with open-pryv.io 2.0.0-rc.92. The review of developers' submissions, the decision notices and mail, `ifUpdatedAt` on publisher decisions and the audiences offered to developers come with 2.0.0-rc.94 (upcoming), with the developer API.

## Who reviews

| Route | Permission |
|---|---|
| [`GET /system/admin/oauth/clients`](/reference-admin/#list-oauth-clients) `?queue=&pending=&origin=&status=&limit=&skip=` | `oauthClients:read` |
| [`GET /system/admin/oauth/clients/{clientId}`](/reference-admin/#get-an-oauth-client) | `oauthClients:read` |
| [`POST .../clients/{clientId}/approve`](/reference-admin/#approve-an-oauth-client) `{ digest, reason? }` | `oauthClients:review` |
| [`POST .../clients/{clientId}/unvalidate`](/reference-admin/#withdraw-an-app-review) `{ reason }` | `oauthClients:review` |
| [`POST .../clients/{clientId}/suspend`](/reference-admin/#suspend-an-oauth-client) `{ reason }` | `oauthClients:review` |
| [`POST .../clients/{clientId}/resume`](/reference-admin/#resume-an-oauth-client) `{ reason? }` | `oauthClients:review` |
| [`GET .../clients/{clientId}/submission`](/reference-admin/#get-a-submission) (owner's home core, 2.0.0-rc.94) | `oauthClients:read` |
| [`POST .../clients/{clientId}/submission/approve`](/reference-admin/#approve-a-submission) `{ digest, reason? }` (owner's home core, 2.0.0-rc.94) | `oauthClients:review` |
| [`POST .../clients/{clientId}/submission/reject`](/reference-admin/#reject-a-submission) `{ digest, reason }` (2.0.0-rc.94) | `oauthClients:review` |
| [`GET /system/admin/oauth/publishers`](/reference-admin/#list-publishers) `?status=&limit=&skip=` | `publishers:read` |
| [`GET /system/admin/oauth/publishers/{userId}`](/reference-admin/#get-a-publisher) | `publishers:read` |
| [`PUT /system/admin/oauth/publishers/{userId}`](/reference-admin/#decide-about-a-publisher) `{ status, displayName?, regions?, reason, ifUpdatedAt? }` | `publishers:review` |

They take an administrator session or the admin key in scope `full` (refused under `break-glass`); none asks for a second factor (each act is reversible and recorded). The `app-reviewer` role holds every permission above, `owner` too; `operator`, `auditor` and `viewer` hold the two reads. Creating or editing an operator's clients stays with `bin/oauth-client.js`.

**Region rule.** OAuth clients and publishers are platform-wide, so these permissions come only from grants at scope `platform` or `region:<r>` (a zone, hosting or core scope gives none, nor do a core's local grants). Each route keeps to the rows the caller's grants cover: `platform` covers every row; `region:<r>` covers a row whose `regions` are all `r`; a row without `regions` needs `platform`. This holds for the lists and the reads too. A row out of reach answers 404, as a missing one. A developer's app takes its publisher's regions at creation.

## The review queue

`GET /system/admin/oauth/clients?queue=true` is computed at each read: developer clients whose review does not stand, clients under review, and, from 2.0.0-rc.94, developer clients waiting with a submission (`pending=true` keeps only those; each line then carries `pending: { digest, submittedAt, by }`, `by` being the account id or `delegate:<relationship id>`, never a username).

## Reviewing a client

**Approve what was read.** A client is answered with its review `digest`. `approve` takes that digest: without the current one it answers `409 stale-resource` and writes nothing, and its answer does not give the new digest (read the client again), so what is approved is always what was read. On a developer's client it records the app review; on a client under review it also approves the held changes. A row the registration rules now refuse answers `400 invalid-operation` (nothing written; `suspend` still works on it).

**Withdraw, suspend, resume.** `unvalidate` withdraws a developer's app review (the app falls back to its publisher's level). `suspend` stops a client at once: authorization, consent and refresh refused, on every core. `resume` serves it again; it refuses a client under review or holding unapproved changes (approve it first).

**Publisher suspended, app still reviewed.** Suspending a publisher does not un-validate its reviewed apps: an app whose review stands keeps its badge and full policy. Suspend each such app to stop it.

## Developers' submissions

From 2.0.0-rc.94 (upcoming). A developer asks for an app review by [submitting a draft](/guides/publish-an-app/#4-submit-a-draft): the client row then holds `pending: { digest, submittedAt, by, eventId, eventModified }`, and the content is the draft event in the developer's account. So:

1. **Read it on the owner's home core.** [`GET .../submission`](/reference-admin/#get-a-submission) reads the draft again and compares it with the live client: the reviewed fields it changes (`fields`, `diff` with `from` and `to`), whether the live row already holds it (`applied`), the row approving it would write (`candidate`). Another core answers `421 not-home-core` without naming the right one: ask the cores you reach (the portal does, and each core that is not the home core records that try as a refused read in its trail). The read is recorded in the platform trail (`target: { clientId, draftEventId }`, no content), since it reads an account.
2. **Approve only the version submitted.** [`submission/approve`](/reference-admin/#approve-a-submission) takes `pending.digest`. It is possible only while the draft still gives that digest (`matches`), is the event version submitted (`changedSinceSubmit: false`) and lists only audiences the platform still offers (`audiencesOutsideBound` empty). Otherwise: `409 stale-resource` (a newer submission replaced it), `409 submission-changed`, `409 submission-gone` (the draft was deleted or moved), `409 no-submission` (withdrawn or decided meanwhile), `400 invalid-submission` (refused by the registration rules, or an audience no longer offered). The developer then submits again. An approval applies the draft (never its secret, owner, origin, kind nor regions), records the app review on it and clears `pending`.
3. **Or reject it.** [`submission/reject`](/reference-admin/#reject-a-submission) takes `pending.digest` and a reason, on any core. It clears the request only: the live version keeps serving. When the submission's content was applied at submit (an app without a standing review), it stays live: the answer says `applied: true`; suspend the app to stop it.

`approve` on the client itself also clears a submission whose content it approves. From a core's shell, `bin/oauth-client.js show` prints a waiting submission and `reject-submission <clientId> --digest <d> --reason <text>` rejects it; there is no approval of a submission from the shell (the tool does not read account data).

## Publisher decisions

[`PUT /system/admin/oauth/publishers/{userId}`](/reference-admin/#decide-about-a-publisher) sets `status` (`none`, `pending`, `validated`, `suspended`), optionally `displayName` (at most 128 characters, shown on consent screens once validated) and `regions` (`null` removes them), with a `reason`. It counts for every app of the account, on every core, from its next consent offer or refresh. Creating a publisher row needs scope `platform`; a reviewer scoped to a region decides only the rows assigned to its region and may only leave them in regions it covers.

**From 2.0.0-rc.94 (upcoming), the account writes its own row** when it asks for a validation, with the name it asks for and the developer terms it accepted (`agreement`, which decisions keep). So a decision `validated` on a row `none` or `pending` names what the reviewer saw: `displayName` (the name validated) or `ifUpdatedAt` (the row's `updatedAt` as read: `409 stale-resource` when the account changed it since); with neither it answers `400`. **Review tools that validated rows without either must be updated.** The trail records the name before and after.

A stored row that cannot be read is never replaced unseen: a reader at scope `platform` sees `{ userId, unreadable: true }`, and a decision on it needs `replaceUnreadable: true` (its former trail and agreement are lost).

## Decision notices

From 2.0.0-rc.94 (upcoming). A decision about a developer's app (`approve`, `submission/approve`, `submission/reject`, `unvalidate`, `suspend`, `resume`, when it changed the row), or a change of status of a publisher account that entered the developer space itself (it accepted the developer terms, asked for a validation, or holds a developer app), made **on the account's home core**, leaves:

- an event in the account: `oauth-app/decision` on the app's stream, or `oauth-publisher/decision` on the developer space stream, `{ act, clientId?, status, level?, reason, applied?, at }`, with `createdBy` and `modifiedBy` both `system`;
- one mail to the account, template **`oauth-review-decision`** (en and fr), switch **`services.email.sendOauthReviewDecision`** (on by default), template name `services.email.oauthReviewDecisionTemplate`.

Neither names the reviewer: **write the reason for the developer and the app's team to read.** A decision taken on another core is valid but leaves nothing in the account and sends no mail, so take decisions on the account's home core (the portal sends the submission acts there anyway). A decision about any other account is recorded only. Every act answers `notified: { event, mail }`; the answer waits a few seconds at most for the mail (past that it says `mail: false` and the send goes on, logged). An account without its `:_cmc:apps` stream gets no notice event (logged); the decision stands.

**The mail template.** A deployment whose templates were seeded before 2.0.0-rc.94 does not have `oauth-review-decision`: add it with `bin/mail.js templates set` from `components/mail/templates/oauth-review-decision/` (`en` and `fr`), or, with `method: mandrill`, create a template of that name in your Mandrill account. Its variables are `USERNAME`, `SERVICE_NAME`, `PUBLISHER` (`true` for a publisher decision), `APP_NAME`, `CLIENT_ID`, `ACT`, `STATUS`, `LEVEL`, `DECISION` (the decision in English words), `REASON`, `APPLIED`, and one flag per act (`ACT_APPROVE`, `ACT_APPROVE_SUBMISSION`, `ACT_REJECT_SUBMISSION`, `ACT_UNVALIDATE`, `ACT_SUSPEND`, `ACT_RESUME`) and per publisher status (`STATUS_VALIDATED`, `STATUS_SUSPENDED`, `STATUS_PENDING`, `STATUS_NONE`), `true` for the decision's own, so that a template words the decision in its own language. `APP_NAME` and `REASON` are free text: let the template escape them. See [Email configuration](/customer-resources/emails-setup/).

## What developers may register

The policy lives in the configuration, platform-wide:

| Key | Default | Meaning |
|---|---|---|
| `oauth.clientRegistration.mode` | `curated` | `delegated` opens the developer API ([registration modes](/customer-resources/oauth-app-review/#registration-modes)) |
| `oauth.clientRegistration.whoMayRegister` | `validatedPublishers` | or `anyAccount` |
| `oauth.clientRegistration.levels.<level>` | everything allowed | what an app of each level may do ([per-level policies](/customer-resources/oauth-app-review/#per-level-policies)) |
| `oauth.clientRegistration.audiences` | `[]` | 2.0.0-rc.94: the resource URLs a developer's app may name, each an absolute `https` URL or the per-account form `https://{username}.<host>/...`, compared as written. **Empty: no developer can register an app** (every app names an audience); the boot warns in mode `delegated`. Clients the operator registers and metadata-document clients are not concerned. Configuration files only |
| `oauth.clientRegistration.limits` | `appsPerAccount: 20`, `creationsPerDay: 5` | per account; configuration files only |
| `oauth.developerTerms` | `{ url: null, version: null }` | terms a developer accepts (both or neither; `url` https); a new `version` is accepted again before the next create or submit; configuration files only |
| `services.email.sendOauthReviewDecision` | `true` | the decision mail (2.0.0-rc.94) |

`mode`, `whoMayRegister` and `levels` can also be held in the [platform store](/customer-resources/platform-configuration/#keys-the-platform-store-holds) (from 2.0.0-rc.93). An audience removed from the list does not change apps already registered, but a submission naming it can no longer be approved (`audiencesOutsideBound`).

## Audit

Every act is recorded in the [platform trail](/customer-resources/admin-audit/) of the core that served it (who acted with which grant, the client or publisher, status and level before and after, the reason, the digest given, for a submission its event and the reviewed fields changed, and from 2.0.0-rc.94 `notified`), in the acting administrator's own trail and, when that account is on this core, in the trail of the client's owner (`oauth.client.reviewed`) or of the publisher (`oauth.publisher.reviewed`). There the actor is named `platform-administrator`, never the reviewer's account. The reads of platform rows are not recorded; a submission read is (it reads an account).
