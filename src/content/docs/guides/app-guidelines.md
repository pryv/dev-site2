---
title: 'App guidelines'
description: General guidelines for building platform-agnostic Pryv.io applications and libraries, including auto-configuration from the service information endpoint.
---


General guidelines for writing applications and libraries for Pryv.io platforms.

Web applications should be implemented to be platform agnostic, so they can be run on your production environment as well as your staging one.  
Our [example applications](/external-resources/#example-web-apps) can be run on our [Pryv Lab platform](https://pryv.com/pryvlab/) as well as your own.

# Auto-configuration

Applications should retrieve configuration parameters from the [service information](/reference/#service-info).

For this we suggest to implement the following ways to load its configuration:


1. **pryvApiEndpoint** query param

  An URL in the [Basic HTTP Authorization form](/reference/#authorization).

  Example:`https://cdtasdjhashdsa@testuser.pryv.me` as API endpoint (URL encoded)

  ```
  https://sample.domain/app/index.html?pryvApiEndpoint=https%3A%2F%2Fcdtasdjhashdsa%40testuser.pryv.me
  ```

  Note: service information should be retrieved by appending the path `/service/info` to the value given by `pryvApiEndpoint`.

2. **pryvServiceInfoUrl** query param

  Example: `https://reg.pryv.me/service/info` as service information URL (URL encoded)

  ```
  https://sample.domain/app/index.html?pryvServiceInfoUrl=https%3A%2F%2Freg.pryv.me%2Fservice%2Finfo
  ```

**Prevalence** 

If multiple parameters are provided, the following order of priority should be used:  

1. `pryvServiceInfoUrl` as query parameter
2. `pryvApiEndpoint` as query parameter
3. `pryvServiceInfoUrl` as default value

**Security**

A `pryvServiceInfoUrl` in the page address lets whoever wrote the link choose the platform: its sign-in page, the account the app then works with, and the stylesheet of the sign-in button. An app that serves known platforms should accept only these. With [lib-js](/libraries/lib-js/) (from 3.20):

```js
const serviceInfoUrl = pryv.Browser.serviceInfoFromUrl(null, {
  allowedServiceInfoUrls: ['https://reg.pryv.me/service/info']
}) || 'https://reg.pryv.me/service/info';
```

Without the option, any http(s) URL is accepted. From lib-js 3.20 a stored sign-in is tied to the service information URL it was made with, so a link naming another platform starts the app signed out; an app that stores the sign-in itself should store its platform with it. Never write text or HTML that comes from a service (its name, messages or assets) into the page with `innerHTML`.

# Authorization

Using a `pryvApiEndpoint` to load an app allows to load data directly as it usually contains credentials. For cases where you require authentication, it is preferred to use `pryvServiceInfoUrl`:

<script src="/assets/js/raphael.min.js"></script>
<script src="/assets/js/flowchart.min.js"></script>
<div id="diagram"></div>
<div id="flowChartCode" style="visibility: hidden; display:inline;">
st=>start: Start
ready=>end: Ready
fail=>end: Fail

authProcess=>operation: Auth Process:>/reference/#authenticate-your-app

condApiEndPoint=>condition: pryvApiEndpoint?
condServiceInfo=>condition: pryvServiceInfoUrl?

st->condApiEndPoint
condApiEndPoint(yes)->ready
condApiEndPoint(no)->condServiceInfo
condServiceInfo(no, bottom)->fail
condServiceInfo(yes, right)->authProcess
authProcess(top)->condApiEndPoint
</div>
<script>
var diagram = flowchart.parse(document.getElementById('flowChartCode').textContent);
diagram.drawSVG('diagram');
</script>

**Poll proof**

The key of an [auth request](/reference/#auth-request) travels in URLs (the auth page address, the return URL, their logs and browser history). Send a poll proof with every auth request: a `pollChallenge` (the SHA-256 of a random verifier your app keeps), then the verifier in the `Pryv-Poll-Verifier` header of your polls once the core echoes `pollChallengeMethod`. The token is then delivered only to your app's polls, not to whoever holds the key. With [lib-js](/libraries/lib-js/#poll-proof-of-the-sign-in) the sign-in button does it by default: keep that default (`authRequest.pollProof: 'none'` turns it off). Never put the verifier in a URL, and prefer a generated token over a fixed `token`, which the pending request still shows to a key holder. A platform may require the proof (`features.accessRequestPollChallenge.required` in the service information); a core older than open-pryv.io 2.0.0-rc.106 ignores it and the flow works as before.

**The auth URL is single-use**

From open-pryv.io 2.0.0-rc.106 the auth page may claim the request on its first opening (the [decide proof](/reference-system/#poll-access-request)), so that only that page can accept or refuse it; the reference auth page does from its next release. Your app sends and sees nothing new, but the `authUrl` is then spent by whoever opens it first: open it in the user's own browser (popup, redirect or system browser sheet) and do not hand it to a link preview or a scanner that runs pages. A user who opens it in a second browser or device is told the link was already opened and must start again from your app: when your poll keeps answering `NEED_SIGNIN` until the request expires, offer a fresh sign-in.