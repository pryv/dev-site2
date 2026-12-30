---
title: 'Cross-account Messaging & Consent (CMC)'
description: How to use CMC, Pryv.io's protocol for federated cross-account consent, chat and system notifications between two user accounts on any platform.
---


This guide describes how to use **CMC** — Pryv.io's built-in protocol for federated, cross-account consent, chat and system notifications. With CMC, two Pryv accounts (which may live on different platforms) can mutually issue and receive data-grants, exchange chat messages, and send system alerts — all on top of standard Pryv events / streams / accesses.

It complements the [Consent request guide](/guides/consent/), which covers the classical single-account consent flow (one app obtaining an access token on one user's account). CMC is what you reach for when consent flows BETWEEN two end-user accounts.

## When to use CMC

Use CMC when:

- Two **end-user accounts** need to share data (e.g. a patient grants their doctor read access to selected streams; a study collector receives data from N participants).
- The data flow is **bi-directional** — chat exchanges, system alerts back-and-forth — not just one-shot reads.
- You want **scope changes** (widening / narrowing the data-grant) to be a first-class user action with audit trail.
- The two accounts may be on **different Pryv.io platforms** (federated). The plugin handles the inter-platform HTTPS plumbing for you.

If your use-case is "one app authenticating to one user's account", stick with the standard [access-request flow](/reference/#authenticate-your-app).

## Concepts

A CMC interaction always involves **two parties**:

- **Requester** — the actor asking for consent (e.g. the doctor's app, a study collector, a research institution).
- **Accepter** — the data-owner whose account is being asked.

The handshake creates **two paired accesses**:

- A **data-grant** access on the accepter's account, issued to the requester. Carries the offer's permissions (e.g. `fertility:read`).
- A **back-channel** access on the requester's account, issued to the accepter. Carries delivery rights for chat and system messages flowing in the reverse direction.

Together these two accesses form a **CMC consent**. Either party may revoke at any time.

### Delegable data-grants (`shared` vs `app`)

By default the data-grant is a Pryv `shared` access, which **cannot** call the
`accesses.*` methods. If the approved requester needs to **re-delegate**
least-privilege, individually-named access to the services acting on its behalf
(e.g. an orchestrator that hands each downstream participant its own scoped,
audited access), the request can opt into an **`app`** data-grant by setting
`request.accessType: "app"` on the offer (default `"shared"`):

```jsonc
{ "type": "consent/request-cmc",
  "content": {
    "request": {
      "title": {"en": "…"}, "description": {"en": "…"}, "consent": {"en": "…"},
      "permissions": [ { "streamId": "body", "level": "manage" } ],
      "accessType": "app"       // default "shared" — "app" makes the grant delegable
    } } }
```

An `app` data-grant can `accesses.create` **sub-accesses whose permissions are a
subset of the grant**, so the requester can issue a distinct, named access per
downstream actor (writes attribute to that named access in the owner's audit
trail). A `shared` grant stays non-delegable. Requires open-pryv.io ≥
`2.0.0-rc.9`. With the `@pryv/cmc` helper, pass `accessType` to `createInvite`
(see [Lib-js helpers](#lib-js-helpers)).

A group that shares one account (a practice, a research team, a bridge) can let
its core create these sub-accesses for each of its members, named after them,
without running a backend: see [Group accounts](/guides/group-accounts/).

### Requiring a verified email

A requester that must be able to reach the person can make a proved email address a condition of the consent, by setting `request.requireVerifiedEmail: true` on the offer (default `false`; from open-pryv.io 2.0.0-rc.88):

```jsonc
{ "type": "consent/request-cmc",
  "content": {
    "request": {
      "title": {"en": "…"}, "description": {"en": "…"}, "consent": {"en": "…"},
      "permissions": [ { "streamId": ":system:email", "level": "read" } ],
      "requireVerifiedEmail": true
    } } }
```

- **The offer must ask to read the address**: `:system:email` at `read`, flagged `mandatory` when `allowUserChoice` is set. An offer that does not is refused when written (`error.data.id: 'cmc-invalid-event-content'`). A membership offer cannot carry the requirement. Set it when you create the invite: the link carries the offer as it was then.
- **The core of the accepting account enforces it** when the grant is made. While the account's primary address is not [proved](/guides/email-verification/#reading-the-status-back), the accept ends `failed` with `content.failure.reason: 'cmc-verified-email-required'`: nothing is granted, the core sends nothing to the requester, and the link stays usable, so a new accept works once the address is proved.
- **The address is that of the account the accept is written on**, also when a [delegate](/guides/account-delegation/#consent-given-by-a-delegate) accepts for an account it manages: the delegate's own address does not count.
- **Detecting support.** A platform that enforces it has `features.cmcRequireVerifiedEmail: true` in its [service information](/reference/#service-info). An earlier core stores the field and ignores it.
- **It is not a guarantee to the requester, even with the flag.** The condition is enforced on the accepter's side: it stops ordinary clients and guides the person, but a person determined to can answer a link with a grant made by hand. What to act on is what the grant reads, each time you use the address: the address and its [`verification/email` event](/guides/account-fields/), which the accepting core derives when it is read. The accept says nothing about the proof.
- **It is a condition of the accept, not of the relationship.** A later change of address, a scope update and a consent already given are not checked. Read `verification/email` when you use the address.

The reference authentication page, [app-web-user-account](https://github.com/pryv/app-web-user-account), helps the person prove the address on the consent screen: see [email verification](/guides/email-verification/#when-a-consent-requires-a-verified-address). With the `@pryv/cmc` helper, pass `requireVerifiedEmail` to `createInvite`.

## Streams reserved by the plugin

The plugin auto-provisions a small reserved namespace on every account on first CMC use:

```
:_cmc:                      reserved root
  :_cmc:inbox               one-shot lifecycle delivery (consent/* events from peers)
  :_cmc:apps                parent of user-creatable app scopes
    :_cmc:apps:<app-code>   user-creatable, one per app
      <user-defined paths>  e.g. :study-A, :campaign-2026
        :chats              auto-created at acceptance time
          :chats:<peer>     one chat thread per peer
        :collectors         auto-created at acceptance time
          :collectors:<peer> one system channel per peer
  :_cmc:_internal           plugin-internal hidden region (capability mint, retry queue)
```

Apps must NEVER write to `:_cmc:_internal:*`. They write to their own `:_cmc:apps:<app-code>:*` streams; the plugin handles everything inside `:_cmc:_internal:*` and `:_cmc:inbox`. No access, the personal one included, can create or update an access with a permission under `:_cmc:_internal` (`403 forbidden`, `error.data.id: 'cmc-protected-stream-grant'`, and `accesses.checkApp` answers the same; app and shared accesses from open-pryv.io 2.0.0-rc.99, every access from 2.0.0-rc.110), and an access that already holds such a permission reads nothing through it: these streams and their events are never listed nor returned, to any access, whether account delegation is turned on or off. The one exception is the invite link's own access, which reads its offer. No token, a personal one included, can create an event in an invite's offer stream or move one in or out of it (`403`, `cmc-protected-event-write`): the plugin writes the offer itself (see [Who the counterparty is](#who-the-counterparty-is-identity-bound-to-its-endpoint)).

**Read on `:_cmc:inbox` is holding every grant.** Each accept that arrives in `:_cmc:inbox` carries the data grant's endpoint, token included (`grantedAccess.apiEndpoint`, which `waitForAccept` reads). An access with `read` on `:_cmc:inbox` therefore holds every data grant the account has received. Grant it only to an app you would trust with all of them.

**An offer cannot ask for these streams** (from open-pryv.io 2.0.0-rc.53). A `consent/request-cmc` whose `request.permissions` names a stream the plugin manages on the accepter's account (`:_cmc:inbox`, the `:_cmc:_internal` subtree, a `chats:<peer>` or `collectors:<peer>` stream, the `:_cmc:apps` root) is refused when written, with `400 invalid-operation` and `error.data.id: 'cmc-invalid-event-content'` (the stream named in `error.data.errors`). The accepter's core refuses such an offer again when accepting it (`content.failure.reason: 'cmc-offer-stream-not-offerable'`, not retried), whatever the requester's core checked. `*` and the accepter's own `:_cmc:apps:<app>[:<path>]` streams stay offerable; either one includes the chat and collector streams of every relationship under it, which the consent screen should make plain. On earlier releases such an offer was accepted, and only the order of two permission entries kept the accepter's inbox unreadable to the requester. From 2.0.0-rc.110, a consent offer, scope request or scope update naming a stream of account delegation's internal subtree (`:_delegation:_internal…`) is refused like one naming these streams.

**An offer grants positive access only.** The accepter's core has always refused an offer carrying an exclusion mask (`level: 'none'` in `request.permissions`) when accepting it (`content.failure.reason: 'cmc-offer-invalid-permissions'`). From open-pryv.io 2.0.0-rc.110 such a `consent/request-cmc` (other than a membership request) is also refused when written (`400`, `cmc-invalid-event-content`), so the requester learns it at once instead of from every accept. The patient can still mask a stream of the grant after accepting.

**What an offer says about its requester is bounded** (from open-pryv.io 2.0.0-rc.100). In a `consent/request-cmc`, `requesterMeta` holds at most 200 characters for `displayName`, `appId` and `username`, 2048 for `appUrl`, 253 for `host`, 1000 for any other string, and 8 KB of JSON in all; larger is refused when written (`cmc-invalid-event-content`). Offers already written, and those of another core, are read as before.

**No token writes in `:_cmc:_internal`** (from open-pryv.io 2.0.0-rc.100). Creating an event there, or moving one into it (the retry queue, the member records, the responses of an invite), is refused with `403 forbidden` and `error.data.id: 'cmc-protected-event-write'` for every token, the account owner's personal token included, as it already was for app and shared tokens. An invite's own access still writes its responses. On earlier releases a personal token could store such an event; the plugin never acted on it.

**No token changes the streams of `:_cmc:_internal` either** (from 2.0.0-rc.110). No token, a personal one included, can rename, move, delete or create a stream there, whether account delegation is turned on or off. Where the plugin's own refusal already applied it is unchanged (`cmc-reserved-stream`, `cmc-reserved-stream-undeletable`); any other `streams.update` or `streams.delete` of one of these streams answers `unknown-resource`, and a `streams.create` under one, or a move into one, `unknown-referenced-resource`, as for a missing stream. The namespace root holding the region cannot be moved, trashed nor deleted (`403`). An attachment, a preview or a series of an event in these streams answers `404 unknown-resource`, as for a missing event, to every access. The invite link's own access still writes its answer into its own responses stream. On earlier releases a personal token could rename these streams.

## Event types

CMC types follow the Pryv `<class>/<format>` convention. Implementation formats are suffixed with `-cmc` so the [data-types directory](/event-types/) groups CMC entries together within shared classes.

| Type | When you write it |
|---|---|
| `consent/request-cmc` | Requester writes to start a request. The plugin mints a capability URL. |
| `consent/accept-cmc` | Accepter writes to accept (carries the capability URL from the request). |
| `consent/refuse-cmc` | Accepter writes to refuse. |
| `consent/revoke-cmc` | Either party writes to revoke an established consent. |
| `consent/invalidate-link-cmc` | Requester writes to close an open-link invite to new accepters (see [Closing an open link](#closing-an-open-link)). |
| `message/chat-cmc` | Either party writes a chat to their per-peer chat stream. |
| `notification/alert-cmc` | Either party sends a system alert (level + title + body). |
| `notification/ack-cmc` | Acknowledge a previously-received alert. |
| `consent/scope-request-cmc` | Collector proposes a scope change. |
| `consent/scope-update-cmc` | User-side accepts / applies a scope change. |
| `consent/back-channel-cmc` | Plugin-internal handshake step. Apps don't write these. |
| `consent/relationship-cmc` | Never: the requester's core writes one per accepted relationship (see [Who accepted](#who-accepted-the-relationship-record)); apps read it. |

`consent/back-channel-cmc` is not app-facing: the plugin emits and consumes it transparently as part of the handshake. `consent/relationship-cmc` (from open-pryv.io 2.0.0-rc.97) is written by the server only: a client create is refused with `cmc-protected-event-write`. Its schema, and the `from` and `sentBy` fields of `message/chat-cmc`, are in the [event-types directory](/event-types/) from catalogue 1.5.0, which open-pryv.io 2.0.0-rc.97 bundles; a core of an earlier release accepts them as it does any content the catalogue does not describe. The pseudonymous `sentBy` of a [group's reply](/guides/group-accounts/#what-a-reply-discloses-memberattribution) (`pseudonym`, `disclosure`) comes with catalogue 1.6.0, which open-pryv.io 2.0.0-rc.99 bundles.

## The handshake — a worked example

Imagine **Alice** (a study participant) wants to grant **Bob** (a research collector) read access to her `fertility` stream, with chat enabled.

**1. Alice creates an app-scope stream.** Once per app:

```js
await aliceConn.api([{ method: 'streams.create', params: {
  id: ':_cmc:apps:my-study', parentId: ':_cmc:apps', name: 'My Study'
}}]);
// Optionally a per-request sub-path for finer-grained scoping:
await aliceConn.api([{ method: 'streams.create', params: {
  id: ':_cmc:apps:my-study:cohort-2026', parentId: ':_cmc:apps:my-study', name: 'Cohort 2026'
}}]);
```

**2. Alice writes the consent request.** This triggers the capability mint:

```js
const res = await aliceConn.api([{ method: 'events.create', params: {
  streamIds: [':_cmc:apps:my-study:cohort-2026'],
  type: 'consent/request-cmc',
  content: {
    to: null,                               // recorded, never routed: the capability URL is the hand-off
    capabilityRequested: true,
    request: {
      title:       { en: 'Cohort 2026 — share fertility data' },
      description: { en: 'Sharing fertility data with the cohort 2026 research team.' },
      consent:     { en: 'I consent to share my fertility data for cohort 2026 research.' },
      permissions: [ { streamId: 'fertility', level: 'read' } ]
    },
    requesterMeta: { username: 'alice', appId: 'my-study' }
  }
}}]);
const triggerId = res[0].event.id;
```

The plugin stamps `content.capabilityUrl` on the trigger event within milliseconds. Alice's app reads it back and shares it with Bob (via email, QR code, etc.).

**Where the request is written: the invite's app scope.** The offer the link serves names the requester's app scope in `originStreamId`. Both accounts anchor the relationship under it (anchor streams, chats, collectors, `appCode`, `scopeStreamId`), so it decides where chat and system messages meet. From open-pryv.io 2.0.0-rc.102 the server always sets it; a value written in the request's content is dropped.

- **On a `:_cmc:apps:<app>[:<path>]` stream** (the usual case, as above, with any token allowed to write there): that stream is the scope. `requesterMeta.appId` is display metadata only.
- **On any other stream, with the account's personal token:** the scope is `:_cmc:apps:<requesterMeta.appId>` (the owner may name any of its apps), on both sides. `requesterMeta.appId` must then be an app code: lower-case letters, digits and `-`, at most 100 characters, not `chats` or `collectors`. Missing or malformed, the write is refused with `400 invalid-operation` and `error.data.id: 'cmc-capability-request-app-id-invalid'`.
- **On any other stream, with any other token** (an app or shared access, a relationship or membership access): refused with `400 invalid-operation` and `error.data.id: 'cmc-capability-request-app-scope-required'`. Write it on the app's `:_cmc:apps:*` stream.

Nothing is stored or minted on a refusal. Before that release, a request written outside `:_cmc:apps:*` was taken from any token, and its offer carried the `originStreamId` its content held, which the requester's core then took as the invite's scope. To withdraw an invite (`consent/invalidate-link-cmc`), write on its scope or an ancestor of it. An invite link minted by an earlier release for a request on no `:_cmc:apps:*` stream names no scope: an accept of it is anchored under `:_cmc:apps:unknown` on the requester's side (the scope is never taken from the accept's own fields).

**3. Bob accepts via the capability URL:**

> Bob's `bobConn` must be authenticated with a **personal** access token. Pryv.io rejects `consent/accept-cmc` writes from app- or shared-access tokens (`400 invalid-operation` + `error.data.id === 'cmc-accept-requires-personal-token'`) because the trigger event is treated as the user's authoritative consent — the personal-token requirement enforces user-presence at the moment of acceptance. Apps that hold only an app/shared token use the [accept hand-off](#accept-hand-off-app-without-a-personal-token) below; the lib helper opens an auth page where Bob signs in and the trigger is written with the fresh personal token.

> **The accesses the plugin mints write only their own consent type** (from open-pryv.io 2.0.0-rc.102). The invite link's capability access delivers the accept, and the relationship access (the peer's token on an account, `role: counterparty`) delivers the scope-update notice; neither may write any other `consent/accept-cmc` or `consent/scope-update-cmc`. Such a write is refused with `400 invalid-operation` and `error.data.id: 'cmc-accept-requires-personal-token'`, and nothing is stored. Before, a relationship access holding `contribute` on a stream could store an accept there, handled as one by the account. On `:_cmc:inbox` the same write now answers this id (it was `cmc-event-type-not-allowed`). A relationship access (counterparty or membership) may not write a `consent/refuse-cmc` either: on any stream other than `:_cmc:inbox` it is refused with `400 invalid-operation` and `error.data.id: 'cmc-event-type-not-allowed'` (on the inbox it already was). No flow has the peer write a refusal; the account's own accesses, app accesses included, write refuses as before.

> **A delegate may accept for an account it manages.** With [account delegation](/guides/account-delegation/), a carer's delegate token for the managed account counts as personal and may write this `consent/accept-cmc` (open-pryv.io 2.0.0-rc.30 or later). The data grant then records the delegation, the accept event carries a server-stamped `content.approvedBy`, and removing the delegate withdraws the grant with a `consent/revoke-cmc` to the requester. See [Consent given by a delegate](/guides/account-delegation/#consent-given-by-a-delegate).

```js
await bobConn.api([{ method: 'events.create', params: {
  streamIds: [':_cmc:apps:my-study'],   // Bob's local app-scope stream
  type: 'consent/accept-cmc',
  content: { capabilityUrl, accessName: 'cmc-cohort-2026' }
}}]);
```

`accessName` is optional (the default is `cmc:<app-code>:<username>@<host>`); a name of the shapes the plugin reserves is refused, see [Reserved access names](#reserved-access-names).

The plugin on Bob's side:
- reads the offer via the capability,
- mints a **data-grant access** on Bob's account (with `fertility:read` + the chat / system anchor permissions),
- delivers `consent/accept-cmc` back to Alice's `:_cmc:_internal:responses:<capId>` stream.

**4. Alice's side automatically:**
- mints the **back-channel access** for Bob,
- provisions the chat / collectors anchor streams,
- POSTs `consent/back-channel-cmc` to Bob's `:_cmc:inbox` (so Bob's data-grant gets the back-channel apiEndpoint stamped on it),
- mirrors a copy of the accept event onto Alice's own `:_cmc:inbox` so Alice's app sees it.

Alice's app subscribes to `:_cmc:inbox` to be notified:

```js
const aliceConn2 = new pryv.Connection(aliceApiEndpoint);
const monitor = aliceConn2.monitor({ streams: [':_cmc:inbox'] });
monitor.on('event', (event) => {
  if (event.type === 'consent/accept-cmc' && event.content?.from?.username === 'bob') {
    console.log('Bob accepted! Data-grant URL:', event.content.grantedAccess.apiEndpoint);
  }
});
```

A scoped subscription or a scoped webhook on `:_cmc:inbox` works as well (from open-pryv.io 2.0.0-rc.104), see [Scoped listeners on the inbox](#scoped-listeners-on-the-inbox).

`content.from = { username, host }` is written by the sending core (never by its app) and the arrival is bound to the access it was written with, so it identifies the account that holds that access on yours: an app of the sender cannot forge it. From open-pryv.io 2.0.0-rc.99, the identity a relationship records is also checked against the named host when the relationship is made (see [Who the counterparty is](#who-the-counterparty-is-identity-bound-to-its-endpoint)). What a group's core asserts about one of its members (`member: { username, host }`) is that core's claim, checked by the member's own core when the membership was requested, not by yours.

After the handshake, both sides have:
- a chat stream `:_cmc:apps:my-study:cohort-2026:chats:<peer-slug>`,
- a system channel `:_cmc:apps:my-study:cohort-2026:collectors:<peer-slug>`,
- the access pair pre-wired for bi-directional delivery.

### Reserved access names

The plugin names a relationship's accesses from the app code and the counterparty: the data grant `cmc:<app-code>:<username>@<host>` (`cmc-member:<app-code>:<username>@<host>` for a [membership](/guides/group-accounts/)) and the back-channel `cmc-back-channel-…`. Since anyone can compute these names, no client gives them. From open-pryv.io 2.0.0-rc.115 (**breaking for clients that name accesses in these shapes**), a name starting with `cmc-back-channel-`, or of the form `cmc:<x>:<y>@<z>` or `cmc-member:<x>:<y>@<z>`, is refused with `400 invalid-operation` and `error.data.id: 'cmc-reserved-access-name'`:

- by [`accesses.create`](/reference/#methods-accesses-accesses-create), and by [`accesses.update`](/reference/#methods-accesses-accesses-update) when it changes the name (an update that keeps the stored name passes; accesses already stored under such names are untouched);
- on an accept trigger's `content.accessName` (`consent/accept-cmc`), and nothing is stored;
- on an access request's `cmcInvites[].accessName` ([`POST /reg/access`](#consent-invites-in-the-authorisation-request)), and no request is created.

This holds for every token, the personal one included, whether such an access exists or not. Choose your own name in another shape (`cmc-cohort-2026` or `my-app-grant` are fine). Before, `409 item-already-exists` told any access allowed to create accesses whether the account had that relationship, and an access created first under a back-channel name made that relationship's accept fail on the requester's side. With lib-js, `cmc.isReservedAccessName(name)` applies the same rule, and `acceptInvite`, `acceptMembership` and `requestAcceptUrl` throw `CmcError` `cmc-reserved-access-name` before anything is written.

### Scoped listeners on the inbox

From open-pryv.io 2.0.0-rc.104, the inbox copy, written by Alice's core and not by an API call, notifies Alice's scoped listeners like an API write of the same event: a socket.io connection holding a [scoped subscription](/reference/#scoped-subscriptions-websockets) on `:_cmc:inbox` receives `notificationsChanged` with its key, once, and so does a [webhook with `scopes`](/guides/webhooks/#scoped-notifications) covering it; a scope that does not cover the inbox, or whose access has no permission on it, is not told. So a scoped subscription is an alternative to `monitor`:

```js
socket.emit('subscribe', { key: 'inbox', kind: 'events', query: { streams: [':_cmc:inbox'] } }, (ack) => {});
socket.on('notificationsChanged', ({ keys }) => {
  if (keys.includes('inbox')) { /* read the new :_cmc:inbox events (events.get, modifiedSince) */ }
});
```

- **The other events the core writes or stamps itself** are notified the same way: the status of a trigger (`delivered`, then `completed` or `failed`), an invite marked accepted or revoked, a relationship record, a revoke arrival, the local record of a scope update, a group's member-sweep record.
- **More stamps from open-pryv.io 2.0.0-rc.106:** a scope request marked `accepted` or `refused` when it is answered, the outcome of a scope update recorded on its trigger before the delivery to the peer, an accept marked replaced when a retried delivery finds a newer one, and a group's stale relationship record marked `ended` when a member asks for an access to a patient the group no longer has a relationship with.
- **One notification per status stamp:** one request can yield two or three `notificationsChanged` (or webhook calls) for the same scope.
- **A notification carries the matched scope keys only**, never the event: read the stream to get it. The scopes are checked against the listener's access as for an API write.
- **Before that release** the inbox copy notified nothing: a scoped listener missed accepts, and an unscoped one saw only the `eventsChanged` of the status updates that followed. The other writes sent the coarse `eventsChanged` only, or nothing. Unscoped socket.io listeners and unscoped webhooks may now get more `eventsChanged` than before.

### When the accept reads `completed`

From open-pryv.io 2.0.0-rc.100 (**behaviour change, no wire change**) Alice's core handles an accept delivered through an invite link **before** it answers the delivery, for up to 5 s (past that it answers and finishes in the background, as before). So when Bob's trigger reads `completed`, a single-use link normally already reads `consumed` ([`access-info`](/reference/#access-info) of the link, `clientData.cmc.capability.state`), the invite `accepted`, and the back-channel is in place.

- **Before**, the answer went first, and the link could still read `open` for a moment after the accept completed (seconds on a core that had just restarted). A second accepter was refused in that window all the same: it was a display lag only.
- **Poll briefly** when you check the link or the invite right after an accept: with a requester core of an earlier release, or a slow one (past the 5 s), `consumed` can still follow `completed` by a moment.
- Accepting can take slightly longer on Bob's side, since it now includes Alice's core handling. A waiting delivery holds one of Alice's account in-flight call slots (and one of the link's access) for up to the 5 s; at most 6 deliveries per account wait at a time in one API process, the next ones are answered at once as before.
- An accept Alice's core refuses (identity or grant check) is still answered `201`: the outcome is recorded on Alice's side only.
- **A redelivered accept whose earlier answer was lost** (a cut connection, a timeout, a 5xx), meeting a consumed link while Bob's grant has no back-channel yet, no longer deletes the grant: the earlier delivery may be the one that consumed the link. The trigger is retried with the failure reason `cmc-handler-accept-awaiting-pairing` (retryable) and completes once the back-channel arrived. A grant still unpaired when the retries run out is released, as for any final failure (see [Retries and the retry loop](#retries-and-the-retry-loop)).

**Counterparties on the same core.** When both accounts are on the same core, that core reaches the other side in-process, without a call to its own public URL. From open-pryv.io 2.0.0-rc.100 this holds for the scope-update notice of `accesses.update`, the revocation notice of a delegation detach and the [group-member sweep](/guides/group-accounts/), as it already did for the revocation of `accesses.delete`: a core that cannot reach its own public URL (or whose peer rules refuse it) no longer loses those notices. An in-process delivery answers as the HTTP route does: a body that is not JSON `400 invalid-request-structure`, any other failure that is not an API error `500 unexpected-error` without its message (logged).

## Who the counterparty is: identity bound to its endpoint

From open-pryv.io 2.0.0-rc.99, each core checks who the other side is before it acts on the handshake. Each party names itself (`user@host`) in content it writes: the requester in the offer the accepter reads through the link (`requesterUsername`, `requesterHost`), the accepter in the accept (`from`) the requester receives. Before that release this name was taken as written, so a server could present itself as an account of another host. A core now takes it only when the endpoint the traffic uses (the invite link on the accepter's side, the granted `apiEndpoint` on the requester's side, later the back-channel endpoint) is the one the named host's platform gives that user: its `api` URL template with `{username}` replaced, compared on scheme, host, port and path.

| Named host | Where the `api` template comes from |
|---|---|
| The core's own platform (its identity host) | The core's own `service.api`, without a call. Covers accounts of the same core and of other cores of the platform. |
| Pinned in [`cmc.trustedPeers`](#for-platform-operators-cmctrustedpeers) | The pin, without a call. |
| Any other host | Its service information, read at `https://<host>/reg/service/info`, then `https://reg.<host>/service/info`, without credentials and through the same guards as every call to a counterparty. The template must sit on that host (path style, `https://<host>/<path>/{username}/`) or be `https://{username}.<host>/` (a host `x.<domain>` is accepted for `{username}.<domain>`). Results are kept 10 minutes. |

What else is checked:

- **On the requester's side, the grant itself.** Endpoint equality names the account, not the token. Before an incoming accept records, heals or re-pairs a relationship, the requester's core reads [`access-info`](/reference/#access-info) with the granted token and requires the grant the accepter's core minted for this account: `clientData.cmc.role` `counterparty` (or `member` for a [membership](/guides/group-accounts/#joining-a-group)), `clientData.cmc.counterparty` naming this account (every 2.0 release stamps both), and the account it opens being the named accepter. So whoever holds an invite link cannot record a relationship in another account's name on a grant that account gave them, nor re-pair an existing relationship onto it. This is one more `access-info` read per incoming accept.
- **The offer must sit in its own offer stream.** The accepter's core refuses an offer read through a link whose event is not in that link's own offer stream, where the requester's core mints it: an event of the offer's type written elsewhere and read through a shared access is not an offer. The offer's identity fields (`requesterUsername`, `requesterHost`, and `requesterUserId` for a membership) are always stamped by the requester's core, never taken from the trigger; a `consent/request-cmc` with `capabilityRequested: true` is refused when that core cannot read its own account's identity.
- **The verified endpoint is recorded.** New grants and back-channels carry `clientData.cmc.counterparty.verifiedEndpoint` (server-owned, like the rest of `clientData.cmc`). A back-channel on another endpoint than the relationship's is refused. A newer accept of the same account ends an older grant of the same relationship (see [Revoking](#revoking)) only when both name the same endpoint; a grant recorded without any endpoint (never paired, made before this release) is left in place until it is revoked.
- **What your app shows.** The `from` of an accept, on the trigger and on the inbox mirror, is an identity the core checked, not a value a peer wrote. On a consent screen, show the requester as the offer's `requesterUsername` on `requesterHost`: the accepter's core accepts only an offer whose named requester owns the link, and refuses the others before anything is granted.

**Limits.** The trust anchor is the DNS and TLS of the named host: a core is trusted about its own users, never about another host's; a malicious core can still speak for its own accounts. A peer core of an earlier release does not make these checks on its side. Relationships recorded before a core ran this release are not verified again; an older grant is verified when its back-channel next arrives.

### Failure reasons

Nothing is provisioned, minted, recorded or delivered when a check fails.

| Id | Where | Retried |
|---|---|---|
| `cmc-counterparty-unverified` | On the accept trigger (`content.failure.reason`), and on the requester's core when an accept arrives: the claimed identity is not the one the endpoint belongs to. `failure.detail = { claimed, endpoint, cause }` (the endpoint without its token), `cause` one of `invalid-claim` (malformed name, or an endpoint with a query or a fragment), `service-info-invalid`, `host-not-anchored` (the host's template is not on that host), `endpoint-mismatch`, `destination-refused` (the lookup may not be called), `no-verifier`. | No |
| `cmc-counterparty-verification-unavailable` | Same places: the named host's service information could not be read (timeout, network error, 5xx, 404 at both URLs). | Yes, by the [retry loop](#retries-and-the-retry-loop); or accept again later |
| `cmc-capability-offer-not-minted` | On the accept trigger: the event read through the link is not in that link's offer stream. `failure.detail = { offerEventId, streamIds }`. | No |
| `cmc-incoming-accept-grant-mismatch` | On the requester's core when an accept arrives: the granted access is not the one minted for this account (`failure.detail.cause`: `role`, `not-for-this-account`, `other-account`, `token-invalid`, `invalid-endpoint`, `destination-refused`, `no-confirmer`). An existing relationship keeps its pairing. | No |
| `cmc-incoming-accept-grant-unreadable` | Same place: the check could not be made (the accepter's core unreachable, 5xx, 408 or 429, an unreadable answer). | Yes |
| `cmc-back-channel-endpoint-mismatch` | On the accepter's core when a back-channel arrives: it names another endpoint than the one the relationship's counterparty was verified on. | No |
| `cmc-mint-identity-unavailable` | API error on `events.create` of a `consent/request-cmc` with `capabilityRequested: true` (`400 invalid-operation`): the core could not read its own account's identity. Nothing is stored. | Write it again |
| `cmc-protected-stream-grant` | `403 forbidden` on `accesses.create` / `accesses.update` / `accesses.checkApp`: an access (the personal one included, from 2.0.0-rc.110) named a stream under `:_cmc:_internal`. | No |

### For platform operators: `cmc.trustedPeers`

A stock core answers both well-known URLs, so peers of earlier releases keep working. A platform is refused by verifying cores (`cmc-counterparty-unverified`, or `cmc-counterparty-verification-unavailable` while unreachable) when its service information is at neither URL (a reverse proxy with a path prefix), when its identity host is not the host of its `api` template, or when your core cannot reach it (a closed network). To admit such a platform, pin it in each core's configuration file:

```yaml
cmc:
  trustedPeers:
    - host: health.example.org
      api: https://api.example.org/pryv/{username}/
```

- `host` is the host as the peer names itself (with its port, if any); `api` its URL template, holding `{username}` once, `https` (`http` only with `cluster.allowInsecurePeerUrl`). The list is checked at boot; the default is `[]`.
- A pin replaces the lookup for that host; the endpoint must still be the pin's.
- It is the only way to admit a non-standard platform: there is no switch that turns the check off.
- A peer on a private network also needs its host in `cmc.allowedPrivateHosts`, as for every call to a counterparty.
- From open-pryv.io 2.0.0-rc.103, `cmc.trustedPeers` and `cmc.allowedPeerHosts` can also be held once for every core in the [platform store](/customer-resources/platform-configuration/#cross-account-messaging-delegation-shared-secrets-setup) (owner only, with a recent second factor), as can the member access budgets and lifetimes of group accounts; `cmc.allowedPrivateHosts` stays in each core's files.

## Sending chat messages

To chat, write `message/chat-cmc` to your per-peer chat stream:

```js
const cmc = require('@pryv/cmc');
const peerSlug = cmc.counterpartySlug({ username: 'bob', host: 'pryv.example' });
const myChatStream = cmc.chatStreamUnder(':_cmc:apps:my-study:cohort-2026', peerSlug);

await aliceConn.api([{ method: 'events.create', params: {
  streamIds: [myChatStream],
  type: 'message/chat-cmc',
  content: { content: 'Hello from Alice' }
}}]);
```

The plugin delivers the chat to Bob's matching chat stream within ~100ms. Bob's app subscribes to the same stream-id pattern (with Alice's slug) to read incoming chats.

**Slugs.** A counterparty's slug is `<username>--<host slug>`, the host with every `.` replaced by `-`. Build and read it with `counterpartySlug` and `parseCounterpartySlug` of `@pryv/cmc`, never by splitting on `--`: a name may hold a double hyphen itself (an account `ab--cd`, a punycode host `xn--...`), and from open-pryv.io 2.0.0-rc.100 such a run of two or more hyphens is written with one more, so that the separator is the only run of exactly two (`ab--cd` on `pryv.me`: `ab---cd--pryv-me`). Before that release an account or a platform with such a name could not accept or receive a consent. Every slug and stream id that exists is unchanged. Both platforms of such a relationship must run that release: against an older core the handshake still fails (on the older side), and a grant the newer accepter made stays without its back-channel until then (revoke it, or accept again once the other platform is upgraded). The helpers follow the rule from `@pryv/cmc` 3.28.0.

A delivered chat carries `content.from = { username, host }`, the sending account, stamped by the receiving core from the access the chat arrived with. From open-pryv.io 2.0.0-rc.97 it may also carry **`content.sentBy = { username, host }`**: a member of a [group account](/guides/group-accounts/#replying-to-a-patient) who wrote it, the group being `from`. `sentBy` is set by the platform: a value sent by an app is dropped when the chat is created and kept as stored on update, and a receiving core keeps a delivered one only when it is exactly two plain strings. It is the sending core's claim about its member, as trustworthy as that core. Show it as "sent by" under `from`; a core of an earlier release stores a delivered `sentBy` without that check.

**Do not assume `sentBy.username`.** From open-pryv.io 2.0.0-rc.99, a group chooses what its members' replies disclose ([`memberAttribution`](/guides/group-accounts/#what-a-reply-discloses-memberattribution)): `sentBy` may then be `{ pseudonym }` (`mp_` and 22 base64url characters, a stable id of the member within the group, never an account: show it as "a team member", with a short tag from it if members must be told apart), or absent. A receiving core keeps a delivered `{ pseudonym }` only when it is well formed and the receiving account is not itself a group, and drops it (never refuses the message) otherwise, or when its event-type catalogue does not describe it yet.

**A counterparty changes only the messages it wrote** (from open-pryv.io 2.0.0-rc.99). The other side's access on your account (the back-channel, or the grant the requester's core delivers through) may update, trash or delete a chat or system message (`message/chat-cmc`, `notification/alert-cmc`, `notification/ack-cmc`, the scope request and update), or any event on a `chats` / `collectors` stream, or change its attachments, only when it created that event (its `createdBy`). Otherwise the call is refused with `403 forbidden` and `error.data.id: 'cmc-counterparty-not-author'`, and nothing changes: your own messages, and a group's copies of its members' replies, cannot be changed by the peer. Deliveries between cores are creates only, so no flow relied on it. Access permission levels are unchanged.

**Features gating.** A relationship's `features` are resolved by the server from the offer (`content.request.features`, each one true unless set to `false`); the accept may only narrow them. The resolved pair is recorded on the accept event and on both relationship accesses (`clientData.cmc.features`): read it there, not the existence of a chat stream, to decide whether to offer chat. A relationship without chat has no `chats:<counterparty-slug>` stream and no chat permission on either side (the `chats` parent stays), so a chat write gets `unknown-referenced-resource`, and a counterparty writing a `message/chat-cmc` directly with its relationship token is refused with `403`, `data.id: 'cmc-chat-disabled'`. Relationships accepted before open-pryv.io 2.0.0-rc.38 keep their chat stream; on them sends reject with `cmc-chat-disabled` when `features.chat` is false, surfaced by `cmc.sendChat()` as a `CmcError({ id: cmc.errorIds.CHAT_DISABLED })`. A third feature, `reach` (from open-pryv.io 2.0.0-rc.111), is resolved differently: it is true only when both the offer and the accept set it; see [Relationship reach](#relationship-reach).

## Sending system notifications

System notifications carry richer structure than chats — a level (info / warning / critical), localised title + body, and optionally an ack-request:

```js
const myCollectorStream = cmc.collectorStreamUnder(':_cmc:apps:my-study:cohort-2026', peerSlug);

await collectorConn.api([{ method: 'events.create', params: {
  streamIds: [myCollectorStream],
  type: 'notification/alert-cmc',
  content: {
    level: 'warning',
    title: { en: 'Daily survey reminder' },
    body:  { en: 'You haven\'t submitted today\'s survey yet.' },
    code:  'survey-reminder',
    ackRequired: true
  }
}}]);
```

If `ackRequired` is true, the recipient sends a `notification/ack-cmc` back referencing the alert event-id.

**Features gating.** Mirrors the chat behaviour: `features.systemMessaging: false` on the original invite blocks `notification/alert-cmc` + `notification/ack-cmc` sends with `cmc-system-messaging-disabled`. `consent/scope-request-cmc` and `consent/scope-update-cmc` are protocol-level and remain permitted regardless of the flag.

## Revoking

Either party can revoke the consent at any time:

```js
await aliceConn.api([{ method: 'events.create', params: {
  streamIds: [':_cmc:apps:my-study:cohort-2026'],
  type: 'consent/revoke-cmc',
  content: {
    accessId: backChannelAccessId,         // the local access being revoked (with or without its serial)
    reason: { en: 'study complete' }
  }
}}]);
```

The plugin tears down both sides of the access pair. The chat / collectors history is preserved (events are not deleted) but no further messages will be delivered.

**Who may revoke.** `content.accessId` names the relationship access to end, and the writer must be allowed to end it:

- a personal token (the account owner's, or a delegate's for an account it manages) always may;
- the relationship access itself may, unless its `selfRevoke` feature permission is `forbidden`;
- an app access may end a shared access it created (the [`accesses.delete`](/reference/#methods-accesses-accesses-delete) rule);
- from open-pryv.io 2.0.0-rc.97, an app access holding `contribute` or `manage` on the relationship's scope stream may end that relationship: the access the plugin created for a counterparty is not created by any app, so this is how an app without a personal token leaves a relationship of its scope (a member's app leaving its group, for one). `read` and `create-only` do not suffice, a shared access never qualifies by this rule, and a group's membership seen from the group's side stays an administrator's to end.

**A refused revoke is refused at write** (from open-pryv.io 2.0.0-rc.96): `403 forbidden` with `error.data = { id: 'cmc-revoke-forbidden', accessId }`, and nothing is stored. An allowed revoke is answered `content.status: 'pending'` and carried out after the write (the other core is notified first): read the trigger's final `content.status` (`completed` or `failed`, with `content.failure.reason`) before telling the person the relationship has ended; the `@pryv/cmc` revoke helpers wait for it. On earlier releases a refused revoke was stored and failed afterwards with `cmc-revoke-forbidden` on the trigger; see the [change log](/change-log/) for the retry case this closed.

**Deleted accesses leave a record** (from open-pryv.io 2.0.0-rc.53). Every access the plugin removes (a revoke written by either side or received from the other, a delegation detach) is deleted as [`accesses.delete`](/reference/#methods-accesses-accesses-delete) does: it appears in `accesses.get` with `includeDeletions: true` (name kept, token never), and its webhooks are deleted. A new accept after a revoke creates a new access.

**When the other core cannot be reached** (from open-pryv.io 2.0.0-rc.53). The revoke notice is sent during the request; when the other core cannot be reached (network error, timeout, 5xx), the notice is queued and re-sent by the sender's retry loop after 1, 5 and 25 minutes, about 2 hours, then every 6 hours: 8 re-sends over about 27 hours, after which it is marked `failed-permanent` for the operator. The `consent/revoke-cmc` event then reports `content.deliveryQueued: true` beside `content.peerNotified: false`. A 4xx is the other core's answer and is not retried; a `403 invalid-access-token` means the other side already deleted the access the notice is sent through (it revoked first), so from open-pryv.io 2.0.0-rc.63 it counts as delivered (`content.peerNotified: true`, no `deliveryFailure`). Deleting a relationship access with `accesses.delete`, or a delegation detach, queues its notices the same way. Until the notice lands, the other side's access on your account is deleted (your core ran its teardown) but yours on theirs still stands. The notices sent while an account is being deleted are queued too (from open-pryv.io 2.0.0-rc.63): the deletion does not wait for the other cores, and the notices are held by the core itself, which outlives the account, then re-sent on the same schedule. On earlier releases they were attempted during the deletion, then logged as lost. Nothing is queued when the operator turned the retry loop off (see [Retries](#retries-and-the-retry-loop)). On earlier releases a revoke notice that could not be delivered was not sent again.

**A revoke received from the peer is carried out until done** (from open-pryv.io 2.0.0-rc.102). When the teardown of a `consent/revoke-cmc` that arrived from the other side cannot delete a relationship access (a storage error, or the accesses could not be read), the arrival reads `content.status: 'failed'` with `content.failure.reason: 'cmc-revoke-delete-failed'` and `failure.detail.failedAccessIds`, `failedPairings` and `incomingRevoke: true`, and the retry loop runs it again until the accesses are gone. A handling that threw reads `cmc-dispatch-handler-threw` (it read `delivered`) and is retried the same way. A retry deletes what is left, except an access that a new accept of the same peer re-paired in the meantime: that one serves a new relationship and is kept. A revoke the peer's access wrote outside the inbox is retried too. Before, such a failure was only logged, and the peer's token on your account stayed valid.

**A late notice does not end a relationship accepted again** (from open-pryv.io 2.0.0-rc.53, on both cores). The accept delivered to the requester carries the accepter's `acceptEventId`, and a revoke notice names the accept it ends and when it was issued (`content.acceptEventId`, `content.revokedAt`). A notice that lands after the two accounts accepted the same link again is recorded in the inbox but tears nothing down when it names an earlier accept than the current one, and an access created after `revokedAt` is kept. Such an arrival is marked `content.superseded: 'relationship-re-established'` by the receiving core and is informational: keep your endpoints for that counterparty and scope, and do not present the relationship as withdrawn (`cmc.revocationFromEvent` surfaces it as `superseded`, and `cmc.revocationMatches` returns false for it). With a core of an earlier release on either side, neither field is sent and the notice is handled as before.

**A second accept on the same scope replaces the first** (from open-pryv.io 2.0.0-rc.90, on both cores). A relationship is one counterparty and one scope stream. When the same account accepts a second invite of yours on a scope it already shares with you, the latest accept replaces the first instead of leaving two live grants:

- on the person's core, the earlier data grant is deleted, with the accesses made through it, once your core has taken the new one; its `consent/accept-cmc` records `withdrawal.by: 'replaced'` with `withdrawal.replacedBy = { acceptEventId, accessId }` naming the newer accept and its grant (see the withdrawal record below);
- on your core, the relationship access stays (same `backChannelAccessId`) and now points to the new grant; the earlier invite reads `status: 'revoked'` with `content.replacedBy = { inviteEventId }` naming the newer invite, which reads `accepted`; the accesses you made through the earlier grant are deleted through it;
- no `consent/revoke-cmc` is exchanged for the earlier grant: treat the relationship as continuing on the newer one.

To change the terms of a relationship (wider permissions, `accessType: 'app'`), send one new invite on the same scope: the person's accept replaces the old consent in one step. On a core of an earlier release, or for invites accepted before this rule, two invites can read `accepted` for one `backChannelAccessId`: the one with the latest `acceptedAt` is the live one. The consent offers an OAuth client registers (`cmc:<name>` scopes) follow the same rule: publish each one on its own scope stream, or authorizing one ends the grant of the other (see [OAuth2 scopes](/customer-resources/auth-oauth2/#scopes)).

**The chat and collector streams outlive the relationship.** A revoke, from either side, deletes the relationship accesses but keeps each side's `chats:<peer>` and `collectors:<peer>` streams and their events. Once no relationship access serves that scope and counterparty any more, the account owner may delete them with [`streams.delete`](/reference/#methods-streams-streams-delete): trash, then delete, with `mergeEventsWithParent: false`, which deletes the messages with the stream (from open-pryv.io 2.0.0-rc.72; earlier releases refuse it with `cmc-reserved-stream-undeletable`). An expired relationship access still counts: delete it first. The collector stream also carries your own alerts, scope requests and, when you posted it there, your revoke record: deleting it erases those too, so keep it if you need the trail. A stream trashed but not yet deleted is restored when the same peer accepts again under the same scope. While the relationship lasts they stay undeletable, `mergeEventsWithParent: true` is refused (it would move the messages into the plugin's `chats` / `collectors` parent), and the parents stay reserved.

### Access ids that carry a serial

After an [`accesses.update`](/reference/#methods-accesses-accesses-update), the API gives an access's id as `<base>:<serial>`. From open-pryv.io 2.0.0-rc.100 the consent triggers read both forms:

- **`consent/revoke-cmc`**: the part before `:` designates the access, whatever the serial, an outdated one included: a withdrawal is never refused because the grant was updated meanwhile. The write gate judges that same access, so a writer that may not end it gets `403 cmc-revoke-forbidden` at once.
- **`consent/scope-update-cmc`**: `accessId` is optional. Given with a serial, it must be the access's current one: an id read before a later `accesses.update` or scope update fails with `content.failure.reason: 'stale-access-id'` (`failure.detail = { accessId, currentSerial }`), nothing changed, not retried: read the access again and decide again. Without a serial no version is named.
- **A value that is no reference** (`x:0`, `x:abc`, `x:1e0`, `x:1:2`) designates nothing. A serial is read in plain decimal digits only, by every method that takes an access id.

**On earlier releases** (from 2.0.0-rc.10 for the revoke, 2.0.0-rc.21 for the scope update), the id of an updated access was not found: the revoke trigger failed with `cmc-revoke-counterparty-access-not-found` and the relationship stood, by the accepter, the requester, a group removing a member or a member leaving; the scope update failed with `cmc-scope-update-target-not-counterparty`. `accesses.delete` was not affected. Against such a core, send the part before `:` (`accessId.split(':')[0]`). If your app recorded revocations that failed with that reason, send them again once the platform is upgraded.

### A scope update versions the grant

From open-pryv.io 2.0.0-rc.100 (**behaviour change**), a `consent/scope-update-cmc` that changes the grant's permissions, written on one's own initiative or to accept a scope request, raises the grant's serial as [`accesses.update`](/reference/#methods-accesses-accesses-update) does. Until then it wrote in place: the id did not change and the version before was lost.

- **What changes on the grant.** Its id becomes `<base>:<serial + 1>`; the version before is in its history (`accesses.getOne` with `includeHistory`); `modified` / `modifiedBy` name the access that wrote the trigger; `accessesChanged` and `accessUpdated` are sent. Tokens are unchanged. Asking for exactly what the grant holds changes nothing, and neither do the plugin's own marks on an access.
- **What the trigger says.** `accessId` stays the base id; the new `accessRef` is the current one (`<base>:<serial>`). `applied` and `accessRef` are the server's: a value a client writes is dropped, at create and at update.
- **Two scope updates decided on the same version** (naming one serial): one applies, the other fails with `stale-access-id`. Before, both applied and the last one won.
- **What was made through the grant follows it.** The accesses the counterparty made with it, a [group member's access](/guides/group-accounts/#opening-a-patients-data) among them, are narrowed with it, each as a new version, and deleted when nothing is left; its webhooks are re-scoped. Before, those accesses kept the reach the person had withdrawn until their own expiry or the end of the relationship.
- **Retries.** A scope update delivered again by the [retry loop](#retries-and-the-retry-loop) does not write the permissions again once an attempt has: it undid a change made to the grant in between. A scope update of a grant deleted meanwhile fails with `cmc-scope-update-target-not-counterparty`. From open-pryv.io 2.0.0-rc.102, a scope update run again is judged against the access that wrote it, as that access is then: deleted, expired or narrowed since, the update is refused with `cmc-insufficient-permissions` (not retried) and nothing changes. Before, a re-run skipped that check.
- **Forced streams are kept** (from open-pryv.io 2.0.0-rc.102). A grant holding the `forcedStreams` feature permission (an access migrated from v1, or one that inherited it from the access that created it) keeps it through a scope update, whoever writes it, the account owner included, and through a re-run. A `forcedStreams` entry in the permissions sent is ignored, as on `accesses.update`.
- **Past versions are not recreated.** The history of a grant changed by scope updates on earlier releases starts with the first change made on that release.

**Before your platform upgrades, check your app.** Until now only an owner's `accesses.update` changed the id of a consent grant; a scope update is the common path. Your app is concerned when it:

1. keeps the id of a relationship access and compares it with `===` with what `accesses.get`, `access-info` or a revocation lists: compare the part before `:`;
2. passes the `accessId` of a scope-update trigger, or `newDataGrantAccessId` of `@pryv/cmc`, to `accesses.update` or `accesses.delete`: use `accessRef`, or read the access again (otherwise `409 stale-resource`);
3. uses `@pryv/cmc` up to 3.27.0: `revocationMatches` and `listSweeps({ membershipAccessId })` do not match the id of an updated access. Upgrade it first.

Revoking, events, tokens and what a counterparty's core holds are not concerned.

### Closing an open link

An open-link invite (`mode: 'open-link'`) accepts several accounts until its requester closes it with `consent/invalidate-link-cmc` (`cmc.invalidateCapability` in `@pryv/cmc`), naming its `capabilityId`. Relationships already accepted are not touched: revoke them one by one (their [relationship records](#who-accepted-the-relationship-record) list them).

From open-pryv.io 2.0.0-rc.53, the trigger must be written on the `:_cmc:apps:*` stream that holds the invite, or on a stream above it (the app root included). Written elsewhere, it fails with `content.failure.reason: 'cmc-invalidate-link-scope-mismatch'` (not retried) and the link stays open, so a token that can write in one app scope cannot close the invites of another by naming their capability ids. The invite's stream is read from the server's own copy of the offer, which no client can edit or delete, so an invite event deleted meanwhile does not keep the link open.

From open-pryv.io 2.0.0-rc.100 its content is validated when written, as the other consent events': `capabilityId` a non-empty string, `reason` (optional) a localized text. Otherwise `400 invalid-operation` with `error.data.id: 'cmc-invalid-event-content'`.

A trigger naming a `capabilityId` the account holds no capability for (never minted there, or deleted, also while the link is being closed) fails with `content.failure.reason: 'cmc-capability-access-not-found'`, not retried; releases before open-pryv.io 2.0.0-rc.102 reported it as `capability-access-not-found`. A link that could not be closed fails with `cmc-invalidate-link-failed` (`failure.detail.cause`) and stays open.

**The withdrawal is recorded on the person's consent.** However the consent ends, the `consent/accept-cmc` event the person wrote to accept it (in their `:_cmc:apps:<app>` scope) records it in `content.withdrawal = { at, by, accessId, revokeEventId? }`, `at` in seconds and `accessId` the data grant that was deleted. Requires open-pryv.io 2.0.0-rc.36 or later.

```json
{ "content": { "withdrawal": { "at": 1791200000, "by": "revoke-cmc", "accessId": "cdatagrant00001", "revokeEventId": "crevoke0000001" } } }
```

| `by` | How the consent ended |
|---|---|
| `accesses.delete` | The data grant was deleted with [`accesses.delete`](/reference/#methods-accesses-accesses-delete). |
| `revoke-cmc` | The person wrote a `consent/revoke-cmc`, as above; `revokeEventId` is that event. |
| `peer-revoke` | The requester revoked; `revokeEventId` is the `consent/revoke-cmc` that arrived in the person's inbox. |
| `delegation-detach` | The consent was given by a delegate who was then removed, and the owner did not keep it (see [account delegation](/guides/account-delegation/#consent-given-by-a-delegate)). This record is `{ at, by, relId }`, `relId` naming the delegation. |
| `replaced` | The person accepted again for the same requester and scope, and the newer grant ended this one (from open-pryv.io 2.0.0-rc.90, see [Revoking](#revoking)). The record adds `replacedBy = { acceptEventId, accessId }`, the newer accept (`null` when it cannot be resolved) and its grant. |

- The record is written by the server only: a client-supplied `withdrawal` is dropped on create, an update keeps the stored value, and once set it is never overwritten (the first record stays).
- It is written on the accepting side only, on the event that gave the consent.
- After `accesses.delete`, it lands shortly after the call answers, and the user's socket clients receive `eventsChanged` when it does.
- A consent accepted on an older core whose data grant does not point back to its accept event has nothing to mark: the audit log remains its record.

**Listing consents.** An app that lists the person's consents should treat an accept event carrying `withdrawal` as ended. Since `@pryv/cmc` 3.18.0, `cmc.listAcceptedRelationships` leaves withdrawn relationships out by default; pass `includeWithdrawn: true` to list them too. Every record carries `withdrawal`, `null` while the relationship is active. On an older core, which records only the `delegation-detach` withdrawal, the other ended relationships still look active.

## Who accepted: the relationship record

From open-pryv.io 2.0.0-rc.97, the requester's core keeps one `consent/relationship-cmc` event per accepted relationship, on the scope stream the invite was published on, for single-use and open-link invites alike. It is the roster of an open link, readable by any access that reads that stream (`events.get` with `types: ['consent/relationship-cmc']`, or `cmc.listRelationships`), including a token that cannot list accesses, such as a [group member's membership](/guides/group-accounts/#inviting-a-patient). On a member's account, the membership has a record too, with `membership: true`.

| Field | Content |
|---|---|
| `counterparty` | Who accepted, `{ username, host }` (the host as stored, not a slug). |
| `scopeStreamId` | The relationship's scope: the event's stream. |
| `appCode` | The app scope. |
| `inviteEventId` | The `consent/request-cmc` the latest accept answered, or `null`. |
| `mode` | `single-use`, `open-link`, or `null` when the accept came without a capability. |
| `membership` | `true` when this account joined `counterparty` (a group). |
| `features` | The resolved `{ chat, systemMessaging }`, and from open-pryv.io 2.0.0-rc.111 `reach` ([Relationship reach](#relationship-reach)). |
| `delegable` | From open-pryv.io 2.0.0-rc.111: the invite asked `accessType: 'app'`. |
| `state` | `live` or `ended`. |
| `acceptedAt` | The latest accept, in seconds (the event's `time` is the first one). |
| `endedAt`, `endedBy` | When ended: `self` (a revoke or `accesses.delete` on this account), `counterparty` (the other side's revoke arrived) or `unknown` (found gone, for instance by a group member's access request). |

- **One record per scope and counterparty** (from open-pryv.io 2.0.0-rc.99, the exact identity, not its slug: see [One counterparty per slug](#one-counterparty-per-slug)). A new accept by the same account (after a revoke, or through another invite on the same scope) updates it and marks it `live` again; the event's history keeps the transitions.
- **Identities and state only:** no endpoint, token, access id or capability id.
- **Written by the server only.** A client create is refused for every token, and an update or a delete by an app or shared access (`403`, `cmc-protected-event-write`). The account owner's personal token may delete one (the next accept then writes a new one); its updates keep the stored content.
- **No record for older relationships.** Relationships accepted before the requester's core ran this release have none, and none is written for them later. For those, a single-use invite's status (`cmc.getInviteStatus`) and, with a token that lists accesses, the relationship accesses (`cmc.listInviteAccepters`) still say who accepted.

```js
const { relationships, truncated } = await cmc.listRelationships(conn, {
  scopeStreamId: ':_cmc:apps:my-study:cohort-2026',
  state: 'all'            // 'live' (default), 'ended' or 'all'
});
// truncated: the read reached `limit` (1000 by default); page back with toTime.
```

### What an access that cannot read sees

A relationship record's id (`cmcrl_` + a digest of the scope stream and the counterparty) and the ids of a relationship's channel streams (`<scope>:chats:<counterparty-slug>`, `<scope>:collectors:<counterparty-slug>` and their `chats` / `collectors` parents) can be computed by anyone who knows the scope and the counterparty. From open-pryv.io 2.0.0-rc.115 (**behaviour change**), an access that cannot read them gets exactly the answer of an absent one, so the answer no longer tells whether the account has a relationship with a given person on a given scope:

| Call | Answer to an access that cannot read | Before |
|---|---|---|
| A relationship record named by id: `events.getOne`, `events.update`, `events.delete`, the attachment calls, the preview, the HF series reads and writes | `404 unknown-resource` (`Unknown event "<id>"`) | `403 forbidden` (or, for a series write, the trashed refusal) |
| A channel stream in `events.get` `streams`, for an access that does not list it | `400 unknown-referenced-resource` | `403 forbidden` |
| A channel stream in `streamIds` of `events.create` / `events.update`, for an access that can neither list it nor create events in it | `400 unknown-referenced-resource` | `403 forbidden`, or the trashed refusal |
| `streams.update` of a channel stream, for an access that does not list it | `404 unknown-resource` | `403 forbidden` |

- **Read a 403 there as nothing more:** a client that took `403` as "exists, not mine" now reads "unknown". An access that reads the record or the stream gets the same answers as before, and events with random ids keep `403 forbidden` for an event the access cannot read. An access listing a channel stream at `create-only` keeps `403` on `events.get`.
- **The permission on a channel stream is judged from the parent its id names**, whether the stream exists or not: an access holding `*` with a `none` entry on the scope is refused an absent channel id as an existing one by `streams.get` (`parentId`, `403`), `streams.delete` and the trash of `streams.update` (`400`, `cmc-reserved-stream-undeletable` / `cmc-reserved-stream`) and `accesses.create` (`403`).
- **Deletions of relationship records go to the personal token only.** `events.getOne` answers a deletion record at such an id `404 unknown-resource` to every other access, and `events.get` with `modifiedSince` and `includeDeletions` leaves it out for them. An app or shared token that syncs deletions (the lib-js Monitor, an incremental backup) is no longer told that a relationship record was deleted: its copy stays until it reads the records again (`cmc.listRelationships`). Deletion records at random ids are unchanged.

## Relationship reach

From open-pryv.io 2.0.0-rc.111, **off by default on every core**. An application the **requesting** account authorized (a practice's tool, an [OAuth registry client](/customer-resources/auth-oauth2/#registry-clients-and-relationship-reach)) lists the relationships it may reach, without learning who the counterparties are, and obtains through the consent grant the **accepting** account gave a short-lived read-only access on that account.

What the platform promises the accepting account:

1. Reach exists on a relationship only when the offer and the accept both said so, on a [delegable invite](#delegable-data-grants-shared-vs-app); the accepting account can turn it off at any time.
2. A reach access is read-only, holds at most what the consent grant holds when it is asked (the grant read live), lives two hours at most (the accepting core's own `cmc.reach.maxTtl`), counts against a cap of live reach accesses per relationship that the accepting core sets (`cmc.reach.maxLivePerGrant`, from 2.0.0-rc.112), names the requesting account and its application on the accepting account's access list and audit, and cannot create accesses, webhooks or shared secrets.
3. On a relationship with reach, every access created through the consent grant names whom it is for: the accepting core refuses one that does not (`403`, `cmc-stamp-required`), whatever its own switch says.
4. It ends with the consent, with a narrowing that leaves it nothing, with reach being turned off, and with the application's authorization on the requesting account.

It does not promise that roster ids stay confidential towards an application that also holds the requesting account's personal token, nor that they stay the same across an erasure and re-creation of the account or a restore from an export made through the API.

### Turning it on, and off

Three switches, all needed:

1. **The relationship.** The offer sets `content.request.features.reach: true` and the accept sets `content.features.reach: true`, on an invite asking `accessType: 'app'`. Unlike `chat` and `systemMessaging`, absent on either side is false; a membership or a non-delegable invite never has it. The resolved value is stamped where the other features are (both relationship accesses, the accept, the delivered accept, the inbox mirror) and on the [relationship record](#who-accepted-the-relationship-record), which also records `delegable`.
2. **The caller.** The personal access, or an access holding `{ "feature": "relationshipReach", "setting": "allowed" }`, the one feature permission denied by default: an access without the entry does not have it, and an access gives it to an access it creates only when it holds it. Its entries at `read` or above on `:_cmc:apps:<app>[:<path>]` streams are its **anchors**: it reaches the relationships whose scope stream is an anchor or below one. For an OAuth session, or an access a session created, the consent grant must hold the feature and anchor the scope too, read live at each call: the grant is the **principal**, which pays the budgets and owns the reach accesses.
3. **The cores.** `cmc.reach.enabled: true` on the requesting core and on the accepting core.

A consent offer, and the `newPermissions` of a scope request or a scope update, cannot hold `relationshipReach: allowed` (`cmc-invalid-event-content` at write): the feature is about the holder's own relationships, never granted to a counterparty.

**Turning it off.** The accepting account writes a `consent/scope-update-cmc` on the relationship's collectors stream with `features: { reach: false }`, alone or with `newPermissions`. Its core deletes the reach accesses of the grant first, then tells the requesting core, whose copy follows (the roster then shows `reach: false`). `reach: true` or any other feature key in a scope update is refused at write (`400`, `cmc-scope-update-feature-refused`): reach is on again only through a new accept of an offer that carries it. On the requesting side, an application loses reach when its access is deleted or updated without the feature, and loses the relationships of an anchor it no longer holds.

### `cmc.reachRoster`

`GET /{username}/cmc/reach/roster?scope=&limit=&after=`, or `{ method: 'cmc.reachRoster', params }` in a batch call, on the requesting account. API reference: [List reachable relationships](/reference/#methods-cmc-reach-cmc-reachRoster).

| Parameter | Meaning |
|---|---|
| `scope` | Optional, a scope id (`g…`) from `scopes`: one scope only. A scope the caller does not anchor answers an empty page. |
| `limit` | Entries per page, default 500, at most 1000. |
| `after` | The opaque `next` of the previous page. |

The answer is `{ scopes: [{ id, name }], entries: [...], next }`, ordered by `since`. Each entry:

| Field | Meaning |
|---|---|
| `id` | `p` + 26 characters: the counterparty, the same in every scope of this account, meaningless outside it. |
| `scope` | `g` + 26 characters: the scope stream the relationship lives on. |
| `state` | `active` (a live relationship record and a completed handshake) or not. |
| `delegable` | The invite asked `accessType: 'app'`. |
| `reach` | This side's resolved value. |
| `sameCore` | The counterparty is hosted on this core. |
| `since` | When the relationship was accepted, in Unix seconds. |

The ids are derived under a key of the account and carry no identity: the roster never holds an endpoint, a token, a username, a host, an access id or a stream id of the counterparty. Each call takes one ask token of the principal (`429`, `cmc-reach-rate-limited`, with `Retry-After`).

### `cmc.reachId`

To name one relationship's roster entry, for example to open a practitioner launch for one patient from a dashboard that shows relationships from their records, call `cmc.reachId` with the relationship's `relationshipEventId` (the id of its `consent/relationship-cmc` record event, as `listRelationships` of `@pryv/cmc` returns it): `GET /{username}/cmc/reach/id?relationshipEventId=`, or in a batch call, from open-pryv.io 2.0.0-rc.114. The answer is `{ entry: { id, scope, state, delegable, reach, sameCore } }`, the same values as in the roster (`state` and `delegable` from open-pryv.io 2.0.0-rc.115; an ended relationship whose reach is still true is answered with `state: "ended"`, so check `state` before a launch). Any access that reads the record event may call it; `relationshipReach: allowed` is not needed. Every refusal (no such record, not a relationship record, a membership, not readable by the caller, no reach) is one `404 unknown-resource`; it takes an ask token of the principal as the roster does. API reference: [Get a relationship's reach id](/reference/#methods-cmc-reach-cmc-reachId). In JavaScript, `@pryv/cmc` has a `reachId(conn, relationshipEventId)` helper.

### `cmc.reachAccess`

`POST /{username}/cmc/reach/access`, or in a batch call, on the requesting account, with `{ id, scope?, permissions?, expireAfter? }` (API reference: [Reach a relationship](/reference/#methods-cmc-reach-cmc-reachAccess)):

| Parameter | Meaning |
|---|---|
| `id` | A roster `id`. |
| `scope` | The roster `scope`; required when the counterparty is reached in several scopes (`cmc-reach-scope-required`). |
| `permissions` | Optional, `[{ streamId, level: 'read' }]` on named data streams the grant reads. Default: every stream the grant reads. |
| `expireAfter` | In seconds, within the requesting core's `cmc.reach.minTtl` and `cmc.reach.maxTtl` (60 and 7200 by default); default `cmc.reach.defaultTtl` (300). |

The answer is `{ access: { id, apiEndpoint, expires }, reused }`. **The endpoint, token included, is answered once and never stored, logged or audited**: keep it in memory for the time you read. The same principal, relationship and permission set get the same access back while it has `cmc.reach.minTtl` left (`reused: true`, with its own `expires`), as long as neither the account owner changed that access nor the consent grant changed since it was made; otherwise it is replaced once by an access that follows the grant as it now stands. From 2.0.0-rc.112 this also holds when the grant holds a narrower entry below a stream asked by name (a new access was created at every such call before).

Nothing leaves the requesting core before the bound is read. In order: an ask token of the principal; the shape of the request; the launch restriction (an OAuth [launch context](/customer-resources/auth-oauth2/#launch-context) with a reach id limits the roster and this call to one counterparty); the relationship (anchored by the caller and its principal, handshake completed); this side's copy (`reach` true, invite `accessType: 'app'`); `cmc.reach.sameCoreOnly` (true by default: a counterparty on another core is unavailable); the peer-host policy; the in-flight lock (a second call for the same principal and relationship waits up to `cmc.reach.inFlightWaitMs`); a mint token; then the bound, the grant read live through itself.

### What the accepting account sees

A reach access is a `shared` access on the accepting account, created through the consent grant and listed under it, with `clientData.cmc = { role: 'reach-child', actor: { name, clientId? }, group: { username, host }, viaAccessId, scopeStreamId, appCode }`. `actor` is the requesting core's word about its application (display text); the rest is rebuilt by the accepting core from the authenticated grant. It holds `read` entries on named data streams only, plus `accessCreation`, `webhooks` and `secretSharing` `forbidden`, and expires within the accepting core's `cmc.reach.maxTtl`. The accepting core admits it only with its own `cmc.reach.enabled` and when its copy of the relationship says `reach: true` (else `403`, `cmc-reach-stamp-refused`), and a stamped access of another shape is refused (`400`, `cmc-reach-stamp-invalid`). Its permissions and expiry are changed by the account's personal access only: an `accesses.update` changing them through any other access, the consent grant included, is refused (`403`, `cmc-reach-child-update-refused`). Deleting it stays allowed.

**At most `cmc.reach.maxLivePerGrant` live reach accesses per relationship** (from 2.0.0-rc.112; 32 by default, set by the accepting core's operator). Past it, the accepting core refuses a new one (`403`, `cmc-reach-stamp-refused`, `data.reason: 'too-many'`) and `cmc.reachAccess` answers `429 cmc-reach-rate-limited` with `data.reason: 'accepting-core-cap'` and `Retry-After: 60`. Expired reach accesses are deleted, by the requesting core once they expire and by the accepting core at the next reach access the grant creates, so the account's access list does not keep them. A call meeting an expired access on the accepting account deletes it and creates a new one (up to 2.0.0-rc.111 it failed with `cmc-reach-peer-rejected`, `item-already-exists`, once an access had expired while the application was idle).

**A reach access ends** with the consent (the accepting core's cascade), when reach is turned off, when the requesting side ends the relationship, when the access that reached it (or the consent grant of the OAuth sessions that reached it) is deleted or expires, when that access or grant loses `relationshipReach: allowed` or the anchor that covered the relationship, and at its own expiry. When the accepting account narrows the grant, the reach access is narrowed with it. A delete the accepting core did not take is retried by the periodic pass, and the next reach call for that relationship mints nothing until the old access is gone.

### Errors

| `error.data.id` (HTTP) | Side | Meaning |
|---|---|---|
| `cmc-reach-disabled` (400) | requesting | `cmc.reach.enabled` is off on this core. |
| `cmc-reach-forbidden` (403) | requesting | The caller, or its consent grant, may not reach relationships (no `relationshipReach: allowed`). |
| `cmc-reach-unavailable` (400) | requesting | This caller cannot reach this entry now: unknown id, not anchored, no reach, not delegable, handshake pending, another core with `sameCoreOnly`, outside the launch restriction. One answer, no detail, on purpose. |
| `cmc-reach-scope-required` (400) | requesting | The counterparty is reached in several scopes: name one. |
| `cmc-reach-permissions-not-subset` (400) | requesting | A permission that is not `read` on a named data stream, or one the grant does not read. |
| `cmc-reach-expiry-out-of-range` (400) | requesting | `expireAfter` outside `minTtl` and `maxTtl`. |
| `cmc-reach-rate-limited` (429) | requesting | The principal's budget is spent: wait for `Retry-After`. With `data.reason: 'accepting-core-cap'` (`Retry-After: 60`, from 2.0.0-rc.112), the accepting core already holds as many live reach accesses of this relationship as its `cmc.reach.maxLivePerGrant` allows: ask again later, or reuse a permission set already asked. |
| `cmc-reach-in-flight` (429) | requesting | Another call for the same principal and relationship is running: ask again shortly. |
| `cmc-reach-peer-unreachable` (503) | requesting | The accepting core cannot be reached, or an earlier reach access is still being removed (`Retry-After` when known). |
| `cmc-reach-peer-rejected` (502) | requesting | The accepting core refused (`data: { peerErrorId, httpStatus }`); a refusal as `reach-off` also turns this side's copy off. |
| `cmc-stamp-required` (403) | accepting | On a relationship with reach, an access created through the grant without a stamp. |
| `cmc-reach-stamp-refused` (403) | accepting | `data.reason`: `disabled` (reach is off on the accepting core), `reach-off` (the relationship's copy says false, also when reach was turned off while the create was in progress: the new access is then deleted) or `too-many` (from 2.0.0-rc.112: the grant already holds `cmc.reach.maxLivePerGrant` live reach accesses). |
| `cmc-reach-stamp-invalid` (400) | accepting | Not a `shared` access of `read` entries on named data streams, a feature entry, or an expiry beyond the accepting core's `maxTtl`. |
| `cmc-reach-child-update-refused` (403) | accepting | An `accesses.update` of a reach access by another access than the personal one changed its permissions or its expiry. |
| `cmc-scope-update-feature-refused` (400) | accepting | A scope update set a feature other than `reach: false`. |

### For platform operators: `cmc.reach.*`

Set in the configuration files only (YAML, not in the platform store in this release), all listed in `default-config.yml`:

| Key | Default | Meaning |
|---|---|---|
| `cmc.reach.enabled` | `false` | Reach on this core, on both the requesting and the accepting side. |
| `cmc.reach.sameCoreOnly` | `true` | Reach only counterparties hosted on this core. |
| `cmc.reach.minTtl`, `defaultTtl`, `maxTtl` | 60, 300, 7200 s | Bounds and default of a reach access's lifetime; `maxTtl` is also what the accepting core admits. |
| `cmc.reach.ratePerMinute`, `mintBurst` | 1000, 5000 | New reach accesses per principal: per minute sustained, and from idle. |
| `cmc.reach.askRatePerMinute`, `askBurst` | 3000, 10000 | Reach calls of any kind per principal: per minute sustained, and from idle. |
| `cmc.reach.inFlightWaitMs` | 5000 | How long a second call for the same principal and relationship waits. |
| `cmc.reach.maxLivePerGrant` | 32 | Accepting side, from 2.0.0-rc.112: live reach accesses one relationship may hold on an account of this core; past it a new one is refused (`too-many`). Read at each create. |

**Rollout.** Every core of a platform must run 2.0.0-rc.111 or later before `cmc.reach.enabled` is set on any of them. A core of an earlier release, or one where it is off, refuses the stamp: the reach access fails closed. Across platforms, both platforms must turn it on. Each outcome is audited (`cmc.reach.minted`, `cmc.reach.reused`; `cmc.reach.refused` on syslog), never with the token, the endpoint or the counterparty's name. A registry OAuth client needs `--allow-feature relationshipReach` (see [Registry clients and relationship reach](/customer-resources/auth-oauth2/#registry-clients-and-relationship-reach)).

## One counterparty per slug

A counterparty is named in stream ids by its slug, `<username>--<host slug>`, which drops a port and maps every `.` of the host to `-`: `bob@clinic.example.com`, `bob@clinic-example.com` and `bob@clinic.example.com:8443` share `bob--clinic-example-com`. Two such counterparties of one account would share its per-peer `chats:<slug>` and `collectors:<slug>` streams and its relationship record. From open-pryv.io 2.0.0-rc.99 an account holds at most one counterparty per slug: a **new** relationship (an accept on the accepter's side, an arriving accept on the requester's side, a [group membership](/guides/group-accounts/) included) is refused when its slug is the one of another counterparty of the account. Nothing is created, minted or delivered.

| Id | Where | Retried |
|---|---|---|
| `cmc-counterparty-identity-conflict` | `content.failure.reason` of the accept trigger (accepter's side; `acceptInvite` throws a `CmcError` with that id), or of the arriving accept on the requester's core. `failure.detail = { cause, counterparty, scopeStreamId }`, `counterparty` being the refused identity: the other one is never named. | No |
| `cmc-counterparty-conflict-check-failed` | Same places: the check could not be made (the account's accesses, streams or relationship records could not be read), or, on the accepter's side, a per-peer stream of the new relationship could not be created or read back (no grant is minted). | Yes, by the [retry loop](#retries-and-the-retry-loop) |

| `cause` | Meaning | Way out |
|---|---|---|
| `live-relationship` | Another counterparty with the same slug holds a live relationship with the account, in any scope. | End every relationship with the other counterparty. |
| `anchor-stream` | The per-peer streams of this scope belong to another counterparty (they outlive its relationship, see [Revoking](#revoking)). | End its relationships, then delete those streams with `streams.delete`. |
| `relationship-record` | Same, for per-peer streams made by an earlier release, judged by the scope's relationship record. | As for `anchor-stream`. |
| `own-identity` | The slug is the account's own under another spelling. | None: use another account. |

- **Identities are compared exactly**: the user name and the host in lower case, one trailing dot of the host removed, the port kept. `bob@clinic.example.com.` (trailing dot) has another slug than `bob@clinic.example.com`, hence other streams, and never counts as the same counterparty for them. The same account reached on the same endpoint under another spelling of the same slug is not a conflict.
- **What is not new is never refused**: a counterparty accepting again in a scope where it holds a relationship (a re-delivery, a retry, a second invite), and a counterparty accepting again after a revoke, work as before.
- **The per-peer streams name their counterparty**: `…:chats:<slug>` and `…:collectors:<slug>` carry `clientData.cmc.counterparty = { username, host }`, written when they are created or next used. Stream ids are unchanged and nothing is migrated.
- **First come.** A lookalike host that relates to an account first keeps the other one out of that account until the owner acts. An app may say so on a refused accept ("you already have a contact with a nearly identical address"), without naming it.
- **On the requester's side** the refusal is recorded on the arriving accept, in the plugin's own streams, and in the core's log: no app of the requester sees it, the invite stays unanswered, and the accepter's grant, delivered already, stays until revoked.

Two counterparties that already shared a slug on an account before that release keep their relationships, and each keeps its own relationship record; the core logs a warning naming their accesses (`two counterparties of this account share a slug`). Operators have nothing to configure; a refusal is logged at warn level by the core that makes it.

## Retries and the retry loop

A delivery to the other core that fails on a network error, a timeout or a 5xx is queued in the account's hidden retry stream (`:_cmc:_internal:retries`) and sent again by the core's retry loop, `cmc:retryLoop:enabled`; the trigger event's `content.status` follows. A 4xx is the other core's answer and is not retried. Revoke notices have a longer schedule of their own (see [When the other core cannot be reached](#revoking)).

**An accept that never reaches the other core.** Accepting mints the data grant on the accepter's account before the accept is delivered, and the grant is kept while the delivery is retried. When the accept fails for good (its retries run out, or it is retired as stale), the relationship never formed: from open-pryv.io 2.0.0-rc.63 that grant is deleted with it, so no access to the accepter's data is left for a counterparty that never received it. One exception: when the requester's back-channel has already arrived on the grant, an earlier delivery went through and only its answer was lost, so the relationship stands and the grant is kept (and a retried accept that the requester refuses as already used completes). On earlier releases the grant stayed until the account owner deleted it.

**A retry never brings back an older consent** (from open-pryv.io 2.0.0-rc.90):

- On the requester's core, an accept it received before a newer one for the same relationship, and that arrives again from a retry, is refused with `cmc-incoming-accept-superseded`.
- On the person's core, a queued retry of an accept is refused with `cmc-accept-withdrawn` on the person's accept trigger (not retried) when the person has accepted again since for the same requester and scope, or when the consent ended meanwhile (its accept carries `withdrawal`, or the person deleted it): nothing is granted or delivered again. When a newer accept took its place, the older accept's grant, if the requester never paired it, is ended and that accept marked `withdrawal.by: 'replaced'`.
- A retry of an accept the requester already took completes without a new delivery.
- A retried accept that the requester's core refuses for good (link closed, consumed or expired since, destination refused) no longer deletes a grant the requester already paired: the working relationship is kept. Before, any such refusal other than "consumed" or "already accepted" deleted the grant.
- The back-channel delivery that follows an accept is retried by the retry loop when the person's core cannot be reached, instead of being lost.
- A redelivered accept that meets its own consumed link before the back-channel arrived is retried with `cmc-handler-accept-awaiting-pairing` instead of deleting the grant (from open-pryv.io 2.0.0-rc.100, see [When the accept reads `completed`](#when-the-accept-reads-completed)).
- **An accept cut on the requester's core is finished** (from open-pryv.io 2.0.0-rc.101). The requester's core records an accept received through an invite link before handling it, and its retry loop finishes one whose handling was cut (a worker stopped between two writes): relationship, link consumed, invite stamped, inbox copy and back-channel, each once. Before, an accept cut after the link was consumed never paired, and the accepter's core released its grant after its retries. The retry queue may show the retryable reason `cmc-incoming-accept-unfinished` meanwhile. One whose relationship was made before the requester withdrew the link is finished all the same; any other accept on a withdrawn link is still refused with `cmc-capability-invalidated`. Not covered: a requester core that stays down longer than the accepter's retries (about 22 minutes).
- **On an open link**, an accept whose earlier answer was lost and that is answered `cmc-capability-already-accepted-by-you` keeps its grant and waits for the pairing (from open-pryv.io 2.0.0-rc.101), as on a consumed single-use link.
- **A single-use link pairs one relationship only, retries included** (from open-pryv.io 2.0.0-rc.101). A consumed link records which relationship consumed it (an opaque reference in the capability's `clientData`, no access id), and any other accept, delivered or retried, is refused with `cmc-capability-consumed`. Before, an accept retried by the requester's retry loop after another account had consumed the link could make a second relationship on it. A retried accept takes the link's claim like a delivered one (`cmc-incoming-accept-link-claimed`, retryable, while another accept is handled), and one that cannot read its link fails retryably (`cmc-incoming-accept-capability-unreadable`) instead of going on.
- **The losing accepter's relationship is ended, and the accepter told** (from open-pryv.io 2.0.0-rc.101). When an accept is refused as `cmc-capability-consumed` after it had made its relationship on the requester's account (two accepters side by side, or a handling cut while another account took the link), the requester's core ends that relationship: its record turns `ended` with `endedBy: 'self'`, its access is deleted, then the accepter is sent a `consent/revoke-cmc` (queued when its core is down). On the accepter's core (2.0.0-rc.19 or later) the revoke deletes the grant and marks the accept `withdrawal.by: 'peer-revoke'`. The winning relationship, the invite and the link are not touched; the refusal's `failure.detail` says `relationshipEnded`. No new error id, event type or field.
- **An accept run again is checked again** (from open-pryv.io 2.0.0-rc.102). On the accepter's core, an accept the retry loop runs again is judged against the access that wrote it, as that access is then, and an accept that chose its permissions also against the offer (`cmc-granted-permissions-not-subset`), as on the first run. A writer deleted, expired or narrowed since is refused with `cmc-insufficient-permissions`, not retried, and nothing is created; when the accesses cannot be read to judge it, the reason is `cmc-handler-writer-unreadable`, retried. A re-run also hands the writer's forced streams to the grant, as the first run does. Before, a re-run skipped both checks.
- **A stale relationship access is not reused** (from open-pryv.io 2.0.0-rc.102). On the requester's core, an arriving accept for a relationship whose access of the same name cannot be updated to the new grant fails with `cmc-incoming-accept-back-channel-update-failed` (`failure.detail.accessId`, retried), nothing consumed or stamped, instead of completing on the stale access.

**The retry loop is on by default from open-pryv.io 2.0.0-rc.53**, on every core (it was off by default before). An operator who sets it to `false` gets a warning at boot, and nothing is queued at all. A core that ran with the loop off still holds the failures of that time in each account's retry queue: when the loop starts, a pending record older than its whole schedule (2 hours for a request, 30 hours for a revoke notice) is retired as `failed-permanent` with `lastFailureReason: 'cmc-retry-stale'` and never sent, so nothing that old reaches another core. Records that succeeded are pruned at once, `failed-permanent` ones after 30 days.

**Timing.** The loop visits an account with something pending every minute; an account with nothing pending is checked again only after 10 minutes, so a delivery queued on such an account can wait up to 10 minutes for its first re-send.

## Lib-js helpers

CMC client helpers live in the **sibling package** [`@pryv/cmc`](https://www.npmjs.com/package/@pryv/cmc) — install alongside `pryv`:

```
npm install pryv @pryv/cmc
```

```js
const pryv = require('pryv');
const cmc = require('@pryv/cmc');

// Level-0 — pure helpers (no network):
cmc.NS;                                                                  // ':_cmc:'
cmc.appScope('my-app');                                                  // ':_cmc:apps:my-app'
cmc.counterpartySlug({ username: 'bob', host: 'pryv.example' });         // 'bob--pryv-example'
cmc.chatStreamUnder(':_cmc:apps:my-app:study-A', 'bob--pryv-example');
// → ':_cmc:apps:my-app:study-A:chats:bob--pryv-example'

// Level-1 — lifecycle wrappers (take a pryv.Connection):
const conn = new pryv.Connection(aliceApiEndpoint);

// Provider issues an invite (writes consent/request-cmc + waits for capabilityUrl).
const { inviteEventId, capabilityUrl } = await cmc.createInvite(conn, {
  appCode: 'my-study',
  scopeStreamId: ':_cmc:apps:my-study:cohort-2026',
  displayName: 'My study',
  requestedPermissions: [{ streamId: 'fertility', level: 'read' }],
  mode: 'single-use',
  // Optional: 'app' issues a delegable data-grant (the requester can then
  // accesses.create scoped sub-accesses); omit for the default 'shared'.
  // accessType: 'app',
  // Optional per-invite expiry (Unix seconds); omit for the 7-day default.
  // single-use: must resolve to [60s, 30d]. open-link: at least 60s, no upper
  // bound, or `expiresAt: null` for a link that never expires (ends with
  // cmc.invalidateCapability). Out of range: cmc-capability-ttl-out-of-range;
  // null on single-use: cmc-capability-no-expiry-not-allowed.
  // expiresAt: Math.floor(Date.now() / 1000) + 3600,
  // Optional features negotiation: omitted defaults to true for both.
  // Setting either to false disables that channel for the resulting
  // relationship (the accept can only narrow): without chat there is no
  // chat stream at all; system sends reject with cmc-system-messaging-disabled.
  features: { chat: true, systemMessaging: true },
});

// Accepter accepts (returns local data-grant access id + counterparty identity).
const { dataGrantAccessId } = await cmc.acceptInvite(bobConn, capabilityUrl, {
  scopeStreamId: ':_cmc:apps:my-study',
});

// Provider polls inbox for the accept arrival.
const { grantedAccessApiEndpoint } = await cmc.waitForAccept(conn, {
  fromUsername: 'bob', appCode: 'my-study', timeoutMs: 15000,
});

// Either side can chat / alert / revoke:
await cmc.sendChat(conn, { scopeStreamId, peerSlug, content: 'Hello' });
await cmc.sendSystemAlert(conn, { scopeStreamId, peerSlug, level: 'info',
  title: { en: 'Reminder' }, body: { en: 'Daily survey reminder' } });
// The revoke helpers wait for the core's outcome (3.26.0 and later) and resolve
// { revokeEventId, status: 'completed' }, or throw a CmcError with the reason.
await cmc.revokeRelationship(conn, { inviteEventId });
// or revoke from accepter side by data-grant access id:
await cmc.revokeAcceptance(bobConn, { scopeStreamId, accessId: dataGrantAccessId });

// Who accepted (open-pryv.io 2.0.0-rc.97 and later): the relationship records of a scope.
const { relationships } = await cmc.listRelationships(conn, { scopeStreamId: ':_cmc:apps:my-study:cohort-2026' });

// Frozen catalogue mirroring the server-side error ids.
cmc.errorIds.CAPABILITY_TTL_OUT_OF_RANGE;     // 'cmc-capability-ttl-out-of-range'
cmc.errorIds.CAPABILITY_NO_EXPIRY_NOT_ALLOWED; // 'cmc-capability-no-expiry-not-allowed'
cmc.errorIds.CHAT_DISABLED;                   // 'cmc-chat-disabled'
cmc.errorIds.SYSTEM_MESSAGING_DISABLED;       // 'cmc-system-messaging-disabled'
cmc.errorIds.CLIENTDATA_CMC_FORBIDDEN;        // 'cmc-clientdata-cmc-forbidden'
cmc.errorIds.RESERVED_ACCESS_NAME;            // 'cmc-reserved-access-name' (see Reserved access names)
cmc.errorIds.RESERVED_STREAM_UNDELETABLE;     // 'cmc-reserved-stream-undeletable'
cmc.errorIds.COUNTERPARTY_IDENTITY_MISSING;   // 'cmc-counterparty-identity-missing'
cmc.errorIds.PEER_HOST_NOT_ALLOWED;           // 'cmc-peer-host-not-allowed' (3.28.0 and later)
cmc.errorIds.SCOPE_UPDATE_TARGET_STALE;       // 'stale-access-id' (3.28.0 and later)
// + the lifecycle / handler / chat-routing ids — see source for the full list.
```

Full surface + JSDoc: [`@pryv/cmc/src/index.js`](https://github.com/pryv/lib-js/blob/master/components/pryv-cmc/src/index.js). Mirror of the server-side `CmcErrorIds` lives at [`components/cmc/src/errorIds.ts`](https://github.com/pryv/open-pryv.io/blob/master/components/cmc/src/errorIds.ts).

**Error ids** (from open-pryv.io 2.0.0-rc.102). `CmcErrorIds`, and the catalogue of the [Implementer's Guide](https://github.com/pryv/open-pryv.io/blob/master/components/cmc/IMPLEMENTERS-GUIDE.md), list every id the plugin records on a trigger or answers at write. Ids that changed in that release:

| Now | Before | Where |
|---|---|---|
| `cmc-back-channel-create-failed` | `cmc-incoming-accept-back-channel-create-failed` | Requester side: the back-channel access of an arriving accept could not be created. |
| `cmc-capability-access-not-found` | `capability-access-not-found` | A `consent/invalidate-link-cmc`, or a refuse delivered through an invite link, names a capability the account does not hold. Not retried. |
| `cmc-accept-requires-personal-token` | `cmc-event-type-not-allowed` | A relationship access writes a `consent/accept-cmc` on `:_cmc:inbox`. |
| `cmc-dispatch-handler-threw` | (the arrival read `delivered`) | A received revoke whose handling threw. Retried. |

New ids: `cmc-capability-request-app-scope-required` and `cmc-capability-request-app-id-invalid` (see [the handshake](#the-handshake--a-worked-example)), `cmc-handler-writer-unreadable`, and `cmc-incoming-accept-back-channel-update-failed` (see [Retries](#retries-and-the-retry-loop)). No event type changes.

## Accept hand-off (app without a personal token)

`acceptInvite` posts the consent/accept-cmc trigger directly. Since Pryv.io gates that trigger AND `consent/scope-update-cmc` to **personal tokens only**, apps that hold only an app- or shared-access token can't accept or scope-update directly: they delegate to the Pryv auth pages. (Revoke uses a different gate — see below.)

`@pryv/cmc` ≥ 3.9 ships hand-off helpers for accept + scope-update:

```js
// URL-only — caller drives navigation (custom popup, mobile deep-link, etc.).
const url = cmc.requestAcceptUrl({
  authUrl: 'https://account.pryv.me/cmc-accept',          // /cmc-accept route on the auth pages
  pryvApi: 'https://reg.pryv.me/',                         // accepter's Pryv API base
  capabilityUrl,                                            // from the requester's invite (out-of-band)
  scopeStreamId: ':_cmc:apps:my-study',                    // accepter's own :_cmc:apps:* stream
  // returnUrl: 'https://your-app.example.com/accepted'    // switches to redirect mode
});

// Popup + postMessage (browser-only).
const result = await cmc.requestAccept({
  authUrl, pryvApi, capabilityUrl,
  scopeStreamId: ':_cmc:apps:my-study'
});
// result = { ok: true, acceptEventId }  (acceptEventId is an id on the accepter's account)
// Rejects with CmcError on popup-closed / popup-blocked / timeout / server failure.

// Redirect mode (full-page navigation; the auth page redirects back via location.assign).
await cmc.requestAccept({
  authUrl, pryvApi, capabilityUrl,
  scopeStreamId: ':_cmc:apps:my-study',
  returnUrl: 'https://your-app.example.com/accepted'
  // → location.assign('https://your-app.example.com/accepted?cmcAcceptResult=<json>')
});
```

The `/cmc-accept` page renders the offer details (requester identity, requested permissions, consent message), prompts the user to sign in with their Pryv credentials, writes the consent/accept-cmc trigger with the fresh personal token, and returns the outcome to your app via popup `postMessage` (default) or `returnUrl` redirect. The outcome carries no credential: the requester gets the data-grant endpoint on its own side, from `cmc.waitForAccept` (`grantedAccessApiEndpoint`).

**An account cannot accept its own invite.** An open link can be opened by anyone, including the account that created it (for example on a device where the requester is signed in). Since open-pryv.io 2.0.0-rc.38 such an accept fails with `failure.reason: 'cmc-self-accept-forbidden'` before anything is provisioned; `acceptInvite` throws a `CmcError` with that id. Have the person the invite was meant for answer it from their own account.

Same shape for scope-update:

```js
const result = await cmc.requestScopeUpdate({
  authUrl: 'https://account.pryv.me/cmc-scope-update',
  pryvApi,
  scopeRequestEventId: 'evt-scope-req-abc123',         // from the collector's proposal on YOUR account
  // scopeStreamId is optional — defaults to the scope-request event's home stream
});
// result = { ok: true, updateEventId, action: 'accept' | 'refuse' }
```

`pryv.cmc.requestScopeUpdateUrl(opts)` builds the URL only for caller-driven navigation. Same `mode: 'popup' | 'redirect'` + `returnUrl` semantics as `requestAccept`.

**Revoke does not need a hand-off.** `consent/revoke-cmc` is gated on access permissions, not on the token class: the [`accesses.delete`](/reference/#methods-accesses-accesses-delete) rule, which honours the `selfRevoke` feature permission on the target, plus (from open-pryv.io 2.0.0-rc.97) an app access holding `contribute` or `manage` on the relationship's scope stream (see [Who may revoke](#revoking)). An app allowed by that rule revokes directly with `cmc.revokeAcceptance(...)` / `cmc.revokeRelationship(...)`. Other attempts are refused with `403 forbidden` and `error.data.id === 'cmc-revoke-forbidden'`, at write from open-pryv.io 2.0.0-rc.96 (on the trigger before).

From open-pryv.io 2.0.0-rc.96 an unauthorised revoke is refused **at write**, before anything is stored: `403 forbidden`, `error.data = { id: 'cmc-revoke-forbidden', accessId }`, when `content.accessId` names a relationship access the writer may not end (see [Who may revoke](#revoking)). Before, it was stored, answered `pending`, and failed afterwards; that failure was retried, and the retry loop could carry it out. **Behaviour change for apps:** on 2.0.0-rc.96, an app token revoking a relationship access the plugin created itself (the back-channel on the accepting side, a membership seen from the member's side) gets this 403 and needs a personal token; from 2.0.0-rc.97 such an app token may, when it holds `contribute` or `manage` on the relationship's scope stream. Revokes by a personal token, and self-revokes, are unchanged.

## Consent invites in the authorisation request

An app that holds invites for the user (capability URLs that requesters sent it, for example with an onboarding link) can ask the user to answer them in the same [auth request](/reference/#auth-request) (`POST /reg/access`) that grants the app its own access. The user signs in once and decides on the app access and on every invite on one page, instead of going through one [accept hand-off](#accept-hand-off-app-without-a-personal-token) per invite. This requires open-pryv.io 2.0.0-rc.32 or later, and an authentication page that supports it, such as app-web-user-account 0.11.0 or later.

### What the app sends

The auth request carries an optional `cmcInvites` list beside `requestedPermissions`:

```json
{
  "requestingAppId": "kid-health",
  "requestedPermissions": [
    { "streamId": "health", "level": "contribute", "defaultName": "Health" }
  ],
  "cmcInvites": [
    { "capabilityUrl": "https://cmc.example.com/…", "mandatory": true },
    { "capabilityUrl": "https://cmc.other.example/…", "for": "target", "accessName": "Kid Health sharing" }
  ]
}
```

| Field | Value |
|---|---|
| `capabilityUrl` | The invite's capability URL, as the requester shared it: an absolute `http` or `https` URL of at most 2048 characters. |
| `mandatory` | Optional boolean, default `false`. `true` when your app cannot work without this consent: declining it ends the whole request (see below). |
| `for` | Optional, `'self'` (default) or `'target'`. `'self'`: the signed-in account accepts. `'target'`: the account the access is granted for accepts, when the user grants it for an account they manage through [account delegation](/guides/account-delegation/#granting-an-app-access-for-a-controlled-account). |
| `accessName` | Optional, 1 to 256 characters: the name of the data grant the person mints by accepting this invite, stored as sent. The core does not use it; the authentication page passes it to the accept. Without it, the grant takes the platform's default name. Requires open-pryv.io 2.0.0-rc.36 or later: an older core refuses an entry carrying it with `400 invalid-parameters`, and no request is created. A [reserved name](#reserved-access-names) is refused with `400 invalid-operation` (`data.id: 'cmc-reserved-access-name'`), and no request is created. |

The list holds 1 to 8 entries, and an entry carries no other key. A malformed list is refused with `400 invalid-parameters` and no request is created. The request's overall size ceiling (`access:maxRequestBytes`) still applies. With lib-js, set `cmcInvites` in `authRequest`: it is sent as is.

**Detecting support.** The `201` answer echoes `cmcInvites`, normalised (`mandatory` and `for` filled in, `accessName` kept on the entries that carried it), only when the core understood the field; an older core drops it and echoes nothing. The `NEED_SIGNIN` poll carries the same list, which is how the authentication page reads it. Without the echo, send the user through the [accept hand-off](#accept-hand-off-app-without-a-personal-token) for each invite instead.

### What the authentication page does

The platform's reference authentication page, [app-web-user-account](https://github.com/pryv/app-web-user-account) 0.11.0 or later, handles the invites as follows.

1. **It shows the app access first, then each invite as its own block**: who asks, the consent text and the requested permissions, with the block's own Approve and Decline. Approving the app access never approves an invite. Approve and Decline only record the choice, which the user can still change; the page's Continue acts, and it is available once every invite has a decision.
2. **Some invites can only be declined.** The page accepts an invite on the requester's offer scope: the offer's origin stream, else `:_cmc:apps:<appId>` from the requester's metadata. An invite whose offer cannot be read, or whose scope cannot be determined, offers Decline only. An invite whose offer [requires a verified email](#requiring-a-verified-email) cannot be approved until the address of the account that answers it is proved, which the person can do on the same page; it can always be declined.
3. **On Continue, it decides, then accepts, then grants.**
   - A declined **mandatory** invite ends the request before anything is written: the page posts `REFUSED` with `reasonId: 'REFUSED_MANDATORY_CONSENT'`, and neither the app access nor any consent is created. Your poll receives that `REFUSED`.
   - A declined invite whose offer is readable gets a `consent/refuse-cmc` sent to the requester. This is best-effort: a refusal that cannot be sent never blocks, and the outcome stays `{ declined: true }`.
   - The approved invites are accepted (a `consent/accept-cmc` event, as in [the handshake](#the-handshake--a-worked-example)), mandatory ones first, then optional ones, each group in the request's order. An invite with `for: 'self'` is accepted with the signed-in user's own personal token; one with `for: 'target'` with the delegate token the page holds for the managed account, on that account's core, which makes it a [consent given by a delegate](/guides/account-delegation/#consent-given-by-a-delegate). When the user grants the access for their own account, a `for: 'target'` invite is accepted with their own token and reported as `acceptedFor: 'self'`. The data grant is named with the invite's `accessName` when it carries one (a page that does not know the field ignores it, and the grant takes the default name).
   - A mandatory invite that cannot be accepted ends the request `REFUSED` with `reasonId: 'MANDATORY_CONSENT_FAILED'`; its `message` names the invite and the platform's error id, and the app access is not created. Invites accepted before it stay accepted: nothing is rolled back.
   - An optional invite that cannot be accepted is reported as `{ reason }` and the page goes on. So is an accept whose wait ends before the platform records the outcome (`cmc-capability-timeout`), mandatory or not: it is never a refusal, as the accept may still complete.
   - The app access is created or updated **last**. When the app already holds the access the user is asked for, the page shows it beside the invites and hands it over unchanged, only after the invites are answered, so holding the access never bypasses a mandatory invite. The page then posts `ACCEPTED` with one outcome per invite, in the request's order.
4. **Delivery to the requester follows.** The accept is complete on the user's account when the page posts; the plugin delivers it to the requester, retrying if needed.

An authentication page that does not support invites ignores them: the request is answered for the app access alone, and the `ACCEPTED` body carries no `cmcInvites`.

### Outcomes in the `ACCEPTED` body

The `ACCEPTED` body carries `cmcInvites`: one outcome per invite, in the order of the request. It is present in the answer to the page's post and in every `ACCEPTED` poll, whether the token is delivered inline or through a [credential hand-off](/reference/#poll-request).

```json
{
  "status": "ACCEPTED",
  "username": "kim-doe",
  "apiEndpoint": "https://…@kim-doe.example.com/",
  "token": "…",
  "cmcInvites": [
    { "acceptEventId": "cacceptevent0001", "dataGrantAccessId": "cdatagrant00001" },
    { "declined": true }
  ]
}
```

| Outcome | Meaning |
|---|---|
| `{ acceptEventId, dataGrantAccessId?, acceptedFor? }` | Accepted. `acceptEventId` is the `consent/accept-cmc` event on the accepting account, `dataGrantAccessId` the data grant minted there when known. `acceptedFor: 'self'` marks a `for: 'target'` invite accepted by the signed-in account. |
| `{ declined: true }` | The user declined this (optional) invite. |
| `{ reason }` | The page could not complete this optional invite, or its accept was still pending when the wait ended (`cmc-capability-timeout`); `reason` says why. |

The core checks the list the page posts: the same number of entries as the request's invites and these shapes only, sent with `ACCEPTED` on a request that carried invites. Anything else is refused with `400 invalid-parameters` before anything is written.

**The outcomes are a hint, not a proof.** They are what the authentication page reports; the core does not verify them, and `mandatory` is enforced by the page, not by the core. Use them to update your interface. The requester learns the truth from its own inbox: the `consent/accept-cmc` that arrives there (`cmc.waitForAccept`).

### Where the capability URLs are kept

A capability URL lets whoever holds it read the offer. The URLs stay in the access request, which lives only in the memory of the core that created it: at most one hour, and 120 seconds after its outcome is first read. Whoever holds the request's poll key can read them, as the rest of the request (the `NEED_SIGNIN` poll carries the list). Share the poll URL no more widely than the invites themselves.

## Closed deployments: `cmc.allowedPeerHosts`

By default a platform exchanges consents and messages with any other platform. From open-pryv.io 2.0.0-rc.100 its operator can limit them to a list, in each core's configuration file (the same list on every core of the platform):

```yaml
cmc:
  allowedPeerHosts: ['partner.example', 'lab.example:8443']   # default null: no restriction; []: this platform only
```

- **An entry is an identity host**: the host of `user@host` as the peer names itself, with its port if it has one. It is compared exactly: no subdomain, no wildcard, no scheme. The platform itself is always allowed. The value is checked at boot and by `bin/check-config.js`, which also warn about an empty list and about a host pinned in `cmc.trustedPeers` that the list leaves out: a pin does not allow its host.
- **Both directions, before anything is read.** An invite of another host can be neither accepted nor refused, an accept coming from one is refused, nothing is delivered to or taken from one. An OAuth consent offer published on such a host is answered `invalid_scope`.
- **What an app sees.** The trigger (accept, refuse, chat, system message, scope change) fails with `content.failure.reason: 'cmc-peer-host-not-allowed'` and `failure.detail = { host, stage }`, not retried. An account of an excluded host gets `403` with that id when it writes in `:_cmc:`, or creates or changes an access through its grant; so does an access it made through its grant, before the list included, for what it writes in `:_cmc:`.
- **Relationships that exist with an excluded host are kept.** They stay readable, and either side can revoke them: the notice is delivered and enforced. The revoke such a counterparty sends is taken on `:_cmc:inbox` without its text (no reason, protocol fields only); one naming an earlier accept than the current one ends nothing and is refused. The access the counterparty holds, with those it made through it, **keeps its data permissions until it is revoked**; an `accesses.update` by the owner still changes what it may read, and the counterparty is not told. The list therefore closes the exchanges of consents and messages, not the access already granted: list the relationships with [`cmc audit-peers`](#auditing-the-counterparties-cmc-audit-peers) and have them revoked where they must end.
- **First contact.** The first call of a handshake may reach a host under an allowed domain (`<label>.<allowed host>`, or `<label>.<domain>` for a listed `x.<domain>` whose domain has two labels or more: a listed `x.co.uk` opens `<label>.co.uk`) before the identity it claims is refused: an invite is read there, or a refusal delivered.

### Auditing the counterparties: `cmc audit-peers`

```
node bin/admin.js cmc audit-peers [--username <name>] [--offline] [--json] [--max-hosts <n>]
```

Lists, for the accounts of the core it runs on (run it on each core, as the server's operating-system user), the consent relationships whose counterparty does not verify against the host it names, and those whose host `cmc.allowedPeerHosts` excludes, then the peer hosts with their number of relationships (what to copy into the list). New handshakes are verified when they are made; a relationship recorded before that check existed never was.

| Verdict | Meaning |
|---|---|
| `verified` | The recorded endpoint is the one the named host gives that user. |
| `unverified` | It is not, with the cause. A platform that changed its `api` template shows as `unverified (endpoint-mismatch)`: review before revoking. |
| `not-allowed` | The host is outside the list. It is not contacted. |
| `unreachable`, `not-checked` | The platform could not be reached; or it was not asked (`--offline`, or past `--max-hosts`, 100 by default). |
| `unpaired` | No endpoint was recorded: a relationship of before the check in this state was never verified and cannot be. Listed apart, for review, not a finding. |

It changes nothing and reads no token; the only calls are service-information reads of the peers' platforms, under the limits of a handshake, none with `--offline`. Exit status: 0 nothing found, 3 findings (`not-allowed`, `unverified`), 4 no finding but incomplete, 1 failed, 2 usage. The output names accounts and whom they relate to: keep it out of shared logs. Each run is recorded in the [platform trail](/customer-resources/admin-audit/) (`admin.cli.cmc.peersAudited`: counts, and the account id with `--username`, never a name nor a host).

## For platform operators: tokens left in stored records

`bin/cmc-scrub-credentials.js` removes, in place, the access tokens that older records kept. Run it on each core, `--dry-run` first; on a multi-core joiner add `--config <host-config.yml>`.

**The CMC records** (without option). Records written by releases before 2.0.0-rc.24 kept the token of a relationship's endpoint in the trigger and back-channel events. The tool rewrites the settled ones (completed, failed, trashed included) and leaves a record still mid-flight alone, reporting it so that a later run sweeps it. From open-pryv.io 2.0.0-rc.100 it also rewrites, on PostgreSQL and SQLite:

- the **version rows** of those records (a core that ran with `versioning.forceKeepHistory` could hold a token in the history of an accept, refuse or back-channel record; the tool only named such records before);
- the **deleted records** whose content the deletion mode kept.

`modified` does not change, and the `integrity` of a row is computed again when the stored one verified (otherwise it is kept and listed). The output adds `version rows scrubbed <n>` and `deleted records scrubbed <n>` (with `--dry-run`, those it would rewrite); `NOT CLEANED` lists only the live records with a version row that cannot be rewritten. Run it once on each core if a core ran before 2.0.0-rc.24 with `versioning.forceKeepHistory`, or with a deletion mode that keeps content, then start a new full backup.

**Records of a legacy collector app** (`--legacy-collector`, from open-pryv.io 2.0.0-rc.100). Before 2026-05-27, a client library wrote access tokens in plain events: `response/collector-v1` and `invite/collector-v1` (in the requester's account) and `request/collector-client-v1` (in the other party's account), each with an API endpoint holding its token in `content.apiEndpoint`. The tool removes the token and keeps the rest of the URL (scheme, host, port, path). Trashed records, deleted records whose content was kept and version rows are rewritten too.

**What it reaches** (from open-pryv.io 2.0.0-rc.101; 2.0.0-rc.100 cleaned `apiEndpoint`, `accessInfo` and `deactivatedDetail` only, and reported a token held anywhere else in the record as `NOT CLEANED`):

- **every field of a record**, at any depth: the user part of every URL goes; in `request/collector-client-v1` also `content.accessInfo.token` (a stored `access-info` answer). Then every occurrence of each token so found that has a Pryv token's shape (the user part of an http(s) URL without a password, or `accessInfo.token`; 8 characters or more) is cut out of every string of the same record: a token in a query (`?auth=`), under another key of `accessInfo`, in `type`, or in a field of no known shape. A property whose whole value is such a token is removed, as `accessInfo.token` is. The output counts apart the strings cut this way;
- **the copies in accesses' `clientData`**: an access of the account whose `clientData` holds, under any key, a copy of a `request/collector-client-v1` event (an app kept the request there). The copy's `eventData.content` is cleaned as a record is, then the copy as a whole (every URL user part, every occurrence of a token found in the copy or in the account's records). Head and history rows, of live, expired and deleted accesses, on PostgreSQL and SQLite. Only `clientData` and the access's `integrity` change (computed again when the stored one verifies, else kept and counted): not its token, permissions, expiry, `modified` nor `modifiedBy`; no history row is added, no access is revoked. An access whose stored token does not open is counted, never rewritten. The copies are rewritten before the account's records, so a run stopped in between still finds the records' tokens next time.

**Refused:** a record where such a token sits inside a longer run of letters and digits (it may be another value) is left as it is and listed `REFUSED`.

**Not reached:** a token that a record holds only as plain text (in no URL and not as `accessInfo.token` of that record), which cannot be told from other text; a token used as a property name; a token equal to or part of an identity value of the record (an id, a username, a host or host label, a URL's first path segment), and the user part of a URL of another scheme or with a password, both removed from their URL only; a URL written with escaped slashes (`\/`). Fields still holding a found token are listed `NOT CLEANED`: check them by hand. A token an earlier run already removed from a record's URL can no longer be found, so its plain copies elsewhere in that record stay. Nor: records on other cores, managed-store events, copies an app made in events of other types or in `clientData` outside an `eventData` of the request type, storage residue (PostgreSQL dead tuples and archived WAL, SQLite free pages and WAL), backups and dumps. Clients that sync with `modifiedSince` do not see the rewrite and keep the copy they have.

- **Reported per account**, before its first write: records per type and state, the accesses of this core the tokens name (`live` ones by account and access id, `not live`, `elsewhere`), and the accesses whose `clientData` holds a copy (the dry run counts the access rows it would rewrite, heads and history rows). Tokens are never printed. An error or a signal stops the run between two rows, prints the totals and the account reached, and exits non-zero: run again to continue.
- **`--report <file>`**: the same as JSON Lines, one entry per token and place (account, record type, event or access id, current or version row, `field`: the field of the content holding it, `other` for a field of no known shape, the access named and its state, or host and account only when it is elsewhere). From 2.0.0-rc.101 also `clientDataToken` entries (one per token of a copy and access: the access the token names, never the token) before the first write, and the `clientData` entries carry `rewritten` (`null` before the writes; in a rewrite they are written again once the account's access rows are processed or the run stopped). A new file only, mode 0600, written before each account's first write. **It holds account identifiers**, never a token nor a full endpoint.
- **An app still reading a token** from these records, or from the copy in its access's `clientData`, stops working after the rewrite: check with the app's author first.

Only if your platform hosted such an app, in this order:

1. on **every** core, `node bin/cmc-scrub-credentials.js --legacy-collector --dry-run --report <file>`, before the first rewrite anywhere; keep the files (after the rewrite, the accesses the tokens name can no longer be listed), and check with the app's author that no client still reads a token from these records;
2. on each core, the same without `--dry-run` (with another new report file);
3. **restart the workers of each core** ([`POST /system/admin/core/restart-workers`](/customer-resources/platform-configuration/#restarting-the-workers-of-a-core), or the portal), or wait `caching:accessMaxAgeSeconds` (60 s by default): a worker may serve the previous `clientData` of an access it holds in cache, token included;
4. the dry run again, until it finds nothing to rewrite (a running core may have written meanwhile);
5. a **new full backup**: an incremental one does not carry the rewritten rows (`modified` does not change), and restoring that chain brings the tokens back;
6. revoke the live accesses listed that are no longer used.

**Platforms that ran the 2.0.0-rc.100 rewrite already: run it again** with 2.0.0-rc.101, the same steps (new report files), to reach the fields and the `clientData` copies that run left.

## Further reading

- [Implementer's Guide (open-pryv.io)](https://github.com/pryv/open-pryv.io/blob/master/components/cmc/IMPLEMENTERS-GUIDE.md) — the deep-dive reference for app developers integrating CMC.
- [Internals (open-pryv.io)](https://github.com/pryv/open-pryv.io/blob/master/components/cmc/INTERNALS.md) — operator / contributor reference, with full sequence diagrams.
- [Group accounts](/guides/group-accounts/): a practice, a team or a bridge sharing one account, with an access per member on each patient's account.
- [Consent request guide](/guides/consent/) — the classical single-account consent flow; pair this guide with that one when designing your data-collection architecture.
- [Event types directory](/event-types/) — the canonical class/format catalogue, including the `consent/*`, `message/chat-cmc`, and `notification/*-cmc` types.
