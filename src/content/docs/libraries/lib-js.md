---
title: 'lib-js: the JavaScript client'
description: Overview of the official Pryv.io JavaScript/TypeScript client library (the `pryv` npm package) for Node.js and the browser, with links to the full docs.
---

`lib-js` is the official Pryv.io client library for **JavaScript / TypeScript**, published
on npm as [`pryv`](https://www.npmjs.com/package/pryv). It works both in **Node.js** and
in the **browser**, and wraps the [HTTP API](/reference/) with a small, promise-based
surface (connections, batched API calls, authentication helpers, high-frequency series,
and event/attachment helpers).

## When to use it

Reach for `lib-js` when you build a JavaScript or TypeScript app or service that talks to
a Pryv.io account, instead of calling the [REST API](/reference/) by hand. For other
languages, use the [OpenAPI definitions](/open-api/) to generate a client, or call the
API directly.

## Install

```bash
npm install pryv
```

## Minimal example

```js
const Pryv = require('pryv');

// An API endpoint is `https://{token}@{username}.{domain}/`
const connection = new Pryv.Connection('https://TOKEN@USERNAME.pryv.me');

// Batched API calls use the same method ids as the reference
const [result] = await connection.api([
  { method: 'events.get', params: { limit: 20 } },
]);

console.log(result.events);
```

In the browser, the same library is available as a bundle; see the repository for the
script-tag and authentication (auth request) flows.

## Sign-in button

In the browser, `pryv.Browser.setupAuth()` renders a sign-in button in the element named by
`spanButtonID`, runs the [auth request](/reference/#auth-request) when it is clicked, and
keeps the signed-in state in a cookie so it survives a reload.

```js
const service = await pryv.Browser.setupAuth({
  spanButtonID: 'pryv-button',
  authRequest: {
    requestingAppId: 'my-app',
    requestedPermissions: [{ streamId: 'diary', defaultName: 'Journal', level: 'read' }]
  },
  onStateChange: async (state) => {
    if (state.status === 'ACCEPTED' && state.key != null) {
      const connection = await pryv.connectFromKey(state.key, serviceInfoUrl);
    }
  }
}, serviceInfoUrl);
```

### A refused sign-in

Since `pryv` 3.16.0, a sign-in refused on the authentication page reaches
`onStateChange` as a `REFUSED` state carrying the page's `reasonId` and `message` (and
`serviceInfo`), on both the popup and the redirect paths, so the app can tell why:

```js
onStateChange: async (state) => {
  if (state.status === 'REFUSED') {
    // 'REFUSED_BY_USER': the person cancelled
    // 'REFUSED_MANDATORY_CONSENT' / 'MANDATORY_CONSENT_FAILED': a mandatory cmcInvites entry
    // 'MANAGED_ACCOUNT_UNAVAILABLE': actAsManagedOnly, and no managed account could be used
    showWhy(state.reasonId, state.message);
  }
}
```

`REFUSED` is followed by `INITIALIZED`: the sign-in button resets as before, and a listener
that only waits for `INITIALIZED` is unaffected. The reason codes are listed with the
[auth request](/reference/#poll-request) results. In the same release, the `ACCEPTED` state of
a popup sign-in keeps `cmcInvites` (the outcome of each
[consent invite](/guides/cross-account-messaging/#outcomes-in-the-accepted-body)) and
`delegation`, as the redirect path already did.

### Poll proof of the sign-in

The key of an auth request travels in URLs (the auth page address, the return URL, and the
logs and browser history that keep them), and used to be enough to collect the access the
request grants. From the `pryv` release that follows 3.24.0, the library adds a **poll proof**
(as in OAuth PKCE, RFC 7636 `S256`): it keeps a random verifier, sends only its SHA-256
(`pollChallenge`) with the request, and when the core answers `pollChallengeMethod: 'S256'`
(open-pryv.io 2.0.0-rc.106 or later), shows the verifier in the `Pryv-Poll-Verifier` header of
every poll. The core then delivers the token (or the one-time hand-off key) only to such a poll.
The verifier is never put in a URL, never reaches the auth page, and is never part of a state
handed to `onStateChange` nor of the stored sign-in. A core without the feature drops the
challenge and answers without the echo: the library sends no header and the flow is as before.

- **Sign-in button and `AuthController` (popup and redirect): on by default.** The verifier
  stays in the page: in memory for the popup, and in `sessionStorage` with the pending request
  across a redirect (same tab and origin, cleared on return). Opt out with
  `authRequest.pollProof: 'none'` (a setting of the library, never sent). Web Crypto is needed,
  so a page served over plain `http` (other than `localhost`) sends no challenge.
- **`service.startAccessRequest(authRequest, { pollProof: true })`: opt in.** When the core
  stored the challenge, the result carries `pollChallengeMethod: 'S256'` and `pollVerifier`.
  Keep the verifier secret, like a password for this one request.
- **Polling and connecting.** `service.pollAccessRequest(keyOrPollUrl, { pollVerifier })`,
  `service.connectFromKey(key, { pollVerifier })` and
  `pryv.connectFromKey(key, serviceInfoUrl, serviceCustomizations, { pollVerifier })` send the
  verifier given, else the one this process kept for that request, else none. An accepted
  request whose credential was withheld throws a `PryvError` with id `poll-verifier-required`
  (`pryv.ERRORS.POLL_VERIFIER_REQUIRED`); a wrong verifier surfaces `invalid-poll-verifier`.
  Never combine an explicit `pollVerifier` with a poll URL read from a return address (the
  `prYvpoll` query parameter, or any URL a link could set): pass the request's key, or the
  `poll` URL your app kept from `startAccessRequest`, so the verifier only ever goes to the
  core that created the request.

**Collecting in another process.** The verifier lives only in the page or process that started
the request. A page that hands `state.key` to its backend to call `connectFromKey(key)` there gets
`poll-verifier-required`: pass the verifier along (`startAccessRequest` with
`{ pollProof: true }` returns it), or set `authRequest.pollProof: 'none'` for that flow. A
platform can require a challenge on every request
([`access.requirePollChallenge`](/customer-resources/pryv.io-setup/#require-a-poll-proof-on-access-requests-optional));
it then refuses a request without one with `poll-challenge-required`
(`pryv.ERRORS.POLL_CHALLENGE_REQUIRED`) and says so in its service information
(`features.accessRequestPollChallenge.required`).

What the proof does not protect: code running in the app page (it can read the verifier), a
compromised auth page, a request started by someone else that the user is lured into approving,
and a fixed `authRequest.token` (readable in the pending request with the key alone: prefer a
generated token). Deciding the request is the auth page's role: with the key alone, unless the
auth page claimed the request (the decide proof, from open-pryv.io 2.0.0-rc.106, which needs
nothing from the library: see [Accept/Refuse access request](/reference-system/#acceptrefuse-access-request)).
See [Poll access request](/reference-system/#poll-access-request).

### Account menu

From lib-js 3.13, clicking the button while signed in opens a small **account menu**
instead of asking to log out. It shows the signed-in username, the service name and the
app id, and two actions:

- **Manage my account** opens the platform's account app (its profile page) in a new tab.
  The entry is hidden when no account app URL can be found (see below).
- **Log out** forgets the stored credentials. `SIGNOUT` reaches `onStateChange` when
  "Log out" is chosen (no longer on the click itself), then the button returns to its
  signed-out state.

The menu is a modal dialog: Escape, the close button or a click outside it close it, and
the keyboard focus stays inside while it is open. Its style uses the `.pryv-menu*` classes,
which a service's button stylesheet can override; its labels (`MENU_TITLE`, `LOGOUT`,
`MANAGE_ACCOUNT`, `APP`, `CLOSE`, `CANCEL`, in English and French) can be overridden by
the service's button messages, key by key.

Settings (beside `spanButtonID` and `authRequest`):

| Setting | Effect |
| --- | --- |
| `menu: false` | No menu: the click emits `SIGNOUT` and asks "Log out?" in a built-in dialog (the previous behaviour, without the browser's native `confirm()`). Cancelling it restores the signed-in state from the stored credentials: listeners see `LOADING`, then `ACCEPTED`. |
| `menu: { account: false }` or `menu: { hide: ['account'] }` | Hides an entry. The entries are `logout`, `account` and `info` (the service and app line). |
| `accountUrl` | Root URL of the account app, overriding discovery. |

**Where "Manage my account" points.** The button uses the first available of:

1. the `accountUrl` setting;
2. the `account` field of the [service information](/reference/#service-info);
3. the auth page URL of the sign-in (the `authUrl` of the auth request, kept with the
   stored credentials) with its trailing `/auth` removed, since the platform's account app
   serves its auth page at `/auth`;
4. none: the entry is hidden.

It opens `{root}/account/profile?pryvServiceInfoUrl={serviceInfoUrl}`.

### Controller methods

The `AuthController` (`button.auth` on the built-in `pryv.Browser.LoginButton`, or the
controller your own button creates) offers:

- `signOut()`: a confirmed logout. Emits `SIGNOUT` once, forgets the active account and
  re-initializes the controller. `signOut({ all: true })` also forgets the other remembered
  accounts.
- `accountUrl()`: the account app's profile URL described above, or `null`.
- `openAccountApp()`: opens that URL in a new tab and returns it, or returns `null`.
- `switchTo(username)`, `addAccount()`, `profiles()`, `currentProfile()`: see
  [Several accounts](#several-accounts) below.

### Custom button HTML

The HTML of the built-in button comes from the service's assets (`lib-js.buttonSignIn.html`) and
must hold an element with the id `pryv-access-btn-text`. From lib-js 3.20 it is filtered: the
elements `div span p br b i strong em small img a button`, classes, styles, `aria-*` attributes,
ids starting with `pryv-access-btn` and absolute http(s) images are kept; scripts, event handlers, links, inline SVG
and embedded content are removed (elements with their content), with a warning in the console. Without a usable text element,
a built-in button is shown. Use an image or a CSS background for a logo.

### Custom buttons

A custom button (the fourth argument of `setupAuth`) may implement an optional
`showMenu()`. When the signed-in button is clicked, the controller calls it; your button
opens its own menu and logs out with `auth.signOut()`. Returning `false` (or not
implementing `showMenu()`) keeps the previous contract: the controller emits `SIGNOUT` and
your button handles the logout itself.

### Several accounts

From lib-js 3.13 the button remembers the accounts signed in on the app, up to
`maxProfiles` (default 5; the least recently used is forgotten first), and the menu
switches between them:

- **Use this app for** lists the remembered accounts. Choosing one activates it without a
  sign-in while its access is still valid (checked with `access-info`); an access that was
  revoked or has expired is shown as "no longer available" and asked for again through the
  sign-in popup.
- **Another account...** (on platforms where `features.delegation` is set in the
  [service information](/reference/#service-info)) runs the auth request again with
  `actAs: 'allow'`: after signing in, the popup asks whom the access is for, the user's own
  account or an account they control through
  [account delegation](/guides/account-delegation/). An access granted for a controlled
  account is shown as `kim (via parent)`, and the menu then offers **Switch back to
  parent**. The app receives an access on the controlled account, never the delegate's own
  credentials; `connection.accessInfo().delegation` confirms it.
- **Log out** logs out of the active account and keeps the others remembered (no account is
  signed in afterwards); **Log out of all accounts**, shown when several are remembered,
  forgets them all.

`authRequest.actAs` controls what the popup may offer: `'allow'` (the server default),
`'deny'` (never another account), or a username to preselect. An app that supplies its own
fixed access `token` and lets users switch ends up with the same token value on several
accounts; set `actAs: 'deny'` to avoid it.

The controller exposes the same actions: `switchTo(username)` (`null`: the user's own
account), `addAccount()`, `profiles()` (`[{ username, actingAs?, active, available }]`) and
`currentProfile()`. A switch emits `SWITCHING` (`{ from, to }`) first, then `ACCEPTED` for
the new account, or for the previous one when the sign-in is refused. Listeners that ignore
`SWITCHING` see the usual `NEED_SIGNIN` then `ACCEPTED`. An `ACCEPTED` reached without a
sign-in (a remembered account, or the return to the previous one) carries the stored
`username` and `apiEndpoint` and no `key`, like the sign-in from stored credentials on page
load. Add `switch` to `menu.hide` to hide the switcher.

The built-in button keeps the active account in its usual cookie (`pryv-libjs-<appId>`)
and the remembered accounts in a second one (`pryv-libjs-<appId>-profiles`), so a version
of lib-js without account switching reads only the active account. From lib-js 3.20 the
stored sign-in is tied to the service information URL it was made with: under another URL
the app starts signed out.

## Full documentation

The authoritative documentation, browser usage, authentication flows, high-frequency
series and the complete API live in the repository:

- **Repository**: [github.com/pryv/lib-js](https://github.com/pryv/lib-js)
- **npm**: [`pryv`](https://www.npmjs.com/package/pryv)

See also [Get started](/getting-started/) and the [API reference](/reference/).
