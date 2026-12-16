---
title: 'Account delegation'
description: How to use Pryv.io account delegation to let one account (a parent or guardian) fully control another (a child or dependent), including the create-from-delegate flow, the request-to-attach handshake, delegate tokens, and the genuine-login rule for removing a delegate.
---

**Account delegation** lets one Pryv.io account hold full control over another. It is the mechanism for parent- or guardian-controlled accounts: a parent manages a young child's account, or a caregiver manages the account of a dependent adult, using their own everyday login.

It complements the [Cross-account Messaging & Consent (CMC) guide](/guides/cross-account-messaging/), but the two solve different problems. CMC shares *selected, permission-bounded* data between two independent account owners, each of whom stays in control of their own account. Delegation grants *full, owner-equivalent* control of one account to another. Reach for delegation when one person is responsible for another person's account, not merely sharing data with them.

## Vocabulary

A **delegation relationship** is a directed link between exactly two accounts:

- The **controlled account** is the account being managed. This is the child, or the dependent adult.
- The **delegate** is the account holding control. This is the parent, or the caregiver.

The same account can sit on both sides of different relationships: a parent's account is a delegate of their child's account, while another caregiver may in turn be a delegate of the parent's own account. Control does not pass along: that caregiver manages the parent's account, not the child's (see [No delegation chains](#no-delegation-chains)).

Two phrasings describe a relationship from each side:

| Phrasing | Point of view | Means |
| --- | --- | --- |
| "the accounts I **manage**" / "my **controlled accounts**" | the delegate | the accounts this account controls |
| "**my delegates**" / "the accounts my account is **delegated to**" | the controlled account | the accounts that control this one |

A relationship has one of two states:

- **`invite`** — the controlled account has requested a delegate, and the delegate has not yet accepted.
- **`active`** — the delegate has accepted, or the account was created directly by a delegate (active immediately).

There is no resting "detached" state: removing a delegate deletes the relationship. The full history lives in the audit trail.

The lists may also show a relationship as **`stale`**: one side no longer holds it (it was detached, or an account of it was deleted). From open-pryv.io 2.0.0-rc.107 a relationship is bound to the delegate **account**, not to its name: see [When the delegate account is gone](#when-the-delegate-account-is-gone).

An account can have **several delegates at once** (for example both parents of a child). Each relationship is fully independent: removing one delegate leaves the others untouched.

## The trust model — what a delegate can do

A delegate holds an **owner-equivalent** token over the controlled account. It cannot remove a delegation relationship, a few consent grants stay reserved to the account owner (see [Grants a delegate cannot make](#grants-a-delegate-cannot-make)), and from open-pryv.io 2.0.0-rc.98 it does not reach the accounts the controlled account itself manages (see [No delegation chains](#no-delegation-chains)). Everything else an account owner can do on the account, a delegate can do.

> **A delegate has full control of the controlled account.** A delegate can read and change all of its data; manage its streams and accesses; change its password and email; delete the account entirely; and add further delegates. Because a delegate can set the account's password, a delegate can also log in to the account directly, which includes the power to change its MFA (MFA changes need the account's own login) and to remove other delegates. Removing any delegate requires logging in to the controlled account itself. Every credential change, login, and removal is recorded in the account's audit trail.

This model is deliberate. The primary use case is a trusted parent or guardian who is responsible for an account they created. Two consequences follow and should be surfaced to users at the moment they grant delegation:

- **A delegate who holds the account's credentials controls the account outright.** A malicious delegate can change the password and MFA, locking the genuine owner out, and can log in as the account to remove other delegates. Delegation is a full trust relationship, not a limited grant.
- **The adult-to-adult case deserves the loudest warning.** A dependent adult delegating to a caregiver is trusting that caregiver at password-custody level. That includes the power to log in as them and to remove other delegates.

The protection that always holds is **attribution**: every action a delegate performs on the controlled account, including credential changes, added delegates, token issuance, and deletions, is recorded in the controlled account's audit trail and attributed to that specific delegate (see [Auditing](#auditing)).

There is no scoped or read-only delegate in this version. If you need permission-bounded sharing rather than full control, use [CMC](/guides/cross-account-messaging/) instead.

## Creating a controlled account from a delegate

A delegate can create a brand-new controlled account in one call. The relationship is `active` immediately, with no handshake and no consent step, because the account is created by, and for, the delegate.

```js
const res = await parentConn.api([{ method: 'delegations.createAccount', params: {
  username: 'kim-doe',
  email: null,        // optional
  password: null,     // optional
  core: null,         // optional target core on a multi-core platform
  language: 'en'
}}]);
// res[0].delegation = { relId, controlled: { username, hostSlug }, status: 'active', activatedAt }
```

Both `email` and `password` are optional:

- **Without an email**, the account simply has no email on file.
- **With an email**, what becomes of the address depends on the platform: see [the email address of a controlled account](#the-email-address-of-a-controlled-account).
- **Without a password**, the account is created with an unguessable random password and cannot be logged into directly. It is reachable **only** through its delegates.

An account with no usable password is exactly what a parent wants for a young child: there is no login for the child to lose or leak, and the parent operates it entirely through delegation. The way *out* of that state is the [majority handover](#majority-handover), where a delegate sets a real password (or an email plus a password reset), the account owner logs in for the first time, and can then take over.

On a multi-core platform, `core` selects which core hosts the new account (it defaults to the delegate's own core). On a single-core platform, omit it.

**Invitation tokens and the registration policy** (from open-pryv.io 2.0.0-rc.99). Creating a controlled account follows the registration policy of the core that creates it, as registration does:

- On a platform where registration needs an [invitation token](/reference-admin/#invitation-tokens), pass one as `invitationToken`. A stored token is consumed by the creation, and given back when the creation fails. Without a valid one the call answers `400 invitationToken-invalid` and creates nothing (until 2.0.0-rc.98 it created the account).
- While the platform setup is pending, the call answers `403 forbidden`, as registration does. The core the request reaches checks it, and so does the core that creates the account, whatever asked it.
- An operator may let any account create controlled accounts whatever the registration policy (`delegation.accountCreation.followRegistrationPolicy: false`).

The platform does not say beforehand whether a token is needed: a client that does not know shows a token field once the call answers `invitationToken-invalid`. One account creates a limited number of accounts a day, whatever the policy (see [Limits](#limits)). An email already held by another account answers `409 item-already-exists` with `data: { email }`, as registration answers it (until 2.0.0-rc.98: `409 delegation-username-taken`); like a wrong token, such a refusal counts toward the daily limit. Where registration requires a proved address, see [the email address of a controlled account](#the-email-address-of-a-controlled-account).

## Requesting a delegate — the attach handshake

For an account that already exists and has its own credentials (the dependent-adult case), delegation is always **initiated by the controlled account**. There is no way for one account to unilaterally take control of another: the account being controlled must ask first, and the delegate must accept.

**1. The controlled account requests a delegate.**

```js
const res = await principalConn.api([{ method: 'delegations.requestAttach', params: {
  delegateUsername: 'carla-care'
}}]);
// res[0].delegation = { relId, delegate: { username }, status: 'invite', requestedAt, expiresAt }
```

This creates a pending invite. On a multi-core platform, the request is delivered to the delegate's core automatically. The invite carries an expiry (30 days by default). From open-pryv.io 2.0.0-rc.99 the expiry applies on both sides: an invite not answered within its 30 days is no longer listed, no longer blocks a new request to the same delegate (until then, `409 delegation-already-exists` until cancelled), and accepting it answers `410 delegation-invite-expired` and deletes it. Expired invites are deleted, at most 200 per write, on the requesting account by its next `requestAttach`, and on the delegate's account by the next invite it receives, accepts or refuses; other calls (`cancelInvite`, the lists) delete none. Invites made by earlier releases follow the same rule from the day they were made. The number of pending invites is limited (see [Limits](#limits)).

**2. The delegate accepts (or refuses).**

```js
await caregiverConn.api([{ method: 'delegations.acceptAttach', params: {
  username: 'principal-pat'   // the controlled account's username
}}]);
// -> relationship becomes 'active'
```

or

```js
await caregiverConn.api([{ method: 'delegations.refuseAttach', params: {
  username: 'principal-pat'
}}]);
```

Refusing is the delegate's unilateral decline of a pending invite; it is not a detach and is always available to the delegate. From open-pryv.io 2.0.0-rc.99 it acts on pending invites only: on an active or stale relationship it answers `404 delegation-not-found` and changes nothing (before, it removed the delegate's record of an active relationship and left the controlled account with an active delegate nobody could use). An active relationship ends by the controlled account's [detach](#removing-a-delegate--the-genuine-login-rule).

**3. Either side can list its relationships.**

```js
// The controlled account sees who controls it:
await principalConn.api([{ method: 'delegations.listDelegates' }]);
// { delegates: [ { relId, delegate: { username, hostSlug }, status, requestedAt, activatedAt, lastTokenIssuedAt, origin } ] }

// The delegate sees the accounts it manages:
await caregiverConn.api([{ method: 'delegations.listControlled' }]);
// { controlled: [ { relId, controlled: { username, hostSlug }, status, requestedAt, activatedAt, origin } ] }
```

`origin` (from open-pryv.io 2.0.0-rc.93) tells how the relationship was made: `created` when the delegate created the account ([create a controlled account](#create-a-controlled-account)), `attached` when the account invited the delegate, whatever the `status`. It is read-only and set by the platform; a relationship made by an earlier release gets the value from its history.

From open-pryv.io 2.0.0-rc.99 relationships are read by status: an active one is always listed and always found by `getToken`, `acceptAttach` and `refuseAttach`, whatever the number of pending invites the account received (until 2.0.0-rc.98, an account that received more than 1000 invites lost its older relationships from these calls). Expired invites are left out (an account-transfer invite stays listed for its owner). Both lists answer `truncated: true` when the account holds more relationships of one status than one answer carries (20 000); the key is absent otherwise.

### Limits

From open-pryv.io 2.0.0-rc.99 (operator settings, defaults shown). Each limit takes a positive integer (a decimal string too, as from an environment variable); 0 or below means the default; any other value stops the delegation methods from starting (`Invalid delegation configuration`). `delegation.accountCreation.followRegistrationPolicy` takes a boolean.

| Limit | Default | Setting | Past it |
|---|---|---|---|
| Pending invites one account holds as a delegate | 50 | `delegation.maxPendingInvitesReceived` | `requestAttach` answers `429 delegation-too-many-pending-invites`, `data.side: "received"`: the delegate must accept or refuse some first |
| Pending invites one account has sent | 20 | `delegation.maxPendingInvitesSent` | `requestAttach` answers `429 delegation-too-many-pending-invites`, `data.side: "sent"` with `data.limit`: cancel some first |
| Controlled accounts one account creates a day | 20 | `delegation.accountCreation.maxPerDay` | `createAccount` answers `429 delegation-too-many-accounts-created` with `Retry-After` and `data: { limit, retryAfterSeconds }` |

From open-pryv.io 2.0.0-rc.103 these settings and `accountCreation.followRegistrationPolicy` can also be held once for every core in the [platform store](/customer-resources/platform-configuration/#cross-account-messaging-delegation-shared-secrets-setup) (a value there is checked like at start, and refused when the check fails); `delegation.active` stays in each core's files.

The two invite limits are capped at 500. Invites sent for an [account transfer](/customer-resources/account-auto-deletion/#transfer-to-a-beneficiary) are outside both.

- **Accounts already holding many invites.** An account that holds 1000 or more pending invites (written before 2.0.0-rc.99) is refused every new invite with `429 delegation-too-many-pending-invites`, whatever the configured limit, until enough of them have expired and been deleted (at most 200 per write, see the expiry above).
- **What `data.side: "received"` tells.** The answer tells the inviting account that the named account is at its limit of invites received.
- **What counts toward the daily creation limit.** A failed creation does not count, except one refused for a wrong invitation token or for an email held by another account: both count, which bounds token guessing and address probing through this call.

Until 2.0.0-rc.98 the delegate's core refusing an invite was answered `503 delegation-delivery-failed`; it still is for any refusal other than the limit.

A pending invite can be withdrawn by the controlled account with `delegations.cancelInvite` (this is subject to the same genuine-login rule as detach, below).

## Acting as a controlled account

To operate a controlled account, a delegate mints a **delegate token** on demand:

```js
const res = await parentConn.api([{ method: 'delegations.getToken', params: {
  username: 'kim-doe'
}}]);
const { token, apiEndpoint } = res[0];

// The delegate now talks to the controlled account's core directly:
const kidConn = new pryv.Connection(apiEndpoint /* with token */);
await kidConn.api([{ method: 'events.get', params: { limit: 20 } }]);
```

The delegate token is a **personal-class token**: it can do everything the account owner could do on the account, with the exceptions of [the trust model](#the-trust-model--what-a-delegate-can-do). It is minted freshly each time and follows the same lifetime as a normal login session; calling `getToken` again re-issues it. The control channel that authorizes minting never leaves the delegate's core; only the delegate token and the controlled account's endpoint are returned to the client.

The token is the delegate's session on the account, **shared by every client of the same delegate**: while that session lives, `getToken` answers the same token to each of them. A client must not call `auth/logout` with it (that ends it for the delegate's other clients too); it calls `getToken` again when a call answers `invalid-access-token`. From open-pryv.io 2.0.0-rc.95 the token answered after the session ended (a logout, the idle expiry) works, on the same delegate access, and `apiEndpoint` always carries the answered token; on 2.0.0-rc.93 and rc.94 such a token was refused by every route until the account detached and attached the delegate again.

**A delegate is not an administrator of the account.** From 2.0.0-rc.95 the administration routes refuse a delegate token, and an account that has a delegate (in any status, until it is detached) opens no administrator session and is granted no role; an account holding an administrator role cannot invite a delegate (`400 invalid-operation`, `data.id: account-holds-admin-role`). See [No administration while delegated](/customer-resources/administrators/#no-administration-while-delegated).

**A delegate token does not act as a delegate.** From open-pryv.io 2.0.0-rc.98, it cannot get a delegate token, accept a delegate invite or create a controlled account for the account it operates (`403 delegation-chain-not-allowed`); those calls need a sign-in of the account itself. See [No delegation chains](#no-delegation-chains).

When a delegate token calls [`access-info`](/reference/#access-info), the result carries an additive `delegation` field so the client knows it is operating a delegated account (see [Recognising a delegated token](#recognising-a-delegated-token)).

The delegate token is meant for the delegate's own, trusted apps (such as the platform's account app). A third-party app never receives it: to let such an app work on a controlled account, the delegate grants it an ordinary app access on that account, as described next.

## Granting an app access for a controlled account

A parent who signs in to an app may want the app to work on their child's account rather than on their own. The standard [auth request](/reference/#auth-request) supports this: after sign-in, the platform's authentication page asks **who the access is for**, and the app receives an app access on the account the parent picked.

**The flow:**

1. The app sends its auth request as usual and opens the returned `authUrl`.
2. The user (the delegate) signs in with their own credentials.
3. If the platform runs delegation (`features.delegation: true` in the [service information](/reference/#service-info)), the app did not opt out (see `actAs` below), and the user controls at least one `active` account, the page asks: this account, or one of the accounts it controls.
4. When the user picks a controlled account, the page obtains a [delegate token](#acting-as-a-controlled-account) for it, keeps it in memory only, and uses it on the controlled account's own core to check for and create the app access with the requested permissions (the same `deviceName`, `expireAfter`, `token` and `clientData` the app asked for). The delegate token is dropped once the access is handed over; it is never stored and never sent to the app.
5. The page accepts the request. The app's poll returns `ACCEPTED` with the **controlled account's** `username` and `apiEndpoint`, a token for that account, and a `delegation` block describing who granted it:

```json
{
  "status": "ACCEPTED",
  "username": "kim-doe",
  "apiEndpoint": "https://…@kim-doe.example.com/",
  "token": "…",
  "delegation": {
    "isDelegatedAccess": true,
    "controlledUsername": "kim-doe",
    "delegate": { "username": "parent-doe" }
  }
}
```

The `delegation` block of the poll is a **display hint** written by the authentication page (the platform's page does not include `delegate.hostSlug`). Base any decision on the token itself: [`access-info`](/reference/#access-info) called with it returns `delegation` with `grantedVia: 'app'` (see [Recognising a delegated token](#recognising-a-delegated-token)).

With lib-js, the app reads it after connecting:

```js
const service = await pryv.Browser.setupAuth({
  spanButtonID: 'pryv-button',
  authRequest: {
    requestingAppId: 'kid-health',
    requestedPermissions: [{ streamId: 'health', defaultName: 'Health', level: 'contribute' }]
    // actAs: 'deny'   // uncomment to keep the access on the signed-in account
  },
  onStateChange: async (state) => {
    if (state.status === 'ACCEPTED' && state.key != null) {
      const conn = await pryv.connectFromKey(state.key, serviceInfoUrl);
      const info = await conn.accessInfo();
      const actingFor = info.delegation?.grantedVia === 'app' ? info.user.username : null;
      // actingFor: the controlled account, when a delegate granted this access for it
    }
  }
}, serviceInfoUrl);
```

### Choosing whether to offer it: `actAs`

The auth request accepts an optional `actAs` field:

| Value | Effect |
| --- | --- |
| `'allow'` (also the behaviour when omitted) | The page may offer the accounts the user controls. |
| `'deny'` | The access is always for the signed-in account; the page does not ask. |
| a username | That controlled account is preselected; the user can still pick another one. An account the user does not control is simply not preselected. |

Any other value fails the auth request with `400 invalid-parameters`. A core that does not support `actAs` ignores it. Set `'deny'` when your app cannot work on an account other than the signed-in user's.

**Fixed tokens.** If the auth request carries a fixed `token`, the page applies it on whichever account the user picks. An app that uses a fixed token and lets the user switch between accounts therefore holds the same token value on several accounts. That is allowed (a token value only has to be unique within one account), but it is your app's design choice; use `actAs: 'deny'` if it does not suit you.

### Requiring a managed account: `actAsManagedOnly`

An app built for the people a user looks after (a parent's app for their child's health data, for example) can ask that the access be granted for a managed account only, never for the signed-in account itself, with `actAsManagedOnly: true` beside `actAs`:

```js
authRequest: {
  requestingAppId: 'kid-health',
  requestedPermissions: [{ streamId: 'health', defaultName: 'Health', level: 'contribute' }],
  actAs: 'allow',          // or the username of the account to preselect
  actAsManagedOnly: true
}
```

- It requires `actAs` set to `'allow'` or a username. `actAsManagedOnly: true` without `actAs`, or with `actAs: 'deny'`, fails the auth request with `400 invalid-parameters`, and so does a value that is not a boolean. `false` is the same as not sending it.
- The platform's authentication page then never offers the signed-in account: it lists the active accounts the user manages, preselects the one `actAs` names when it is among them (else the account the session was already acting for), and waits for a choice otherwise. When the user manages no account yet, it opens the form to create one, and the account created receives the access.
- When no managed account can be used (for example on a platform without delegation), the page says why and offers Cancel only: the request ends `REFUSED` with `reasonId: 'MANAGED_ACCOUNT_UNAVAILABLE'` and a `message` naming the cause.
- `cmcInvites` with `for: 'target'` are then always answered on the managed account (see [Consent invites in the authorisation request](/guides/cross-account-messaging/#consent-invites-in-the-authorisation-request)).

**Detecting support.** The `201` answer and the `NEED_SIGNIN` poll echo `actAsManagedOnly: true` only when the core understood the field; an older core drops it and echoes nothing, and an older authentication page ignores it. In both cases the page behaves per `actAs` alone, which is why `actAs` is required: with `'allow'`, the user can still pick their own account, so check the account you receive (the `delegation` block of the `ACCEPTED` poll, or [`access-info`](/reference/#access-info)). Like `actAs`, this is a hint the authentication page enforces, not the core. Requires open-pryv.io 2.0.0-rc.36 or later.

### What the controlled account sees

The access lives on the controlled account, like any app access its owner could have granted:

- The account's owner (for example a teenager who has taken over their account) sees it among the account's apps and can **revoke** or update it; the delegate can too, and the app can revoke itself. No access can update itself.
- The server marks it as granted through the delegation. This marker cannot be set, changed or removed by any client, and it is kept when the access is updated. Accesses the app creates with it (shared accesses) carry the same marker.
- Everything the app does on the account is recorded in the account's audit trail under the app's access, with the delegate named on the record (see [Auditing](#auditing)).
- If the account's owner later signs in to the same app on the same device, the existing access is reused, and it still ends with the delegation (below).

### When the delegate is removed

**Removing the delegate revokes what it granted.** [`delegations.detachDelegate`](#remove-a-delegate) deletes, together with the delegate token, every access granted through that delegation: the app accesses the delegate granted and the accesses those apps created. The app's token stops working on its next request. Accesses the account's owner granted are untouched; the owner can grant the app again from their own login.

**Relationship credentials it already read stay valid.** A delegate token reads the account's `:_cmc:inbox` as the account's owner does, so it can read the endpoints of the account's [relationships](/guides/cross-account-messaging/) delivered there (the endpoint of a [membership](/guides/group-accounts/) included). Removing the delegate does not revoke the relationship credentials it already read: they are credentials of the other account, not accesses of this one. The account rotates them by ending the relationship and creating it again (for a membership, the member leaves and asks again).

### Grants a delegate cannot make

Some grant paths write accesses outside `accesses.create` and cannot yet record that they came through a delegation, so those grants would outlive it. A delegate token, and any access granted through a delegation, is refused on them; only the account's owner, signed in genuinely, can make these grants:

| Path | Refusal |
| --- | --- |
| OAuth2 consent (`POST /oauth2/authorize/accept`) | `403` with `error: 'access_denied'` |
| Writing a `consent/request-cmc` or `consent/scope-update-cmc` event ([CMC](/guides/cross-account-messaging/)) | `400 invalid-operation` with `error.data.id === 'delegation-grant-requires-owner'` |

From open-pryv.io 2.0.0-rc.102 this holds for `events.update` too: a delegate token may not give an event one of these two types, nor update one the account's owner wrote (its content, streams or type), with the same answer. A pending request is read again when its peer accepts, so an edited one could widen what the account grants without the delegation's lineage.

Accepting a CMC consent (`consent/accept-cmc`) is not on this list: since open-pryv.io 2.0.0-rc.30 a delegate token may accept for the account it manages, and the grant records the delegation (see [Consent given by a delegate](#consent-given-by-a-delegate)).

### Credentials of the account's other accesses

A delegate token manages all the accesses of the controlled account, but it receives the credentials (`token` and `apiEndpoint`) of an access only for itself and for the accesses it created. The owner's own tokens (login sessions, apps, shares) would otherwise be handed to the delegate and outlive the delegation. This applies to [accesses.get](/reference/#get-accesses), [accesses.getOne](/reference/#get-one-access) (and its history), [accesses.update](/reference/#update-access) and [accesses.checkApp](/reference/#check-app-authorization): the other accesses are returned without `token` and `apiEndpoint`, and `accesses.checkApp` reports a `matchingAccess` only for an app access the delegate created, so an authorization flow run by the delegate creates its own access (removed with the delegation).

**Delegation's own accesses are listed without credentials.** From open-pryv.io 2.0.0-rc.98, the accesses the platform keeps for a delegation (the control and notify channels, a pending invite's capability, the delegate's token) are returned without `token` and `apiEndpoint` by the same four methods, for every caller except the access itself: the account's own sign-in does not see its delegate's token, and a delegate does not see the control or notify credential. `clientData.delegation` still identifies them. Accesses a delegate granted (apps, shares, consents) are unchanged.

### Webhooks of the controlled account

A delegate token lists and reads every [webhook](/guides/webhooks/) of the account; the URL of a webhook it did not create is reduced to scheme, host and path (a webhook URL often carries the receiver's secret). From open-pryv.io 2.0.0-rc.100 (**behaviour change**) it may change only the webhooks it created, those of the accesses it created: [webhooks.update](/reference/#methods-webhooks-webhooks-update), [webhooks.delete](/reference/#methods-webhooks-webhooks-delete) and [webhooks.test](/reference/#test-webhook) answer `403 forbidden` on the owner's webhooks, as `webhooks.rotateSecret` already did, so a delegate cannot point the owner's webhooks elsewhere. A delegate token issued again (same access, new token) keeps the webhooks it created. The account owner's own access is unchanged.

## Consent given by a delegate

A delegate can give the consent a [cross-account messaging](/guides/cross-account-messaging/) request asks for, on behalf of the account it manages: with its [delegate token](#acting-as-a-controlled-account), it writes the `consent/accept-cmc` event on the controlled account as the owner would. This requires open-pryv.io 2.0.0-rc.30 or later on the controlled account's core.

Only the delegate token itself may do this. An app or shared access the delegate granted stays refused by the CMC personal-token rule (`cmc-accept-requires-personal-token`), as for any app. Publishing an offer (`consent/request-cmc`) and widening a grant (`consent/scope-update-cmc`) stay reserved to the account owner (see [Grants a delegate cannot make](#grants-a-delegate-cannot-make)).

**A request that [requires a verified email](/guides/cross-account-messaging/#requiring-a-verified-email)** (from open-pryv.io 2.0.0-rc.88) looks at the controlled account's own primary address, not the delegate's. The delegate may add an address to the controlled account and ask for its verification mail; without a proved address of its own, the account cannot give that consent.

**The data grant carries the delegation lineage.** The access minted for the accept carries `clientData.delegation = { kind: 'delegated-child', relId, delegate, viaAccessId }`, taken by the server from the authenticated delegate token (never from the request), like an access a delegate creates with `accesses.create`. [`access-info`](/reference/#access-info) called with the grant's token reports it, so the requester can tell the consent was given by a delegate:

```json
{
  "delegation": {
    "isDelegatedAccess": true,
    "controlledUsername": "kim-doe",
    "delegate": { "username": "parent-doe", "hostSlug": "example-core" },
    "grantedVia": "app"
  }
}
```

**The accept event records who approved.** The server stamps `content.approvedBy` on the `consent/accept-cmc` event when it is written:

```json
{ "content": { "approvedBy": { "delegate": { "username": "parent-doe", "hostSlug": "example-core" }, "relId": "…" } } }
```

`hostSlug` is present when known. A client-supplied `approvedBy` is dropped on create, whatever the token, and an update keeps the stored value. An accept written by the account owner has no `approvedBy`.

**An accept in progress when the delegation ends does not complete.** The relationship is checked when the accept is processed and again once the grant exists. If the delegate was removed in between, no grant is left and the accept trigger fails with `content.failure.reason: 'cmc-handler-delegation-ended'`. The failure is permanent (not retried); the account owner may accept again.

**Removing the delegate withdraws those consents.** [`delegations.detachDelegate`](#remove-a-delegate) deletes the consent grants given through the relationship, together with the other accesses granted through it, before it answers. Each requester then receives `consent/revoke-cmc` in its inbox, as for a consent withdrawn with `accesses.delete`, instead of meeting a dead token. This notification is best-effort and never holds up the detach. The requester may invite the account again, and the account owner may accept.

**The owner reviews these consents when removing the delegate.** Since open-pryv.io 2.0.0-rc.31, [`delegations.detachDelegate`](#remove-a-delegate) takes an optional `keepAccessIds`: the ids of the consent grants given through this relationship that the account owner keeps. Nothing is kept by default.

```js
// Genuine login on the controlled account: keep one consent, withdraw the others.
await controlledConn.api([{ method: 'delegations.detachDelegate', params: {
  username: 'carla-care',
  keepAccessIds: ['ckeptgrant0001']
}}]);
```

- **A kept grant** becomes the owner's own consent: `clientData.delegation` is removed, [`access-info`](/reference/#access-info) with its token no longer reports a delegation, and the requester is told nothing. Its accept event records `content.ownerConfirmedAt` (the detach time, in seconds); `approvedBy` stays as history.
- **A grant not kept** is deleted and its requester receives `consent/revoke-cmc`, as above. Its accept event records `content.withdrawal = { at, by: 'delegation-detach', relId }`, the same record the other ways of ending a consent write (see [Revoking](/guides/cross-account-messaging/#revoking)).
- **Every id must be the grant's current one** (from open-pryv.io 2.0.0-rc.100): as [`accesses.get`](/reference/#methods-accesses-accesses-get) returns it, with its serial (`<base>:<serial>`) once the grant was updated, bare only when it never was. Otherwise the call is refused with `400 delegation-invalid-keep-list`, `error.data = { accessId, currentSerial }`, and nothing changes: read the grants again, show them to the owner again, or keep none. A delegate can widen a grant it gave; a list made on an outdated reading would keep what the owner did not review. A grant updated while the call runs is not kept. A detach with an empty list is never refused for this. From 2.0.0-rc.31 to 2.0.0-rc.99 an id with a serial made the whole call fail, and the bare id kept the grant whatever its version.
- **Every id must be a consent grant given through the relationship being removed.** Otherwise the whole call is refused before anything is written, with `400 delegation-invalid-keep-list` (`error.data.accessId` names the first id refused). A `keepAccessIds` that is not an array of ids is refused the same way.

`approvedBy`, `ownerConfirmedAt` and `withdrawal` are written by the server only: a client-supplied value is dropped on create, whatever the token, and an update keeps the stored value. The other accesses granted through the delegation are deleted whatever the keep list holds.

## Removing a delegate — the genuine-login rule

Every power a delegation grants lives in tokens stored **on the controlled account**. Removing them there is the authoritative teardown, and it is the controlled account's exclusive right.

> **Removing a delegate requires a genuine login on the controlled account.** The request must be authenticated by a token that came from the controlled account's own login flow (its password, plus MFA if configured). A delegate token cannot remove a delegation, not another delegate's and not its own.

```js
// Authenticated as a genuine login on the controlled account:
await controlledConn.api([{ method: 'delegations.detachDelegate', params: {
  username: 'carla-care'
}}]);
```

Attempting this with a delegate token is rejected with `delegation-genuine-login-required` (403).

A detach immediately and permanently destroys the delegate's token and control channel on the controlled account, so the delegate loses access on its very next request, regardless of network reachability between cores. It also deletes every access granted through the delegation (see [When the delegate is removed](#when-the-delegate-is-removed)). When the delegate gave consents for the account, the owner chooses which of them to keep (see [Consent given by a delegate](#consent-given-by-a-delegate)). Delegation resources cannot be deleted through the generic `accesses.*` or `events.*` APIs by any token, so this rule cannot be side-stepped; from 2.0.0-rc.98 the accesses methods do not return their credentials either (see [Credentials of the account's other accesses](#credentials-of-the-accounts-other-accesses)). (Accesses granted *through* a delegation are not delegation resources: they are ordinary accesses that anyone entitled to revoke an access may revoke.)

There is deliberately **no delegate-initiated detach** in this version: a delegate cannot walk away on its own. A parent who created a passwordless child account must not be able to abandon it and strand it with no way in. The way a delegate is released is always through the controlled account logging in genuinely, as in the handover below.

> **The exact boundary.** The rule proves the *token* came from the controlled account's login flow; it does not prove *who* performed the login. A delegate that holds the account's credentials can set its password, log in as the account, obtain a genuine-login token, and use it to remove other delegates. This is a direct consequence of the owner-equivalent trust model, not a gap. Each such step (the password change, the login, the removal) is recorded and attributed in the audit trail.

## No delegation chains

**A delegate token does not act as a delegate.** From open-pryv.io 2.0.0-rc.98, a delegate token used on the controlled account is refused with `403 delegation-chain-not-allowed` on the three calls that would give it control of another account: [get a delegate token](#get-a-delegate-token) for the accounts the controlled account itself manages, [accept a delegate invite](#accept-a-delegate-invite) addressed to the controlled account, and [create a controlled account](#create-a-controlled-account) for it (also inside a batch call). These calls need a sign-in of the account itself. Otherwise a delegate of a delegate would hold an owner-equivalent token on an account whose owner never chose it and whose records do not name it.

Listing the account's relationships, refusing an invite, dismissing a stale row and inviting another delegate for the account ([request a delegate](#request-a-delegate)) stay available to a delegate token.

A token obtained through such a chain before the upgrade is the delegate's own session on that account: it ends with that session (which stays alive while it is used, `auth.sessionMaxAge` after its last use) and can no longer be renewed through the chain. To end it at once, the delegate signs out with its delegate token and asks a new one, or the account detaches and invites the delegate again. On a multi-core platform the rule holds once every core runs 2.0.0-rc.98 or later.

The limit described in [the exact boundary](#removing-a-delegate--the-genuine-login-rule) still holds: a delegate that sets the account's password can sign in as the account, and that genuine sign-in may act as a delegate of the accounts it manages. Each step is recorded in the audit trail.

## Worked walkthroughs

### Parent and child

1. **Create.** A parent creates the child's account from their own account with `delegations.createAccount` (no email, no password). It is `active` immediately.
2. **Operate.** The parent calls `delegations.getToken` whenever they need to act as the child, and manages the child's data with the returned token.
3. **Add the other parent.** From a delegate token acting as the child, the parent calls `delegations.requestAttach` naming the other parent, who accepts with `delegations.acceptAttach`. The child now has two independent delegates.

### Dependent adult and caregiver

1. **Request.** The dependent adult, logged into their own account, calls `delegations.requestAttach` naming the caregiver.
2. **Accept.** The caregiver accepts with `delegations.acceptAttach`. Before accepting, they should be shown the [trust-model warning](#the-trust-model--what-a-delegate-can-do): accepting means holding full, password-level control of the other person's account.
3. **Operate.** The caregiver uses `delegations.getToken` to act on the dependent adult's account.
4. **Release.** To remove the caregiver, the dependent adult logs into their **own** account and calls `delegations.detachDelegate`. A caregiver cannot remove itself.

### Majority handover

When a child reaches an age where they should own their account, or any owner takes over a delegate-run account, no new mechanism is needed:

1. Using a delegate token, the parent either **sets a password** on the account directly and hands it over, or **sets the account's email** and triggers the standard password reset so the new owner receives it. On a platform whose registration requires a proved address, the email must be proved first: the holder opens the verification mail of the address ([the email address of a controlled account](#the-email-address-of-a-controlled-account)).
2. The new owner **logs in genuinely** with their own credentials, obtaining a real login token that carries no delegation marker.
3. Only now, from that genuine login, can they call `delegations.detachDelegate` and remove the parent (and any other delegate).

The genuine-login detach rule and the delegate's power to set credentials fit together to produce a clean handover, using nothing more than the password-reset flow that already exists.

## The email address of a controlled account

From open-pryv.io 2.0.0-rc.99, `delegations.createAccount` follows the email proof of registration. Whether a proved address is required is the setting of the core that creates the account, advertised as `features.emailVerification.atRegistration` in the [service information](/guides/email-verification/#first-ask-the-platform-what-it-does).

| Platform | What you send | What becomes of the address | `emailStatus` |
| --- | --- | --- | --- |
| registration asks no proof | `email` | The account's email, as given. | `asserted` |
| registration requires a proof | `email` and `emailProof` | The account's email, proved (`verificationMethod: "email-code"`). | `proved` |
| registration requires a proof | `email` only | **Not** the account's email yet: recorded on the account as pending. | `pending` |

The proof is the one a registration sends: [request a code and exchange it](/guides/email-verification/#sign-up-when-a-proved-address-is-required) for the address, with its holder at hand.

```js
const res = await parentConn.api([{ method: 'delegations.createAccount', params: {
  username: 'kim-doe',
  email: 'kim@example.com',
  emailProof,                  // optional: from email-challenge/verify
  language: 'en'
}}]);
// res[0] = { delegation: { ... }, emailStatus: 'proved' }
// without emailProof: { delegation: { ... }, emailStatus: 'pending', emailVerificationSent: true }
```

- **A proof that is not valid** answers `403 forbidden` with `data.emailVerificationRequired: true` and creates nothing. The proof is consumed only once the creation is complete: a creation that fails leaves it usable for a retry.
- **A pending address reserves nothing** on the platform, so its owner can still register with it. A verification mail is sent to it when the platform sends them (`onAccount`). When the holder proves it, with the link or the code of that mail, it becomes the account's email ([the first proved address](/guides/email-verification/#the-first-proved-address-of-an-account-without-email)). Until then the account has no email, and no password reset mail can be sent for it.
- **`emailVerificationSent: false`**: no mail went out. The verification mail is off or not configured on that core, a mail budget is used, a creation mailed the same address less than `account.emailVerification.resendCooldownMs` (5 minutes) ago, or the delivery failed. Send it later with a token of the account, a delegate token for instance: `account.update` with `{ "emails": { "resend": ["kim@example.com"] } }`.
- **An address another account holds** is refused with `409 item-already-exists`, pending or not.
- **Deleting a delegate.** An account cannot be deleted while it controls an account that has no email: a pending address counts as none. When it is deleted, what it held on the accounts it controlled is removed (see [When the delegate account is gone](#when-the-delegate-account-is-gone)).

On a multi-core platform, a core that still runs an earlier release stores the address without proof and answers no `emailStatus`: do not read its absence as proved. Operators: `delegation.accountCreation.followRegistrationPolicy: false` does not lift this rule, which protects the address; `system.createUser` stays ungated.

## Cross-core, same platform

On a multi-core Pryv.io platform, the delegate and the controlled account can live on **different cores of the same platform**. The delegation methods handle the core-to-core delivery for you: creating an account on another core, delivering an attach invite to the delegate's core, minting a delegate token across cores, and propagating a detach. The account tokens themselves never move between cores; each core issues and holds its own.

Cross-*platform* delegation (accounts on two different Pryv.io platforms) is not supported. That is CMC's territory.

## When the delegate account is gone

From open-pryv.io 2.0.0-rc.107 (**behaviour change**, no change for clients), a relationship is bound to the delegate **account** it was opened with, not to its username. A relationship turns `stale` when its delegate account no longer holds it: the account was deleted, or its name now belongs to another account, on the same core or on another one. From that moment the delegate's token (and its session), its control credential and the accesses it granted are removed from the controlled account; the [consent grants it gave](#consent-given-by-a-delegate) stay until the owner [removes the delegate](#remove-a-delegate), when the owner chooses which to keep (`keepAccessIds`), as before. Before 2.0.0-rc.107 a `stale` relationship kept all of them until the owner's detach, and a delegate on another core was checked by its name only, so a name registered again there passed the check.

**How the delegate is checked.** The controlled account's core asks the delegate's core, with the relationship's own notify credential, whether it still holds the relationship (see [Core-to-core methods](#core-to-core-methods)). Only the account the relationship was opened with holds that credential, and it is erased with that account. On the same core, the delegate's record is read directly. The check runs:

- at every [token request](#get-a-delegate-token);
- after answering [List my delegates](#list-my-delegates) and [List accounts I manage](#list-accounts-i-manage): those lists check the active relationships not checked in the last day, at most 10 a call, so a relationship may show `stale` from the next call on without any token request;
- when the platform operator runs `bin/admin.js delegation audit-delegates` (see [First boot and administrators](/customer-resources/administrators/#delegation-relationships-delegation-audit-delegates)).

An answer that settles nothing (the delegate's core unreachable, an earlier release, an unexpected answer) changes nothing: the token is issued as before, and the lists try that relationship again at most once an hour.

**Both sides agree.** A relationship the delegate's own record shows `stale`, or no longer holds (outside the first 10 minutes after it became active), is ended on the controlled account too. In turn, the delegate's record turns `stale` only on an answer that the relationship ended on the controlled account's core: its control credential refused, or `410 delegation-not-active`. Any other refusal of a token request (the controlled account suspended, a mismatch, a forbidden call) answers `503 delegation-delivery-failed` and changes nothing. Until 2.0.0-rc.106 any 401 or 403 marked the delegate's record `stale`.

**A delegate that changes its username** keeps its relationships on the same core: the relationship is matched by the delegate's account id once it is recorded, and a token is issued under the new name and the former one. Until 2.0.0-rc.106 such a delegate got `410 delegation-not-active` and its record turned `stale`. A relationship made before the account id was recorded (before 2.0.0-rc.47) gets it from its first passing check (the owner's list, a token issue through the control channel, the operator's tool); until then a renamed delegate of such a relationship gets `503 delegation-delivery-failed`, and nothing turns `stale`.

**When an account of the relationship is deleted** on another core, the end of its relationships that this deletion sends there (the release of a deleted delegate, the refusal of its pending invites, the detach notice of a deleted controlled account) is retried for up to 30 hours when that core cannot be reached, like the consent revocations of a deleted account (it needs the core's retry loop, `cmc.retryLoop.enabled`, on by default). If that end never gets through, a delegate token saved by a client and used without a new token request stays valid until the next check finds the delegate gone.

## Recognising a delegated token

Delegation surfaces additively on [`access-info`](/reference/#access-info); nothing about existing responses changes. When the calling token is a delegate token, the result gains:

```json
{
  "delegation": {
    "isDelegatedAccess": true,
    "controlledUsername": "kim-doe",
    "delegate": { "username": "parent-doe", "hostSlug": "example-core" }
  }
}
```

The token acts *as* the controlled account, so `access-info`'s `user.username` remains the controlled account. A client can read the `delegation` field to know it is operating on a delegated account, and to display which delegate is acting.

An app access [granted for a controlled account](#granting-an-app-access-for-a-controlled-account), and any access such an app creates, reports the same shape with `grantedVia: 'app'`:

```json
{
  "delegation": {
    "isDelegatedAccess": true,
    "controlledUsername": "kim-doe",
    "delegate": { "username": "parent-doe", "hostSlug": "example-core" },
    "grantedVia": "app"
  }
}
```

This field is the authoritative signal that an app is acting for a controlled account; the `delegation` block of the auth request's `ACCEPTED` poll is only a display hint.

## Auditing

Delegation is fully attributable:

- **Per-delegate attribution is automatic.** Each delegate holds its own distinct token on the controlled account, so every action lands under that token in the account's audit trail. A delegate's activity is never blended with the owner's or with another delegate's.
- **Delegate identity on the record.** Audit events produced by a delegate token, or by an access granted through the delegation, carry an additive `content.delegation = { delegateUsername, delegateHostSlug }`, so the acting delegate is legible directly on the record.
- **Lifecycle events are audited.** Requests, accepts, refusals, token issuances, account creation, and detaches each leave an audit record on the account they execute on.

## The internal streams of account delegation

The plugin keeps its own records in the internal streams of account delegation (`:_delegation:_internal…`) of each account. From the release after 2.0.0-rc.109:

- **Never listed nor returned**, to any access, the personal one included, whether delegation is turned on or off (`delegation:active`). An attachment, a preview or a series of an event there answers `404 unknown-resource`, as for a missing event.
- **Never granted.** A permission on one of them is refused on `accesses.create`, `accesses.update` and `accesses.checkApp` with `403 forbidden` and `error.data.id: 'delegation-protected-stream-grant'`, for every access; an access that already holds such a permission reads nothing through it. A cross-account consent offer, scope request or scope update naming one is refused too.
- **Never written.** While delegation is turned on, the plugin's own refusal is unchanged (`delegation-reserved-stream`); any other `streams.update` or `streams.delete` of one of these streams answers `unknown-resource`, and a `streams.create` under one, or a move into one, `unknown-referenced-resource`, as for a missing stream. The namespace root holding them cannot be moved, trashed nor deleted (`403`). An event write into them answers `400 delegation-reserved-stream`, whether delegation is turned on or off.

Before that release a personal token could rename these streams and, with delegation turned off, read their events by id, delete them or write events there.

## API reference

All methods below belong to the `delegations.*` family, under the `/delegations` path on a user's API endpoint. **Controlled account** methods run on the account being managed; **delegate** methods run on the controlling account. Error ids are namespaced `delegation-*`.

Two token requirements appear:

- **Personal token**: a standard personal (login) token. A delegate token counts as personal for every method except detach and invite-cancel and, from open-pryv.io 2.0.0-rc.98, get a delegate token, accept a delegate invite and create a controlled account (`403 delegation-chain-not-allowed`, see [No delegation chains](#no-delegation-chains)).
- **Genuine login** — a personal token that came from the account's own login flow and carries no delegation marker. A delegate token is rejected.

The whole family can be switched off by an operator via the `delegation:active` configuration flag (enabled by default); when disabled, none of these methods are registered.

### Request a delegate

| | |
| ---- | --------------- |
| id | `delegations.requestAttach` |
| HTTP | `POST /delegations/attach-request` |
| side | controlled account |
| token | personal (delegate tokens included) |

Requests attachment of a delegate. Creates a pending `invite` relationship and delivers it to the delegate's core.

**Parameters**

| | |
| --- | --- |
| `delegateUsername` | string — the account to request as a delegate. |

**Result** `HTTP 201 Created`

```json
{ "delegation": { "relId": "…", "delegate": { "username": "carla-care" },
  "status": "invite", "requestedAt": 1789000000, "expiresAt": 1791592000 } }
```

**Errors**

| Status | Error id | |
| --- | --- | --- |
| 404 | `delegation-unknown-username` | The delegate username does not resolve to an account. |
| 400 | `delegation-self-not-allowed` | An account cannot delegate to itself. |
| 409 | `delegation-already-exists` | A pending or active relationship to this delegate already exists (from 2.0.0-rc.99, an expired invite does not count). |
| 429 | `delegation-too-many-pending-invites` | From 2.0.0-rc.99: `data.side: "received"`, the delegate holds too many invites awaiting its answer; `data.side: "sent"` (with `data.limit`), this account sent too many; also for an account already holding 1000 or more older invites (see [Limits](#limits)). |
| 503 | `delegation-delivery-failed` | The delegate's core could not be reached, or refused the invite for another reason than the limit; the request leaves no trace. |
| 400 | `invalid-operation` | From 2.0.0-rc.95, `data.id: account-holds-admin-role`: the account holds an active administrator role (revoke it first). |
| 403 | `forbidden` | A non-personal (app or shared) token was used; a personal token is required. |

From open-pryv.io 2.0.0-rc.96 the `delegation-delivery-failed` (503) and `delegation-creation-failed` (502) answers of every delegation method carry no `data.cause` (the internal error message): the detail is in the core's log. A 503 for a peer that answered with an error status still carries `data.peerStatus`.

### Accept a delegate invite

| | |
| ---- | --------------- |
| id | `delegations.acceptAttach` |
| HTTP | `POST /delegations/controlled/{username}/accept` |
| side | delegate |
| token | personal; from 2.0.0-rc.98 a delegate token is refused (`403 delegation-chain-not-allowed`) |

Accepts a pending invite, activating the relationship. `{username}` is the controlled account.

**Result** `HTTP 200 OK`

```json
{ "delegation": { "relId": "…", "controlled": { "username": "principal-pat", "hostSlug": "example-core" },
  "status": "active", "activatedAt": 1789000100 } }
```

**Errors**

| Status | Error id | |
| --- | --- | --- |
| 404 | `delegation-not-found` | No pending invite from this account. |
| 410 | `delegation-invite-expired` | The invite has expired or the controlled account no longer holds it. From 2.0.0-rc.99 an invite older than its 30 days is refused without calling the controlled account's core and is removed. From 2.0.0-rc.102 an invite the controlled account no longer holds (for example a cancel that did not reach this core) is removed the same way. |
| 400 | `delegation-delegate-mismatch` | The invite was not addressed to this account. |
| 503 | `delegation-delivery-failed` | The controlled account's core could not be reached. |
| 403 | `delegation-chain-not-allowed` | From 2.0.0-rc.98: called with a delegate token; a sign-in of the account itself is required (see [No delegation chains](#no-delegation-chains)). |

### Refuse a delegate invite

| | |
| ---- | --------------- |
| id | `delegations.refuseAttach` |
| HTTP | `POST /delegations/controlled/{username}/refuse` |
| side | delegate |
| token | personal (delegate tokens included) |

Declines a pending invite. This is a handshake decline, not a detach, and is always available to the delegate. Result: `HTTP 200 OK`, empty body.

**Errors**

| Status | Error id | |
| --- | --- | --- |
| 404 | `delegation-not-found` | No pending invite from this account; from 2.0.0-rc.99 also on an active or stale relationship, which this call no longer touches. |

### Cancel a pending invite

| | |
| ---- | --------------- |
| id | `delegations.cancelInvite` |
| HTTP | `POST /delegations/delegates/{username}/cancel` |
| side | controlled account |
| token | **genuine login** |

Withdraws a pending invite the controlled account sent. Because it removes a relationship record, it requires a genuine login (a delegate token cannot cancel invites). Result: `HTTP 200 OK`, empty body.

From open-pryv.io 2.0.0-rc.102, an invite cancelled (here, or with [remove a delegate](#remove-a-delegate)) while the delegate accepts it leaves the delegate nothing: a delegate token it obtained meanwhile, the accesses granted with that token and the control access are removed with the invite. A [token request](#get-a-delegate-token) that finds the relationship ended while it runs answers `410 delegation-not-active` and keeps no token.

**Errors**

| Status | Error id | |
| --- | --- | --- |
| 403 | `delegation-genuine-login-required` | Called with a delegated (or non-personal) token. |
| 404 | `delegation-not-found` | No pending invite for this delegate. |

### List my delegates

| | |
| ---- | --------------- |
| id | `delegations.listDelegates` |
| HTTP | `GET /delegations/delegates` |
| side | controlled account |
| token | personal (delegate tokens included) |

Lists the accounts that control this account. Token values, control endpoints, and capability URLs are never included.

**Result** `HTTP 200 OK`

```json
{ "delegates": [ { "relId": "…", "delegate": { "username": "carla-care", "hostSlug": "example-core" },
  "status": "active", "requestedAt": 1789000000, "activatedAt": 1789000100, "lastTokenIssuedAt": 1789000500,
  "origin": "attached" } ] }
```

`origin` is `created` (the delegate created this account) or `attached` (this account invited the delegate), from open-pryv.io 2.0.0-rc.93. From 2.0.0-rc.99 expired invites are left out (an account-transfer invite stays listed), and `truncated: true` is added when the account holds more than 20 000 relationships of one status (absent otherwise).

From 2.0.0-rc.107, after answering, the call checks up to 10 active relationships not checked in the last day: a delegate found gone shows `stale` from the next call on, with its token, control credential and non-consent grants removed (see [When the delegate account is gone](#when-the-delegate-account-is-gone)).

### List accounts I manage

| | |
| ---- | --------------- |
| id | `delegations.listControlled` |
| HTTP | `GET /delegations/controlled` |
| side | delegate |
| token | personal (delegate tokens included) |

Lists the accounts this account controls. A row's `status` may be `invite`, `active`, or `stale` (a local marker meaning the relationship is no longer reachable on the controlled account; see [Dismiss](#dismiss-a-stale-managed-account)).

**Result** `HTTP 200 OK`

```json
{ "controlled": [ { "relId": "…", "controlled": { "username": "kim-doe", "hostSlug": "example-core" },
  "status": "active", "requestedAt": 1789000000, "activatedAt": 1789000100, "origin": "created" } ] }
```

`origin` is `created` (this account created the controlled account) or `attached` (the controlled account invited this account), from open-pryv.io 2.0.0-rc.93. From 2.0.0-rc.99 expired invites are left out, and `truncated: true` is added when the account holds more than 20 000 relationships of one status (absent otherwise).

From 2.0.0-rc.107, after answering, the call checks up to 10 active relationships not checked in the last day: one the controlled account no longer holds shows `stale` from the next call on.

### Get a delegate token

| | |
| ---- | --------------- |
| id | `delegations.getToken` |
| HTTP | `POST /delegations/controlled/{username}/token` |
| side | delegate |
| token | personal; from 2.0.0-rc.98 a delegate token is refused (`403 delegation-chain-not-allowed`) |

Mints a fresh delegate token for an active controlled account and returns it with the controlled account's API endpoint. The control channel stays server-side; only the token and endpoint reach the client.

**Result** `HTTP 200 OK`

```json
{ "token": "…", "apiEndpoint": "https://kim-doe.example.com/" }
```

**Errors**

| Status | Error id | |
| --- | --- | --- |
| 404 | `delegation-not-found` | No relationship with this account. |
| 410 | `delegation-not-active` | The relationship is no longer active on the controlled account (the local row is marked `stale`; from 2.0.0-rc.102 also when the controlled account answers that the relationship ended, not only when it refuses the control credential), or it ended while the token was issued (no token is kept). From 2.0.0-rc.107 also when the check made at the request finds that this account no longer holds the relationship (see [When the delegate account is gone](#when-the-delegate-account-is-gone)). |
| 503 | `delegation-delivery-failed` | The controlled account's core could not be reached. From 2.0.0-rc.107 also for any other refusal by the controlled account's core than an ended relationship (the controlled account suspended, a mismatch, a forbidden call), with `data.peerStatus`: the local row stays `active` (until 2.0.0-rc.106 any 401 or 403 marked it `stale`). |
| 403 | `delegation-chain-not-allowed` | From 2.0.0-rc.98: called with a delegate token; a sign-in of the account itself is required (see [No delegation chains](#no-delegation-chains)). |

### Create a controlled account

| | |
| ---- | --------------- |
| id | `delegations.createAccount` |
| HTTP | `POST /delegations/controlled` |
| side | delegate |
| token | personal; from 2.0.0-rc.98 a delegate token is refused (`403 delegation-chain-not-allowed`) |

Creates a brand-new account controlled by the caller. The relationship is `active` immediately.

**Parameters**

| | |
| --- | --- |
| `username` | string — the new account's username. |
| `email` | string (optional): omit for an account with no email. From open-pryv.io 2.0.0-rc.99, where registration requires a proved address it is the account's email only with `emailProof`, and pending otherwise (see [the email address of a controlled account](#the-email-address-of-a-controlled-account)). |
| `emailProof` | string (optional): from open-pryv.io 2.0.0-rc.99, the proof of the address, as a registration sends it. |
| `password` | string (optional) — omit for an account reachable only through its delegates. |
| `core` | string (optional) — target core on a multi-core platform; defaults to the caller's own core. |
| `language` | string (optional) — the account's language. |
| `invitationToken` | string (optional): from 2.0.0-rc.99, an invitation token where the platform's registration needs one (see [Invitation tokens and the registration policy](#creating-a-controlled-account-from-a-delegate)). |

**Result** `HTTP 201 Created`

```json
{ "delegation": { "relId": "…", "controlled": { "username": "kim-doe", "hostSlug": "example-core" },
  "status": "active", "activatedAt": 1789000100 } }
```

From open-pryv.io 2.0.0-rc.99, when an `email` was given the answer also carries `emailStatus` (`proved`, `asserted` or `pending`) and, with `pending`, `emailVerificationSent`.

**Errors**

| Status | Error id | |
| --- | --- | --- |
| 409 | `delegation-username-taken` | The requested username is already in use. |
| 400 | `delegation-unknown-core` | The requested target core is unknown to this platform. |
| 400 | `delegation-self-not-allowed` | The username matches the caller. |
| 409 | `item-already-exists` | From 2.0.0-rc.99: another account holds the email given, `data: { email }` (until 2.0.0-rc.98: `delegation-username-taken`); counts toward the daily limit. |
| 400 | `invitationToken-invalid` | From 2.0.0-rc.99: registration needs an invitation token on this platform, and none or an unknown one was given; nothing is created; counts toward the daily limit. |
| 403 | `forbidden` | From 2.0.0-rc.99: the platform setup is pending (registration is not open yet), on the core the request reaches or on the core that creates the account. |
| 429 | `delegation-too-many-accounts-created` | From 2.0.0-rc.99: this account created as many accounts in a day as it may; `Retry-After`, `data: { limit, retryAfterSeconds }`. |
| 502 | `delegation-creation-failed` | The account could not be created, or it was created but this account's record of it could not be written (tried twice). From 2.0.0-rc.102, in the second case an account on the caller's own core is removed (its username is free again, an invitation token it used is given back) and the message says it was not kept; an account created on another core is kept, with its relationship, and its owner can end that relationship. From 2.0.0-rc.103 an account created on another core is removed there too (through `undoCreation`, see [Core-to-core methods](#core-to-core-methods)) while it is untouched, with the same outcome; one that could not be removed stays with its relationship and still counts against the daily creation limit (`delegation.accountCreation.maxPerDay`). |
| 403 | `delegation-chain-not-allowed` | From 2.0.0-rc.98: called with a delegate token; a sign-in of the account itself is required (see [No delegation chains](#no-delegation-chains)). |
| 403 | `forbidden` | From open-pryv.io 2.0.0-rc.99, with `data.emailVerificationRequired: true`: `emailProof` is not valid for the address; nothing is created. |
| 400 | `invalid-parameters-format` | From open-pryv.io 2.0.0-rc.99: `email` (at most 300 characters), `emailProof` (256) or `language` (a language tag of 1 to 5 characters) is out of bounds or not a string; `data.param` names it. |

### Remove a delegate

| | |
| ---- | --------------- |
| id | `delegations.detachDelegate` |
| HTTP | `DELETE /delegations/delegates/{username}` |
| side | controlled account |
| token | **genuine login** |

Removes a delegate, authoritatively and immediately, on the controlled account. Destroys the delegate's token and control channel so it loses access on its next request, and deletes every access granted through the delegation (the app accesses the delegate granted, the accesses those apps created, and the CMC consent grants the delegate gave, whose requesters receive `consent/revoke-cmc`; see [Consent given by a delegate](#consent-given-by-a-delegate)). For a pending invite, this cancels it. Requires a genuine login. Result: `HTTP 200 OK`, empty body.

**Parameters**

| | |
| --- | --- |
| `keepAccessIds` | array of access ids (optional, open-pryv.io 2.0.0-rc.31 or later): the consent grants the delegate gave that the owner keeps, each by its current id (with its serial once updated, from 2.0.0-rc.100). Over HTTP, repeat the query parameter: `?keepAccessIds=<id>&keepAccessIds=<id>`. Nothing is kept by default. |

**Errors**

| Status | Error id | |
| --- | --- | --- |
| 400 | `delegation-invalid-keep-list` | `keepAccessIds` is not an array of ids, or names an id that is not a consent grant given through this relationship; nothing is written, and `error.data.accessId` names the first id refused. From 2.0.0-rc.100 also for a grant not named by its current id (`data: { accessId, currentSerial }`). |
| 403 | `delegation-genuine-login-required` | Called with a delegated (or non-personal) token. |
| 404 | `delegation-not-found` | No relationship with this delegate. |

### Dismiss a stale managed account

| | |
| ---- | --------------- |
| id | `delegations.dismissControlled` |
| HTTP | `DELETE /delegations/controlled/{username}` |
| side | delegate |
| token | personal (delegate tokens included) |

Removes a `stale` row from the delegate's local list. This is housekeeping only: it removes no authority and never touches the controlled account. It is **not** a detach. Only a `stale` row can be dismissed. Result: `HTTP 200 OK`, empty body.

**Errors**

| Status | Error id | |
| --- | --- | --- |
| 400 | `delegation-mirror-not-stale` | The row is not stale; only stale rows are dismissable. |
| 404 | `delegation-not-found` | No such row. |

### access-info additions

[`access-info`](/reference/#access-info) gains an additive `delegation` field when the calling token is a delegate token or a control token. For a delegate token:

```json
{ "delegation": { "isDelegatedAccess": true, "controlledUsername": "kim-doe",
  "delegate": { "username": "parent-doe", "hostSlug": "example-core" } } }
```

For an access granted through the delegation (an app access granted for the controlled account, an access such an app created, or a CMC consent grant the delegate gave), the same shape plus `"grantedVia": "app"`.

The field is purely additive; existing `access-info` behaviour is unchanged, and `user.username` remains the controlled account.

### Audit additions

Audit events produced by a delegate token, a control token, or an access granted through the delegation carry an additive `content.delegation`:

```json
{ "content": { "delegation": { "delegateUsername": "parent-doe", "delegateHostSlug": "example-core" } } }
```

Per-delegate attribution is automatic because each delegate holds its own distinct token on the controlled account.

### Core-to-core methods

The remaining `delegations.*` methods (`issueToken`, `acceptResponse`, `refuseResponse`, `acceptComplete`, `notifyDetach`, `releaseControl`, `controlledStatus`, `undoCreation`, under `/delegations/controlled-side/*`, and from 2.0.0-rc.107 `getRelationshipStatus`, under `/delegations/delegate-side/status`) are used **between cores** to carry out the handshake, token minting, and detach propagation. They authorize on internal, forge-protected delegation credentials rather than on a client token, and are not part of the client-facing surface. Applications never call them directly; the methods above orchestrate them for you.

- `releaseControl` (`POST /<username>/delegations/controlled-side/release`): sent when the delegate account is deleted; ends that one relationship on the controlled account. From open-pryv.io 2.0.0-rc.107, a release (like the refusal of a deleted delegate's pending invites and the detach notice of a deleted controlled account) that does not get through (unreachable, timeout, 5xx, 408 or 429) is queued in the sending core's deletion outbox and retried for 30 hours.
- `getRelationshipStatus` (`POST /<username>/delegations/delegate-side/status`): from open-pryv.io 2.0.0-rc.107, asked by the controlled account's core of the **delegate's** core (`<username>` is the delegate). Authenticated by the relationship's notify credential only (any other token: `403`); answers `{ status, userId }`, `status` being the delegate's record of the relationship (`active`, `invite`, `stale` or `none`) and `userId` the delegate's account id. Refused on a suspended account. See [When the delegate account is gone](#when-the-delegate-account-is-gone).
- From open-pryv.io 2.0.0-rc.107 (**behaviour change**), the control credential of a relationship whose delegate was found gone is deleted: a `controlled-side/*` call with it answers `403 invalid-access-token`, where the credential of a `stale` relationship answers `410 delegation-not-active`.
- `controlledStatus` (`POST /<username>/delegations/controlled-side/status`): tells the delegate's core whether the controlled account has a primary email; answered only while the relationship is active, else `410 delegation-not-active`.
- `undoCreation` (`POST /<username>/delegations/controlled-side/undo-creation`): from open-pryv.io 2.0.0-rc.103, removes an account a delegate created on this core when the delegate's core could not record it. Authenticated by the relationship's control access only, accepted within 10 minutes of the creation and only while the account is untouched; every refusal answers one `403 forbidden`. Answers `{ undone: true }`, and an invitation token the creation used is given back.

## Further reading

- [Cross-account Messaging & Consent (CMC)](/guides/cross-account-messaging/) — permission-bounded data sharing between two independent account owners.
- [Group accounts](/guides/group-accounts/): delegates of a group account as membership administrators.
- [Consent implementation](/guides/consent/) — the classical single-account consent flow.
- [Audit logs](/guides/audit-logs/) — how account activity is recorded.
- [API reference](/reference/) — the complete method reference.
