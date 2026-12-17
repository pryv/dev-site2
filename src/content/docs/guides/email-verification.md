---
title: 'Email address verification'
description: How an application proves an email address at sign-up, verifies further addresses on an account, and reads the verification status back, including which provenance values count as proved ownership.
---

## Introduction

A Pryv.io account can hold several email addresses, and each one carries a verification state. Two independent features put that state there:

- **at registration**, the platform can require the address to be proved before the account exists. The holder receives a code and pastes it back;
- **on an account**, an address can be proved afterwards. The holder receives a link and opens it, or, from open-pryv.io 2.0.0-rc.99, types the short code printed beside it.

Both are operator settings, so the same application code runs against platforms that use neither, one, or both. This guide is for application developers. For the configuration side, which keys turn these on and what they require, see [email configuration](/customer-resources/emails-setup/#email-verification).

## First, ask the platform what it does

Never hard-code the assumption. `GET /service/info` always carries both switches:

```json
{
  "features": {
    "emailVerification": { "atRegistration": true, "onAccount": true }
  }
}
```

| Field | What it means for your app |
|---|---|
| `atRegistration` | `true`: your sign-up form must collect an email address and prove it before calling create user. `false`: the address is optional as before. |
| `onAccount` | `true`: you can offer a "verify this address" action, and a verification mail will actually be sent. `false`: hide the action, since a request would report success while nothing is mailed. |

Hold your "create account" button until this answer arrives, rather than assuming a default and correcting later. If the call fails, say the feature is unavailable instead of guessing.

## Sign-up when a proved address is required

Three calls against the registration server (`serviceInfo.register`), in order.

### 1. Request a code

```http
POST {serviceInfo.register}email-challenge
Content-Type: application/json

{ "email": "alice@example.com", "language": "en" }
```

```json
{ "sent": true }
```

The core mails a 10-character code, shown to the holder as `XXXXX-XXXXX` (8 characters, `XXXX-XXXX`, before 2.0.0-rc.90: a code field must accept 10). It is single-use and short-lived (10 minutes by default). Requesting a new code invalidates the previous one for that address.

What can come back instead:

| Status | Error | Meaning |
|---|---|---|
| `400` | `invalid-parameters-format`, `data: { email, reason: "recipient-rejected" }` | The mail server refused the address for good (unknown domain or mailbox). Ask the holder to check it. The challenge is released. Releases up to 2.0.0-rc.62 answered `500` here. |
| `403` | `forbidden`, `data.emailVerificationRequired: false` | This platform does not gate sign-up. You should not have called this. |
| `409` | `item-already-exists`, `data.email` | An account already holds the address. Offer sign-in or password recovery. |
| `429` | `too-many-attempts`, `data.reason`, `data.retryAfterSeconds` | A per-address limit was hit. `reason` is `cooldown` (seconds), `daily-limit` or `failure-budget` (come back later). A `Retry-After` header carries the same delay. |
| `500` | `unexpected-error` | Delivery failed. The challenge is released, so the holder can retry at once. |

### 2. Exchange the code for a proof

```http
POST {serviceInfo.register}email-challenge/verify
Content-Type: application/json

{ "email": "alice@example.com", "code": "K7M4P-9RXQ2" }
```

```json
{ "emailProof": "chtplghfp0000hqjx814u6393" }
```

The separator and the case do not matter, so you can send what the holder typed. A wrong, unknown or expired code all answer `401 invalid-access-token` with the same message, and `data.attemptsRemaining` tells you how many tries the pending code has left. Show that number: "that code is not valid, 4 attempts left" is the difference between a holder who retries and one who gives up. When `attemptsRemaining` is `0`, ask them to request a new code.

Once the attempts are spent the code is discarded and the endpoint answers `429 too-many-attempts` with `data.reason: "exhausted"`.

### 3. Create the account with the proof

```http
POST {serviceInfo.register}users
Content-Type: application/json

{
  "appId": "my-app-id",
  "username": "alice",
  "password": "...",
  "email": "alice@example.com",
  "emailProof": "chtplghfp0000hqjx814u6393"
}
```

The proof is bound to that address and expires (30 minutes by default), so treat it as part of the same sitting rather than something to store. Registration without it answers `403 forbidden` with `data.emailVerificationRequired: true`; a missing or empty `email` answers `400 invalid-parameters-format` with the same data field.

The founding address of an account created this way is recorded as proved, with `verificationMethod: email-code`.

Two things worth knowing: the code is minted platform-wide, so in a cluster it verifies on any core; and the rate limits above are keyed on the address, not on the caller, because these endpoints are public.

### Accounts created by a delegate

From open-pryv.io 2.0.0-rc.99, an account created by a delegate ([`delegations.createAccount`](/guides/account-delegation/#the-email-address-of-a-controlled-account)) follows the same rule. Where registration requires a proved address, pass the `emailProof` of step 2 for the address to be the account's email; without it the address is recorded as pending and a verification mail is sent to it, as for an address added to an account.

## Verifying addresses on an existing account

Addresses are managed through the account method, and each operation is a list:

```http
PUT /:username/account

{ "emails": { "add": ["alice.work@example.com"] } }
```

`add` records the address as `pending` and mails a verification link to it. It reserves nothing on the platform: the first account to prove the address takes it. The other operations are `remove`, `setPrimary` and `resend`, applied in that order:

- `remove` refuses the primary address;
- `setPrimary` only accepts an address that is already on the account **and** `verified`, so a newly added address cannot become primary until its link has been used;
- `resend` mails a fresh link and kills the previous one, subject to a per-address cooldown (5 minutes by default). If the mail server refuses the address for good, the update answers `400 invalid-parameters-format` with `data: { email, reason: "recipient-rejected" }` (releases up to 2.0.0-rc.62 answered `500`).

Adding an address another account already holds answers `409 item-already-exists`. The refusals above answer `400 invalid-operation`, with `data.email` and, for the cooldown, `data.retryAfterSeconds`.

To show the wait before a resend, for example on a page reloaded after an `add`, read `verificationCooldownUntil` on the address's entry in [the account](#reading-the-status-back) (from open-pryv.io 2.0.0-rc.93): the [timestamp](/reference/#data-structure-timestamp) until which a resend of that address is refused, or `null` when no cooldown runs (no mail sent yet, the cooldown is over, the address is verified, the last mail failed, or the operator switched the cooldown off). Compute the remaining time against the server's clock, for example `verificationCooldownUntil - meta.serverTime` of the same answer, rather than the device's clock, which may differ. The field reflects this per-address cooldown only, not the account's daily budget of addresses, the mail budgets of the platform, or every other reason a mail may be held back: a resend can still be refused while it reads `null`, so a refused resend's `data.retryAfterSeconds`, when present, stays the authoritative wait.

### The verification page

The mailed link points at the page the operator configured in `auth.emailVerificationPageURL`, which is a page of **your** application. It arrives with two query parameters:

```
https://your-app.example/verify-email?verifyToken=<token>&username=<username>
```

The username is there because the call is user-scoped and the address cannot be resolved to an account from the page. Your page then calls:

```http
POST /:username/account/verify-email
Content-Type: application/json

{ "token": "<token>", "appId": "my-app-id" }
```

```json
{ "email": "alice.work@example.com" }
```

Notes for that page:

- **No access token.** The mailed token (or code) is the credential, so the holder does not need to be signed in. The call does require [trusted app verification](/reference/#basics-trusted-apps-verification), so send your `appId` and let the browser send its `Origin`.
- **One answer for every failure.** Unknown, expired, already used and belonging-to-another-account all return `401 invalid-access-token` with the same message. Do not try to distinguish them for the holder; offer "request a new link" instead.
- **Drop the token from the address bar** once you have read it, with a `history.replaceState`. Otherwise a spent token follows the holder into their history, their next page, and any `Referer` header your page sends.
- If the operator's page URL already carries its own query, the core appends with `&`, so parse the parameters rather than assuming a position.

### The short code

From open-pryv.io 2.0.0-rc.99 the verification mail (the welcome mail of an unproved founding address, an added address, a resend, an address given to [`delegations.createAccount`](#accounts-created-by-a-delegate)) also carries a short code, `XXXX-XXXX`: 8 characters, none of `0`, `O`, `1` or `I`. It serves a holder who reads the mail on another device than the one where your app waits: offer a code field there. The same call accepts it:

```http
POST /:username/account/verify-email
Content-Type: application/json

{ "code": "K7M4-P9RX", "email": "alice.work@example.com", "appId": "my-app-id" }
```

```json
{ "email": "alice.work@example.com" }
```

- **Exactly one of `token` and `code`**: neither or both answers `400 invalid-parameters-format`. A value of 16 characters or less sent as `token` is read as a code, so one field that posts what the holder pasted works for both (a link token has 43 characters). Case, spaces and dashes are ignored.
- **Send `email` when you know the address.** Without it the code is tried on every address of the account awaiting verification, and a wrong value costs one try on each.
- **It works once and expires with the link** (`account.emailVerification.tokenMaxAgeMs`, 24 hours by default). Verifying by link or by code ends both; a new mail (a resend) replaces both.
- **Wrong tries are counted**: a code dies after 5 of them, and after 10 on one address of the account within a day, codes for that address are refused until the day has passed, and new mails carry the link only. The link is never affected: when the code fails, point the holder to it, or to a new email.
- **One answer for every failure**, as for the link: `401 invalid-access-token`, with no count of tries left (unlike the registration code). A code presented while a wrong try on it is still being counted is refused once: do not post twice for one click, and let the holder retry.
- **The code exists only in a mail that went out.** The mail may not show it: it depends on the platform's templates (see [email configuration](/customer-resources/emails-setup/#verify-email)). Show the field as an alternative to the link, never as the only way.

An address verified by code reads `verificationMethod: "email-code"`, as one proved at registration.

### The first proved address of an account without email

From open-pryv.io 2.0.0-rc.99, when the account has no primary email, the address proved by `verify-email` becomes it: no `setPrimary` call is needed, and the answer carries `primary: true`.

```json
{ "email": "kim@example.com", "primary": true }
```

It is the case of an account created by its delegate with a pending address, and of an account that added its first address: once proved, the password reset reaches its holder. An account that has a primary email is unchanged (`setPrimary` chooses another one), and the field is absent.

## Reading the status back

`GET /:username/account` returns the addresses alongside the legacy singular `email`:

```json
{
  "account": {
    "username": "alice",
    "email": "alice@example.com",
    "emails": [
      {
        "value": "alice@example.com",
        "primary": true,
        "status": "verified",
        "verifiedAt": 1735682400,
        "verificationMethod": "email-code",
        "verificationCooldownUntil": null
      },
      {
        "value": "alice.work@example.com",
        "primary": false,
        "status": "pending",
        "verifiedAt": null,
        "verificationMethod": null,
        "verificationCooldownUntil": 1735686300
      }
    ]
  }
}
```

**`status: "verified"` alone does not mean the address was proved.** The founding address of an account created without the sign-up gate is recorded as `verified` with `verificationMethod: "registration"`: asserted by whoever typed it, never demonstrated. Read `verificationMethod` whenever ownership has to be trusted, for example before treating the address as an identity:

| Value | Proved? | How it got there |
|---|---|---|
| `email-link` | yes | the holder opened a one-time link mailed to the address |
| `email-code` | yes | the holder pasted a code mailed to the address while creating the account, or (from open-pryv.io 2.0.0-rc.99) the code of a verification mail |
| `operator` | yes | the platform operator vouched for it |
| `registration` | no | the founding address, asserted at sign-up |
| `legacy` | no | set through the singular `email` field |
| `null` | no | data predating this field |

Accounts that never used the feature report their single primary address as one entry, so the array is always safe to read.

`verificationCooldownUntil` (from open-pryv.io 2.0.0-rc.93; `account.update` answers it too) is the time until which a resend of that address is refused, `null` when none is: see [resending](#verifying-addresses-on-an-existing-account).

An account holds at most `account.maxEmails` addresses (an operator setting, with a hard ceiling of 20), and exactly one is primary. The singular `email` field always mirrors the primary one.

The emails container (`:_emails:`) is read by the personal access only: an app or shared access never gets its entries, from `events.get` (naming it returns an empty list), `events.getOne` or a scope, whatever its permissions, and from the release after 2.0.0-rc.109 `streams.get` does not list it to them either (a `parentId` of `:_emails:` answers `403 forbidden`).

**Being told of a change** (from open-pryv.io 2.0.0-rc.106). Every entry of the emails container (`:_emails:`) created, updated or deleted by the `emails` operations of `account.update` (`add`, `setPrimary`, `remove`, `resend`), by `account.verifyEmail` or by the core (registration, verification mails) notifies the [scoped subscriptions](/reference/#scoped-subscriptions-websockets) and [scoped webhooks](/guides/webhooks/#scoped-notifications) covering it; only the personal token can name `:_emails:` in a scope, and a removed address is told as a deletion. An app that reads `:system:email` is told through a scope on that stream when the primary address changes or is proved (see [account fields](/guides/account-fields/#being-told-of-a-change)). `account.update` sends one coarse `eventsChanged` per call that wrote, and none when an `emails` operation is refused before any write (a `resend` inside the cooldown, an unknown address, an unverified address made primary).

## When a consent requires a verified address

A [cross-account consent offer](/guides/cross-account-messaging/#requiring-a-verified-email) can require a proved primary address (from open-pryv.io 2.0.0-rc.88). The core of the accepting account refuses the accept until the address is proved, so a consent page should help the person get there. The reference page, [app-web-user-account](/apps/app-web-user-account/), does it on both of its consent screens (the sign-in screen with consent invites, and the accept hand-off):

- Approve is not available until the primary address is proved; Decline always is.
- An address already on the account gets a "send the verification email" action (`emails.resend`). An account without one gets a field to add it (`emails.add`); the page makes it primary once proved (`emails.setPrimary`).
- The link may be opened on another device: the page reads the account again every few seconds and updates by itself.
- The proof belongs to the account, not to the request. If the sign-in request expires meanwhile (one hour), the next one finds the address proved.
- With `onAccount: false` the platform sends no verification mail, so an account whose address is not proved cannot give such a consent there.

The proof is a condition at the time of the accept. If the person later moves to an address that is not proved, the consent stays: the requester reads the [`verification/email` event](/guides/account-fields/) when it uses the address.

## Where to look next

- [Email configuration](/customer-resources/emails-setup/#email-verification): the operator view, including what the mails contain and how to change them.
- [API reference](/reference/#methods-account-account-verifyEmail): verify email address, and the `emails` operations of update account information.
- [System API](/reference-system/#request-an-email-challenge): the two registration endpoints.
- [app-web-user-account](/apps/app-web-user-account/): a reference application implementing all of the above, including the sign-up step and the verification page.

This surface is **beta**: it may still change before it is declared stable.
