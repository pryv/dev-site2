dataStructure = require("./data-structure.coffee")
examples = require("./examples")
helpers = require("./helpers")
_ = require("lodash")
timestamp = require('unix-timestamp')

# For use within the data declaration here; external callers use `getDocId` (which checks validity)
_getDocId = (sectionId) ->
  return helpers.getDocId("basics", sectionId)

module.exports = exports =
  id: "basics"
  title: "Basics"
  sections: [
    id: "endpoint-url"
    title: "API endpoint"
    description: """
                 Depending on the Pryv.io setup or distribution, the root endpoint can have the following formats:

                 Pryv Lab: `https://{username}.pryv.me`
                 Own Domain: `https://{username}.{domain}`
                 DNS-less (Open): `https://{hostname}/{username}`

                 Each user account has a dedicated root API endpoint as it is potentially served from a different location. The API endpoint format may vary, so check your platform's [service information](#service-info) if needed.

                 You can adapt the examples with "API" selector in the top navigation bar.

                 """
    examples: [
      title: "For instance, user '#{examples.users.one.username}' would be served from

              `https://#{examples.users.one.username}.pryv.me` or `https://host.your-domain.io/#{examples.users.one.username}`"
    ]

  ,

    id: "call-with-http"
    title: "Call with HTTP"
    description: """
                 The API serves regular REST-like HTTP requests, with the usual verbs for reading and manipulating data:

                 - **GET** (parameters: query string)<br>
                   for reading resources
                 - **POST** (parameters: request body)<br>
                   for creating new resources and other methods modifying data
                 - **PUT** (parameters: request body)<br>
                   for modifying resources
                 - **DELETE** (parameters: query string)<br>
                   for removing resources; logical deletion (trashing) is supported for some resources such as events and streams

                 In a query string, an array parameter repeats its key (`streams=A&streams=B`) or uses brackets (`streams[]=A&streams[]=B`). From open-pryv.io 2.0.0-rc.111 an array takes up to 1000 values (earlier releases refused more than 20 with `400 invalid-request-structure`), and a query string of more than 1000 parameters, or with an array index of 1000 or more (`a[1000]=x`), is refused with `400 invalid-request-structure` (earlier releases cut it silently at 1000 parameters).
                 """
    examples: [
      title: "Example request"
      content: """
               Pryv Lab:
               ```http
               GET /events HTTP/1.1
               Host: {username}.pryv.me
               Authorization: {token}
               ```

               DNS-less:
               ```http
               GET /{username}/events HTTP/1.1
               Host: host.your-domain.io
               Authorization: {token}
               ```
               """
    ]
    sections: [
      id: "alternative-http-request-method"
      title: "Alternative HTTP request method"
      description: """
                   For those having trouble with [HTTP access control (CORS) rules](https://developer.mozilla.org/en-US/docs/HTTP/Access_control_CORS), the API allows web apps to fake POST, PUT and DELETE requests through `application/x-www-form-urlencoded` POST requests with the following fields (all optional):
                   """
      properties: [
        key: "_method"
        description: """
                     The HTTP override method to use (usually `PUT` or `DELETE`; `POST` is used if not set).
                     """
      ,
        key: "_auth"
        description: """
                     The `Authorization` header value (alternative to sending the header itself).
                     """
      ,
        key: "_json"
        description: """
                     Considered as the JSON request body if set (overriding all other body content, if any). From open-pryv.io 2.0.0-rc.100, a form holding it more than once is refused (`400 invalid-request-structure`), as a repeated `_method` or `_auth` already was; before, it was ignored and the form fields were taken as the parameters.
                     """
      ]
    ]

  ,

    id: "call-with-websockets"
    title: "Call with websockets"
    description: """
                 The API supports real-time interaction by accepting websocket connections via [Socket.io 2.0](http://socket.io)

                 For API versions prior to 1.5.8, use Socket.io 0.9.
                 """
    sections: [
      id: "connecting"
      title: "Connecting"
      description: """
                   First, load the right Socket.IO client library.

                   Then initialize the connection with the URL:

                   Pryv Lab:
                   ```
                   https://{username}.pryv.me/{username}?auth={accessToken}
                   ```

                   Own Domain:
                   ```
                   https://{username}.{domain}/{username}?auth={accessToken}
                   ```

                   DNS-less:
                   ```
                   https://host.your-domain.io/{username}/{username}?auth={accessToken}
                   ```
                   *Yes, the username is quoted 2 times..*

                   For API versions prior to 1.5.8, append `&resource={username}`.
                   """
      examples: [
        title: "In a web app"
        content: """
                 Pryv.me:
                 ```html
                 <script>
                 var socket = io("https://#{examples.users.one.username}.pryv.me/#{examples.users.one.username}?auth=#{examples.accesses.app.token}");
                 </script>
                 ```
                 Own domain:
                 ```html
                 <script>
                 var socket = io("https://#{examples.users.one.username}.{domain}/#{examples.users.one.username}?auth=#{examples.accesses.app.token}");
                 </script>
                 ```
                 DNS-less:
                 ```html
                 <script>
                 var socket = io("https://host.your-domain.io/#{examples.users.one.username}/#{examples.users.one.username}?auth=#{examples.accesses.app.token}");
                 </script>
                 ```
                 """
      ]
    ,
      id: "call-methods"
      title: "Call methods"
      description: """
                   You call API methods by sending a corresponding Socket.IO [`{method-id}`](#method-ids) message, passing a parameters object and a callback:

                   ```javascript
                   // javascript
                   socket.emit('{method-id}', {/*parameters*/}, function (error, result) {
                     // handle result
                   });
                   ```

                   See [methods ids](#method-ids)
                   """
      errors: [
        key: "invalid-method"
        http: "404"
        description: """
                     The given method id is invalid.
                     """
      ]
      examples: [
        title: "Retrieving events (Javascript)"
        content: """
                 ```javascript
                 socket.emit('events.get', {sortAscending: true}, function (error, result) {
                   // ...
                 });
                 ```
                 """
      ]
    ]
  ,

    id: "subscribe-to-changes"
    title: "Subscribe to changes"
    description: """
                  Get notified when data changes by subscribing to messages.
                  Available messages are:
                    - `eventsChanged`
                    - `streamsChanged`
                    - `accessesChanged`
                    - `systemBoot` (webhooks only)

                  Messages do not include the content of the changes, but they describe what type of resource has been changed (created, updated or deleted).
                  They inform the server that it needs to fetch new or updated data through the API by doing a HTTP GET request with a valid access token.
                  The `systemBoot` message is executed when the notifications system is started in order to query possibly missed data changes.

                  Both transports can be narrowed to **named scopes** so you are notified only of matching changes — see [scoped subscriptions](#scoped-subscriptions-websockets) for websockets and the [webhook](#webhook) `scopes` field for webhooks. A scoped subscription replaces the coarse messages above with the matched scope keys.
                  """
    sections: [
      id: "with-websockets"
      title: "With websockets"
      description: """
                  Get notified of data changes in a web application using websockets.

                  An open connection does not keep a personal session alive by itself (from open-pryv.io 2.0.0-rc.90): the server re-checks each connection's access periodically without extending its session, and only calls made on the connection extend it, like HTTP requests. A client that only listens with a personal token makes a call from time to time, or is disconnected once the session expires (`auth.sessionMaxAge`, 14 days by default) and connects again after a new login. App and shared accesses have no session and are not affected.

                  Each server process accepts at most 20 connections per access and 100 per account, 16 calls in progress per connection and 100 scopes per connection; past a connection limit the handshake is refused with `too-many-requests` (see [rate limiting](/customer-resources/rate-limiting/#why-at-the-proxy)).
                  """
      examples: [
        title: "Subscribe to events changes (Javascript)"
        content: """
                  ```javascript
                  socket.on('eventsChanged', function() {
                    // retrieve latest changes and act accordingly
                  });
                  ```
                  """
      ]
    ,
      id: "scoped-subscriptions"
      title: "Scoped subscriptions (websockets)"
      description: """
                  By default a websocket connection receives the coarse `eventsChanged` / `streamsChanged` / `accessesChanged` messages above for **every** change in the account. You can instead register one or more **named scopes** so the server wakes you only when a *matching* change occurs.

                  Manage scopes by emitting these messages (each takes a callback that receives an acknowledgement):

                  - `subscribe` — register scopes. Payload is a single `{ key, kind, query }` or a bulk `{ scopes: { key: { kind, query } } }`. `kind` is one of `events` (default), `streams` or `accesses`; `query` is shaped like the parameters of the matching read method (an [events.get](#get-events) query for `events`, `{ streams }` for `streams`, an accesses filter for `accesses`). Acknowledged with `{ ok: true, keys: [...] }`.
                  - `unsubscribe` — remove scopes. Payload is `{ key }`, `{ keys: [...] }` or `{ all: true }`. Acknowledged with `{ ok: true, keys: [...] }`.
                  - `getSubscriptions` — list the active scopes. Acknowledged with `{ scopes: { key: { kind, query } } }`.

                  As soon as a connection holds at least one scope, it **opts out** of the coarse broadcasts and instead receives a single `notificationsChanged` message whose payload is `{ keys: [...] }` — the matched scope keys. Older servers that don't support scoped subscriptions reject `subscribe` (treating it as an unknown method); clients should fall back to the coarse messages in that case.

                  From open-pryv.io 2.0.0-rc.104 the events the core writes or stamps itself, outside an API call (the accept copy of cross-account messaging in `:_cmc:inbox`, the status of a trigger, an invite marked accepted or revoked, a relationship record, a revoke arrival, a group's member-sweep record), notify scoped subscriptions as an API write of the same event does; before, the inbox copy notified nothing and the others sent `eventsChanged` only, or nothing, so unscoped connections may now get more `eventsChanged`. A trigger is notified once per status stamp: one request can yield two or three `notificationsChanged` for the same scope. See [cross-account messaging, scoped listeners on the inbox](/guides/cross-account-messaging/#scoped-listeners-on-the-inbox).

                  From open-pryv.io 2.0.0-rc.106 these writes notify scoped subscriptions too, as an events write of the same event (a scope is told when it covers the event's stream and its access can read it):

                  - [delete stream](#methods-streams-streams-delete), the final deletion: the events it moves to the parent stream, detaches from the deleted streams or deletes. Above 100 events in one call, the remaining ones are announced by **one** notification to each scope covering the affected streams, matched at stream level whatever the scope's `types`, `content` or `clientData` conditions: a scope is covered when the notification names one of the streams of its `any` part (those its access may read) and one of each of its `all` entries and forced streams.
                  - [update event](#methods-events-events-update): a scope the event leaves (other streams, type, content or `clientData`) is told as well, not only the scopes it enters or still matches.
                  - [update account information](#methods-account-account-update): each account field it writes, and the entries of the emails container (`:_emails:`, which only the personal token can name in a scope) written by its `emails` operations, by [verify email address](#methods-account-account-verifyEmail) and by the core; a removed address is told as a deletion.
                  - The `duration` of an HF series event, extended by the server as points arrive (at most once per 10 s without new points, or once per 5 min of continuous writes), notifies as an event update; a series data write itself notifies nothing.
                  - [Shared secrets](#methods-shared-secrets): an item created, consumed or discarded by a retrieval, or scrubbed at its expiry (a `*` scope never covers them).
                  - The deletion of an event's attachment; the developer terms record and the reviewers' decision notices of the [developer space](/guides/publish-an-app/#decisions); and more cross-account messaging stamps (a scope request answered, a scope update's outcome before its delivery, an accept marked replaced, a group's stale relationship record marked ended).

                  A key means "re-read this scope", never one event: a notification carries no event, so read the scope again ([events.get](#get-events) with `modifiedSince` and `includeDeletions`). From open-pryv.io 2.0.0-rc.105, scopes written as stream query objects (`{ any, all, not }`) are no longer dropped at the account's first stream or access change. The writes above that notified nothing before (shared secrets, the developer space records, the `add`, `remove` and `resend` email operations) now also send `eventsChanged` to unscoped connections, including those whose access cannot read the item (it says only that some event changed); [update account information](#methods-account-account-update) sends one per call that wrote, and none when an `emails` operation is refused before any write.

                  A refused `subscribe` adds none of its scopes (all or nothing) and is acknowledged with `{ error: { id, message } }` in the callback's first argument. From open-pryv.io 2.0.0-rc.100 a scope naming an internal stream of cross-account messaging or account delegation (`:_cmc:_internal…`, `:_delegation:_internal…`, with or without the `!` marker, in `streams`, `any` or `all`) is refused with `invalid-parameters-format`, as for a [webhook](#webhook) scope.

                  An `accesses` scope may list `accessIds`. An update gives an access a new versioned id (`{id}:{serial}`): from open-pryv.io 2.0.0-rc.101 a listed id, with or without its serial, matches every version of that access, so the scope follows it across updates. Before, only the listed version matched (an update of the access was never notified, its deletion was), and the scope lost its `accessIds` filter once the scopes were resolved again (every 30 seconds by default, or after a stream or access change), then matching the changes of other accesses too.
                  """
      examples: [
        title: "Subscribe to a scoped events stream (Javascript)"
        content: """
                  ```javascript
                  socket.emit('subscribe', {
                    scopes: {
                      newReadings: { kind: 'events', query: { streams: ['measurements'], types: ['mass/kg'] } },
                      structure:   { kind: 'streams', query: { streams: ['measurements'] } }
                    }
                  }, function (ack) {
                    // ack === { ok: true, keys: ['newReadings', 'structure'] }
                  });

                  socket.on('notificationsChanged', function (payload) {
                    // payload.keys lists which scopes matched, e.g. ['newReadings']
                    // retrieve the latest matching data and act accordingly
                  });
                  ```
                  """
      ]
    ,
      id: "with-webhooks"
      title: "With webhooks"
      description: """
                  Get notified of data changes in a web service using [webhooks](#webhook).

                  An unfiltered webhook reports the coarse change types (`eventsChanged`, `streamsChanged`, …). A [scoped webhook](#webhook) (one created with a `scopes` map) instead reports the **matched scope keys** in the same `messages` array — see the second example below.

                  Each call of a webhook with a signing secret carries a `Pryv-Signature: t=<unix seconds>,v1=<hex>` header that lets the receiver check the call comes from the platform: see [verify the signature](/guides/webhooks/#verify-the-signature).
                  """
      examples: [
        title: "Webhooks data changes payload"
        content: """
                ```json
                {
                  "messages": [
                    "eventsChanged",
                    "streamsChanged"
                  ],
                  "meta": {
                    "apiVersion": "1.4.11",
                    "serial": "20190802",
                    "serverTime": #{timestamp.now()}
                  }
                }
                ```
                """
      ,
        title: "Scoped webhook data changes payload"
        content: """
                The `messages` array carries the matched scope keys (here a webhook created with scopes `newReadings` and `structure`):
                ```json
                {
                  "messages": [
                    "newReadings"
                  ],
                  "meta": {
                    "apiVersion": "1.4.11",
                    "serial": "20190802",
                    "serverTime": #{timestamp.now()}
                  }
                }
                ```
                """
      ]
    ]

  ,

    id: "method-ids"
    title: "Method ids"
    description: """
                 Pryv.io API methods have ids that are available at each method's doc. For example, the id of the [Get events](#get-events) method is `events.get`.
                 This id is useful in the following:

                 - when calling an API method [using websockets](#call-with-websockets)
                 - when making a [batch call](#call-batch)
                 - for filtering per method id when fetching [audit logs](/guides/audit-logs/)
                 """
    sections: [

    ]

  ,

    id: "service-info"
    title: "Service info"
    http: "GET /service/info"

    description: """
                 Service information provides a unified way for third party services to access the necessary information related to a Pryv.io platform as this route is served by any Pryv.io API endpoint.

                 For many applications, the first step is to authenticate a user. For this you need to know the path to **access** which is usually set to `https://access.{domain}/` or `https://{hostname}/access/`.
                 Fetching the path `/service/info` on any valid URL endpoint will return you a list of useful informations, such as **access**, containing the URL to access.

                 See [Auto-Configuration](/guides/app-guidelines/#auto-configuration) in the guide *App Guidelines*.
                 """
    params:
      properties: []
    result:
      http: "200 OK"
      properties: [

        key: "register"
        type: "string"
        description: """
                    The URL of the register service.
                    """
      ,
        key: "access"
        type: "string"
        description: """
                    The URL to perform [authentication requests](#auth-request).
                    """
      ,
        key: "api"
        type: "string"
        description: """
                    The API endpoint format.
                    """
      ,
        key: "name"
        type: "string"
        description: """
                    The platform name.
                    """
      ,
        key: "home"
        type: "string"
        description: """
                    The URL of the platform's home page.
                    """
      ,
        key: "support"
        type: "string"
        description: """
                    The email or URL of the support page.
                    """
      ,
        key: "terms"
        type: "string"
        description: """
                    The terms and conditions, in plain text or the URL displaying them.
                    """
      ,
        key: "eventTypes"
        type: "string"
        description: """
                    The URL of the list of validated event types.
                    """
      ,
        key: "version"
        type: "string"
        description: """
                    The API version.
                    """
      ,
        key: "account"
        type: "string"
        optional: true
        description: """
                    The root URL of the platform's account app (self-service account management, e.g. app-web-user-account), when the platform names one. The lib-js sign-in button uses it for its *Manage my account* link.
                    """
      ,
        key: "features"
        type: "object"
        optional: true
        description: """
                    Capabilities of the platform, so clients need not probe for them. Among them: `noHF` (no high-frequency series), `contentQueries` (content queries on [events.get](#get-events)), `mfa.methods` (active multi-factor methods), `emailVerification`, `cmcRequireVerifiedEmail` (`true` when the platform enforces consent offers that [require a verified email](/guides/cross-account-messaging/#requiring-a-verified-email)), `passwordResetByEmail` (`true` when a [password-reset request](#methods-account-account-requestPasswordReset) mails a reset link: the reset mail is switched on and mail is configured; the request answers the same either way, so a client can tell "check your mailbox" from "ask the platform operator"), `delegation` (`true` when [account delegation](/guides/account-delegation/) is available: an auth page may then offer to grant an app access for an account the user controls), and `autoDeletion` (present when an account holder may [schedule the deletion of the account](#methods-account-account-getAutoDeletion): `triggers` (`date`, and `inactivity` where the platform records account use), `actions` (the actions a holder may choose: `delete` only where the holder may delete the account themselves, `transfer` where account delegation, mail and an account app make a transfer to a beneficiary possible; may be empty), `reminderLeadDays` (days before the deletion the reminders are sent, e.g. `[60, 30, 7, 1]`), `bounds` (`minDays`, `maxDays`, `minLeadDays`), `userOverride`, `allowUserOptOut` and `mailAvailable`, and from open-pryv.io 2.0.0-rc.106 `suspensionGraceDays` when the platform [suspends accounts before their erasure](/customer-resources/account-auto-deletion/#suspension-before-erasure) (the days between the suspension and the erasure; absent when it erases at the deadline); absent when the platform turned the feature off), and `managedStorage` (`true` when the platform runs a [managed store](/customer-resources/managed-storage/), stream ids `:_managed:...`: the store is never included unless asked for, so an export tool reads it explicitly; from open-pryv.io 2.0.0-rc.97), and `accessRequestPollChallenge` (`{ methods: ['S256'], required }`: the core takes a [poll proof](#auth-request) (`pollChallenge`) on auth requests, and `required` is `true` when it refuses a request without one; the echo of each auth request stays the signal to rely on, as the cores of a platform may differ during an upgrade; from open-pryv.io 2.0.0-rc.106), and `accessRequestDecideProof` (`{ methods: ['S256'], required }`, for auth pages: the core takes a [decide proof](/reference-system/#poll-access-request) (`Pryv-Decide-Challenge` on the auth page's first read, `Pryv-Decide-Verifier` on the decision), and `required` is `true` when it refuses a decision on a request no auth page claimed; the `decideChallengeMethod` echo of the claiming read stays the signal to rely on; from open-pryv.io 2.0.0-rc.106). An absent key means an older server: treat the capability as unknown.
                    """
      ]
    examples: [
          title: "Retrieving service information."
          params: {}
          result:
            examples.serviceInfo.info
        ]

  ,

    id: "data-format"
    title: "Data format"
    description: """
                 The API exchanges data with clients in JSON (MIME type `application/json`), except when uploading/downloading attached files.

                 As input, the API accepts JSON payloads of maximum 10MB.
                 """
    examples: [
      title: "Example event"
      content: examples.events.position
    ]

  ,

    id: "authorization"
    title: "Authorization"
    description: """
                 All requests for retrieving and manipulating activity data must carry a valid [access token](##{dataStructure.getDocId("access")}).
                 The preferred method is to use the HTTP `Authorization` header.

                 Access tokens are obtained via the [app authentication](#authenticate-your-app) or from sharing.

                 **Alternative methods:**

                 1. Pryv.io supports the **Basic HTTP** Authorization Scheme This allows to present
                    a Pryv.io endpoint as a single URL without exposing the token in query parameters:

                    <pre><code>curl https://{token}@<span class="api">{username}.pryv.me</span>/access-info
                    </code></pre>

                    This method is not supported by modern browsers but by tools such as [cURL](https://curl.haxx.se), the Node.js library [superagent](https://www.npmjs.com/package/superagent)
                    or [Postman](https://www.getpostman.com).
                    These tools implicitly translate the `${token}@` part of the URL to the `Authorization` header in basic auth format. Please use the main authorization method for tools that do not operate this translation, such as Grafana.

                    Note that Pryv.io does not require a username, so only the token should be Base64 encoded. For more information see [RFC671](https://tools.ietf.org/html/rfc7617 ).

                 2. The access token can be provided in the query string's `auth` parameter, for example during the Socket.IO handshake or for a direct HTTP GET call in a browser:

                    <pre><code>curl https://<span class="api">{username}.pryv.me</span>/access-info?auth={token}
                    </code></pre>

                 """
    examples: [
      title: "HTTP `Authorization` header"
      content: """
               <pre><code>GET <span class='api-user'></span>/events HTTP/1.1
               Host: <span class='api-host'>{username}.pryv.me</span>
               Authorization: {token}
               </code></pre>
               """
    ,
      title: "HTTP `Basic HTTP` authorization header"
      content: """
               <pre><code>GET <span class='api-user'></span>/events HTTP/1.1
               Host: <span class='api-host'>{username}.pryv.me</span>
               Authorization: Basic {Base64 encoded token}
               </code></pre>
               """
    ,
      title: "HTTP `auth` query string parameter"
      content: """
               <pre><code>GET <span class='api-user'></span>/events?auth={token} HTTP/1.1
               Host: <span class='api-host'>{username}.pryv.me</span>
               Authorization: Basic {Base64 encoded token}
               </code></pre>
               """
    ]

  ,

    id: "trusted-apps-verification"
    title: "Trusted apps verification"
    trustedOnly: true
    description: """
                 These API methods require that the `appId` parameter and `Origin` (or `Referer`) header are trusted.

                 Only Apps that need to use a Personal token are be registered as "Trusted Apps".

                 These are usually:
                  1. The web app for the Authentication and Consent process such as [app-web-user-account](https://github.com/pryv/app-web-user-account)
                  2. An admin panel for the end-user to manage Access Tokens and Profile.

                 Trusted app api methods are tagged with <span class="trusted-tag"><span title="Trusted Apps Only" class="label">T</span></span>

                 This setting can be adapted in the Pryv.io service configuration.
                 By default, any valid `appId` works and the `Origin` (or `Referer`) header must be in the form `https://*.{domain}`, ex.: `https://login.{domain}`.
                 """
    examples: [
      title: "HTTP `Origin` header"
      content: """
                <pre><code>POST <span class='api-user'></span>/auth/login HTTP/1.1
               Host: <span class='api-host'>{username}.pryv.me</span>
               Authorization: Basic {Base64 encoded token}
               Origin: https://sw.{domain}</code></pre>
               """
    ,
      title: "HTTP `Referer` header"
      content: """
                <pre><code>POST <span class='api-user'></span>/auth/login HTTP/1.1
               Host: <span class='api-host'>{username}.pryv.me</span>
               Authorization: Basic {Base64 encoded token}
               Referer: https://sw.{domain}/something</code></pre>
               """
    ]
  ,

    id: "v2-badge"
    title: "v2 additions and changes"
    description: """
                 API methods added or whose semantics changed in **Pryv.io v2** (open-pryv.io ≥ 2.0.0-pre.X) are tagged with <span class="v2-tag"><span title="Added or changed in v2" class="label">v2</span></span>

                 v2 is backwards-compatible by default: existing v1 clients continue to work against a v2 server, and v1 servers ignore v2-only request parameters they don't recognise. The badge highlights the surfaces where behaviour or shape changed between major versions, so SDK authors and integrators can scope their compatibility work.

                 See the [change log](/change-log/) for the full per-release breakdown.
                 """
  ,

    id: "authenticate-your-app"
    title: "Authenticate your app"
    description: """
                 To authenticate users in your app, and thus for users to grant your app access to their data, you must:

                 1. Choose an app identifier (min. length 6 chars)
                 2. Fetch the [service information](#service-info)
                 3. Send an [auth request](#auth-request) to the URL exposed by the **access** parameter of the service information
                 4. Open the `authUrl` field of the HTTP response in a browser or webframe. The web page will prompt the user to sign in using her Pryv.io credentials (or to create an account if she doesn't have one).
                 5. The result of the sign-in process: an authenticated Pryv API endpoint or a refusal can be obtained in two ways:

                    - by [polling the URL](#poll-request) obtained in the `poll` field of the HTTP response to the auth request (preferred method)
                    - by being redirected to the `returnURL` provided in the auth request with the result in query parameters

                 The key of the auth request travels in URLs (the `authUrl`, the `returnURL` and the logs and browser history that keep them). Send a **poll proof** with the request (`pollChallenge`, as in OAuth PKCE): the granted token is then delivered only to a poll that shows the matching verifier, which your app keeps and never puts in a URL, rather than to whoever holds the key. It is recommended for every app; [lib-js](/libraries/lib-js/) sends it by default from its sign-in button, and a platform may require it. From open-pryv.io 2.0.0-rc.106; see `pollChallenge` in the [auth request](#auth-request) and the [poll request](#poll-request).

                 The same key also lets whoever holds it accept or refuse the request in the user's place. The auth page closes that with a **decide proof**: on its first read it claims the request with a challenge (`Pryv-Decide-Challenge`, the SHA-256 of a verifier it keeps), and from then on only a decision that shows the verifier (`Pryv-Decide-Verifier`) is taken. Nothing changes for your app: it does not send or see these headers. The reference auth page of app-web-user-account claims every request it opens from its next release, and a platform may require the claim. One visible effect: an `authUrl` opened first in another browser or device (or by a link preview that runs the page's script) is spent, and the user is asked to start again from the app. From open-pryv.io 2.0.0-rc.106; see [Poll access request](/reference-system/#poll-access-request) and [Accept/Refuse access request](/reference-system/#acceptrefuse-access-request).

                 #### Generate token app

                 The **Access token generator** is a simple web application that allows its user to enter the parameters of the [Auth request](#auth-request) and performs it. It is accessible at the following URL:

                 ```
                 https://pryv.github.io/app-web-access/?pryvServiceInfoUrl=${pryvServiceInfoUrl}
                 ```

                 For example:

                 [https://pryv.github.io/app-web-access/?pryvServiceInfoUrl=https://reg.pryv.me/service/info](https://pryv.github.io/app-web-access/?pryvServiceInfoUrl=https://reg.pryv.me/service/info)



                 """
    sections: [
      id: "auth-request"
      title: "Auth request"
      type: "method"
      description: """
                   The API endpoint to use is given by the [service information's](#service-info) `access` property.
                   """
      http:
        text: "POST to `{serviceInfo.access}`"
      httpOnly: true
      params:
        properties: [
          key: "requestingAppId"
          type: "string"
          description: """
                       Your app's identifier.
                       """
        ,
          key: "requesterDisplay"
          type: "object"
          optional: true
          description: """
                       How the authentication page names your app to the user: a display name, a logo and a one-line purpose. Without it, an app the platform's app catalog does not know is shown by its raw `requestingAppId`. See [How your app is named on the sign-in page](/guides/consent/#how-your-app-is-named-on-the-sign-in-page).

                       An auth request is not authenticated, so these values are a claim, and the page shows them as one: the declared name always comes with the fixed note "Name and logo provided by the app, not verified. Identifier: `<requestingAppId>`". When the catalog knows your `requestingAppId` (in its `apps` or `partnerApps` list), its name and icon are shown and the declared name, logo and purpose are ignored. A declared name equal to the catalog name of another app is not shown either: the page falls back to the raw identifier.

                       A malformed value fails the request with `invalid-parameters` (HTTP 400), the message naming the key (`requesterDisplay.name`, ...), never the value: not an object, a missing `name`, a text too long, a refused character (see `name`), a `name` without any letter or digit, a `logoUri` that is not https or carries user information or a fragment. `null` is the same as not sending it, and unknown keys inside the object are ignored. A platform may switch the feature off (`access.requesterDisplay: off`): a well-formed value is then accepted and ignored, and a malformed one is still refused. A `logoUri` whose host the platform does not list (`access.logoHosts`, empty by default) is dropped and the request still succeeds.

                       The result below echoes `requesterDisplay` as stored (texts trimmed and NFC-normalised, `logoUri` in its canonical form or left out when dropped), which is how you detect support and what was kept; an older core drops the field and echoes nothing. It is not kept on the created access. Requires open-pryv.io 2.0.0-rc.94 or later.
                       """
          properties: [
            key: "name"
            type: "string or language map"
            description: """
                         Your app's display name: a text, or a map of texts by language code (`en`, `fr`, `de-CH`, 1 to 32 languages). Each text holds at least one letter or digit, of any script, and is 1 to 64 UTF-16 code units long once trimmed and NFC-normalised (most characters count one, an emoji two). The page picks the user's language, then `en`, then the first entry.

                         Refused characters, anywhere in the text as sent: control, format, private-use, surrogate and unassigned characters, line and paragraph separators (newline, zero-width space, bidi overrides, soft hyphen, tag characters, ...), and the marks and letters that render as nothing (variation selectors, Hangul fillers, Braille blank, ...). The emoji presentation selector U+FE0F is refused only at the start of a text or right after a letter or digit, so emoji presentation sequences stay valid. The zero-width joiner and non-joiner are refused on purpose, at the cost of some Persian and Indic spellings and of emoji ZWJ sequences. Ordinary and no-break spaces are accepted. Which code points are unassigned follows the Unicode version of the core's runtime.
                         """
          ,
            key: "logoUri"
            type: "string"
            optional: true
            description: """
                         An https URL of your logo, without user information or fragment. The core stores and serves it in its canonical URL form, as a browser parses it (an international host name in its `xn--` form, for example), at most 2048 characters in that form, and matches its host (`host`, or `host:port` for a port other than 443) on that form against the platform's `access.logoHosts`. Shown only when listed there; the user's browser fetches it from that host.
                         """
          ,
            key: "purpose"
            type: "string or language map"
            optional: true
            description: """
                         One line saying what your app will do with the access: a text or a map of texts by language code, each 1 to 140 UTF-16 code units once trimmed and NFC-normalised, with the same refused characters as `name` (no letter or digit required). The page shows it as plain text (never as a link or markup) in a fixed, attributed frame, "{app} says: “{purpose}”", under the sign-in prompt and in the consent panel, for a declared name or the raw identifier only: never under a catalog name.
                         """
          ]
        ,
          key: "requestedPermissions"
          type: "array of permission request objects"
          description: """
                       The requested permissions. Each permission request has properties:
                       """
          properties: [
            key: "streamId"
            type: "[identifier](##{dataStructure.getDocId("identifier")})"
            description: """
                         The id of the requested stream.
                         """
          ,
            key: "level"
            type: "`read`|`contribute`|`manage`|`create-only`|`none`"
            description: """
                         The required permission level; `none` withholds a stream that another requested permission would cover (not with `consent`, see below).
                         """
          ,
            key: "defaultName"
            type: "string"
            description: """
                         The name to create the stream if needed (in the language of the user). Not needed for a `none` permission, which never creates a stream.
                         """
          ]
        ,
          key: "consent"
          type: "object"
          optional: true
          description: """
                       How the authentication page should present each requested permission. Its lists name permission ids: a stream permission's `streamId`, or a feature permission's `feature`.

                       | The permission is | Write it as | The user sees |
                       |---|---|---|
                       | required for the app to work | listed in `mandatory` | ticked and locked, with a "required by this app" note |
                       | optional, expected to be kept | in neither list | ticked, and they may untick it |
                       | optional, chosen deliberately | listed in `optIn` | **unticked**, and they may tick it |

                       Where consent is your lawful basis under the GDPR, prefer `optIn`: [Recital 32](https://gdpr.eu/recital-32-conditions-for-consent/) states that pre-ticked boxes do not constitute consent.

                       A core that does not support this ignores the whole object, so the authentication falls back to all-or-nothing rather than failing. The result below echoes `consent` only when the core understood it, which is how you detect support.

                       The request fails with `invalid-parameters` (HTTP 400) if an id matches no requested permission or matches more than one, if an id appears in both lists, or if a requested permission uses level `none`.
                       """
          properties: [
            key: "allowUserChoice"
            type: "boolean"
            optional: true
            description: """
                         Whether the user may grant a subset. Default `false`: the consent is all or nothing, whatever the lists below say.
                         """
          ,
            key: "mandatory"
            type: "array of strings"
            optional: true
            description: """
                         Ids of permissions the user cannot leave out.
                         """
          ,
            key: "optIn"
            type: "array of strings"
            optional: true
            description: """
                         Ids of permissions presented NOT pre-selected, so the user has to choose them.
                         """
          ]
        ,
          key: "languageCode"
          type: "string"
          optional: true
          description: """
                       The two-letter ISO (639-1) code of the language in which to display user instructions, if possible. Default: `en`.
                       """
        ,
          key: "returnURL"
          type: "string"
          optional: true
          description: """
                       The URL to redirect the user to after authentication completes.
                       Required if you are not using polling to retrieve the authentication result (see Result below).
                       Must be an absolute URL (no `javascript:`, `data:`, `vbscript:` or `blob:` scheme, no
                       `user:password@` part), and, when the platform registers your app's origins
                       (`access.returnOrigins`), on one of them: otherwise the request is refused with
                       `400 invalid-parameters` (`data.param: "returnURL"`).
                       """
        ,
          key: "clientData"
          type: "[key-value](##{dataStructure.getDocId("key-value")})"
          optional: true
          description: """
                       Additional client data that will be transmitted alongside the auth request (see Result below).
                       """
        ,
          key: "authUrl"
          type: "string"
          optional: true
          description: """
                       Custom authentication-page URL for this request (your own auth UI instead of the platform's default page).
                       Honored only when it matches one of the operator-configured `access.trustedAuthUrls` entries: same protocol and host, and the path must equal the entry's path or extend it on a `/` segment boundary.
                       A non-matching `authUrl` (or any `authUrl` when the platform configures no trusted entries) fails the request with `invalid-parameters` (HTTP 400) — it is never silently ignored.
                       """
        ,
          key: "serviceInfo"
          type: "object"
          optional: true
          description: """
                       Overrides the default [service information](#service-info) object that will be transmitted in the polling responses.
                       """
        ,
          key: "deviceName"
          type: "string"
          optional: true
          description: """
                       See [access data structure](##{dataStructure.getDocId("access")})
                       """
        ,
          key: "expireAfter"
          type: "number"
          optional: true
          description: """
                       See [access data structure](##{dataStructure.getDocId("access")})
                       """
        ,
          key: "token"
          type: "string"
          optional: true
          description: """
                       A fixed token for the access, applied as is by the authentication page. See [access data structure](##{dataStructure.getDocId("access")}).
                       When the user grants the access for an account they control (see `actAs`), the same token value is used on that account: an app that sets a fixed token and lets the user choose between accounts holds the same token value on each of them. Set `actAs` to `deny` if that does not suit your app.
                       A fixed token is part of the pending request, which the `NEED_SIGNIN` poll serves to whoever holds the key, even with a `pollChallenge`: prefer a generated token.
                       """
        ,
          key: "pollChallenge"
          type: "string"
          optional: true
          description: """
                       A **poll proof**, as in OAuth PKCE (RFC 7636, method `S256`): the base64url (no padding) SHA-256 of a random verifier your app keeps secret, 43 characters. Create the verifier as 32 random bytes in base64url (43 to 128 characters of `A-Z a-z 0-9 - . _ ~` are accepted), send only its hash here, and keep the verifier in the page or process that will poll. When the core stores it, the result below echoes `pollChallengeMethod: 'S256'`, and the access is then delivered only to a [poll](#poll-request) that shows the verifier in the `Pryv-Poll-Verifier` request header: the key, which travels in the `authUrl`, the `returnURL` and their logs, no longer collects the token on its own. Never put the verifier in a URL.

                       A core that does not support it drops the field and echoes nothing: the request then works as without it, and you send no header. A malformed value fails the request with `invalid-parameters` (HTTP 400, `data.param: "pollChallenge"`). A platform may require it (`features.accessRequestPollChallenge.required` in the [service information](#service-info)): a request without it then fails with `poll-challenge-required` (HTTP 400).

                       What it does not cover: code running in your app page (it can read the verifier), a compromised authentication page, a request someone else started and lured the user into approving, a fixed `token` or an `externalId` blinded value (both readable in the pending poll with the key alone), and the decision itself (whoever holds the key can still post the authentication page's answer, unless the page claimed the request: see the decide proof in [Authenticate your app](#authenticate-your-app)). With `credentialHandoff`, the one-time hand-off key is delivered only to a verified poll, and is then redeemed with that key alone, as before. Requires open-pryv.io 2.0.0-rc.106 or later.
                       """
        ,
          key: "pollChallengeMethod"
          type: "string"
          optional: true
          description: """
                       The method of `pollChallenge`: `S256`, the default and only one. Another value, or the method without `pollChallenge`, fails the request with `invalid-parameters` (HTTP 400, `data.param: "pollChallengeMethod"`).
                       """
        ,
          key: "actAs"
          type: "string"
          optional: true
          description: """
                       Who the access may be granted for, when the user controls other accounts through [account delegation](/guides/account-delegation/#granting-an-app-access-for-a-controlled-account):

                       - `allow` (the default behaviour when omitted): after sign-in, the authentication page may ask whether the access is for the signed-in account or for an account it controls;
                       - `deny`: the signed-in account only;
                       - a username: preselect that controlled account (the user can still choose another one; an account the user does not control is simply not preselected).

                       Any other value fails the request with `invalid-parameters` (HTTP 400). A core that does not support it ignores the field. The page offers the choice only when the platform's [service information](#service-info) reports `features.delegation: true` and the user controls at least one active account.
                       """
        ,
          key: "actAsManagedOnly"
          type: "boolean"
          optional: true
          description: """
                       `true` when the access must be granted for an account the user manages through [account delegation](/guides/account-delegation/#granting-an-app-access-for-a-controlled-account), never for the signed-in account itself. Requires `actAs` set to `allow` or a username: `true` without `actAs`, or with `actAs: 'deny'`, fails the request with `invalid-parameters` (HTTP 400), and so does a value that is not a boolean. `false` is the same as not sending the field.

                       The authentication page enforces it, not the core: the reference page lists only the active accounts the user manages and opens the account creation form when there is none yet; when no managed account can be used (for example on a platform without delegation), it says why and offers Cancel only, which ends the request `REFUSED` with `reasonId: 'MANAGED_ACCOUNT_UNAVAILABLE'`. The result below echoes `actAsManagedOnly: true` only when the core understood it, which is how you detect support: an older core drops the field, and an older authentication page ignores it and behaves per `actAs`. Requires open-pryv.io 2.0.0-rc.36 or later.
                       """
        ,
          key: "cmcInvites"
          type: "array of invite objects"
          optional: true
          description: """
                       [Cross-account messaging](/guides/cross-account-messaging/#consent-invites-in-the-authorisation-request) invites the user should answer on the authentication page, next to the app access: 1 to 8 entries, each with no other key than the properties below. The page shows each invite with its own Approve and Decline, accepts the approved ones (mandatory first) before it creates the app access or hands over one the app already holds, sends a refusal to the requester of each readable declined invite, and reports one outcome per invite in the `ACCEPTED` result (see [Poll request](#poll-request)). The reference authentication page supports it from app-web-user-account 0.11.0.

                       A malformed list fails the request with `invalid-parameters` (HTTP 400). A core that does not support it ignores the field; the result below echoes `cmcInvites` only when the core understood it, which is how you detect support. Requires open-pryv.io 2.0.0-rc.32 or later.
                       """
          properties: [
            key: "capabilityUrl"
            type: "string"
            description: """
                         The invite's capability URL: an absolute `http` or `https` URL of at most 2048 characters.
                         """
          ,
            key: "mandatory"
            type: "boolean"
            optional: true
            description: """
                         Default `false`. When `true`, declining this invite ends the request `REFUSED` with `reasonId: 'REFUSED_MANDATORY_CONSENT'`, before the page writes anything, and failing to accept it ends the request `REFUSED` with `reasonId: 'MANDATORY_CONSENT_FAILED'` (invites accepted before it stay accepted). Enforced by the authentication page.
                         """
          ,
            key: "for"
            type: "`self`|`target`"
            optional: true
            description: """
                         Default `self`: the signed-in account accepts. `target`: the account the access is granted for accepts, when the user grants it for an account they manage (see `actAs`); the page then accepts with its delegate token for that account.
                         """
          ,
            key: "accessName"
            type: "string"
            optional: true
            description: """
                         The name of the data grant the user mints by accepting this invite: 1 to 256 characters, stored as sent and echoed with the invite. The core does not use it; the authentication page passes it to the accept. Without it, the grant takes the platform's default name. An older core refuses an entry carrying it with `invalid-parameters` (HTTP 400). Requires open-pryv.io 2.0.0-rc.36 or later.

                         From the open-pryv.io release after 2.0.0-rc.113, a name of the shapes the core gives a relationship's accesses ([reserved access names](/guides/cross-account-messaging/#reserved-access-names): any `cmc-back-channel-…`, any `cmc:<x>:<y>@<z>` or `cmc-member:<x>:<y>@<z>`) refuses the whole request with `invalid-operation` (HTTP 400, `data.id: 'cmc-reserved-access-name'`), and no request is created.
                         """
          ]
        ,
          key: "externalId"
          type: "object"
          optional: true
          description: """
                       A record id of your system to link to the account that signs in (see [External ids](/customer-resources/external-ids/)). The request never links by itself. In `hint` mode the authentication page asks the user ("link this record to your account?") and links it with [claim an external id](/reference/#claim-an-external-id); when the user declines, the `ACCEPTED` result carries `externalIdDeclined: true`. A registration started from the page links the id to the new account.

                       In `forced` mode only the account that holds the id receives the credential. When the page posts `ACCEPTED`, the core checks that the posted token is an app access of the posted username and that this account holds the id; otherwise it refuses the acceptance with `external-id-mismatch` (HTTP 400, `data: { namespace, reason }`, `reason` being `token-invalid` or `not-holder`, also when nobody holds the id) and the request stays `NEED_SIGNIN`, so the user can sign in with the account that holds it. A check that cannot run answers `external-id-check-unavailable` (HTTP 503), never a pass. The page posts the token inline: an acceptance carrying a `handoff` or `externalIdDeclined` is refused with `invalid-parameters` (HTTP 400), and the core still converts the token into a hand-off when the request asked for `credentialHandoff`. `not-holder` refusals count in the budget of the [external id lookups](/reference-system/#get-core-holding-an-external-id) (`429 too-many-attempts`). A registration started from the page refuses an id another account holds (see [create user](/reference-system/#create-user)). The `forced` mode requires open-pryv.io 2.0.0-rc.59 or later: an older core refuses it with `invalid-parameters-format` (`data.reason: 'forced-mode-not-available'`).

                       Refused with `invalid-parameters-format` (HTTP 400, `data.param` naming the field, never the value) for an unknown namespace or a malformed value. The result below echoes `externalId: { namespace, mode }`, without the value, only when the core understood it. The field itself requires open-pryv.io 2.0.0-rc.58 or later.
                       """
          properties: [
            key: "namespace"
            type: "string"
            description: """
                         The namespace of the id, as registered by the platform administrator.
                         """
          ,
            key: "blindedValue"
            type: "string"
            description: """
                         The blinded value of the record id, `HMAC(K_namespace, recordId)`: base64url without padding, 16 to 64 bytes once decoded. Handle it like a secret.
                         """
          ,
            key: "mode"
            type: "`hint`|`forced`"
            optional: true
            description: """
                         Default: the namespace's default mode. `hint` offers the link and never forces it. `forced` delivers the credential only to the account that holds the id.
                         """
          ]
        ,
          key: "referer"
          type: "string"
          optional: true
          description: """
                       Used when creating a user in the process of authentication. See [Create user method](/reference-system/#create-user).
                       """
        ]
      result: [
        title: "Result: need sign-in"
        http: "200"
        properties: [
          key: "status"
          type: "`NEED_SIGNIN`"
          description: """
                       Authentication in progress.
                       """
        ,
          key: "url"
          type: "string"
          description: """
                       **(DEPRECATED)** Please use the `authUrl` parameter.

                       The URL of the authentication page to show the user from your app as popup or webframe.
                       """
        ,
          key: "authUrl"
          type: "string"
          description: """
                       The URL of the authentication page to show the user from your app as popup or webframe.
                       """
        ,
          key: "key"
          type: "string"
          description: """
                       The key used to identify the auth request. It is also part of the poll URL described just below.
                       """
        ,
          key: "poll"
          type: "string"
          description: """
                       The poll URL to use for retrieving the auth result via an HTTP GET request.
                       Responses to polling requests are the same as those from the auth request.
                       """
        ,
          key: "poll_rate_ms"
          type: "number"
          description: """
                       The rate at which the poll URL can be polled, in milliseconds.
                       """
        ,
          key: "pollChallengeMethod"
          type: "string"
          optional: true
          description: """
                       Present in the creation answer ONLY when the request carried a `pollChallenge` and this core stored it: show the verifier in the `Pryv-Poll-Verifier` header of every poll of this request. Absent means the request works as without a challenge (an older core). Never in the `NEED_SIGNIN` poll.
                       """
        ,
          key: "requestingAppId"
          type: "string"
          description: """
                       The app identifier provided during the auth request.
                       """
        ,
          key: "requestedPermissions"
          type: "string"
          description: """
                       The permissions provided during the auth request.
                       """
        ,
          key: "consent"
          type: "object"
          optional: true
          description: """
                       The resolved consent form: the requested permissions with their annotations attached, as the authentication page renders them. Present ONLY when the request carried a `consent` object that this core understood, so its absence means the authentication will be all-or-nothing. Carries `allowUserChoice` and `permissions`, each entry being the requested permission plus `mandatory: true` or `optIn: true` where they apply.
                       """
        ,
          key: "lang"
          type: "string"
          optional: true
          description: """
                       The language code provided during the auth request.
                       """
        ,
          key: "returnURL"
          type: "string"
          optional: true
          description: """
                       The return URL provided during the auth request.
                       """
        ,
          key: "clientData"
          type: "[key-value](##{dataStructure.getDocId("key-value")})"
          optional: true
          description: """
                       The client data provided during the auth request.
                       """
        ,
          key: "actAs"
          type: "string"
          optional: true
          description: """
                       The `actAs` value provided during the auth request; absent when the request did not carry one.
                       """
        ,
          key: "actAsManagedOnly"
          type: "`true`"
          optional: true
          description: """
                       Present, in the creation answer and in the `NEED_SIGNIN` poll, ONLY when the request carried `actAsManagedOnly: true` and this core understood it. Never on `ACCEPTED`.
                       """
        ,
          key: "cmcInvites"
          type: "array of invite objects"
          optional: true
          description: """
                       The `cmcInvites` provided during the auth request, normalised (`mandatory` and `for` filled in with their defaults, `accessName` present only on an entry that carried it). Present, in the creation answer and in the `NEED_SIGNIN` poll, ONLY when the request carried `cmcInvites` and this core understood them. The capability URLs are readable by whoever holds the poll key, like the rest of the request.
                       """
        ,
          key: "externalId"
          type: "object"
          optional: true
          description: """
                       Present ONLY when the request carried an `externalId` and this core understood it: `{ namespace, mode }` in the creation answer (never the value); `{ namespace, label, blindedValue, mode }` in the `NEED_SIGNIN` poll, where `label` is the namespace's display label. The poll is the one place the blinded value goes back, for the authentication page to look the id up and link it; it is readable by whoever holds the poll key, like the rest of the request.
                       """
        ,
          key: "requesterDisplay"
          type: "object"
          optional: true
          description: """
                       The `requesterDisplay` provided during the auth request, as stored: texts trimmed and NFC-normalised, `logoUri` in its canonical URL form, or left out when its host is not in the platform's `access.logoHosts`. Present, in the creation answer and in the `NEED_SIGNIN` poll, ONLY when the request carried it and this core stored it (absent from an older core, or when the platform switched the feature off). Never on `ACCEPTED`, `REFUSED` or `ERROR`.
                       """
        ,
          key: "serviceInfo"
          type: "string"
          optional: true
          description: """
                       The [service information](#service-info).
                       On a poll, this is the platform's configured service information as is: values the server derives at runtime, such as `features.delegation`, may be missing from it. Read capabilities from [service info](#service-info) itself.
                       """
        ]
      ]
      examples: [
        title: "Auth request on Pryv Lab"
        content: """
                 ```http
                 POST https://access.pryv.me/access HTTP/1.1
                 Host: access.pryv.me

                 {
                   "requestingAppId": "test-app-id",
                   "requesterDisplay": {
                     "name": { "en": "Test App", "fr": "App de test" },
                     "purpose": "Keeps your journal and your positions in one place."
                   },
                   "requestedPermissions": [
                     {
                       "streamId": "diary",
                       "level": "read",
                       "defaultName": "Journal"
                     },
                     {
                       "streamId": "position",
                       "level": "contribute",
                       "defaultName": "Position"
                     }
                   ],
                   "languageCode": "fr"
                 }
                 ```
                 """
        result:
          status: 'NEED_SIGNIN'
          authUrl: 'https://account.pryv.me/auth?lang=fr&key=6CInm4R2TLaoqtl4&requestingAppId=test-app-id&poll=https%3A%2F%2Faccess.pryv.me%2Faccess%2F6CInm4R2TLaoqtl4&poll_rate_ms=1000&serviceInfo=https%3A%2F%2Freg.pryv.me%2Fservice%2Finfo'
          key: '6CInm4R2TLaoqtl4'
          poll: 'https://access.pryv.me/access/6CInm4R2TLaoqtl4',
          poll_rate_ms: 1000,
          requestingAppId: 'test-app-id',
          requesterDisplay: {
              name: { en: 'Test App', fr: 'App de test' },
              purpose: 'Keeps your journal and your positions in one place.'
          },
          requestedPermissions: [
              {
                  streamId: 'diary',
                  level: 'read',
                  defaultName: 'Journal'
              },
              {
                  streamId: 'position',
                  level: 'contribute',
                  defaultName: 'Position'
              }
          ],
          lang: 'fr',
          serviceInfo: {}

      ,
        title: 'Auth request using cURL'
        content: """
                 ```bash
                 curl -i -H 'Content-Type: application/json' -X POST -d '{"requestingAppId": "my-app-id","requestedPermissions": [{"streamId": "diary","level": "read","defaultName": "Journal"},{"streamId": "position","level": "contribute","defaultName": "Position"}]}' "https://access.pryv.me/access"
                 ```
                 """
      ]
    ,
      id: "poll-request"
      title: "Poll request"
      type: "method"
      http:
        text: "GET `{needSignInResponse.poll}`"
      httpOnly: true
      description: """
                   The polling URL is given by the `poll` parameter in the result the [Auth Request](#auth-request) or a Poll request.

                   When the auth request carried a `pollChallenge` and the result echoed `pollChallengeMethod: 'S256'`, send the verifier in the `Pryv-Poll-Verifier` header of each poll. Without it, an accepted request answers `{ "status": "ACCEPTED", "pollChallengeMethod": "S256" }` and nothing else (the token is withheld, and the request is kept for a poll that shows the verifier); a wrong or malformed verifier answers `invalid-poll-verifier` (HTTP 401) and changes nothing. The pending and refused answers are the same with or without the verifier. From open-pryv.io 2.0.0-rc.106; see [Poll access request](/reference-system/#poll-access-request).
                   """
      params:
        properties: [
          key: "Pryv-Poll-Verifier"
          type: "string"
          optional: true
          http:
            text: "request header"
          description: """
                       The verifier of the auth request's `pollChallenge`, as a request header (never in the URL). Only when the auth request's result echoed `pollChallengeMethod`.
                       """
        ]
      result: [
        title: "Result: need sign-in"
        http: "200"
        description: """
                     indentical to `RESULT: SIGN-IN` from [Auth Request](#auth-request)
                     """
      ,
        title: "Result: accepted"
        http: "200"
        properties: [
          key: "status"
          type: "`ACCEPTED`"
          description: """
                       Authentication successful.
                       """
        ,
          key: "username"
          type: "string"
          description: """
                       **(DEPRECATED)** Please use the `apiEndpoint` parameter.

                       The authenticated user's username.
                       """
        ,
          key: "token"
          type: "string"
          description: """
                       **(DEPRECATED)** Please use the `apiEndpoint` parameter.

                       Your app's API access token.
                       """
        ,
          key: "apiEndpoint"
          type: "string"
          description: """
                       The API endpoint containing the authorization token. See [app guidelines](/guides/app-guidelines/).
                       """
        ,
          key: "delegation"
          type: "object"
          optional: true
          description: """
                       Present when the user granted the access for an account they control (see `actAs` in the [auth request](#auth-request)); `username` and `apiEndpoint` then name that controlled account. Shape: `{ isDelegatedAccess: true, controlledUsername, delegate: { username, hostSlug? } }`, where `delegate` is the signed-in user who granted it. The platform's authentication page does not send `delegate.hostSlug`.

                       This is a **display hint** posted by the authentication page. The authoritative answer is the `delegation` field of [access-info](#access-info) called with the received token.
                       """
        ,
          key: "cmcInvites"
          type: "array of outcome objects"
          optional: true
          description: """
                       Present when the request carried `cmcInvites` and the authentication page processed them: one outcome per invite, in the order of the request, each one of `{ acceptEventId, dataGrantAccessId?, acceptedFor?: 'self' }` (accepted; `acceptedFor: 'self'` marks a `for: 'target'` invite accepted by the signed-in account), `{ declined: true }` or `{ reason }` (an optional invite the page could not accept, or an accept still pending when the wait ended, `cmc-capability-timeout`). Carried whether the token is delivered inline or through a `handoff`.

                       This is a **hint** posted by the authentication page, not verified by the core. The requester of each invite learns the truth from its own inbox (the `consent/accept-cmc` delivered there). See [Consent invites in the authorisation request](/guides/cross-account-messaging/#consent-invites-in-the-authorisation-request).
                       """
        ,
          key: "externalIdDeclined"
          type: "`true`"
          optional: true
          description: """
                       Present when the request carried an `externalId` and the user chose not to link it. Absent otherwise, whether the id was linked or not (to know, [look it up](/reference-system/#get-core-holding-an-external-id) or list the account's ids with a personal token). Never on a `forced` request. A **hint** posted by the authentication page.
                       """
        ,
          key: "pollChallengeMethod"
          type: "string"
          optional: true
          description: """
                       Present ONLY on a request with a `pollChallenge` polled without the `Pryv-Poll-Verifier` header: the body is then `{ "status": "ACCEPTED", "pollChallengeMethod": "S256" }` and nothing else. Poll again with the verifier to get the fields above.
                       """
        ,
          key: "serviceInfo"
          type: "object"
          optional: true
          description: """
                       The [service information](#service-info).
                       """
        ]
      ,
        title: "Result: refused"
        http: "403"
        properties: [
          key: "status"
          type: "`REFUSED`"
          description: """
                       Authentication failed.
                       """
        ,
          key: "reasonId"
          type: "string"
          description: """
                       A code indicating the reason for the failure. For a request with `cmcInvites`: `REFUSED_MANDATORY_CONSENT` when the user declined a mandatory invite, `MANDATORY_CONSENT_FAILED` when a mandatory invite could not be accepted (the `message` then names the invite and the platform's error id). For a request with `actAsManagedOnly`: `MANAGED_ACCOUNT_UNAVAILABLE` when the user had no account they manage to grant the access for (the `message` then names the cause).
                       """
        ,
          key: "message"
          type: "string"
          description: """
                       A message indicating the reason for the failure.
                       """
        ,
          key: "serviceInfo"
          type: "object"
          optional: true
          description: """
                       The [service information](#service-info).
                       """
        ]
      ]
      examples: [
        title: 'Polling request on Pryv Lab'
        content: """
                 ```http
                 GET /access/6CInm4R2TLaoqtl4 HTTP/1.1
                 Host: access.pryv.me
                 ```
                 """
      ,
        title: '**"Need sign-in"** response'
        content: """
                 identical to `RESULT: NEED SIGN-IN` from [Auth Request](#auth-request)
                 ```
                 {
                   "status": "NEED_SIGNIN",
                   ...
                 }
                 ```
                 """
      ,
        title: '**"Accepted"** response'
        content: """
                 ```json
                 {
                    "status": "ACCEPTED",
                    "apiEndpoint": "#{helpers.getApiEndpoint(examples.accesses.app.token, examples.users.one.username)}",
                    "serviceInfo": {...}
                }
                 ```
                 """
      ,
        title: '**"Refused"** response'
        content: """
                 ```json
                 {
                    "status": "REFUSED",
                    "reasonId": "REASON_UNDEFINED",
                    "message": "...."
                    "serviceInfo": {...}
                }
                 ```
                 """
      ]
    ]

  ,

    id: "common-metadata"
    title: "Common metadata"
    description: """
                 General API and server information.
                 """
    sections: [
      id: "http"
      title: "In HTTP headers"
      description: """
                   Every HTTP response has header:
                   """
      properties: [
        key: "API-Version"
        description: """
                     The version of the API in the form `{major}.{minor}.{revision}`. Mirrored in method results as `meta.apiVersion`.
                     """
      ,
        key: "Pryv-Access-Id"
        optional: true
        description: """
                     The id of the [Access](##{dataStructure.getDocId("access")}) used for the API call.
                     Only present if a valid access token has been provided.
                     """
      ]
    ,
      id: "method-results"
      title: "In method results"
      description: """
                   Every JSON method result has properties:
                   """
      properties: [
        key: "meta.apiVersion"
        description: """
                     The version of the API in the form `{major}.{minor}.{revision}`. Mirrored in HTTP header `API-Version`.
                     """
      ,
        key: "meta.serverTime"
        description: """
                     The current server time as a [timestamp](##{dataStructure.getDocId("timestamp")}). Keeping track of server time is necessary to properly handle time in API calls.
                     """
      ,
        key: "meta.serial"
        description: """
                     The serial will change every time the core or register is updated. If you compare it with the serial of a previous response and notice a difference, you should reload the service information.
                     """
      ]
      examples: [
        title: "Metadata in API Response"
        content: examples.metadata.apiResponse
      ]
    ]


  ,

    id: "errors"
    title: "Errors"
    description: """
                 When an error occurs, the API returns a response with an `error` object (see [error](##{dataStructure.getDocId("error")}) detailing the cause. (Over HTTP, the response status is set to 4xx or 5xx.) In this documentation, errors are identified by their `id`.
                 """
    examples: [
      content: examples.errors.invalidAccessToken
    ]
    sections: [
      id: "usual-errors"
      title: "Usual errors"
      description: """
                   See also [error data structure](##{dataStructure.getDocId("error")}).
                   """
      properties: [
        key: "invalid-request-structure"
        http: "400"
        description: """
                     The request's structure is not that expected; for example: invalid JSON syntax, unexpected multipart structure when uploading file attachments, a query string of more than 1000 parameters or with an array index of 1000 or more (from open-pryv.io 2.0.0-rc.111).
                     """
      ,
        key: "invalid-parameters-format"
        http: "400"
        description: """
                     The request's parameters do not follow the expected format. The error's `data` contains an array of validation errors. From open-pryv.io 2.0.0-rc.100 it is also the answer to a stored field over its [size limit](/customer-resources/rate-limiting/#stored-sizes-and-account-quotas): `data` is then an object naming it, with `data.field` and `data.maxBytes` (or `data.maxItems`).
                     """
      ,
        key: "unknown-referenced-resource"
        http: "400"
        description: """
                     One or more referenced resource(s) can't be found. The error's `data.{method-parameter-key}` (e.g. `data.streamId`) contains the unknown reference(s). From the open-pryv.io release after 2.0.0-rc.113, a stream whose id a caller can compute, a [cross-account messaging](/guides/cross-account-messaging/#what-an-access-that-cannot-read-sees) channel stream of a relationship, is answered so to an access that cannot list it, exactly as an absent one (before, `403 forbidden`).
                     """
      ,
        key: "invalid-access-token"
        http: "401"
        description: """
                     The access token is missing or invalid.
                     """
      ,
        key: "forbidden"
        http: "403"
        description: """
                     The given access token does not grant permission for this operation. See [accesses](##{dataStructure.getDocId("access")}) for more details about accesses and permissions.
                     """
      ,
        key: "quota-exceeded"
        http: "403"
        description: """
                     From open-pryv.io 2.0.0-rc.100: the account reached one of the quotas its platform sets. `data.quota` is `events`, `attachmentBytes` or `accesses`, `data.limit` the value set. It is not a missing permission: retrying or asking for more permissions does not help; something must be deleted, or the operator asked. Only creations get it (an event, an attached file, an access, and an event turned into another one while the account is above its quota); reads, updates, deletions and sign-ins keep working. See [Stored sizes and account quotas](/customer-resources/rate-limiting/#stored-sizes-and-account-quotas).
                     """
      ,
        key: "account-suspended"
        http: "403"
        description: """
                     From open-pryv.io 2.0.0-rc.106: the account is [suspended before its erasure](/customer-resources/account-auto-deletion/#suspension-before-erasure) and refuses every call made with one of its accesses (personal, delegate, app, shared, OAuth session), over every transport. To a personal access, `data.eraseAt` gives when the account is erased unless reactivated. Its holder signs in and calls [reactivate](#methods-account-account-reactivate); retrying or asking for more permissions does not help. An unknown token or an expired session keeps its own error.
                     """
      ,
        key: "unknown-resource"
        http: "404"
        description: """
                     The resource can't be found. From the open-pryv.io release after 2.0.0-rc.113, a resource whose id a caller can compute (a [cross-account messaging](/guides/cross-account-messaging/#what-an-access-that-cannot-read-sees) relationship record, `cmcrl_…`, and the channel streams of a relationship on `streams.update`) is answered so to an access that cannot read it, exactly as an absent one, so the answer does not tell whether the account has that relationship (before, `403 forbidden`). Other resources keep `403 forbidden`.
                     """
      ,
        key: "removed-method"
        http: "410"
        description: """
                     The resource or method has been removed from the API.
                     """
      ,
        key: "too-many-results"
        http: "413"
        description: """
                     The `events.get` method in batch or websocket call yielded too many results. Call the API method directly, narrow the request scope or page the request.
                     """
      ,
        key: "payload-too-large"
        http: "413"
        description: """
                     The request is larger than the platform accepts: an attached file or the JSON part of a multipart upload over the upload size limit (`uploads.maxSizeMb`, given as `data.limitMb`; a plain JSON body over it is answered `400 invalid-request-structure`), an oversized access request body, or an image with too many pixels to be previewed.
                     """
      ,
        key: "missing-header"
        http: "400"
        description: """
                     A required HTTP header is missing, e.g. `Content-Type` on a request with a body, or the authorization header of a High-Frequency series call (answered `401` on a series query).
                     """
      ,
        key: "unsupported-content-type"
        http: "415"
        description: """
                     The request's `Content-Type` is not one the method accepts (`application/json`, and for some methods `application/x-www-form-urlencoded` or `multipart/form-data`).
                     """
      ,
        key: "unavailable-method"
        http: "451"
        description: """
                     The method is switched off on this platform (e.g. account auto-deletion, account transfers without account delegation, shared secrets).
                     """
      ,
        key: "api-unavailable"
        http: "503"
        description: """
                     The server cannot serve the request right now, e.g. a feature that is not set up on this platform, or (from open-pryv.io 2.0.0-rc.87, PostgreSQL engine) a database statement of the request ran past the platform's time limit and was stopped. Nothing of a stopped statement is kept, so the same request can be retried; for an expensive read, narrowing the request (time range, streams, `limit`) is the better answer. A response already streaming when this happens is cut short instead. From open-pryv.io 2.0.0-rc.101 a streamed read (`events.get`, the audit reads) stopped this way inside a [batch call](#methods-callBatch) or over socket.io gets this error in its own result too, as over plain HTTP (before, `unexpected-error`).

                     **Multi-core platforms** (from open-pryv.io 2.0.0-rc.90): while the platform database changes leader, or when the core cannot reach it, a request that needs a platform read waits up to 3 seconds for an answer, then answers `503 api-unavailable` with `Retry-After: 2` instead of acting on a missing row (an invitation or a name read as invalid, a user read as unknown). This applies to the API methods, the routing of `/{username}/*` requests, the `/reg/*` routes and the adapter ingress; a platform write the cluster did not carry out answers the same (it was `500`). Send the request again after the delay: a leader change usually takes 1 to 2 seconds.
                     """
      ,
        key: "unsupported-operation"
        http: "501"
        description: """
                     The data store holding the resource does not support this operation, e.g. creating a stream in a store without streams, or changing or deleting a read-only account event. Up to open-pryv.io 2.0.0-rc.89 this answer had the id `api-unavailable` (also with status 501); a client keying on that id with a 501 should accept `unsupported-operation` as well.
                     """
      ,
        key: "user-account-relocated"
        http: "301"
        description: """
                     The user has relocated her account to another server. Both the `Location` header and the error's `data` contain the equivalent URL pointing to the physical server now hosting the user's account. This error can only occur between the moment the account is relocated and the moment your DNS is updated to point to the new server. So we're stretching the HTTP convention a little, in that the returned URL should not be used permanently (only until `{username}.pryv.me` points to the correct server again). It's up to you to decide whether to keep it for the duration of the session (if you use sessions), for a given time, etc.
                     """
      ,
        key: "user-intervention-required"
        http: "402"
        description: """
                     The request cannot be served temporarily because the user's account has exceeded its limits. The user must log into her account and fix the issue.
                     """
      ,
        key: "wrong-core"
        http: "421"
        description: """
                     **Multi-core deployments only.** The request reached a core that does not host the requested user account.
                     The error's `coreUrl` (`error.coreUrl`, next to `id` and `message`) contains the correct API endpoint for this user. Clients MUST retry the
                     request directly against `coreUrl`. An HTTP redirect is not used because cross-origin redirects strip
                     the `Authorization` header.

                     From open-pryv.io 2.0.0-rc.101, when the platform has no usable address for that core (none, or one that leads back to the core that answers, in any spelling), the answer carries no `coreUrl`: retry later. Before, `coreUrl` could name the core that answered, `null/` or an empty url.
                     """
      ,
        key: "external-id-already-claimed"
        http: "409"
        description: """
                     An [external id](/customer-resources/external-ids/) cannot be linked to the account. The error's `data` contains `namespace` and `reason`: `value-taken` when another account holds the id (the error never says which), `namespace-taken` when the account already holds another id in that namespace.
                     """
      ,
        key: "external-id-mismatch"
        http: "400"
        description: """
                     An [auth request](#auth-request) in `forced` mode cannot be accepted for this account. The error's `data` contains `namespace` and `reason`: `token-invalid` when the posted token does not belong to the posted username, `not-holder` when the account does not hold the request's external id (the error never says who does). The request stays `NEED_SIGNIN`.
                     """
      ,
        key: "external-id-check-unavailable"
        http: "503"
        description: """
                     The core could not check who holds the external id of a `forced` [auth request](#auth-request) (`data.reason` says why). The request stays `NEED_SIGNIN`; retry the acceptance.
                     """
      ,
        key: "external-id-namespace-in-use"
        http: "409"
        description: """
                     **Admin routes only.** An external-id namespace cannot be deleted while ids are still claimed in it. The error's `data.namespace` names it. Delete it with `force=true` to remove the namespace anyway.
                     """
      ]
    ]
  ]

# Returns the in-doc id of the given type, for safe linking from other doc sections
exports.getDocId = (typeId) ->
  typeSection = _.find(exports.sections, (type) -> type.id == typeId)
  if typeSection
    return helpers.getDocId(exports.id, typeId)
  else
    throw new Error("Unknown type id")
