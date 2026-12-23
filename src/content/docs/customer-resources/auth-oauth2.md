---
title: 'Pryv.io OAuth2 app authorization'
description: How Pryv.io apps obtain access to a user account, comparing the native access-request polling flow with the built-in OAuth2 authorization-code flow.
---


This document is for **app developers** choosing how their application obtains access to a Pryv.io user account, and for **platform operators** deciding whether to enable the OAuth2 layer. Pryv.io v2 supports two app-authorization flows side by side:

- the **Pryv-native access-request polling flow** (`/reg/access` — see [Authenticate your app](/reference/#authenticate-your-app)), and
- a standard **OAuth2 authorization-code flow** (RFC 6749 + PKCE / RFC 7636) served by the core itself.

Neither flow is deprecated. Pick per app using the decision matrix below.

## Which flow should my app use?

| Your situation | Recommended flow |
|---|---|
| Self-hosted webapp with its own login UI, tightly integrated with one Pryv.io platform | **Access-request polling** (`/reg/access`) — no client registration needed, works with the stock auth pages |
| SaaS product serving many users, possibly across platforms | **OAuth2** — standard redirect flow, refresh tokens, revocable app accounts |
| Third-party SDK / integration built on a generic OAuth2 client library | **OAuth2** — any RFC 6749-compliant library works against the discovery document |
| Device or CLI without a browser | **Access-request polling** (display the URL / QR, poll for approval) |
| Server-to-server access under an application identity (no end user in the loop) | **OAuth2 `client_credentials`** grant |
| A backend that reads one account, which authorized it once, without the user present | **`client_credentials` for a [client bound to one account](#client-credentials-for-a-client-bound-to-one-account)** (registry clients) |
| A service that holds a user's shared access and hands a resource server a read-only session | **[Exchanging a shared access](#exchanging-a-shared-access)** (registry clients) |

Both flows end in the same thing: a Pryv.io **app access** whose token authenticates API calls. The difference is how the token is obtained and how its lifetime is managed.

## The OAuth2 flow at a glance

1. Your app redirects the user's browser to `GET /oauth2/authorize` with `client_id`, `redirect_uri`, `scope`, `state`, and a PKCE `code_challenge` (S256 — mandatory for every authorization-code request, public and confidential clients alike). Generate `state` as an unguessable random value and remember it for step 3.
2. The user signs in and reviews the consent screen, which lists every permission your consent offer asks for (see [Scopes](#scopes)); the user may untick individual permissions — you receive only the kept subset.
3. The browser is redirected back to your registered `redirect_uri` with an authorization `code` and your `state`. **Verify the returned `state` matches the value you sent** before proceeding — this is your CSRF protection. The response also carries `iss` (RFC 9207); if your library supports it, confirm it equals the discovery document's issuer to guard against mix-up attacks.
4. Your app exchanges the code at `POST /oauth2/token` (with the PKCE `code_verifier`) and receives the token response.
5. API calls carry the access token as `Authorization: Bearer <token>`.

The token response is the standard RFC 6749 §5.1 JSON plus a Pryv extension field:

```json
{
  "access_token": "...",
  "token_type": "Bearer",
  "expires_in": 3600,
  "refresh_token": "...",
  "scope": "cmc:study-A",
  "apiEndpoint": "https://{token}@{host}/{path}/"
}
```

## Endpoints and discovery

Each deployment publishes an RFC 8414 discovery document at:

```
GET https://<deployment-base>/.well-known/oauth-authorization-server
```

It advertises `authorization_endpoint`, `token_endpoint`, `scopes_supported`, `code_challenge_methods_supported` (`["S256"]`) and the supported grant types, and since 2.0.0-rc.69 `introspection_endpoint` (`POST /oauth2/introspect`, RFC 7662, for confidential clients the operator allowed to introspect) and `revocation_endpoint` (`POST /oauth2/revoke`, RFC 7009). Point any generic OAuth2 client library at this document instead of hardcoding endpoint URLs.

The issuer is the core's own URL unless the operator sets `oauth.issuer` (for instance a vanity host such as `https://auth-eu.<domain>`); the discovery document always names the configured issuer. Operators: see "`issuer` (optional)" in the [OAuth2 operator guide](https://github.com/pryv/open-pryv.io/blob/master/docs/oauth2.md).

With OpenID Connect on (at least one signing key), `/.well-known/openid-configuration` and the JWK Set `/oauth2/jwks` are served too, and registry clients may ask for `openid`; without a key both answer 404. From open-pryv.io 2.0.0-rc.111 the signing keys can be one set for the whole platform, generated and rotated by the core: see [OpenID Connect signing keys](/customer-resources/platform-configuration/#openid-connect-signing-keys-one-set-per-platform).

## Scopes

There are no coarse wildcard scopes: every grant is an explicit, granular permission set, with the same expressiveness as a native `accesses.create` permissions array, including per-stream levels (`read`, `contribute`, `manage`, `create-only`) and feature permissions such as `{"feature": "selfRevoke", "setting": "forbidden"}` (the feature names are a closed set, listed in the [access data structure](/reference/#data-structure-access)).

The `scope` parameter carries exactly **one consent-offer reference**: `scope=cmc:<offer-name>`. The offer is a cross-account consent request your app account publishes once (with the permission list and the consent texts shown to the user); the platform operator registers it on your OAuth client under `<offer-name>`. At authorization time the server resolves the offer and the consent screen displays each permission.

**One scope stream per offer.** Publish each offer on its own scope stream (the `:_cmc:apps:*` stream the `consent/request-cmc` event is written to, e.g. `:_cmc:apps:my-app:read` and `:_cmc:apps:my-app:write`). Between one account and your app account, a consent on a scope stream replaces the earlier one on that stream (see [cross-account messaging](/guides/cross-account-messaging/#revoking), "A second accept on the same scope replaces the first"), and each OAuth grant is the consent to one offer. With two offers on one scope stream, authorizing one ends the user's grant of the other and every access token of it (its refresh tokens then answer `invalid_grant`), and authorizing the other again ends the first. This holds across two clients registered on the same app account too. The platform does not refuse such a registration (an offer's scope stream is known only once the offer is read); the operator's registration tool reminds of it when a client has several offers, and the core logs a warning when a consent ends a grant on the same scope stream.

This section describes clients backed by an app account. A platform may also register **registry clients**, whose scope vocabulary comes from an OAuth extension the operator installs; their scopes, consent screen (composed with what the user already granted, where unticking narrows the grant when the screen shows the composed offer) and token `scope` follow that extension: see the [OAuth2 operator guide](https://github.com/pryv/open-pryv.io/blob/master/docs/oauth2.md) and the platform's own documentation. Since 2.0.0-rc.87, a consent posted on the composed screen (with `shownDigest`) still sets the grant to exactly what was ticked, but the session it mints (and its refresh chain and token `scope`) holds only the ticked streams the request names, through the stream tree, each at the lower of the ticked and the requested level; the ticked features are kept. On a re-authorization, each stream entry of the composed `/oauth2/authorize/offer` that the request names carries `requested: true` (display only), so a consent screen can show the streams already held outside the request apart. A composed consent that keeps none of the requested streams is refused with `400 invalid_scope`, `reason: "request-no-reach"`, before anything is written.

**All-or-nothing by default.** Unless the offer sets `allowUserChoice: true`, the consent is take-it-or-leave-it: the user accepts the whole permission set or denies (no cherry-picking). Set `allowUserChoice: true` in your offer to let the user untick individual permissions — and flag any entry your app cannot run without as `mandatory: true` so it stays locked (the user's only way to withhold it is to deny the whole request). The minted access always carries **exactly the granted subset**, so always read the effective grant (see below) rather than assuming the full offer.

**How each entry opens.** Once the offer allows user choice, an entry can also carry `optIn: true`, which makes the consent screen present it **unticked**, so the user has to choose it. The three states are:

| Entry carries | The user sees |
|---|---|
| `mandatory: true` | ticked and locked, with a "required by this app" note |
| neither flag | ticked, and they may untick it |
| `optIn: true` | unticked, and they may tick it |

`optIn` is display-only: it decides how the screen opens, never what may be granted, so an opt-in entry the user leaves unticked is simply absent from the grant. An entry may not carry both flags. A forbidden feature (`{ "feature": …, "setting": "forbidden" }`) is a restriction on your app, not a permission: since 2.0.0-rc.68 it is always mandatory, and an offer marking one `optIn` is refused. Where consent is your lawful basis under the GDPR, prefer `optIn`: [Recital 32](https://gdpr.eu/recital-32-conditions-for-consent/) states that pre-ticked boxes do not constitute consent.

**Offers that require a verified email.** An offer may carry `requireVerifiedEmail: true` (see [cross-account messaging](/guides/cross-account-messaging/#requiring-a-verified-email), from open-pryv.io 2.0.0-rc.88). The first authorization on such an offer is refused while the account's primary address is not proved: `/oauth2/authorize/accept` answers `400 invalid_grant`, naming `cmc-verified-email-required`. A re-authorization on an existing grant is not checked again, and the OAuth consent screen does not yet help the person verify the address.

**Offers on another platform.** From open-pryv.io 2.0.0-rc.100, on a platform that limits its exchanges to listed platforms ([`cmc.allowedPeerHosts`](/guides/cross-account-messaging/#closed-deployments-cmcallowedpeerhosts)), an authorization whose offer is published on another host answers `invalid_scope`, without reading it. From the same release, reading an offer follows the rules of every call to a counterparty: no private, loopback or reserved destination (unless listed in `cmc.allowedPrivateHosts`; the platform's own names are always allowed), https only unless `cluster.allowInsecurePeerUrl`, no redirect. **An offer published on a private network** therefore needs its host in `cmc.allowedPrivateHosts`; otherwise the authorization answers `invalid_scope`, and the host and the rule are in the server's log only.

Two consequences worth designing for:

- **The grant is a durable consent on the user's account.** The user can revoke it (or narrow it) at any time from their account tooling; revocation makes your next token refresh fail with `invalid_grant` (re-run the authorization flow), and narrowing reaches your live access tokens at once (since 2.0.0-rc.68; earlier releases applied it at the next refresh). Revocation targets the durable consent (the data-grant): deleting it breaks the refresh chain and, since 2.0.0-rc.64, deletes the live session accesses minted from it too, so account tooling and UIs should revoke the data-grant rather than rely on any single access token expiring. Since 2.0.0-rc.66 a refresh keeps, stream by stream, what both your consent and the current grant allow: a stream the user narrowed is kept at the narrowed level, an exclusion the user added below a stream you hold (a child stream at `none` or `create-only`) and a feature restriction added to the grant reach the refreshed access, and a refresh left with no stream fails with `invalid_grant`. Since 2.0.0-rc.68 the access minted at consent also starts under the grant's restrictions, and when the grant changes (the user narrows it, a re-consent, a consent scope update) each live access token of your app is brought at once to what its next refresh would mint; one left with no stream is deleted, and its refresh then fails with `invalid_grant` unless the user widened the grant again meanwhile.
- **Re-authorizing merges per stream.** When the user consents again to an app that already holds a grant, the new consent is joined into the grant stream by stream (a stream at `read` consented again at `contribute` holds `contribute`). A consent combining `read` and `create-only` on one stream is refused with `400 invalid_scope`: no level grants exactly both, so ask for `contribute` if your app needs both.
- **Always read the effective grant, not the requested one** — call `GET /access-info` with the access token to see the exact permissions you hold.

## Multi-core deployments: the `apiEndpoint` extension

On a multi-core platform, each user's data lives on one specific core. The `/oauth2/*` endpoints are available on every core, but **API calls must target the user's own core**.

- **Clients SHOULD read the `apiEndpoint` field from the token response** and use it as the base for all subsequent API calls. It already points at the right core (and embeds the token in Pryv's standard [API endpoint format](/reference/#api-endpoint)).
- **Pseudonymous grants** (a registry client with `pairwise` subjects, or an offer asking for a pseudonym; since 2.0.0-rc.69) get no `apiEndpoint`: the app knows the account by an alias only, given as the token's subject and in `access-info`, and the token is accepted at that alias only.
- **Vanilla RFC 6749 clients** that ignore `apiEndpoint` and call an arbitrary core will receive **HTTP `421 Misdirected Request`** with an error body containing `coreUrl` — the base URL of the user's core. Retry the same request against `coreUrl`.
- **Consent UIs**: when the signed-in account is served by another core than the one that issued the authorization (the app used another region's address), the signed-in `/oauth2/authorize/offer` and `/oauth2/authorize/accept` answer `421 { "error": "wrong_core", "error_description", "coreUrl" }` (from open-pryv.io 2.0.0-rc.74). The flow cannot move to that core: end it with a message (the host of `coreUrl` may be shown) and a way back to the app (`/oauth2/authorize/refuse`); do not send the user back to the sign-in.
- **A core without a usable address** (from open-pryv.io 2.0.0-rc.101): when the platform has no usable address for the account's core (none, or one that leads back to the core that answers, in any spelling), the API's `421 wrong-core` and the `421 wrong_core` of `/oauth2/introspect`, `/oauth2/revoke`, the token exchange and `/oauth2/token` on an account's own host carry **no `coreUrl`**. Retry later; never fall back to the core that answered. Before, `coreUrl` could name that same core, `null/` or an empty url.
- **Revoking a token of another core** (from open-pryv.io 2.0.0-rc.102): `POST /oauth2/revoke` of a token that lives on another core always answers `421 { "error": "wrong_core" }` (with `coreUrl` when an address of that core is known), never `200` with nothing revoked. Send the revocation to that core.
- **Full accounts** (from open-pryv.io 2.0.0-rc.100, on a platform that sets [account quotas](/customer-resources/rate-limiting/#account-quotas)): `/oauth2/authorize/accept` answers `403 { "error": "access_denied", "reason": "quota-exceeded" }` before anything is written or withdrawn. A consent to an offer needs room for one event, a registry client's first consent for one access; a consent that reuses the client's grant needs none, and one that replaces it is refused (the grant kept) only while the account is above its quota. Tell the person the account is full. A consent the app's own account has no room to receive leaves no relationship.

```json
{
  "error": {
    "id": "wrong-core",
    "message": "User \"alice\" is hosted on a different core. Retry the request against the URL in `coreUrl`.",
    "coreUrl": "https://core-b.example.com"
  }
}
```

[lib-js](https://github.com/pryv/lib-js) handles this automatically.

## Token lifetimes and refresh

Unlike Pryv-native app tokens (long-lived until revoked or expired via `expireAfter`), OAuth2 access tokens are **short-lived** (1 hour by default) and come with a **refresh token** (30-day sliding window, 90-day absolute cap, by default — operators can tune all three). Refresh with:

```
POST /oauth2/token
grant_type=refresh_token&refresh_token=...&client_id=...
```

Each refresh rotates the refresh token; the response carries a new access token, a new refresh token and the `apiEndpoint` (not for a pseudonymous grant). Since 2.0.0-rc.69 the access token a refresh replaces expires 60 seconds later (operator setting `oauth.refreshRetireGraceSeconds`), so switch to the new one at once. To sign out, revoke either token at `POST /oauth2/revoke`: it ends that refresh chain only (other devices and the user's consent stay).

**Sender-constrained (DPoP) chains** (from open-pryv.io 2.0.0-rc.102): a refresh of a DPoP-bound token chain sent without a proof by the chain's key (no proof, or a proof by another key) is refused with `400 invalid_dpop_proof`, and the refresh token is not spent: send the refresh again with a proof by the right key. Before, the refused request used the token up, so the client's next refresh read as a reuse and ended the grant.

**Client-credentials tokens** (from open-pryv.io 2.0.0-rc.102): an access token of the `client_credentials` grant can be revoked at `POST /oauth2/revoke` and introspected at `POST /oauth2/introspect`. A token issued by an earlier release stays as it was until it expires (1 hour by default): its revocation answers `200` while it keeps working, and its introspection answers `active: false`.

**A busy server** (from 2.0.0-rc.87): when the server is checking too many passwords and client secrets at once, `POST /oauth2/token`, `/introspect` and `/revoke` answer `503 { "error": "temporarily_unavailable" }` with `Retry-After`, without checking the client's credentials (never `invalid_client`). A refresh, client-credentials or token-exchange request can be sent again after the delay. An authorization code is single-use and spent by the refused exchange (its access is revoked): start a new authorization. See [access tokens](/concepts/#accesses) for how this relates to the general access model.

**A platform DB without an answer** (multi-core platforms, from open-pryv.io 2.0.0-rc.90): while the platform DB changes leader, an OAuth endpoint that cannot read a client, a code or the core list within the wait answers `503 { "error": "temporarily_unavailable" }` with `Retry-After`, instead of taking the missing row for an invalid code or an unknown client. `POST /oauth2/revoke` no longer answers `200` when it could not read the core list. Send the request again after the delay; see [What do clients see while the platform DB changes leader?](/faq-infra/#what-do-clients-see-while-the-platform-db-changes-leader).

**When introspection sees a revocation** (multi-core platforms, from open-pryv.io 2.0.0-rc.99). `POST /oauth2/introspect` is answered by the token's own core, which checks its own data: a token revoked at `POST /oauth2/revoke`, a deleted or expired session and a withdrawn consent read `active: false` at once, as before. The client records and the client revocations are read from that core's own copy of the platform DB when it is in sync with the leader: an operator's `revoke` or `suspend` of a client made on another core is seen after the replication delay (milliseconds in normal operation) instead of immediately. A copy that has not heard from the leader within `storages.engines.rqlite.localReadFreshnessMs` (1000 ms by default) is not used, and the operator can turn these reads off (see [How soon does a core see a change made on another core?](/faq-infra/#how-soon-does-a-core-see-a-change-made-on-another-core)). A resource server that caches introspection answers adds its own cache time to this delay.

**Health probes against introspection.** A token the answering core's copy does not hold is always looked up at the leader (it may have been issued a moment ago on another core), so a probe that introspects a new random token each time costs a leader round trip per call. Probe without credentials (the uniform `401`) or with one fixed token instead.

## Token exchange for resource servers

From open-pryv.io 2.0.0-rc.73, a **resource server** in front of a core (an API facade, an agent gateway) can trade the access token a user's client sent it for a session of its own on the user's core (OAuth 2.0 Token Exchange, RFC 8693), then call the data API with that derived token. The user's authorization named the resource server (`aud` / `resource`) when the client obtained its token.

The resource server is a registry client the operator registers with `--can-exchange` (confidential, with an audience list). It posts to the token endpoint with its own client authentication:

```
POST /oauth2/token
grant_type=urn:ietf:params:oauth:grant-type:token-exchange
&subject_token=<the access token the client sent>
&subject_token_type=urn:ietf:params:oauth:token-type:access_token
```

The answer carries `access_token`, `issued_token_type`, `token_type: Bearer`, `expires_in`, `scope` and `api_base` (the account's API base URL), no refresh token. The derived session has the client's permissions, lives no longer than the client's session, ends when that session is deleted or the grant withdrawn, and a repeated exchange of the same subject token answers the same token while it lives. An unusable subject token answers `invalid_grant`; a subject session living on another core answers `421 wrong_core` with its `coreUrl` (without it, from 2.0.0-rc.101, when that core has no usable address).

Operators: advertise the grant by adding `urn:ietf:params:oauth:grant-type:token-exchange` to `oauth.grantTypesSupported`. With `oauth.audienceBoundSessions` (`true` by default since 2.0.0-rc.82; `false` from 2.0.0-rc.73 to 2.0.0-rc.81), the data API refuses the client's own token for a resource server: it works only through that resource server's exchange. From 2.0.0-rc.112 the previews server refuses such a token with the same `WWW-Authenticate` challenge as the API (the header was missing there). Set it to `false` explicitly on a core whose resource servers do not exchange yet. Full rules, errors and lifecycle: [OAuth2 operator guide, § 1e](https://github.com/pryv/open-pryv.io/blob/master/docs/oauth2.md#1e-token-exchange-rfc-8693-for-resource-servers).

From 2.0.0-rc.75 the resource server may also send `subject_token_resource`, the resource URL at which it received the subject token: it must be the token's audience (`400 invalid_target`, "the subject token was not issued for the resource it was presented at"), so a token issued for one account's address is not exchanged when presented at another's. `resource` / `audience` keep naming the resource server itself.

**Where the exchange reads** (multi-core platforms, from open-pryv.io 2.0.0-rc.104). The client records (the resource server's and the subject token's client) and the subject token's index are read from the answering core's own copy of the platform DB, as for [introspection](#token-lifetimes-and-refresh), within `storages.engines.rqlite.localReadFreshnessMs`. A successful exchange on a core that is not the platform leader waits for one round trip of reads to the leader (the two revocation reads, made together) instead of five. What this means for a resource server:

- **A revoke stops the exchange at once.** The revocations of both clients are still read at the leader before anything is issued, and a resource server that was ever revoked is decided on its record as the leader holds it.
- **A suspension** made on another core within the replication delay ends a session exchanged meanwhile at its next request (the data API checks both clients' status).
- **A change of a resource server's role (`canExchange`) or allowed audiences, or of the subject client's role,** reaches a core that is not the leader after the replication delay (milliseconds; at most `localReadFreshnessMs`). It does not end a session already exchanged: that session lasts until its expiry, at most the resource server's access-token lifetime. To cut a resource server off at once, revoke or suspend it.
- **A secret rotation not yet replicated** to the answering core: the new secret is checked against the leader's record before the exchange is refused, so a correct secret is not answered `invalid_client`.

## Exchanging a shared access

From open-pryv.io 2.0.0-rc.111, a service that holds the token of a user's **shared access** (a link the user created and gave it, with its API endpoint) can trade it for a **read-only session issued for one of its own resources**, then hand that session to its resource server, which introspects it or [exchanges it](#token-exchange-for-resource-servers) like any session issued for it. The shared access itself is not changed. The session is never wider than the access, and it ends with it.

The service is a registry client the operator registers with `--can-exchange-access` (registry field `canExchangeAccess`): confidential (`client_secret_basic` or `private_key_jwt`), with an audience list, never `--any-audience`. It posts to the token endpoint with its own client authentication:

```
POST /oauth2/token
grant_type=urn:ietf:params:oauth:grant-type:token-exchange
&subject_token=<the token of the shared access>
&subject_token_type=urn:pryv:params:oauth:token-type:access
&subject_account=<the name the access is used at>
&resource=<one of the caller's audiences>
&scope=<in the extension's grammar>
```

| Parameter | Rule |
|---|---|
| `subject_token_type` | `urn:pryv:params:oauth:token-type:access`. With `urn:ietf:params:oauth:token-type:access_token`, the [exchange of a client's token](#token-exchange-for-resource-servers) runs, unchanged. |
| `subject_account` | Required: the name the access is used at, as in its API endpoint: the account's username (or a former username it still holds), or the access's alias when it has one. A token alone does not name its account. |
| `resource` | Required, one value: the resource the session is issued for, one of the caller's audiences: an exact entry, or a [per-user entry](#per-user-resource-addresses) whose address is a name the access is used at (its alias for an aliased access, never the username). |
| `scope` | Required, in the extension's grammar, within the caller's registered scope. No `openid` nor `offline_access` (`invalid_scope`). |
| `requested_token_type` | Optional; if given, `urn:ietf:params:oauth:token-type:access_token`. |
| `actor_token`, `actor_token_type`, `audience`, `subject_token_resource` | Refused (`invalid_request`). |

- **What the session holds.** What the scope asks, met with what the access holds through the stream tree, every level capped at `read`. A `create-only` entry of the access gives nothing, nor does a scope token asking for `create-only`. `webhooks`, `secretSharing` and `accessCreation` are always forbidden on it, whatever the caller's `--allow-feature`. Nothing in common: `invalid_scope`.
- **Forced streams** (from 2.0.0-rc.112). A shared access holding forced streams (an access migrated from v1, or one created by an access that holds them) keeps them through the exchange: the session, and the resource server's copy of it, read only events inside the shared access's forced streams, as the shared access does when used directly (up to 2.0.0-rc.111 they read outside them). With [`accesses.childClip: enforce`](/customer-resources/administrators/#limiting-shared-accesses-to-their-managing-access) the session also gets the forced streams of the app access that manages the shared access, and is limited to what that app access holds at the time of the exchange.
- **Which accesses.** A plain shared access only. A personal or app access, an access an OAuth session created, or one carrying a marker a server component owns (cross-account messaging, delegation, managed storage, DPoP) is refused: `invalid_grant`, "this access cannot be exchanged". A `pairwise` caller needs an access with an alias. An unknown, expired or deleted access, an unknown account, an access presented at a name it may not be used at, a suspended account: one answer, `invalid_grant`, "subject token is not active". An account on another core: `421 wrong_core` with `coreUrl`, only once the `resource` check has passed.
- **Lifetime.** The caller's `accessExchangeTTL` (`--access-exchange-ttl`, in seconds, at most 7776000, that is 90 days), else its access-token lifetime, never past the access's own expiry (nor its managing access's). It is not capped by `oauth.accessTokenTTL`: the session is read-only, issued for one resource, and ends with the access. Under two seconds left: `invalid_grant`.
- **Reuse.** One session per access, caller, resource and scope: the same request answers **the same token** while it lives (its expiry moved forward, never earlier). Another scope is another session; at most 16 live sessions per access (`invalid_request`, "too many sessions for this access"). An exchange that races a change of the access answers `invalid_grant` and leaves no session.
- **Response** (`Cache-Control: no-store`): `access_token`, `issued_token_type`, `token_type: Bearer`, `expires_in`, `scope` (the extension's echo over what the session holds) and `api_base` (built on the access's alias when it has one; no credential). No `refresh_token`, `id_token` nor `apiEndpoint`. The extension's hooks see `grantType: 'access-exchange'`.
- **The session** is an access of the account named `oauth:<caller id>`, issued for the resource: with `oauth.audienceBoundSessions` on (the default), the data API refuses it and it works through the resource server. Introspection answers `client_id` the caller, `aud` the resource, and `sub` the access's alias, else the user's stable id.

**It ends with the access.** The session is deleted with the shared access (and the sessions a resource server derived from it with it), is inactive once the access expires, and is deleted when the owner changes the access's permissions or its expiry, also while it is being minted: exchange again for a session cut to the access as it now stands (renaming the access changes nothing). It is inactive while the caller is revoked, suspended, under review or no longer registered with `--can-exchange-access`. `purge-grants <caller>` deletes the caller's sessions and leaves the shared accesses alone.

**It ends when the stream tree changes** (from 2.0.0-rc.112). A move of any stream of the account (`streams.update` changing `parentId`) ends every session obtained by exchanging a shared access of that account, and the resource servers' copies of them: a move can take a stream out of an access, or put one under a session's stream, without changing the access itself. A stream deleted for good (the second `streams.delete`, not trashing) does the same, since its id is free again and may be created under another parent. The client exchanges again and gets a session cut on the tree as it now stands (`invalid_scope` when nothing it asked is left). An exchange in flight during such a change answers `invalid_grant` when the permissions computed again after its insert differ. A rename, a `clientData` update, or an update repeating the current `parentId` ends nothing. Up to 2.0.0-rc.111, a session minted for a stream below one the access holds kept that stream when the stream was moved elsewhere, up to its exchange lifetime.

Operators: `--can-exchange-access` and `--access-exchange-ttl` are vetted fields (a change puts an active client under review). Audit events `oauth.token.access_exchanged` and `oauth.token.access_exchange_refused`. No configuration key. Full rules: [OAuth2 operator guide, § 1e, exchanging a shared access](https://github.com/pryv/open-pryv.io/blob/master/docs/oauth2.md#exchanging-a-shared-access).

## Client credentials for a client bound to one account

From open-pryv.io 2.0.0-rc.111, a registry client can serve **one account** and read it without the user present: a backend that the account authorized once. The operator registers it with `--account-binding` (registry field `accountBinding`). With its key, the client then obtains by `grant_type=client_credentials` a session of **at most five minutes** holding what that account's grant holds (or less, by `scope`), issued for the client's single resource server and usable only through that resource server's [token exchange](#token-exchange-for-resource-servers): the data API refuses it. The session hangs on the grant, and ends or narrows with it.

**Registration.** `private_key_jwt` only (no secret), exactly one `--audience` (no `{username}` entry, never `--any-audience`), and the grant types `authorization_code` (the bound account's consent) and `client_credentials`. Without the flag, a registry client cannot list `client_credentials`. The flag is a vetted field; withdrawing it stops new sessions, and those issued end within their five minutes.

**The binding.**

- The operator names the account with `node bin/oauth-client.js bind <clientId> --username <name>`, on the account's home core. That is the one way to bind the client; the account then consents as usual.
- **A consent never binds** (from 2.0.0-rc.112). While no account is bound, every consent is refused at `/oauth2/authorize/offer` (signed in) and at `/accept`: `403 access_denied`, `reason: "client-not-bound"`, nothing written. The core logs a warning at boot for each account-bound client still without a binding.
- Any other account than the bound one is refused the same way, with `reason: "client-bound-elsewhere"`. A consent UI should tell the person that this app serves another account (or, for `client-not-bound`, is not set up yet).
- The binding outlives the grant: when the account deletes its grant, nobody else can take the client, and the account's next consent is served again. A grant given to an earlier registration of the same client id never serves a later one: the account consents again.
- `node bin/oauth-client.js unbind <clientId>` releases it, on the bound account's home core, refused while that account holds a live grant of the client unless `--force`. Then run `purge-grants <clientId> --yes` on that account's home core when its grant must end too. An erased account leaves its binding in place: release it with `unbind --force`.
- **After an `unbind`** (or a `bind` to another account), the refresh tokens and pending authorization codes of the former account answer `invalid_grant` on every core, and a refused refresh token ends its chain: binding that account again does not bring it back, the account consents again. Its sessions already issued end within the client's access-token lifetime, its `client_credentials` sessions within their five minutes.

**Upgrading from 2.0.0-rc.111** (BREAKING for clients registered with `--account-binding`). On 2.0.0-rc.111 the first account that consented bound the client, and a client with no binding kept refreshing its tokens. From 2.0.0-rc.112, before upgrading, run `node bin/oauth-client.js show <clientId>` for each such client, and `bind` every one that prints `not bound yet`. Otherwise its consents are refused (`client-not-bound`) and its refresh tokens and codes answer `invalid_grant`, which ends their chains for good. A client already bound, including by a first consent on 2.0.0-rc.111, keeps its binding.

**Request.**

```
POST /oauth2/token
grant_type=client_credentials
&client_assertion_type=urn:ietf:params:oauth:client-assertion-type:jwt-bearer
&client_assertion=<the client's private_key_jwt assertion>
&scope=<optional, in the extension's grammar>
```

Without `scope`, the session holds everything the grant holds; `openid` and `offline_access` are refused (`invalid_scope`). `resource` / `audience` are optional; when given, they must be the client's one audience (else `invalid_target`). A secret, or no assertion: `401 invalid_client`.

**Response** (`Cache-Control: no-store`): `access_token`, `token_type: Bearer`, `expires_in` (300 at most, or the client's shorter access-token lifetime), `scope` (the extension's echo). No `refresh_token`, `id_token`, `apiEndpoint` nor `api_base`. The same scope again answers **the same token** while it has more than a minute left; with a minute or less, a new session is minted and the old one runs to its own expiry. At most 16 scopes with a live session per grant (`invalid_request`, "too many sessions for this client"). The extension's hooks see `grantType: 'client_credentials'`.

**Refusals.**

| Answer | Cause |
|---|---|
| `400 invalid_grant`, "no account is bound to this client" | No account was named with `bind` (on 2.0.0-rc.111, none had consented yet), or the operator ran `unbind`. |
| `400 invalid_grant`, "this application does not serve this account" | At the refresh or the code exchange (from 2.0.0-rc.112): the operator ran `unbind`, or bound another account, since the account consented. The refresh chain ends. |
| `400 invalid_grant` | The bound account holds no live grant of the client's current registration (it deleted its grant, or has not consented to a new registration yet), is suspended, or was erased. A request that races a change of the grant also answers it, and leaves no session. |
| `421 wrong_core`, with `coreUrl` | The bound account lives on another core: send the request there. |
| `400 unauthorized_client` | The client is not active, or `oauth.audienceBoundSessions` is off on that core (the session would then open the data API directly, which this grant never gives). |
| `400 invalid_scope` | A scope beyond the client's registered one, or one that leaves no stream of the grant. |

**The session** is an ordinary session of the grant (`clientData.oauth.clientCredentials: true`): the grant deleted or narrowed, the client revoked, suspended or purged, the account suspended, each reaches it at once. Introspection and revocation work as for any session.

**Key sets (`jku`), for every client.** From 2.0.0-rc.111, a `private_key_jwt` assertion whose header names a key set (`jku`) other than the client's registered `jwks_uri` is refused (`invalid_client`); with an inline key set, any `jku` is refused. The keys were and are always read from the registered set. For a bound client, the key is the only credential of an unattended reader of the account: keep it in a `--jwks-uri` the operator can rotate.

Operators: watch `oauth.token.client_credentials_refused` (with its `reason`); `oauth.client.account_bound` and `oauth.client.account_unbound` record the binding, and the issuance row `oauth.token.issued.client_credentials` carries `bound: true`. `client_credentials` of app-account clients is unchanged. No configuration key. Full rules: [OAuth2 operator guide, § 1c, client credentials for a client bound to one account](https://github.com/pryv/open-pryv.io/blob/master/docs/oauth2.md#client-credentials-for-a-client-bound-to-one-account).

## Per-user resource addresses

From open-pryv.io 2.0.0-rc.75, a resource server (an API facade, an agent gateway, an adapter) can be addressed at each account's own host. An `allowedAudiences` entry of a client (a registry client's `--audience`, or the metadata-document template's `client.allowedAudiences`) may be written `https://{username}.<host>[:port][/path][?query]`: exactly one `{username}`, as the first host label.

- **Matching.** A requested `aud` / `resource` matches such an entry when its first host label has the shape of an account name; the address is stored with that label as any audience. Exact entries keep working beside it and are matched first.
- **Bound at consent.** The signed-in `/oauth2/authorize/offer` and `/oauth2/authorize/accept` accept the address only when its label is the signed-in account's current username and not a name the platform answers itself (a service host, a core id, a static DNS entry, an OAuth issuer label, a hosted site): otherwise `403 { "error": "access_denied", "reason": "audience-account-mismatch" }`, before anything is written. A former username is refused for a new authorization; existing authorizations keep their address after a username change.
- **Address aliases** (from 2.0.0-rc.76). The label may also be one of the signed-in account's [address aliases](/reference/#methods-account-account-addressAliases.create), names the owner mints (`a-` + 8 letters or digits) to give an app instead of the username. The consent then adopts the alias for this client's grant, whatever its `subjectType`: introspection `sub` is the alias string, and `api_base`, the token's address and `aud` are that one name; the tokens are used at that address only and the username is never served to the app. One grant per alias: an alias another grant holds, another account's alias or a former username is refused `audience-account-mismatch`, except that from 2.0.0-rc.79 the owner consenting at their own alias that another app's grant holds is answered `403 access_denied` with `reason: "address-alias-held"` (the owner frees it by deleting the alias or withdrawing that app); the same client re-authorizing at its alias joins its grant. The signed-in `/offer` answers `addressAlias` when the consent adopts one. A consent at the username over a grant that adopted an alias is a change of subject (`subjectChange`, `acknowledgeSubjectChange` required, `from: "pseudonym"` to `"pseudonym"` included); for a `pairwise` client the new grant then gets a random `r-` alias, so `sub` and `api_base` name that alias while `aud` stays the username address: call the core at `api_base`. When the owner deletes the alias, or withdraws the grant, its sessions and refresh tokens end and the alias no longer reaches the account; a grant that merely expired, or whose client was revoked and registered again, keeps the alias for the next consent at that address. An app-account client is refused an alias address at `/accept`.
- **Client list changed.** An authorization whose audience the client's list no longer holds (or whose client is gone) answers `400 invalid_target`, `reason: "audience-not-listed"`: restart the flow.
- **Token exchange.** A subject token issued for such an address is exchanged when the resource server lists the matching entry; on the home core the address must name the subject account.
- **The account moved, or the request reached the wrong core:** on the host of an account another core serves, `/oauth2/token` answers `421 { "error": "wrong_core", "error_description", "coreUrl" }` with `Retry-After` before any code or refresh token is read (from 2.0.0-rc.101 without `coreUrl` when that core has no usable address), and `/oauth2/authorize` answers `421` with a static "this address has just moved" page. Retry the same address after the delay. From 2.0.0-rc.77 the host read is the client-facing one (`X-Forwarded-Host` from a proxy the core trusts, else `Host`); from 2.0.0-rc.102 its last entry, the one the proxy next to the core wrote (see [the forwarding headers](/customer-resources/rate-limiting/#the-routes-that-matter)).

Operators: add a per-user entry only once every core of the platform runs 2.0.0-rc.75 (an older core matches it to nothing); the entry is the same on every core. Full rules: [OAuth2 operator guide, § 1c, resource indicators](https://github.com/pryv/open-pryv.io/blob/master/docs/oauth2.md#resource-indicators-aud--resource).

## Per-user issuer

From 2.0.0-rc.77 an operator can make each account's own host its OAuth issuer (`oauth.perUserIssuer`, off by default; platforms with per-user hosts only). An app that knows the account's address then finds the authorization server at that address. While it is off, nothing on this page changes.

At `https://<name>.<domain>`, where `<name>` is a username or an address alias the core serves:

- **Discovery.** `/.well-known/oauth-authorization-server` and `/.well-known/openid-configuration` name the issuer `https://<name>.<domain>` and list their endpoints under it.
- **Authorization.** `iss` (RFC 9207) on every redirect and `pryvApi` name that issuer; a `resource` / `aud` on another host is refused `invalid_target`. The consent calls (`/oauth2/authorize/offer`, `/accept`, `/refuse`) must reach the issuer the authorization was made at, else `400 invalid_request` with `reason: "issuer-mismatch"` (restart the flow). Only the account the host names consents there (its username, or a consent adopting that address alias); anyone else gets `403 access_denied`, `reason: "audience-account-mismatch"`.
- **Tokens.** A code or refresh token is redeemed at its issuer only (`invalid_grant` elsewhere; a refused refresh token is not used up), and the id_token `iss` is that issuer. A `private_key_jwt` assertion names the issuer of the host it is sent to (or the endpoint URL) at `/oauth2/token`, `/oauth2/revoke` and `/oauth2/introspect`. Introspection (`iss`), revocation and the token exchange keep the platform's configured issuer.

Operators: the consent UI must accept `pryvApi` on every account host before it is turned on, and every core must turn it on together; turning it off later ends the refresh chains issued at a per-user issuer (apps authorize again). A proxy must forward the host without a port. From open-pryv.io 2.0.0-rc.99, whether an account's host is served by this core is read from the routing cache (`cluster.userCoreCache`), as for API requests, instead of a platform read per request (a name the cache does not find is still confirmed by a platform read, so a just-registered account gets its issuer at once): an account moved to another core keeps its issuer on its former core for up to `positiveTtlMs` (30 s by default), where no consent or token can be issued for it. Full rules: [OAuth2 operator guide, § 2 `perUserIssuer`](https://github.com/pryv/open-pryv.io/blob/master/docs/oauth2.md#peruserissuer-optional-dns-topology-only).

## Client metadata documents

From open-pryv.io 2.0.0-rc.74, a client can name itself, as its `client_id`, by the https URL of a JSON document it publishes (a **client metadata document**, RFC 7591 member names), instead of being registered by the operator. The platform must turn the feature on (`oauth.clientMetadataDocuments.mode: allowList` or `any`); the discovery documents then advertise `client_id_metadata_document_supported: true`.

```json
{
  "client_id": "https://app.example.com/oauth/client.json",
  "client_name": "Example app",
  "redirect_uris": ["https://app.example.com/callback"],
  "token_endpoint_auth_method": "none"
}
```

- **The URL** is an absolute `https:` URL with a path other than `/`, a host name (no IP address, not a host of the platform itself), written exactly as the URL standard serialises it (lower-case host, no `:443`): it is compared as a string, so two spellings are two clients. `client_id` in the document must be exactly that URL.
- **Redirect URIs** are `https`, or plain `http` on a loopback host only.
- **Public or confidential.** `token_endpoint_auth_method: none` (the default) makes a public client: PKCE (S256) on the code flow, no credential. `private_key_jwt` with a `jwks_uri` on the document's own host (or an inline `jwks`) makes a confidential client: it authenticates at `/oauth2/token` and `/oauth2/revoke` with a client assertion whose `iss` and `sub` are the document URL, signed with `ES256`, `ES384`, `RS256` or `RS384`.
- **What the client may be granted** comes from the platform's template, never from the document (a `scope` member is ignored). Such a client gets no introspection and no token exchange.
- **The fetch:** https only, no redirect followed, private addresses refused, `application/json` (or an `application/*+json` type), 16 KiB at most, 5 s. The document is cached (one hour by default); a changed document is taken at the next authorization after that.
- **Consent screen:** the offer carries `client.origin: "metadata-document"`, `client.metadataUrl` and `client.metadataHost`. A consent UI must show the host next to the client's name, never the name alone. The grant and its sessions carry `clientData.oauth.client` (`{ name?, host, url, origin: "metadata-document" }`; a stamp written before 2.0.0-rc.80 has no `origin`), which an account app uses to name the connected app. Since 2.0.0-rc.80 a registry client the operator registered is stamped too, with `{ name?, origin: "operator" }` (the registered name, no host): an account app tells the two apart by `host` or `origin`.
- **Errors** at `/oauth2/authorize` are HTML 400 pages ("client metadata document invalid", "client metadata document unavailable, retry later"). Operators read the reason with `bin/oauth-client.js check-metadata <url>`, which fetches and checks a document without writing anything.

Operators: the configuration (`allowList` with `allowedHosts` is the cautious setting; `deniedHosts`; the fetch and row budgets; the `client` template, which `bin/oauth-client.js template-from <clientId>` prints from an existing registry client) is in the [OAuth2 operator guide, § 1f and § 2](https://github.com/pryv/open-pryv.io/blob/master/docs/oauth2.md#1f-client-metadata-documents-an-https-url-as-client_id). A `revoke` of such a client voids every code, refresh token, session and consent issued before it; the next authorization naming the URL creates the client again, with a new consent, unless its host is denied.

## Client registration

App accounts are **curated**: an operator registers your application on the platform (dynamic client registration is not offered; on a platform that accepts them, a [client metadata document](#client-metadata-documents) can stand in for a registration). To get a `client_id`, redirect URIs and (for confidential clients) a `client_secret`, contact the operator of the platform you are integrating with. Redirect URIs are matched **exactly**, with one carve-out (RFC 8252 § 7.3): on plain `http`, the loopback hosts `127.0.0.1`, `[::1]` and `localhost` (the latter since 2.0.0-rc.71) may vary the port, so a native or CLI app listening on an ephemeral port registers `http://127.0.0.1/callback`, `http://[::1]/callback` or `http://localhost/callback`. The three host forms are not interchangeable: register each loopback form your client may send.

Operators: registration and rotation are done with the `bin/oauth-client.js` CLI: see the [OAuth2 operator guide](https://github.com/pryv/open-pryv.io/blob/master/docs/oauth2.md).

**Client authentication follows the registered method** (from open-pryv.io 2.0.0-rc.102). At `/oauth2/token`, `/oauth2/introspect` and `/oauth2/revoke`, a registry client authenticates only the way its `tokenEndpointAuthMethod` says: a `client_secret_basic` client with its secret (an assertion is refused, whatever keys it holds), a `private_key_jwt` client with a signed assertion (a secret is refused). A client registered with either method whose credential is not on file is refused with `401 invalid_client`, never taken for a public client. `none` clients and clients without a registered method (app-account clients) are unchanged. A key set (`jwks`, `jwksUri`) is accepted on a `private_key_jwt` client only.

**What each method costs per request** (from open-pryv.io 2.0.0-rc.104), at `/oauth2/token`, `/oauth2/introspect`, `/oauth2/revoke` and the token exchange. A resource server calling at a high rate can pick its method with this in mind:

- **`client_secret_basic` / `client_secret_post`:** a secret checked successfully is not checked by bcrypt again (about 80 ms and one of the server's password-check slots) for `oauth.clientSecretCacheSeconds` (per core, default `300`, `0` turns it off, at most `3600`; the core refuses to start on another value) in the same server process: one bcrypt check per client, process and period, then none. The cache does not delay a rotation, a revoke or a suspension: they apply as soon as the answering core reads the changed record. A wrong secret is always checked and never remembered; no secret is kept.
- **`private_key_jwt`:** a signature check and the burn of the assertion's `jti` on every request (a platform DB write, so a round trip to the leader on a core that is not the leader). Unchanged.
- **`none`** (public clients): nothing to check; public clients cannot introspect nor exchange.

**Validation level.** From open-pryv.io 2.0.0-rc.91 every registry client has a validation level the core decides (`appValidated` for a client the operator registered, `publisherValidated` or `nonValidated` otherwise), answered to the consent screen in `client.validation` of `POST /oauth2/authorize/offer` and shown as a badge; the operator can restrict what a client of each level may do. An account app lists the current level of the apps an account granted with [`POST /oauth2/clients/validation`](/reference/#methods-accesses-oauth2-clientsValidation) (from 2.0.0-rc.92). Operators: [OAuth control levels and app review](/customer-resources/oauth-app-review/).

## Launch context

From open-pryv.io 2.0.0-rc.110, a **registry client** can start an authorization from a context its platform knows (an app opened from another system, for one record or one person): it adds `launch` (an opaque string of 1 to 2048 bytes) to `/oauth2/authorize`. The parameter is read only when the platform's OAuth extension implements the `verifyLaunch` hook; without it, `launch` is ignored as before. No configuration key.

The hook verifies the value and answers the launch's **context** (any JSON value, at most 2048 bytes), a **one-use key** (`burnId`), an **expiry** (`exp`, at most 24 hours ahead), and optionally a **subject binding**, a **reach** id and **display texts**. A refusal sends the app back to its `redirect_uri` with `invalid_request` and the hook's description.

- **Sealed in the state.** The verified launch travels to the consent steps encrypted inside the signed `state` (AES-256-GCM, bound to the client and the PKCE challenge): the app and the browser carry it but cannot read it.
- **One consent per launch.** `/authorize` refuses a launch already used (`invalid_request`, "launch already used"); `/oauth2/authorize/accept` burns it just before the consent is written, so of two concurrent consents one wins and the other gets `launch-used`. A used launch stays used for at least 24 hours, whatever `exp` the hook answered. Past its `exp`, `/offer` and `/accept` answer `launch-expired`.
- **Bound to one account.** With `subjectBinding`, only that account may consent: `{ salt, digest }` (a salted SHA-256 of the account's internal id, compared in constant time; the extension never learns who signed in) or `{ account }` (a name of the account's address: its username or an alias, resolved by the core at each consent step). Any other signed-in account is refused at `/offer` and `/accept` with `403 access_denied`, `reason: "launch-wrong-account"`, before anything is written; the launch stays usable by the right account.
- **What the consent screen shows.** Signed in, a bound account gets the launch's display texts (`launch: { display }`) from `/oauth2/authorize/offer`. Signed out, nothing of the launch is answered, but the offer the extension's grammar derives from it is: whoever holds the `state` can read it. Put subject-specific text in the display texts, and keep the subject's name out of the permissions.
- **Where it is kept.** The session the consent creates records the context in `clientData.oauth.launch` (written by the server only), and so does every session minted from it: refresh, token exchange, and any access a session creates. The extension's hooks get it at each step and decide what to say of it; no core member of a token or introspection answer carries it. On the wire it is shown to the account's personal access only: `access-info`, `accesses.get` and the create, update and `checkApp` answers give any other caller (the session, an access it created) the access without it.
- **Audit.** Consent rows record `launch: true` and `launchId` (the first 16 hex characters of SHA-256 of `burnId`); refusals record `launch-refused`, `launch-used`, `launch-expired` or `launch-wrong-account`. Never the context nor `burnId`.

The full contract of the hook is in open-pryv.io's `components/oauth2/IMPLEMENTERS-GUIDE.md` and `docs/oauth2.md` (section "Launch context").

## Registry clients and relationship reach

From open-pryv.io 2.0.0-rc.111, a registry client can list the relationships of the account that authorized it and obtain short-lived read-only accesses on the accounts that accepted them, through [relationship reach](/guides/cross-account-messaging/#relationship-reach) (off by default on every core).

- **Registration.** The operator registers the client with `--allow-feature relationshipReach`. Without it, an offer holding `relationshipReach: allowed` is refused (`invalid_scope`), in a request and in the registered scope alike.
- **The offer.** It holds `{ "feature": "relationshipReach", "setting": "allowed" }` together with entries at exactly `read` on streams of the account's `:_cmc:apps:` tree (never the tree's root, a `chats` nor a `collectors` segment). For such a client these entries give no read of those streams: they designate the relationships (those whose scope stream is the named stream or below it) the client may list and reach with `cmc.reachRoster` and `cmc.reachAccess`. A consent that drops the feature while keeping such an entry leaves an entry with no use.
- **Nothing of `:_cmc:` is readable.** An access under a registry client's consent (its grant, its sessions, the sessions derived from them and the accesses they create), and any OAuth session holding `relationshipReach`, reads, lists and writes nothing under `:_cmc:`, whatever its permissions. Sessions of an app-account client are unchanged. Sessions and the accesses they create record their lineage in `clientData.oauth.lineage` (`registry`, `cmc` or `access`), written by the server only and refused on `accesses.create` and `accesses.update`.
- **One counterparty per launch.** A [launch context](#launch-context) may carry a reach id, which restricts the roster and the reach access to that one counterparty.
- **Live reach accesses per relationship** (from 2.0.0-rc.112). The accepting core holds at most `cmc.reach.maxLivePerGrant` (32 by default) live reach accesses of one relationship. At the cap, `cmc.reachAccess` answers `429 cmc-reach-rate-limited` with `data.reason: "accepting-core-cap"` and `Retry-After: 60`: ask again later, or reuse a permission set already asked, which answers the same access. See [What the accepting account sees](/guides/cross-account-messaging/#what-the-accepting-account-sees).

## Using lib-js

The [`pryv` JavaScript library](https://github.com/pryv/lib-js) ships an `OAuth2Client` that wraps the whole browser flow — discovery, PKCE, redirect, callback handling, refresh — and returns a ready `pryv.Connection`:

```javascript
const client = new pryv.OAuth2Client({
  authorizationServer: 'https://core-euc1.pryv.me',
  clientId: 'my-app',
  redirectUri: 'https://my-app.example.com/callback',
  scope: 'cmc:study-A' // your registered consent-offer reference
});
// on your login page:
await client.redirectToAuthorize();
// on your callback page (pass the callback query string):
const connection = await client.handleCallback(window.location.search);
const info = await connection.get('access-info');
```

See the [lib-js README](https://github.com/pryv/lib-js#oauth2) for details.

## Related documents

- [Authenticate your app (access-request polling)](/reference/#authenticate-your-app)
- [API concepts — accesses](/concepts/#accesses)
- [OAuth2 operator guide (open-pryv.io)](https://github.com/pryv/open-pryv.io/blob/master/docs/oauth2.md)
