basics = require('./basics')
dataStructure = require('./data-structure.coffee')
examples = require("./examples")
helpers = require("./helpers")
timestamp = require("unix-timestamp")
_ = require("lodash")
generateId = require("cuid")

# For use within the data declaration here; external callers use `getDocId` (which checks validity)
_getDocId = (sectionId, methodId) ->
  return helpers.getDocId("methods", sectionId, methodId)

# The answer of account.getAutoDeletion and account.setAutoDeletion (same shape)
_autoDeletionResult =
  http: "200 OK"
  properties: [
    key: "autoDeletion"
    type: "object"
    description: """
                 The account's auto-deletion schedule. Times are [timestamps](##{dataStructure.getDocId("timestamp")}) (seconds).
                 """
    properties: [
      key: "username"
      type: "string"
      description: """
                   The account's own username (from open-pryv.io 2.0.0-rc.106), answered to the account's own sessions.
                   """
    ,
      key: "effective"
      type: "object"
      description: """
                   The policy in effect for the account.
                   """
      properties: [
        key: "source"
        type: "`user`|`operator`|`none`"
        description: """
                     `user`: the holder's own setting; `operator`: the platform's preset; `none`: neither, the account is not scheduled for deletion (`mode` is then `never`).
                     """
      ,
        key: "mode"
        type: "`never`|`date`|`inactivity`"
        description: """
                     `date`: deletion at a fixed instant; `inactivity`: deletion after a period without use; `never`: no deletion.
                     """
      ,
        key: "date"
        type: "[timestamp](##{dataStructure.getDocId("timestamp")})"
        optional: true
        description: """
                     With `mode: "date"`: the instant of the deletion.
                     """
      ,
        key: "inactivityDays"
        type: "number"
        optional: true
        description: """
                     With `mode: "inactivity"`: the period without use, in days.
                     """
      ,
        key: "action"
        type: "`delete`|`transfer`"
        description: """
                     What happens at the deadline: `delete`, or `transfer` to a beneficiary (holder's setting only; a platform preset always deletes).
                     """
      ]
    ,
      key: "setting"
      type: "object"
      nullable: true
      description: """
                   The holder's own setting, `null` when the account follows the platform's policy: `mode`, `date` or `inactivityDays` as in `effective`, `action`, `transfer` (with `action: "transfer"`: `email`, `notifyBeneficiary`, `fallback`, and `identityGiven: true` when a name or a date of birth is stored; those are never answered), `acknowledgedNoReminders` (`true` when it was set on an account that cannot receive reminders) and `updatedAt` (when it was last changed).
                   """
    ,
      key: "lastActivity"
      type: "object"
      description: """
                   The latest use of the account, the clock of the `inactivity` mode. A sign-in counts, and so does every call made with a personal access: the holder's own, or a delegate's. Calls made with app accesses count only where the platform says so (`account.autoDeletion.inactivity.countAppUse`, off by default): an app syncing in the background is not the holder using the account. Calls made with shared accesses never count.
                   """
      properties: [
        key: "personal"
        type: "[timestamp](##{dataStructure.getDocId("timestamp")})"
        nullable: true
        description: """
                     Latest use of the account's personal accesses (its own sign-ins), `null` when none was used.
                     """
      ,
        key: "app"
        type: "[timestamp](##{dataStructure.getDocId("timestamp")})"
        nullable: true
        description: """
                     Latest use of the account's app accesses (an app a delegate granted included), reported even where it does not count as use.
                     """
      ,
        key: "delegate"
        type: "[timestamp](##{dataStructure.getDocId("timestamp")})"
        nullable: true
        description: """
                     Latest use of the own token of a [delegate](##{helpers.getDocId("methods", "delegations")}) of the account: it counts as use of the account.
                     """
      ,
        key: "max"
        type: "[timestamp](##{dataStructure.getDocId("timestamp")})"
        nullable: true
        description: """
                     The latest use that counts. It never moves backwards: deleting an access does not make the account look unused for longer.
                     """
      ,
        key: "by"
        type: "`owner`|`delegate`"
        nullable: true
        description: """
                     Who used the account last, among the uses that count: the holder or a delegate.
                     """
      ]
    ,
      key: "deadline"
      type: "[timestamp](##{dataStructure.getDocId("timestamp")})"
      nullable: true
      description: """
                   The deletion date the policy sets, which the reminders count down to; `null` when nothing is scheduled. In `inactivity` mode it moves with every use of the account.
                   """
    ,
      key: "deleteAt"
      type: "[timestamp](##{dataStructure.getDocId("timestamp")})"
      nullable: true
      description: """
                   When the account is actually due for deletion: the deadline, or later when the minimum notice holds the deletion back (no account is deleted less than the platform's minimum notice, by default 7 days, after its first notice).
                   """
    ,
      key: "deadlineReason"
      type: "`date`|`inactivity`|`minimum-notice`"
      nullable: true
      description: """
                   What sets `deleteAt`: the chosen date, the period without use, or the minimum notice.
                   """
    ,
      key: "nextReminderAt"
      type: "[timestamp](##{dataStructure.getDocId("timestamp")})"
      nullable: true
      description: """
                   When the next reminder mail is due, `null` when none is left.
                   """
    ,
      key: "remindersSent"
      type: "array of objects"
      description: """
                   The reminders sent for the current deadline, each `{ leadDays, at }` (how many days before the deadline it was due, and when it was sent). Empty when the deadline moved since.
                   """
    ,
      key: "blocked"
      type: "object"
      nullable: true
      description: """
                   `{ reason, at }` when the schedule is held: `reason` is `no-email` when the account lost its email address under a setting made without `acknowledgeNoReminders` (the schedule resumes once an address is set again), or names the check that refused the deletion (the same checks as a direct account deletion, for example an account controlling a delegated account that has no email address). `null` otherwise.
                   """
    ,
      key: "mail"
      type: "`available`|`no-email`|`not-configured`"
      description: """
                   Whether reminders can reach the account: `no-email` when it has no email address, `not-configured` when the platform sends no mail.
                   """
    ,
      key: "bounds"
      type: "object"
      description: """
                   What the holder may choose: `minDays` and `maxDays` (the range of `inactivityDays`), `minLeadDays` (how many days from now a `date` must be at least).
                   """
    ,
      key: "userOverride"
      type: "boolean"
      description: """
                   Whether the holder may choose a date or a period.
                   """
    ,
      key: "allowUserOptOut"
      type: "boolean"
      description: """
                   Whether the holder may set `never` while a platform preset covers the account.
                   """
    ,
      key: "actions"
      type: "array of strings"
      description: """
                   The actions the holder may choose: `delete` only where the holder may delete the account themselves, `transfer` where the platform can run a [transfer](/customer-resources/account-auto-deletion/#transfer-to-a-beneficiary) (account delegation on, mail, an account app); empty when none.
                   """
    ,
      key: "transfer"
      type: "object"
      nullable: true
      description: """
                   The current or last transfer of the account, `null` when there was none: `status` (`named`: the beneficiary was told at setup; `open`: the claim window is open; `claimed`: claimed by an account, its acceptance pending; `completed`, `declined`, `cancelled`, `lapsed`: the window ended without a claim and the account was kept; `fallback-delete`), `email` (the beneficiary's address), `beneficiaryNotifiedAt`, `openedAt` and `endsAt` (the claim window), `claimedBy` (`{ username, at }`), `failedClaims` (`{ count, lastAt }`: claims made with a wrong link; they refuse nothing), `ownerNotifiedAt`, `closedAt` and `closedReason` (`owner-activity`, `delegate-activity`, `owner-change`, `declined`). Never the beneficiary's name or date of birth.
                   """
    ,
      key: "claimWindowDays"
      type: "number"
      description: """
                   How long a beneficiary has to claim the account once a transfer starts, in days.
                   """
    ,
      key: "suspended"
      type: "boolean"
      description: """
                   From open-pryv.io 2.0.0-rc.106: `true` when the account is [suspended before its erasure](/customer-resources/account-auto-deletion/#suspension-before-erasure). It then answers every call with `account-suspended`, except this method, [reactivate](##{_getDocId("account", "account.reactivate")}), signing in and out, until it is reactivated or erased at `eraseAt`. While suspended, the schedule shown (`deadline`, `deleteAt`) is the one that suspended it.
                   """
    ,
      key: "suspendedAt"
      type: "[timestamp](##{dataStructure.getDocId("timestamp")})"
      nullable: true
      description: """
                   From open-pryv.io 2.0.0-rc.106: when the account was suspended, `null` when it is not.
                   """
    ,
      key: "eraseAt"
      type: "[timestamp](##{dataStructure.getDocId("timestamp")})"
      nullable: true
      description: """
                   From open-pryv.io 2.0.0-rc.106: when a suspended account is erased unless reactivated, fixed at the suspension; `null` when it is not suspended.
                   """
    ]
  ]

module.exports = exports =
  id: "methods"
  title: "API methods"
  sections: [
      id: "registration"
      title: "Registration"
      description: """
                  Method for user registration. This documentation has been moved to [System reference](/reference-system).
                  """
      sections: [
      ]
    ,
    id: "auth"
    title: "Authentication"
    trustedOnly: true
    description: """
                 Methods for trusted apps to login/logout users.
                 """
    sections: [
      id: "auth.login"
      type: "method"
      title: "Login user"
      http: "POST /auth/login"
      httpOnly: true
      description: """
                   Authenticates the user against the provided credentials, opening a personal access session. By default, the session is valid for 14 days after the last token usage. This duration is configurable in the platform parameters.
                   This is one of the only API methods that do not expect an [auth parameter](#basics-authorization).
                   This method requires that the `appId` and `Origin` (or `Referer`) header comply with the [trusted app verification](##{basics.getDocId("trusted-apps-verification")}).
                   """
      params:
        properties: [
          key: "username"
          type: "string"
          description: """
                       The user's username. After a [username change](##{_getDocId("account", "account.changeUsername")}), a former username of the account is accepted too: the session opens under the current username, which the returned `apiEndpoint` carries. The alias of an access (`r-` followed by 8 characters, see `randomAlias` in [create access](##{_getDocId("accesses", "accesses.create")})) is not a sign-in name. A username of another account answers `400 invalid-operation`.
                       """
        ,
          key: "password"
          type: "string"
          description: """
                       The user's password.
                       """
        ,
          key: "appId"
          type: "string"
          description: """
                       Your app's unique identifier.
                       """
        ]
      result:
        http: "200 OK"
        properties: [
          key: "apiEndpoint"
          type: "string"
          description: """
                       The API endpoint containing the authorization token, built with the account's current username. See [app guidelines](/guides/app-guidelines/).
                       """
        ,
          key: "token"
          type: "string"
          description: """
                       The personal access token to use for further API calls.
                       """
        ,
          key: "preferredLanguage"
          type: "string"
          description: """
                       The user's preferred language as a 2-letter ISO language code.
                       """
        ,
          key: "passwordExpires"
          type: "[timestamp](##{dataStructure.getDocId("timestamp")})"
          description: """
                       _If password maximum age rule is enabled_: The time the password will expire, according to platform setting `PASSWORD_AGE_MAX_DAYS`.
                       """
        ,
          key: "passwordCanBeChanged"
          type: "[timestamp](##{dataStructure.getDocId("timestamp")})"
          description: """
                       _If password minimum age rule is enabled_: The time after which the password can be changed, according to platform setting `PASSWORD_AGE_MIN_DAYS`. Can be in the past.
                       """
        ]
      errors: [
        key: "invalid-credentials"
        http: "401"
        description: """
                     The username and password do not match.
                     """
      ,
        key: "too-many-attempts"
        http: "429"
        description: """
                     Too many wrong passwords for the account or from the client address: the password is not checked until the delay runs out. Retry after the `Retry-After` header (seconds), also given as `error.data.retryAfterSeconds`. See [Limits at a glance](/customer-resources/rate-limiting/#limits-at-a-glance).
                     """
      ,
        key: "too-many-requests"
        http: "429"
        description: """
                     The server is checking too many passwords at once: the password was not checked, and the call does not count as a failed attempt. Retry after the `Retry-After` header (5 seconds), also given as `error.data.retryAfterSeconds`. From open-pryv.io 2.0.0-rc.87.
                     """
      ]
      examples: [
        params:
          username: examples.users.one.username
          password: examples.users.one.password
          appId: "my-app-id"
        result:
          apiEndpoint: helpers.getApiEndpoint(examples.accesses.personal.token, examples.users.one.username)
          token: examples.accesses.personal.token
          preferredLanguage: examples.users.one.language
      ]

    ,

      id: "auth.logout"
      type: "method"
      httpOnly: true
      title: "Logout user"
      http: "POST /auth/logout"
      description: """
                   Terminates a personal access session by invalidating its access token (the user will have to login again).
                   Simply provide the Authorization token in own of [the supported ways](/reference/#authorization), no request body is required.
                   """
      result:
        http: "200 OK"
      examples: [
        params: {}
        result: {}
      ]
    ]

  ,

    id: "mfa"
    title: "Multi-factor authentication"
    trustedOnly: true
    description: """
                 Methods for handling multi-factor authentication (MFA) on top of the usual [Login method](##{_getDocId("auth", "auth.login")}). Two methods exist: an authenticator app (`totp`) and `sms`; which ones a platform offers, and how SMS codes are sent, is set by the platform operator (see [MFA configuration](/customer-resources/mfa/)).

                 **MFA session token.** The login and the activation open a pending MFA session and answer its `mfaToken`. It is valid only under the path of its own account (`/{username}/mfa/...`) and expires a fixed time after it was created (30 minutes by default): attempts and re-sent challenges do not extend it. An invalid, expired or foreign token answers `401 invalid-access-token`.

                 **Step-up.** Turning MFA off ([Deactivate MFA](##{_getDocId("mfa", "mfa.deactivate")})) and replacing an active enrolment ([Activate MFA](##{_getDocId("mfa", "mfa.activate")}) when one is active) also require, besides the personal token, a proof in the request body: either `password` (the account password) or `code` (a current code of the account's authenticator app, accepted once). An SMS enrolment steps up with the password. Neither of the two (or both) answers `400 invalid-parameters-format` with `error.data.id: 'step-up-required'`; a wrong one answers `403 invalid-step-up` and counts as a failed attempt in the account's MFA backoff. (A platform can lift this requirement for one release with `services.mfa.stepUp.required: false`, a migration opt-out for clients not yet sending the step-up.)

                 **Notices.** When the platform has e-mail configured, the account's address receives a notice when its MFA is enrolled, replaced, deactivated, removed with a recovery code or reset by the platform administrator.
                 """
    sections: [
      id: "mfa.login"
      type: "method"
      title: "Login with MFA"
      httpOnly: true
      http: "POST /auth/login"
      description: """
                   Proxied [Login](##{_getDocId("auth", "auth.login")}) call that initiates MFA authentication,
                   when MFA is activated for the current user. Instead of the personal token, the result carries an `mfaToken` to complete the login with [Verify MFA challenge](##{_getDocId("mfa", "mfa.verify")}). For the `sms` method a code is sent to the enrolled phone for this session.

                   An account enrolled in a method that is not active on the server cannot log in: the login answers `403 mfa-method-inactive` and creates no session (an operator can restore a password-only login for these accounts with `services.mfa.allowLoginWhenMethodInactive`).
                   """
      params:
        description: """
                       Similar to the usual [Login](##{_getDocId("auth", "auth.login")}) parameters.
                       """
      result:
        http: "200 OK"
        properties: [
          key: "mfaToken"
          type: "string"
          description: """
                       An expiring MFA session token to be used all along the MFA flow (challenge, verification).
                       """
        ,
          key: "mfaMethod"
          type: "`totp`|`sms`"
          description: """
                       The method of the account's enrolment, so the app prompts for the right code (authenticator app or SMS).
                       """
        ]
      errors: [
        key: "mfa-method-inactive"
        http: "403"
        description: """
                     The account is enrolled in an MFA method that is not active on this server. No session is created; the user should contact the platform operator.
                     """
      ,
        key: "too-many-attempts"
        http: "429"
        description: """
                     `sms` method: an SMS send limit is reached (see [Trigger MFA challenge](##{_getDocId("mfa", "mfa.challenge")})). Retry after `error.data.retryAfterSeconds`.
                     """
      ,
        key: "too-many-requests"
        http: "429"
        description: """
                     The server holds too many pending MFA sessions. Retry later (`Retry-After` header).
                     """
      ]
      examples: [
        title: "Login when MFA is activated."
        params:
          username: examples.users.one.username
          password: examples.users.one.password
          appId: "my-app-id"
        result:
          mfaToken: '215bcc40-1296-11ea-9ff7-453ff2437834'
          mfaMethod: 'totp'
      ]

    ,

      id: "mfa.activate"
      type: "method"
      title: "Activate MFA"
      httpOnly: true
      http: "POST /mfa/activate"
      description: """
                   Initiates the MFA activation flow for a given Pryv.io user: for `totp` the result carries the secret to add to the authenticator app, for `sms` a code is sent to the given phone. The enrolment takes effect once [confirmed](##{_getDocId("mfa", "mfa.confirm")}).

                   Requires a personal token as [authorization](#basics-authorization), obtained by the account's own [Login call](##{_getDocId("auth", "auth.login")}): a delegated personal access ([account delegation](/guides/account-delegation/)) is refused with `403 delegation-genuine-login-required`.

                   An account has at most one pending activation: a new call invalidates the `mfaToken` of the previous one. When the account already has an active enrolment, this call replaces it and requires a step-up (`password` or `code`, see [Multi-factor authentication](#multi-factor-authentication)); if the enrolment changes in the meantime, the confirmation is refused and the activation must be started again.
                   """
      params:
        properties: [
          key: "method"
          type: "`totp`|`sms`"
          optional: true
          description: """
                       The MFA method to enrol. Defaults to the platform's default method (`services.mfa.defaultMethod`, `totp` unless configured otherwise).
                       """
        ,
          key: "phone"
          type: "string"
          optional: true
          description: """
                       `sms` method only, required: the phone number to send codes to, in E.164 format: `+` followed by the country code and number, 7 to 15 digits, the first not `0` (e.g. `+41791234567`).
                       """
        ,
          key: "password"
          type: "string"
          optional: true
          description: """
                       Step-up, when replacing an active enrolment: the account password.
                       """
        ,
          key: "code"
          type: "string"
          optional: true
          description: """
                       Step-up, when replacing an active `totp` enrolment: a current code of the authenticator app (used once).
                       """
        ]
        description: """
                     A `totp` activation takes no other parameter. An `sms` activation accepts, besides `phone`, only the keys the platform lists in `services.mfa.methods.sms.contentKeys` (for example `language`, used in the provider's message template); each value is a string, and the enrolment content (`phone` and these keys) is limited to 256 bytes. Any other key is refused.
                     """
      result:
        http: "200 OK"
        properties: [
          key: "mfaToken"
          type: "string"
          description: """
                       An expiring MFA session token to be used all along the MFA flow (challenge, verification).
                       """
        ,
          key: "method"
          type: "string"
          optional: true
          description: """
                       `totp` method: `"totp"`.
                       """
        ,
          key: "otpauthUri"
          type: "string"
          optional: true
          description: """
                       `totp` method: the `otpauth://` URI to show as a QR code to the authenticator app.
                       """
        ,
          key: "secret"
          type: "string"
          optional: true
          description: """
                       `totp` method: the Base32 secret, for manual entry in the authenticator app.
                       """
        ]
      errors: [
        key: "invalid-parameters-format"
        http: "400"
        description: """
                     The parameters are not accepted. `error.data.id` tells why: `invalid-mfa-content` (a missing or non-E.164 `phone`, a key that is not accepted, a value that is not a string, or content over 256 bytes), `invalid-mfa-method` (an unknown or inactive method), `step-up-required` (an active enrolment is replaced without `password` or `code`, or with both).
                     """
      ,
        key: "invalid-step-up"
        http: "403"
        description: """
                     The step-up `password` or `code` does not match. The attempt counts in the account's MFA backoff.
                     """
      ,
        key: "forbidden"
        http: "403"
        description: """
                     The call does not use a personal token.
                     """
      ,
        key: "delegation-genuine-login-required"
        http: "403"
        description: """
                     The call uses a delegated personal access: MFA changes need the account's own login.
                     """
      ,
        key: "too-many-attempts"
        http: "429"
        description: """
                     Too many failed second factors or step-ups for this account (the step-up is not checked until the delay runs out), or, for `sms`, an SMS send limit is reached. Retry after `error.data.retryAfterSeconds`.
                     """
      ,
        key: "too-many-requests"
        http: "429"
        description: """
                     The server holds too many pending MFA sessions, or (from open-pryv.io 2.0.0-rc.87) is checking too many passwords at once: a step-up `password` was then not checked, and the call does not count as a failed attempt. Retry later (`Retry-After` header).
                     """
      ]
      examples: [
        title: "Initiating an authenticator app (TOTP) activation."
        params:
          method: 'totp'
        result:
          mfaToken: '215bcc40-1296-11ea-9ff7-453ff2437834'
          method: 'totp'
          otpauthUri: "otpauth://totp/pryv.me%3A#{examples.users.one.username}?secret=JBSWY3DPEHPK3PXPJBSWY3DPEHPK3PXP&issuer=pryv.me&algorithm=SHA1&digits=6&period=30"
          secret: 'JBSWY3DPEHPK3PXPJBSWY3DPEHPK3PXP'
      ,
        title: "Initiating an SMS activation."
        params:
          method: 'sms'
          phone: '+41791234567'
        result:
          mfaToken: '215bcc40-1296-11ea-9ff7-453ff2437834'
      ,
        title: "Replacing an active enrolment (step-up with the account password)."
        params:
          method: 'totp'
          password: examples.users.one.password
        result:
          mfaToken: '215bcc40-1296-11ea-9ff7-453ff2437834'
          method: 'totp'
          otpauthUri: "otpauth://totp/pryv.me%3A#{examples.users.one.username}?secret=KRSXG5CTMVRXEZLUKRSXG5CTMVRXEZLU&issuer=pryv.me&algorithm=SHA1&digits=6&period=30"
          secret: 'KRSXG5CTMVRXEZLUKRSXG5CTMVRXEZLU'
      ]

    ,

      id: "mfa.confirm"
      type: "method"
      title: "Confirm MFA activation"
      httpOnly: true
      http: "POST /mfa/confirm"
      description: """
                   Confirms the MFA activation by verifying the MFA challenge triggered by a prior [MFA activation call](##{_getDocId("mfa", "mfa.activate")}). On success the enrolment is saved (replacing the previous one, if any) and recovery codes are returned.

                   Requires the MFA session token of the activation as [authorization](#basics-authorization).
                   """
      params:
        properties: [
          key: "code"
          type: "string"
          description: """
                       The code shown by the authenticator app (`totp`) or received by SMS (`sms`): 4 to 10 digits. Only this parameter is used.
                       """
        ]
      result:
        http: "200 OK"
        properties: [
          key: "recoveryCodes"
          type: "array of strings"
          description: """
                       An array of recovery codes that can be used for the [MFA recover method](##{_getDocId("mfa", "mfa.recover")}).
                       """
        ]
      errors: [
        key: "invalid-access-token"
        http: "401"
        description: """
                     Invalid or expired MFA session token, a token of another account or of a login, or a session invalidated after too many wrong codes.
                     """
      ,
        key: "invalid-parameters-format"
        http: "400"
        description: """
                     Missing or malformed `code`, or a wrong code (`error.data.id: 'invalid-mfa-code'`).
                     """
      ,
        key: "invalid-operation"
        http: "400"
        description: """
                     The account's enrolment changed since this activation started: start again with [Activate MFA](##{_getDocId("mfa", "mfa.activate")}).
                     """
      ,
        key: "too-many-attempts"
        http: "429"
        description: """
                     Too many failed second factors for this account: the attempt is delayed. Retry after the number of seconds given by the `Retry-After` header and `error.data.retryAfterSeconds`. See [MFA security notes](/customer-resources/mfa/#authenticator-app-totp).
                     """
      ]
      examples: [
        title: "Finalizing the MFA activation."
        params:
          code: '123456'
        result:
          recoveryCodes: [
            'fba6e1f6-9f8f-4a0a-9c4f-8cf3458b4c55',
            'eb81be18-3168-4a44-8914-d97187df991c',
            'f7d7e863-0589-4779-8ddd-6c7e33df66af',
            'fb1d579f-2b92-42e3-82fa-8d7154c334f6',
            '52d3f019-3712-41d3-8c13-4924c3a7a703',
            'ac9de48c-a47d-46db-b276-e045ba693672',
            'de1072aa-6ed9-46a7-962c-1f8bb88ece2e',
            'cb5277cf-af86-47c3-a03e-7cc5011314ac',
            '16055dff-bc09-4262-b276-d70df82a9a2b',
            '36c7dd9b-5d23-4fb9-8504-c3e04aeb62c0'
            ]
      ]

    ,

      id: "mfa.challenge"
      type: "method"
      title: "Trigger MFA challenge"
      http: "POST /mfa/challenge"
      description: """
                   Triggers the MFA challenge again, depending on the chosen MFA method: for `sms`, sends a new code (the login and the activation already send one); for `totp`, nothing is sent (the code is on the user's device) and the result names the method.

                   Requires a MFA session token as [authorization](#basics-authorization). No request body parameter is used. A login session is refused once the account's enrolment has changed (deactivated, recovered or replaced) since the login.

                   **SMS send limits.** Every SMS (login, activation, this call) is counted, with platform-set limits; by default at most one SMS every 30 seconds on one MFA session, 5 per account per hour and 10 per phone number per day. When the platform generates the code itself (`single` mode), the code is valid for 5 minutes by default and a new challenge replaces the previous code of the session.
                   """
      result:
        http: "200 OK"
        properties: [
          key: "message"
          type: "string"
          description: """
                       "Please verify the MFA challenge."
                       """
        ,
          key: "method"
          type: "string"
          optional: true
          description: """
                       `totp` method: `"totp"`, so the app prompts for an authenticator code.
                       """
        ]
      errors: [
        key: "invalid-access-token"
        http: "401"
        description: """
                     Invalid or expired MFA session token, a token of another account, or a login session whose enrolment has changed since the login.
                     """
      ,
        key: "too-many-attempts"
        http: "429"
        description: """
                     Too many failed second factors for this account, or an SMS send limit is reached: nothing is sent until the delay runs out (`Retry-After` header, `error.data.retryAfterSeconds`).
                     """
      ]
    ,

      id: "mfa.verify"
      type: "method"
      title: "Verify MFA challenge"
      httpOnly: true
      http: "POST /mfa/verify"
      description: """
                   Verifies the second factor of a [login with MFA](##{_getDocId("mfa", "mfa.login")}) and completes the login.

                   Requires the MFA session token of the login as [authorization](#basics-authorization). The session is refused once the account's enrolment has changed (deactivated, recovered or replaced) since the login.
                   """
      params:
        properties: [
          key: "code"
          type: "string"
          description: """
                       The code shown by the authenticator app (`totp`, accepted once) or received by SMS (`sms`): 4 to 10 digits. Only this parameter is used.
                       """
        ]
      result:
        http: "200 OK"
        properties: [
          key: "token"
          type: "string"
          description: """
                       The personal access token to use for further API calls.
                       """
        ,
          key: "apiEndpoint"
          type: "string"
          description: """
                       The API endpoint containing the authorization token, as returned by [Login](##{_getDocId("auth", "auth.login")}).
                       """
        ]
      errors: [
        key: "invalid-access-token"
        http: "401"
        description: """
                     Invalid or expired MFA session token, a token of another account or of an activation, a session invalidated after too many wrong codes, or a session whose enrolment has changed since the login.
                     """
      ,
        key: "invalid-parameters-format"
        http: "400"
        description: """
                     Missing or malformed `code`, or a wrong code (`error.data.id: 'invalid-mfa-code'`).
                     """
      ,
        key: "too-many-attempts"
        http: "429"
        description: """
                     Too many failed second factors for this account: the code is not checked until the delay runs out (`Retry-After` header, `error.data.retryAfterSeconds`). The delay grows with each further failure up to a cap set by the platform; it never locks the account.
                     """
      ]
      examples: [
        title: "Verifying the MFA challenge."
        params:
          code: '123456'
        result:
          token: examples.accesses.personal.token
          apiEndpoint: helpers.getApiEndpoint(examples.accesses.personal.token, examples.users.one.username)
      ]
    ,

      id: "mfa.deactivate"
      type: "method"
      title: "Deactivate MFA"
      httpOnly: true
      http: "POST /mfa/deactivate"
      description: """
                   Deactivate MFA for a given Pryv.io user. From open-pryv.io 2.0.0-rc.104, when an enrolment was active, the account's platform administrator sessions (if any) end on every core.

                   Requires a personal token as [authorization](#basics-authorization), obtained by the account's own [Login call](##{_getDocId("auth", "auth.login")}) (a delegated personal access is refused with `403 delegation-genuine-login-required`), and a step-up in the request body: `password` or `code` (see [Multi-factor authentication](#multi-factor-authentication)). The step-up is required whether or not the account has an active enrolment. No other parameter is accepted.
                   """
      params:
        properties: [
          key: "password"
          type: "string"
          optional: true
          description: """
                       The account password. Send either `password` or `code`.
                       """
        ,
          key: "code"
          type: "string"
          optional: true
          description: """
                       A current code of the account's authenticator app (`totp` enrolment only; used once). Send either `password` or `code`.
                       """
        ]
      result:
        http: "200 OK"
        properties: [
          key: "message"
          type: "string"
          description: """
                       "MFA deactivated."
                       """
        ]
      errors: [
        key: "invalid-parameters-format"
        http: "400"
        description: """
                     Neither `password` nor `code` (or both) is given (`error.data.id: 'step-up-required'`), or an unexpected parameter is sent.
                     """
      ,
        key: "invalid-step-up"
        http: "403"
        description: """
                     The `password` or `code` does not match. The attempt counts in the account's MFA backoff.
                     """
      ,
        key: "forbidden"
        http: "403"
        description: """
                     The call does not use a personal token.
                     """
      ,
        key: "delegation-genuine-login-required"
        http: "403"
        description: """
                     The call uses a delegated personal access: MFA changes need the account's own login.
                     """
      ,
        key: "too-many-attempts"
        http: "429"
        description: """
                     Too many failed second factors or step-ups for this account: the step-up is not checked until the delay runs out (`Retry-After` header, `error.data.retryAfterSeconds`).
                     """
      ,
        key: "too-many-requests"
        http: "429"
        description: """
                     The server is checking too many passwords at once: the step-up `password` was not checked, and the call does not count as a failed attempt. Retry after the `Retry-After` header (5 seconds), also given as `error.data.retryAfterSeconds`. From open-pryv.io 2.0.0-rc.87.
                     """
      ]
      examples: [
        title: "Deactivating MFA with the account password."
        params:
          password: examples.users.one.password
        result:
          message: "MFA deactivated."
      ,
        title: "Deactivating MFA with a current authenticator app code."
        params:
          code: '123456'
        result:
          message: "MFA deactivated."
      ]
    ,

      id: "mfa.recover"
      type: "method"
      title: "Recover MFA"
      http: "POST /mfa/recover"
      description: """
                   Deactivate MFA for a given Pryv.io user using a MFA recovery code. From open-pryv.io 2.0.0-rc.104, the account's platform administrator sessions (if any) end on every core.

                   This is useful when [Deactivate MFA](##{_getDocId("mfa", "mfa.deactivate")}) can not be used (in case of 2nd factor loss).
                   Instead, requires a MFA recovery code (obtained when [confirming the MFA activation](##{_getDocId("mfa", "mfa.confirm")})), as well as the account's username and password.
                   """
      params:
        description: """
                     The account's `username` and `password`, as well as (no other parameter is accepted):
                     """
        properties: [
          key: "recoveryCode"
          type: "string"
          description: """
                       One MFA recovery code.
                       """
        ]
      result:
        http: "200 OK"
        properties: [
          key: "message"
          type: "string"
          description: """
                       "MFA deactivated."
                       """
        ]
      errors: [
        key: "invalid-parameters-format"
        http: "400"
        description: """
                     A missing or unexpected parameter, or an invalid recovery code.
                     """
      ,
        key: "invalid-credentials"
        http: "401"
        description: """
                     The username and password do not match.
                     """
      ,
        key: "invalid-operation"
        http: "400"
        description: """
                     MFA is not active for this account.
                     """
      ,
        key: "too-many-requests"
        http: "429"
        description: """
                     The server is checking too many passwords at once: the password was not checked, and the call does not count as a failed attempt. Retry after the `Retry-After` header (5 seconds), also given as `error.data.retryAfterSeconds`. From open-pryv.io 2.0.0-rc.87.
                     """
      ]
      examples: [
        title: "Deactivate MFA using a recovery code."
        params:
          recoveryCode: 'fba6e1f6-9f8f-4a0a-9c4f-8cf3458b4c55'
          username: examples.users.one.username
          password: examples.users.one.password
        result:
          message: "MFA deactivated."
      ]
    ]

  ,

    id: "callBatch"
    type: "method"
    title: "Call batch"
    http: "POST /"
    description: """
                  Sends a batch of API methods calls in one go (e.g. for syncing offline changes when resuming connectivity).

                  The batch is authorized like any other call: the `Authorization` header (the token alone, `Bearer {token}` or Basic) or the `auth` query parameter. From open-pryv.io 2.0.0-rc.101 this holds for `POST /{username}` as for `POST /{username}/`; before, without the final slash, `Bearer {token}` was read as the token `Bearer` (`403 invalid-access-token`) and `auth` was ignored.

                  Each call's error is in its own result, the batch answering `200` (see the example). From open-pryv.io 2.0.0-rc.101 a call whose database statement ran past the platform's time limit (PostgreSQL) gets `api-unavailable` (503) in its result, as it does over plain HTTP, and the other calls are served; before, a streamed read (`events.get`, the audit reads) got `unexpected-error` there. The same applies over [socket.io](#call-with-websockets).
                  """
    params:
      description: """
                    Array of method call objects, each defined as follows:
                    """
      properties: [
        key: "method"
        type: "string"
        description: """
                      The method id.
                      """
      ,
        key: "params"
        type: "object or array"
        description: """
                      The call parameters as required by the method.
                      """
      ]
    result:
      http: "200 OK"
      properties: [
        key: "results"
        type: "array of call results"
        description: "The results of each method call, in order."
      ]
    errors: [
      key: "wrong-core"
      http: "421"
      description: """
                   **Multi-core platforms.** The account is served by another core: retry against the error's `coreUrl`, as described in the [errors](##{basics.getDocId("errors")}). From open-pryv.io 2.0.0-rc.101 also for `POST /{username}` without the final slash, which answered `unknown-resource` before.
                   """
    ]
    examples: [
      title: "Ensure stream path for a new event. In this example the 'health' stream already exists."
      params: [
        method: "streams.create"
        params: _.pick(examples.streams.health[0], "id", "name")
      ,
        method: "streams.create"
        params: _.pick(examples.streams.healthSubstreams[1], "id", "name", "parentId")
      ,
        method: "events.create"
        params: _.pick(examples.events.heartRate, "streamIds", "type", "content")
      ]
      result:
        results: [
          error:
            id: 'item-already-exists'
            message: 'A stream with id \"health\" already exists'
            data:
              id: 'health'
        ,
          stream:
            examples.streams.healthSubstreams[1]
        ,
          event:
            examples.events.heartRate
        ]
    ]
  ,

    id: "events"
    title: "Events"
    description: """
                 Methods to retrieve and manipulate [events](##{dataStructure.getDocId("event")}).
                 """
    sections: [
      id: "events.get"
      type: "method"
      title: "Get events"
      http: "GET /events"
      description: """
                   Queries accessible events.
                   """
      params:
        properties: [
          key: "fromTime"
          type: "[timestamp](##{dataStructure.getDocId("timestamp")})"
          optional: true
          description: """
                       The start time of the timeframe you want to retrieve events for. Default is 24 hours before `toTime` if the latter is set; otherwise it is not taken into account.
                       """
        ,
          key: "toTime"
          type: "[timestamp](##{dataStructure.getDocId("timestamp")})"
          optional: true
          description: """
                       The end time of the timeframe you want to retrieve events for. Default is the current time if `fromTime` is set. We recommend to set both `fromTime` and `toTime` (for example by choosing a very small number for `fromTime` or a large one for `toTime` if you want to retrieve all events). Note: events are considered to be within a given timeframe based on their `time` and `duration`.
                       """
        ,
          key: "streams"
          type: "array of stream [identifiers](##{dataStructure.getDocId("identifier")}) or [streams query](##{dataStructure.getDocId("streams-query")})"
          optional: true
          description: """

                       **Array of streamIds:** Events assigned to any of the specified streams or their children will be returned.

                       or

                       **[Streams query](##{dataStructure.getDocId("streams-query")})**: Object used for filtering events by complex streamIds relations.

                       A stream that does not exist, or (from open-pryv.io 2.0.0-rc.115) a [cross-account messaging](/guides/cross-account-messaging/#what-an-access-that-cannot-read-sees) channel stream of a relationship the access does not list, answers `400 unknown-referenced-resource` (before, `403 forbidden` for such a channel stream).

                       By default, all accessible events are returned regardless of their stream, except those of the [managed store](/customer-resources/managed-storage/) (`:_managed:` streams, where the platform runs one), which are returned only when `streams` names them (or the store root `:_managed:`).

                       A streams query item names streams of ONE store (`["A", "B"]`, or `[":_audit:action-events.get"]`). To read several stores in one call, use one item per store, e.g. `[{"any": ["A"]}, {"any": [":_audit:action-events.get"]}]` (an array of stream ids is grouped per store for you). From open-pryv.io 2.0.0-rc.104, the events of all stores come back as one list, see `sortAscending`, `skip` and `limit`.

                       From 2.0.0-rc.110, a stream id of another access's shared secrets (`:_shared-secrets:<access id>`) answers `403 forbidden` whether it exists or not.

                       In a GET query string, an array of stream ids (`streams=A&streams=B` or `streams[]=A&streams[]=B`) takes up to 1000 values from open-pryv.io 2.0.0-rc.111; earlier releases refused more than 20 with `400 invalid-request-structure`. The length of a URL is bounded too: for long lists, send the call in a [batch call](#call-batch) or pass a streams query (one parameter).
                       """
        ,
          key: "tags"
          type: "array of strings"
          optional: true
          description: """
                       **(DEPRECATED)** Please use [streams query](##{dataStructure.getDocId("streams-query")}) instead.

                       If set, only events assigned to any of the listed tags will be returned.
                       """
        ,
          key: "types"
          type: "array of strings"
          optional: true
          description: """
                       If set, only events of any of the listed types will be returned.
                       """
        ,
          key: "content"
          type: "array of [content query](##{dataStructure.getDocId("content-query")}) conditions"
          optional: true
          description: """
                       If set, only events whose `content` matches all the conditions will be returned. See [content query](##{dataStructure.getDocId("content-query")}) for the condition syntax, supported operators and availability. Server support is advertised by `features.contentQueries` in [service info](#service-info).
                       """
        ,
          key: "clientData"
          type: "array of [content query](##{dataStructure.getDocId("content-query")}) conditions"
          optional: true
          description: """
                       Same as `content`, applied to the events' `clientData`. Conditions from both parameters must all match.
                       """
        ,
          key: "running"
          type: "boolean"
          optional: true
          description: """
                       If `true`, only running period events will be returned.
                       """
        ,
          key: "sortAscending"
          type: "boolean"
          optional: true
          description: """
                       If `true`, events will be sorted from oldest to newest. Default: false (sort descending). From open-pryv.io 2.0.0-rc.104, when the call reads several stores, the sort applies to the whole list, all stores together; on equal times, local events come first, then the other stores in the order the query names them.
                       """
        ,
          key: "skip"
          type: "number"
          optional: true
          description: """
                       The number of items to skip in the results (from open-pryv.io 2.0.0-rc.104, the whole result, all stores together).
                       """
        ,
          key: "limit"
          type: "number"
          optional: true
          description: """
                       The number of items to return in the results. A default value of 20 items is used if no other range limiting parameter is specified (`fromTime`, `toTime`). From open-pryv.io 2.0.0-rc.104 it is the total over all the stores read by the call (before, each store applied it on its own). To page, add `limit` (or the number of events received) to `skip`; a page shorter than `limit` is the last one.
                       """
        ,
          key: "state"
          type: "`default`|`trashed`|`all`"
          optional: true
          description: """
                       Indicates what items to return depending on their state. By default, only items that are not in the trash are returned; `trashed` returns only items in the trash, while `all` return all items regardless of their state.
                       """
        ,
          key: "modifiedSince"
          type: "[timestamp](##{dataStructure.getDocId("timestamp")})"
          optional: true
          description: """
                       If specified, only events modified since that time will be returned. Events the server writes or changes itself (`createdBy` / `modifiedBy` reading `system`, see [event](##{dataStructure.getDocId("event")})) are returned like any other.
                       """
        ,
          key: "includeDeletions"
          type: "boolean"
          optional: true
          description: """
                       Whether to include event deletions since `modifiedSince` for sync purposes (only applies when `modifiedSince` is set). Defaults to `false`.

                       From open-pryv.io 2.0.0-rc.115 (**behaviour change**), the deletion of a [cross-account messaging](/guides/cross-account-messaging/#what-an-access-that-cannot-read-sees) relationship record (`cmcrl_…`) is listed to the personal access only: an app or shared token that syncs deletions keeps its copy of a deleted record until it reads the records again. Other deletions are unchanged.

                       From open-pryv.io 2.0.0-rc.115, a platform may set a retention for event deletion records ([`versioning.deletionRecords.retentionDays`](/customer-resources/platform-configuration/#the-event-deletion-records-retention-only-lengthens), off by default): records deleted longer ago than it are removed. A client syncing with a `modifiedSince` older than the retention then misses those deletions and must read its data again in full. The id of a removed record is free again: an `events.create` with that id creates a new event (while the record is kept, it is refused with `409`).
                       """
        ]
      result:
        http: "200 OK"
        properties: [
          key: "events"
          type: "array of [events](##{dataStructure.getDocId("event")})"
          description: """
                       The accessible events ordered by time (see `sortAscending` above).
                       """
        ,
          key: "eventDeletions"
          type: "array of [item deletions](##{dataStructure.getDocId("item-deletion")})"
          optional: true
          description: """
                       If requested by `includeDeletions`, the event deletions since `modifiedSince`, ordered by deletion time.
                       """
        ]
      examples: [
        title: "Fetching the last 20 events (default call)"
        params: {}
        result:
          events: [examples.events.picture, examples.events.activity, examples.events.position]
      ,
        title: "cURL with streams query for activity or nutrition that are tagged with the health stream (URL encoded)"
        params: """
                ```bash
                curl -i "https://${token}@${username}.pryv.me/events?streams=%7B%22any%22%3A%5B%22activity%22%2C%22nutrition%22%5D%2C%22all%22%3A%5B%22health%22%5D%7D"
                ```
                """
        result:
          events: [ examples.events.running, examples.events.vegetablesEaten ]
      ,
        title: "cURL for multiple streams"
        params: """
                ```bash
                curl -i "https://${token}@${username}.pryv.me/events?streams[]=diary&streams[]=weight"
                ```
                """
        result:
          events: [examples.events.picture, examples.events.note, examples.events.position, examples.events.mass]
      ,
        title: "cURL with deletions"
        params: """
                ```bash
                curl -i "https://${token}@${username}.pryv.me/events?includeDeletions=true&modifiedSince=#{timestamp.now('-24h')}""
                ```
                """
        result:
          events: [examples.events.mass]
          eventDeletions: [examples.itemDeletions[0], examples.itemDeletions[1], examples.itemDeletions[2]]
      ]

    ,

      id: "events.getOne"
      type: "method"
      title: "Get one event"
      http: "GET /events/{id}"
      description: """
                   Fetches a specific event. This request is mostly used to fetch an event's version history, allowing to review all the modifications to an event's data.

                   **A deleted event** (a deletion record, no streams kept) is answered `{ id, deleted }` (with `includeHistory`, `{ id, modified }` and its history) to an access that reads the whole store: the personal access, or an access reading `*`. From open-pryv.io 2.0.0-rc.100 (**behaviour change**) any other access gets `404 unknown-resource` for it, as [get events](#get-events) leaves deletion records out of `includeDeletions` for such an access; before, any token of the account got the record. An event the access cannot read is still answered `403 forbidden` (event ids are random, so this tells nothing).

                   **Ids a caller can compute** (from open-pryv.io 2.0.0-rc.115, **behaviour change**): a relationship record of [cross-account messaging](/guides/cross-account-messaging/#who-accepted-the-relationship-record) (`consent/relationship-cmc`, id `cmcrl_` + a digest of the scope stream and the counterparty) is answered `404 unknown-resource`, exactly as an id that holds nothing, to an access that cannot read it, here and on every call that names an event by id ([update](##{_getDocId("events", "events.update")}), [delete](##{_getDocId("events", "events.delete")}), the attachment calls, the HF series calls); before, `403 forbidden` told whether the account had that relationship. Its deletion record goes only to the personal access. An access that reads the record gets the same answers as before.
                   """
      params:
        properties: [
          key: "includeHistory"
          type: "boolean"
          optional: true
          description: """
                       If `true`, the event's history will be added to the response. Default: false (don't include the history).
                       """
        ]
      result:
        http: "200 OK"
        properties: [
          key: "event"
          type: "[event](##{dataStructure.getDocId("event")})"
          description: """
                       The event.
                       """
        ,
          key: "history"
          type: "array of [events](##{dataStructure.getDocId("event")})"
          optional: true
          description: """
                       If requested by `includeHistory`, the history of the event as an array of events, ordered by modification time.
                       """
        ]
      examples: [
        title: "Fetching an event's version history"
        params: {"includeHistory": true}
        result:
          event: examples.events.noteWithHistory
          history: [
            examples.events.noteHistory1,
            examples.events.noteHistory2
          ]
      ]
      errors: [
        key: "unknown-resource"
        http: "404"
        description: """
                     No event with this id, or (from open-pryv.io 2.0.0-rc.100) a deleted event and an access that does not read the whole store. From open-pryv.io 2.0.0-rc.115, also a CMC relationship record (`cmcrl_…`) the access cannot read, and its deletion record to any access but the personal one.
                     """
      ,
        key: "forbidden"
        http: "403"
        description: """
                     The event exists and the access cannot read it (an event with a random id; a CMC relationship record is answered `404`, see above).
                     """
      ]

    ,

      id: "events.create"
      type: "method"
      title: "Create event"
      http: "POST /events"
      description: """
                   Records a new event, in addition to JSON, this request accepts standard multipart/form-data content to support the creation of event with attached files in a single request. When sending a multipart request, one content part must hold the JSON for the new event and all other content parts must be the attached files.
                   """
      params:
        description: """
                     The new event's data: see [Event](##{dataStructure.getDocId("event")}).
                     """
      result:
        http: "201 Created"
        properties: [
          key: "event"
          type: "[event](##{dataStructure.getDocId("event")})"
          description: """
                       The created event.
                       """
        ]
      errors: [
        key: "invalid-operation"
        http: "400"
        description: """
                     The referenced stream is in the trash, and we prevent the recording of new events into trashed streams. Also answered for an event in an [account stream](/customer-resources/system-streams/) that breaks its rules: the event names more than one account stream, or another stream next to it; the account field is not editable; the account field is the email (change it with [update account information](##{_getDocId("account", "account.update")})). From 2.0.0-rc.100, also for more files than one event may carry (`data.maxAttachments`, 100 by default). Also for an event in a stream of [account delegation](/guides/account-delegation/) (`:_delegation:…`, the `:local:` form included) or of a `delegation/…` type, whatever the token (`data.id: 'delegation-reserved-stream'`), and for a `consent/request-cmc` or `consent/scope-update-cmc` event written with a token obtained through account delegation (`data.id: 'delegation-grant-requires-owner'`). From open-pryv.io 2.0.0-rc.115, also for a `consent/accept-cmc` whose `content.accessName` has one of the shapes [cross-account messaging](/guides/cross-account-messaging/#reserved-access-names) reserves (`data.id: 'cmc-reserved-access-name'`), whatever the token; nothing is stored.
                     """
      ,
        key: "unknown-referenced-resource"
        http: "400"
        description: """
                     A stream of `streamIds` does not exist. From open-pryv.io 2.0.0-rc.115 (**behaviour change**), also a [cross-account messaging](/guides/cross-account-messaging/#what-an-access-that-cannot-read-sees) channel stream of a relationship (`<scope>:chats:<counterparty-slug>`, `<scope>:collectors:<counterparty-slug>` and their `chats` / `collectors` parents) the access can neither list nor create events in, as an absent one; before, `403 forbidden`.
                     """
      ,
        key: "invalid-event-type"
        http: "400"
        description: """
                     The type starts with `series:` but is not a known High-Frequency series type (`data.type`): free types cannot use that prefix.
                     """
      ,
        key: "invalid-parameters-format"
        http: "400"
        description: """
                     Among other format errors, from 2.0.0-rc.100: a field is over its [size limit](/customer-resources/rate-limiting/#stored-sizes-and-account-quotas). `data.field` names it (`content`, `clientData`, `description`) and `data.maxBytes` gives the limit.
                     """
      ,
        key: "quota-exceeded"
        http: "403"
        description: """
                     From 2.0.0-rc.100: the account reached its quota of events, or its quota of attached bytes when the request carries files (`data: { quota, limit }`). What ends a relationship passes, see [Account quotas](/customer-resources/rate-limiting/#account-quotas).
                     """
      ]
      examples: [
        title: "Capturing a simple number value"
        params: _.pick(examples.events.mass, "streamIds", "type", "content")
        result:
          event: examples.events.mass
      ,
        title: "cURL with attachment"
        content: """
                 ```bash
                 curl -i -F 'event={"streamIds":["#{examples.events.picture.streamId}"],"type":"#{examples.events.picture.type}"}'  -F "file=@#{examples.events.picture.attachments[0].fileName}" "https://${token}@${username}.pryv.me/events"
                 ```
                 """
        result:
          event: examples.events.picture
      ]

    ,

      id: "events.update"
      type: "method"
      title: "Update event"
      http: "PUT /events/{id}"
      description: """
                   Modifies the event.

                   From open-pryv.io 2.0.0-rc.106, a [scope](#scoped-subscriptions-websockets) the updated event leaves (other streams, type, content or `clientData`) is told of the update, as well as a scope it enters or still matches; before, only the scopes matching the event after the update were told.
                   """
      params:
        properties: [
          key: "id"
          type: "[identifier](##{dataStructure.getDocId("identifier")})"
          http:
            text: "set in request path"
          description: """
                       The id of the event.
                       """
        ,
          key: "update"
          type: "object"
          http:
            text: "request body"
          description: """
                       New values for the event's fields: see [event](##{dataStructure.getDocId("event")}). All fields are optional, and only modified values must be included.
                       """
        ]
      result:
        http: "200 OK"
        properties: [
          key: "event"
          type: "[event](##{dataStructure.getDocId("event")})"
          description: """
                       The updated event.
                       """
        ]
      errors: [
        key: "invalid-operation"
        http: "400"
        description: """
                     The update turns a normal event into a High-Frequency series event or the reverse, or breaks the rules of an [account stream](/customer-resources/system-streams/): the event would be in more than one account stream, or in another stream next to it; it would move from one account stream to another; the account field is not editable; the account field is the email (change it with [update account information](##{_getDocId("account", "account.update")})). An event in a stream of [account delegation](/guides/account-delegation/) is refused (`data.id: 'delegation-managed-resource'`). From 2.0.0-rc.102, also when the update would move the event into such a stream (`:_delegation:…`, the `:local:` form included) or give it a `delegation/…` type, whatever the token, the account's personal token included (`data.id: 'delegation-reserved-stream'`, as on [create event](##{_getDocId("events", "events.create")})); and, with a token obtained through account delegation, when it would give an event the type `consent/request-cmc` or `consent/scope-update-cmc`, or change such an event the account's owner wrote (`data.id: 'delegation-grant-requires-owner'`).
                     """
      ,
        key: "unknown-referenced-resource"
        http: "400"
        description: """
                     A stream of the new `streamIds` does not exist. From open-pryv.io 2.0.0-rc.115, also a cross-account messaging channel stream the access can neither list nor create events in, as for [create event](##{_getDocId("events", "events.create")}); before, `403 forbidden`.
                     """
      ,
        key: "unknown-resource"
        http: "404"
        description: """
                     No event with this id. From open-pryv.io 2.0.0-rc.115, also a CMC relationship record (`cmcrl_…`) the access cannot read, as for [get one event](##{_getDocId("events", "events.getOne")}) (before, `403 forbidden`).
                     """
      ,
        key: "invalid-event-type"
        http: "400"
        description: """
                     The new type starts with `series:` but is not a known High-Frequency series type (`data.type`): free types cannot use that prefix.
                     """
      ,
        key: "invalid-parameters-format"
        http: "400"
        description: """
                     Among other format errors, from 2.0.0-rc.100: a field is over its [size limit](/customer-resources/rate-limiting/#stored-sizes-and-account-quotas). `data.field` names it (`content`, `clientData`, `description`) and `data.maxBytes` gives the limit. Judged on what would be stored (the merged `clientData`), and refused only when the update makes the field larger: an event already over the limit stays updatable.
                     """
      ,
        key: "quota-exceeded"
        http: "403"
        description: """
                     From 2.0.0-rc.100: the update attaches files past the quota of attached bytes; or, while the account is above its quota of events, it turns an event that ends a relationship into another one (another type, other streams, another content, a larger size). `data: { quota, limit }`.
                     """
      ]
      examples: [
        title: "Changing streams"
        params:
          id: "ckbs54rfh0014ik0sabqobcsb"
          update:
            streamIds: ["position"]
        result:
          event: _.defaults({ id: "ckbs54rfh0014ik0sabqobcsb", streamIds: ["position"], streamId: "position", modified: timestamp.now(), modifiedBy: examples.accesses.app.id }, examples.events.position)
      ]

    ,

      id: "events.addAttachment"
      type: "method"
      title: "Add attachment(s)"
      httpOnly: true
      http: "POST /events/{id}"
      description: """
                   Adds one or more file attachments to the event. This request expects standard multipart/form-data content, with all content parts being the attached files.
                   """
      result:
        http: "200 OK"
        properties: [
          key: "event"
          type: "[event](##{dataStructure.getDocId("event")})"
          description: """
                       The updated event.
                       """
        ]
      errors: [
        key: "invalid-operation"
        http: "400"
        description: """
                     From 2.0.0-rc.100: the event would carry more files than one event may (`data.maxAttachments`, 100 by default, `limits.events.maxAttachments`).
                     """
      ,
        key: "quota-exceeded"
        http: "403"
        description: """
                     From 2.0.0-rc.100: the account reached its quota of attached bytes (`data: { quota: 'attachmentBytes', limit }`).
                     """
      ]
      examples: [
        title: "cURL"
        content: """
                 ```bash
                 curl -i -F "file=@travel-expense.jpg" "https://${token}@${username}.pryv.me/events/#{examples.events.activityAttachment.id}""
                 ```
                 """
        result:
          event: examples.events.activityAttachment
      ]

    ,

      id: "events.getAttachment"
      type: "method"
      title: "Get attachment"
      httpOnly: true
      http: "GET /events/{id}/{fileId}[/{fileName}]"
      description: """
                   Gets the attached file. Accepts an arbitrary filename path suffix (ignored) for easier link readability.
                   For this function using the `auth` query parameter is not accepted. You can either use the [access token](##{dataStructure.getDocId("access")}) in the `Authorization` header or provide the `readToken` as query parameter.
                   """
      params:
        properties: [
          key: "readToken"
          type: "string"
          http:
            text: "set in request path"
          description: """
                       Required if not using the `Authorization` HTTP header. The file read token to authentify the request. See [`event.attachments[].readToken`](##{dataStructure.getDocId("event")}) for more info.
                       """
        ]
      result:
        http: "200 OK"
        description: """
                     The file's content, with a **Digest** header with SHA-256 hash of the file, encoded in base64, `SHA-256=....` to check file integrity see [RFC3230](https://www.ietf.org/rfc/rfc3230.txt) and [RFC5843](https://datatracker.ietf.org/doc/html/rfc5843)

                     An attachment deleted while it is downloaded (PostgreSQL file storage, `storages.file.engine: postgresql`) fails the download from open-pryv.io 2.0.0-rc.103: `404 unknown-resource` when no byte was sent yet, otherwise a response cut before its `Content-Length`. Before, the server could end the response as if the file were complete. Check the `Digest` header against what you received.

                     The file is always sent with `Content-Disposition: attachment`. Since open-pryv.io 2.0.0-rc.34, a file whose content type a browser executes or renders as a document (HTML, XHTML, SVG, XML, XSL, any `+xml` type, `multipart/x-mixed-replace`, JavaScript) is also sent with `Content-Security-Policy: sandbox; default-src 'none'`: opened on the API's origin, it cannot run scripts, load resources or call the API with the viewer's session. To display such a file, fetch its content and render it in your app's own sandbox. An SVG used as an `<img src>` is not affected.

                     From 2.0.0-rc.110, an attachment of an event in the internal streams of cross-account messaging or account delegation (`:_cmc:_internal…`, `:_delegation:_internal…`) answers `404 unknown-resource`, as for a missing event, to every access, the personal one included (an app or shared access got `403` before).
                     """
    ,

      id: "events.getPreview"
      type: "method"
      title: "Get event preview"
      httpOnly: true
      http: "GET /previews/events/{id}[.jpg|.jpeg]"
      description: """
                   Gets a JPEG preview of a `picture/attached` event's image, resized from its first attachment. Previews are generated on first request and cached until the event is modified. Authenticate with the [access token](##{dataStructure.getDocId("access")}) in the `Authorization` header or the `auth` query parameter; the access needs read permission on one of the event's streams.

                   Previews are served by the core's previews worker (on by default). Since open-pryv.io 2.0.0-rc.36 this URL is answered on the API's public port, like every other API call; before, it was reachable only through a reverse proxy routing it to the worker.

                   From 2.0.0-rc.110, the preview of an event in the internal streams of cross-account messaging or account delegation (`:_cmc:_internal…`, `:_delegation:_internal…`) answers `404 unknown-resource`, as for a missing event, to every access, the personal one included.
                   """
      params:
        properties: [
          key: "id"
          type: "[identifier](##{dataStructure.getDocId("identifier")})"
          http:
            text: "set in request path"
          description: """
                       The id of the event. An optional `.jpg` or `.jpeg` suffix is accepted.
                       """
        ,
          key: "w"
          type: "number"
          optional: true
          description: """
                       The desired width in pixels (alias: `width`). Rounded up to 256, 512, 768 or 1024 (the maximum); a value equal to one of these sizes is used as is (from open-pryv.io 2.0.0-rc.102; before, `w=256` gave the 512 preview). The height follows the image's aspect ratio.
                       """
        ,
          key: "h"
          type: "number"
          optional: true
          description: """
                       The desired height in pixels (alias: `height`), rounded the same way. When both are set, the preview fits within them. When neither is set, the preview is 256 × 256.
                       """
        ]
      result: [
        title: "Preview"
        http: "200 OK"
        description: """
                     The preview image, `Content-Type: image/jpeg`.
                     """
      ,
        title: "No preview"
        http: "204 No Content"
        description: """
                     The event is not of type `picture/attached`.
                     """
      ]
    ,

      id: "events.deleteAttachment"
      type: "method"
      title: "Delete attachment"
      http: "DELETE /events/{id}/{fileId}"
      description: """
                   Irreversibly deletes the attached file.
                   """
      params:
        properties: [
          key: "id"
          type: "[identifier](##{dataStructure.getDocId("identifier")})"
          http:
            text: "set in request path"
          description: """
                       The id of the event.
                       """
        ,
          key: "fileId"
          type: "[identifier](##{dataStructure.getDocId("identifier")})"
          http:
            text: "set in request path"
          description: """
                       The id of the attached file.
                       """
        ]
      result:
        http: "200 OK"
        properties: [
          key: "event"
          type: "[event](##{dataStructure.getDocId("event")})"
          description: """
                       The updated event.
                       """
        ]
      examples: [
        params:
          id: examples.events.activityAttachment.id
          fileId: examples.events.activityAttachment.attachments[0].id
        result:
          event: _.omit(examples.events.activityAttachment, "attachments")
      ]
    ,

      id: "events.delete"
      type: "method"
      title: "Delete event"
      http: "DELETE /events/{id}"
      description: """
                   Trashes or deletes the specified event, depending on its current state:

                   - If the event is not already in the trash, it will be moved to the trash (i.e. flagged as `trashed`)
                   - If the event is already in the trash, it will be irreversibly deleted (including all its attached files, if any).
                   """
      params:
        properties: [
          key: "id"
          type: "[identifier](##{dataStructure.getDocId("identifier")})"
          http:
            text: "set in request path"
          description: """
                       The id of the event.
                       """
        ]
      result: [
        title: "Result: trashed"
        http: "200 OK"
        properties: [
          key: "event"
          type: "[event](##{dataStructure.getDocId("event")})"
          description: """
                       The trashed event.
                       """
        ]
      ,
        title: "Result: deleted"
        http: "200 OK"
        properties: [
          key: "eventDeletion"
          type: "[item deletion](##{dataStructure.getDocId("item-deletion")})"
          description: """
                       The event deletion record.
                       """
        ]
      ]
      errors: [
        key: "unknown-resource"
        http: "404"
        description: """
                     No event with this id. From open-pryv.io 2.0.0-rc.115, also a CMC relationship record (`cmcrl_…`) the access cannot read, as for [get one event](##{_getDocId("events", "events.getOne")}) (before, `403 forbidden`).
                     """
      ]
      examples: [
        title: "Trashing"
        params:
          id: examples.events.note.id
        result:
          event: _.defaults({ trashed: true, modified: timestamp.now(), modifiedBy: examples.accesses.app.id }, examples.events.note)
      ,
        title: "Deleting"
        params:
          id: examples.events.note.id
        result: {eventDeletion:{id:examples.events.note.id}}
      ]
    ]
  ,

  id: "hfs"
  title: "HF events"
  description: """
                Methods to manipulate high-frequency data through HF events and [HF series](##{dataStructure.getDocId("high-frequency-series")}).

                From 2.0.0-rc.110, reading or adding the series data points of an event in the internal streams of cross-account messaging or account delegation (`:_cmc:_internal…`, `:_delegation:_internal…`) answers `404 unknown-resource`, as for a missing event, to every access, the personal one included.
               """
  sections: [
      id: "hfs.create"
      type: "method"
      title: "Create HF event"
      http: "POST /events"
      description: """
                   Creates a new event that will be holding [HF series](##{dataStructure.getDocId("high-frequency-series")}).
                   """
      params:
        description: """
                     The new event's data: see [Event](##{dataStructure.getDocId("event")}).

                     The content of HF events is read-only, so you should not provide any content.
                     However, the event type should correspond to the type of the data points in the series, prefixed with `series:`.
                     For example, to store HF series of `mass/kg` data points, the type of the holder event should be `series:mass/kg`.
                     """
      result:
        http: "201 Created"
        properties: [
          key: "event"
          type: "[event](##{dataStructure.getDocId("event")})"
          description: """
                       The created event.
                       """
        ]
      errors: [
        key: "invalid-operation"
        http: "400"
        description: """
                     The referenced stream is in the trash, and we prevent the recording of new events into trashed streams.
                     """
      ,
        key: "invalid-parameters-format"
        http: "400"
        description: """
                     The event content's format is invalid. Events of type High-frequency have a read-only content.
                     """
      ]
      examples: [
        title: "Creating a new HF event that will hold HF series"
        params: _.pick(examples.events.series.holderEvent, "streamIds", "type")
        result:
          event: examples.events.series.holderEvent

      ]

    ,
      id: "hfs.get"
      type: "method"
      httpOnly: true
      title: "Get HF series data points"
      http: "GET /events/{id}/series"
      description: """
                   Retrieves HF series data points from a HF event.
                   Returns data in order of ascending deltaTime between "fromTime" and "toTime".
                   Data is returned as input, no sampling or aggregation is performed.
                   """
      params:
        properties: [
          key: "fromDeltaTime"
          type: "[timestamp](##{dataStructure.getDocId("timestamp")})"
          optional: true
          description: """
                       Only returns data points later than this deltaTime. If no value is given the query will return data starting at the earliest deltaTime in the series.
                       """
        ,
          key: "toDeltaTime"
          type: "[timestamp](##{dataStructure.getDocId("timestamp")})"
          optional: true
          description: """
                       Only returns data points earlier than this deltaTime. If no value is given the server will return only data that is in the past. From open-pryv.io 2.0.0-rc.101 `0` returns no point (the bound is exclusive and a deltaTime is never negative); before, it was read as no bound and every point was returned. `fromDeltaTime=0` still matches every point.
                       """
        ]
      result:
        http: "200 OK"
        description: """
              The [HF series data points](##{dataStructure.getDocId("high-frequency-series")}).
              """
      examples: [
        title: "Retrieving HF series data points from a HF event"
        params: {}
        result:
          examples.events.series.position
      ]

    ,

      id: "hfs.add"
      type: "method"
      httpOnly: true
      title: "Add HF series data points"
      http: "POST /events/{id}/series"
      description: """
                   Adds new HF series data points to a HF event.

                   The HF series data will only store one set of values for any given deltaTime. This means you can update existing data points by 'adding' new data with the original deltaTime.
                   """
      params:
        description: """
                     The new HF series data point(s), see [HF series](##{dataStructure.getDocId("high-frequency-series")}).
                     """
      result:
        http: "200 OK"
        properties: [
          key: "status"
          type: "string"
          description: """
                       The string "ok".
                       """
        ]
      errors: [
        key: "invalid-operation"
        http: "400"
        description: """
                     The event is not a HF event.
                     """
      ,
        key: "invalid-operation"
        http: "400"
        description: """
                     The referenced HF event is in the trash, and we prevent the recording of new data points into trashed events.
                     """
      ]
      examples: [
        title: "Adding new HF series data points to a HF event"
        params: examples.events.series.position
        result:
          status: "ok"
      ]

    ,

      id: "hfs.addBatch"
      type: "method"
      httpOnly: true
      title: "Add HF series batch"
      http: "POST /series/batch"
      description: """
                    Adds data to multiple HF series (stored in multiple HF events) in a single atomic operation. This is the fastest way to append data to Pryv; it allows transferring many data points in a single request.

                    For this operation to be successful, all of the following conditions must be fulfilled:

                      - The access token needs write permissions to all series identified by "eventId".
                      - All events referred to must be HF events (type starts with the string "series:").
                      - Fields identified in each individual message must match those specified by the type of the HF event; there must be no duplicates.
                      - All the values in every data point must conform to the type specification.

                    If any part of the batch message is invalid, the entire batch is aborted and the returned result body identifies the error.

                    As with [add HF series data points](##{_getDocId("hfs", "hfs.add")}), a series stores one set of values per deltaTime: when two entries of a batch for the same event hold a point at the same deltaTime, the last one is kept. From open-pryv.io 2.0.0-rc.103 this holds on the PostgreSQL series engine too, which refused such a batch with `500 unexpected-error` before.
                   """
      params:
        properties: [
          key: "format"
          type: "string"
          description: """
                       The format string "seriesBatch".
                       """
        ,
          key: "data"
          type: "array"
          description: """
                       Array of batch entries. Each batch entry is defined as follows:
                       """
          properties: [
            key: "eventId"
            type: "string"
            description: """
                        The id of the HF event.
                        """
          ,
            key: "data"
            type: "object"
            description: """
                        HF series data to add to the HF event.
                        """
          ]
        ]
      result:
        http: "201 Created"
        properties: [
          key: "status"
          type: "string"
          description: """
                       The string "ok".
                       """
        ]
      errors: [
        key: "invalid-request-structure"
        http: "400"
        description: """
                     The request was malformed and could not be executed. The entire operation was aborted.
                     """
      ]
      examples: [
        title: "Adding a batch of HF series data to multiple HF events"
        params: examples.events.series.batch
        result:
          status: "ok"
      ]

    ,

      id: "hfs.update"
      type: "method"
      title: "Update HF event"
      http: "PUT /events/{id}"
      description: """
                    Similar to the standard [Update event](##{_getDocId("events", "events.update")}) method.

                    You may update all non read-only fields, except `content` which is read-only for HF events.
                   """
      errors: [
        key: "invalid-parameters-format"
        http: "400"
        description: """
                     The event content's format is invalid. Events of type High-frequency have a read-only content.
                     """
      ]

    ,

      id: "hfs.delete"
      type: "method"
      title: "Delete HF event"
      http: "DELETE /events/{id}"
      description: """
                   Similar to the standard [Delete event](##{_getDocId("events", "events.delete")}) method.
                   """
  ]

  ,

    id: "streams"
    title: "Streams"
    description: """
                 Methods to retrieve and manipulate [streams](##{dataStructure.getDocId("stream")}).
                 """
    sections: [
      id: "streams.get"
      type: "method"
      title: "Get streams"
      http: "GET /streams"
      description: """
                   Gets the accessible streams hierarchy.
                   """
      params:
        properties: [
          key: "parentId"
          type: "[identifier](##{dataStructure.getDocId("identifier")})"
          optional: true
          description: """
                       The id of the parent stream from which to retrieve streams. Default: `null` (returns all accessible streams from the root level). The root level does not list the [managed store](/customer-resources/managed-storage/): ask for its tree with `parentId: ':_managed:'`. From 2.0.0-rc.110, a `parentId` inside the internal streams of cross-account messaging or account delegation (`:_cmc:_internal…`, `:_delegation:_internal…`) answers `unknown-referenced-resource`, whether the stream exists or not: these streams are never listed, to any access. From 2.0.0-rc.110, the emails container (`:_emails:`) as `parentId` answers `403 forbidden` to every access but the personal one, whatever its permissions, and the root listing no longer shows it to them; a shared-secrets substream spelled with the local-store prefix (`:local::_shared-secrets:<id>`) answers as its plain spelling (`403 forbidden` for another access's substream; the listing of the access's own, also before its first shared secret).
                       """
        ,
          key: "state"
          type: "`default`|`all`"
          optional: true
          description: """
                       By default, only items that are not in the trash are returned; `all` return all items regardless of their state.
                       """
        ,
          key: "includeDeletionsSince"
          type: "[timestamp](##{dataStructure.getDocId("timestamp")})"
          optional: true
          description: """
                       Whether to include stream deletions since that time for sync purposes. From 2.0.0-rc.110, the deletion records of the internal streams of cross-account messaging and account delegation are not listed, to any access.
                       """
        ]
      result:
        http: "200 OK"
        properties: [
          key: "streams"
          type: "array of [streams](##{dataStructure.getDocId("stream")})"
          description: """
                       The tree of the accessible streams, sorted by name.
                       """
        ,
          key: "streamDeletions"
          type: "array of [item deletions](##{dataStructure.getDocId("item-deletion")})"
          optional: true
          description: """
                       If requested by `includeDeletionsSince`, the stream deletions since then, ordered by deletion time.
                       """
        ]
      examples: [
        title: "Retrieving streams for work activities"
        params:
          parentId: examples.streams.activities[1].id
        result:
          streams: examples.streams.activities[1].children
      ]

    ,

      id: "streams.create"
      type: "method"
      title: "Create stream"
      http: "POST /streams"
      description: """
                   Creates a new stream.

                   From 2.0.0-rc.110, no access, the personal one included, creates a stream under the internal streams of cross-account messaging or account delegation (`:_cmc:_internal…`, `:_delegation:_internal…`), whether account delegation is turned on or off. Where the plugin's own refusal applies it is unchanged (`cmc-reserved-stream`, and `delegation-reserved-stream` while account delegation is turned on); otherwise the call answers `unknown-referenced-resource`, as for a missing parent. Creating a stream with one of their ids under another parent answers `invalid-item-id`.
                   """
      params:
        description: """
                     The new stream's data: see [stream](##{dataStructure.getDocId("stream")}).
                     """
      result:
        http: "201 Created"
        properties: [
          key: "stream"
          type: "[stream](##{dataStructure.getDocId("stream")})"
          description: """
                       The created stream.
                       """
        ]
      errors: [
        key: "item-already-exists"
        http: "409"
        description: """
                     A similar stream already exists. The error's `data` contains the conflicting properties.
                     """
      ,
        key: "invalid-item-id"
        http: "400"
        description: """
                     The specified id is invalid: a reserved word such as `null` or `..`, or (since 2.0.0-rc.85) a path-style id (`:_cmc:…`, kept as given) holding whitespace or a control character.
                     """
      ,
        key: "invalid-parameters-format"
        http: "400"
        description: """
                     Among other format errors, from 2.0.0-rc.100: `clientData` is over its [size limit](/customer-resources/rate-limiting/#stored-sizes-and-account-quotas) (64 KiB by default). `data: { field: 'clientData', maxBytes }`.
                     """
      ]
      examples: [
        title: "Create sub-stream 'white-cells' of 'blood'"
        params: _.pick(examples.streams.healthSubstreams[0], "id", "name", "parentId")
        result:
          stream: examples.streams.healthSubstreams[0]
      ]

    ,

      id: "streams.update"
      type: "method"
      title: "Update stream"
      http: "PUT /streams/{id}"
      description: """
                   Modifies the stream.

                   Moving a stream (a new `parentId`) by an access other than a personal one needs a `manage` permission on the stream, on every stream below it (trashed ones included), and on the new parent stream (or on `*` to move it to the root); otherwise the call answers `403 forbidden` and nothing moves. The new parent cannot be the stream itself or one of its descendants (`400 invalid-operation`).

                   From 2.0.0-rc.110, no access, the personal one included, renames or moves a stream of the internal streams of cross-account messaging or account delegation (`:_cmc:_internal…`, `:_delegation:_internal…`), whether account delegation is turned on or off. Where the plugin's own refusal applies it is unchanged (`cmc-reserved-stream`, and `delegation-reserved-stream` while account delegation is turned on); otherwise the call answers `unknown-resource`, as for a missing stream. Moving a stream into them answers `unknown-referenced-resource`, as for a missing parent, and the namespace root holding them cannot be moved (`403 forbidden`).
                   """
      params:
        properties: [
          key: "id"
          type: "[identifier](##{dataStructure.getDocId("identifier")})"
          http:
            text: "set in request path"
          description: """
                       The id of the stream.
                       """
        ,
          key: "update"
          type: "object"
          http:
            text: "request body"
          description: """
                       New values for the stream's fields: see [stream](##{dataStructure.getDocId("stream")}). All fields are optional, and only modified values must be included.
                       """
        ]
      result:
        http: "200 OK"
        properties: [
          key: "stream"
          type: "[stream](##{dataStructure.getDocId("stream")})"
          description: """
                       The updated stream (without child streams).
                       """
        ]
      errors: [
        key: "item-already-exists"
        http: "409"
        description: """
                     A similar stream already exists. The error's `data` contains the conflicting properties.
                     """
      ,
        key: "invalid-parameters-format"
        http: "400"
        description: """
                     Among other format errors, from 2.0.0-rc.100: `clientData` is over its [size limit](/customer-resources/rate-limiting/#stored-sizes-and-account-quotas) (64 KiB by default) once merged, and larger than what is stored. `data: { field: 'clientData', maxBytes }`.
                     """
      ,
        key: "unknown-resource"
        http: "404"
        description: """
                     No stream with this id. From open-pryv.io 2.0.0-rc.115 (**behaviour change**), also a [cross-account messaging](/guides/cross-account-messaging/#what-an-access-that-cannot-read-sees) channel stream of a relationship (`<scope>:chats:<counterparty-slug>`, `<scope>:collectors:<counterparty-slug>` and their parents) the access does not list, as an absent one; before, `403 forbidden`.
                     """
      ]
      examples: [
        title: "Renaming a stream"
        params:
          id: examples.streams.activities[0].id
          update:
            name: "Slothing"
        result:
          stream: _.defaults({ name: "Slothing", modified: timestamp.now(), modifiedBy: examples.accesses.app.id }, _.omit(examples.streams.activities[0], "children"))
      ]

    ,

      id: "streams.delete"
      type: "method"
      title: "Delete stream"
      http: "DELETE /streams/{id}"
      description: """
                   Trashes or deletes the specified stream, depending on its current state:

                   - If the stream is not already in the trash, it will be moved to the trash (i.e. flagged as `trashed`)
                   - If the stream is already in the trash, it will be irreversibly deleted with its descendants (if any). If events exist that refer to the deleted item(s), you must indicate how to handle them with the parameter `mergeEventsWithParent`.

                   Since the deletion removes the whole subtree, an access other than a personal one needs a `manage` permission on every stream of the subtree (the stream and all its descendants), not only on the stream itself; with `mergeEventsWithParent=true` it also needs the right to create events on the parent stream, which receives them (`create-only`, `contribute` or `manage`). Otherwise the call answers `403 forbidden` and nothing is deleted.

                   From open-pryv.io 2.0.0-rc.106 the final deletion notifies the account's [scoped listeners](#scoped-subscriptions-websockets) of the events it moves to the parent stream, detaches from the deleted streams or deletes (before, it sent the coarse `eventsChanged` only); above 100 events, the rest are announced by one stream-level notification per covering scope. A deletion without merge also lowers the account's `storageUsed.attachedFiles` by the files of the deleted events, as [delete event](##{_getDocId("events", "events.delete")}) does.

                   From 2.0.0-rc.110, no access, the personal one included, trashes or deletes a stream of the internal streams of cross-account messaging or account delegation (`:_cmc:_internal…`, `:_delegation:_internal…`), whether account delegation is turned on or off. Where the plugin's own refusal applies it is unchanged (`cmc-reserved-stream-undeletable`, and `delegation-reserved-stream` while account delegation is turned on); otherwise the call answers `unknown-resource`, as for a missing stream. The namespace root holding them cannot be trashed nor deleted (`403 forbidden`).
                   """
      params:
        properties: [
          key: "id"
          type: "[identifier](##{dataStructure.getDocId("identifier")})"
          http:
            text: "set in request path"
          description: """
                       The id of the stream.
                       """
        ,
          key: "mergeEventsWithParent"
          type: "boolean"
          description: """
                       Required if actually deleting the item and if it (or any of its descendants) has linked events, ignored otherwise. If `true`, the linked events will be assigned to the parent of the deleted item; if `false`, the linked events will be deleted.
                       """
        ]
      result: [
        title: "Result: trashed"
        http: "200 OK"
        properties: [
          key: "stream"
          type: "[stream](##{dataStructure.getDocId("stream")})"
          description: """
                       The trashed stream.
                       """
        ]
      ,
        title: "Result: deleted"
        http: "200 OK"
        properties: [
          key: "streamDeletion"
          type: "[item deletion](##{dataStructure.getDocId("item-deletion")})"
          description: """
                       The stream deletion record.
                       """
        ]
      ]
      examples: [
        title: "Trashing"
        params:
          id: examples.streams.health[0].children[2].id
        result:
          stream: _.defaults({ trashed: true, modified: timestamp.now(), modifiedBy: examples.accesses.app.id }, examples.streams.health[0].children[2])
      ,
        title: "Deleting"
        params:
          id: examples.streams.health[0].children[2].id
        result: {streamDeletion:{id:examples.streams.health[0].children[2].id}}
      ]
    ]

  ,

    id: "accesses"
    title: "Accesses"
    description: """
                 Methods to retrieve and manipulate [accesses](##{dataStructure.getDocId("access")}), e.g. for sharing.
                 Any app token can manage shared accesses it created. Full access management is available to personal tokens.
                 """
    sections: [
      id: "accesses.get"
      type: "method"
      title: "Get accesses"
      v2Tag: true
      http: "GET /accesses"
      description: """
                   Gets accesses that were created by your access token, unless you're using a personal token then it returns all accesses.
                   Only returns accesses that are active when making the request. To include accesses that have expired or were deleted, use
                   the `includeExpired` or `includeDeletions` parameters respectively.

                   The platform accesses of the [managed store](/customer-resources/managed-storage/) are never listed to another access, the personal one included (see `clientData` in the [access](##{dataStructure.getDocId("access")}) structure).

                   A delegated personal access ([account delegation](/guides/account-delegation/#credentials-of-the-accounts-other-accesses)) also lists all accesses, but receives `token` and `apiEndpoint` only for itself and for the accesses it created; the other accesses are returned without them.

                   From open-pryv.io 2.0.0-rc.98, the accesses the platform keeps for a delegation (the control and notify channels, a pending invite's capability, a delegate's token; `clientData.delegation` identifies them) are returned without `token` and `apiEndpoint` to every caller except the access itself, the account's own sign-in included. Accesses a delegate granted (apps, shares, consents) are unchanged.

                   In v2 the returned `id`, `createdBy`, and `modifiedBy` fields use the composite reference format `<base>:<serial>` for accesses that have been updated at least once. Never-updated accesses still serialise as bare cuid (`<base>`) for full backwards-compatibility. Parse with `pryv.utils.parseAccessRef(ref)` if you need to extract the version.

                   Called with a personal access (the account owner's, or a delegate's personal access), every access listed, deletion records (`includeDeletions`) included, carries `usage`: approximate lifetime call counts of that access, per method and summed by class (see `usage` in the [access](##{dataStructure.getDocId("access")}) structure). `usage` is absent when access tracking is off on the platform (`accessTracking.isActive`), and app and shared callers never receive it (an app reads its own counters with [Access info](#methods-getAccessInfo)). Available from 2.0.0-rc.84.
                   """
      params:
        properties: [
          key: "includeExpired"
          type: "boolean"
          optional: true
          description: """
            If `true`, also includes expired accesses. Defaults to `false`.
          """
        ,
          key: "includeDeletions"
          type: "boolean"
          optional: true
          description: """
            If `true`, also includes deleted accesses. Defaults to `false`.
          """
        ]
      result:
        http: "200 OK"
        properties: [
          key: "accesses"
          type: "array of [accesses](##{dataStructure.getDocId("access")})"
          description: """
                       All manageable accesses in the user's account, ordered by name.
                       """
        ,
          key: "accessDeletions"
          type: "array of deleted [accesses](##{dataStructure.getDocId("access")})"
          description: """
                       If requested by `includeDeletions`, the access deletions, ordered by deletion time.
                       """
        ]
      examples: [
        params: {}
        result:
          accesses: [examples.accesses.shared]
      ,
        title: "cURL with deletions"
        params: """
                ```bash
                curl -i "https://${token}@${username}.pryv.me/accesses?includeDeletions=true
                ```
                """
        result:
          accesses: [examples.accesses.shared]
          accessDeletions: [examples.accesses.deleted]
      ]

    ,

      id: "accesses.getOne"
      type: "method"
      title: "Get one access"
      v2Tag: true
      http: "GET /accesses/{id}"
      description: """
                   Returns the access identified by `{id}`. The id can be either:

                   - **bare** `<base>`, returns the current head row.
                   - **composite** `<base>:<serial>` matching the current head's serial, returns the current head row.
                   - **composite** `<base>:<serial>` referring to an *older* serial, returns the historical snapshot from that version, alongside a `current` hint pointing at the live head's composite id. Mirrors GitHub's `GET /repos/X/Y/commits/<sha>` behaviour for ref-by-version.
                   - any other id (unknown base, or a serial that never existed), `404 unknown-resource`.

                   Pass `?includeHistory=true` to also return the full chronological history of the access (oldest first) in a `history` array. Default `false`, the singular case covers the typical "audit this access" use case without the list-side overhead.

                   App callers can only fetch their own access (self) or shared accesses they directly manage; other access ids return `404 unknown-resource` to avoid info leakage.

                   A delegated personal access ([account delegation](/guides/account-delegation/#credentials-of-the-accounts-other-accesses)) receives `token` and `apiEndpoint` (in `access` and in `history`) only for itself and for the accesses it created. From open-pryv.io 2.0.0-rc.98, an access the platform keeps for a delegation (`clientData.delegation`: the control and notify channels, a pending invite's capability, a delegate's token) is returned without them to every caller except that access itself.

                   A non-personal access fetching its own id gets its `clientData` with the user part (the token) of every URL in it removed, as in [access info](#access-info), since 2.0.0-rc.90. From open-pryv.io 2.0.0-rc.100 the same applies to the rows of its `history` (before, they kept the credentials another account stamped in URLs there, such as a consent counterparty's endpoints), as already to an older serial.

                   Called with a personal access (the account owner's, or a delegate's personal access), the current head carries `usage`: approximate lifetime call counts of that access, per method and summed by class (see `usage` in the [access](##{dataStructure.getDocId("access")}) structure). An older version (a composite id with an earlier serial) and the `history` snapshots carry none. `usage` is absent when access tracking is off on the platform, and app and shared callers never receive it. Available from 2.0.0-rc.84.
                   """
      params:
        properties: [
          key: "id"
          type: "[identifier](##{dataStructure.getDocId("identifier")})"
          http:
            text: "set in request path"
          description: """
                       The access id to fetch. Bare cuid on never-updated accesses, composite `<base>:<serial>` once versioned.
                       """
        ,
          key: "includeHistory"
          type: "boolean"
          optional: true
          description: """
                       If `true`, include the chronological history of the access. Defaults to `false`.
                       """
        ]
      result:
        http: "200 OK"
        properties: [
          key: "access"
          type: "[access](##{dataStructure.getDocId("access")})"
          description: """
                       The requested access (current head, or historical snapshot when the id targets an older serial).
                       """
        ,
          key: "current"
          type: "string"
          optional: true
          description: """
                       Set when the request targeted an older serial, the composite id `<base>:<serial>` of the current head.
                       """
        ,
          key: "history"
          type: "array of [accesses](##{dataStructure.getDocId("access")})"
          optional: true
          description: """
                       Set when `includeHistory=true`, the chronological history of the access (oldest first). Each entry uses the composite id of the frozen version.
                       """
        ]
      errors: [
        key: "unknown-resource"
        http: "404"
        description: """
                     The access does not exist, was soft-deleted, or the caller cannot see it (app caller visibility rule).
                     """
      ]
      examples: [
        params: { id: examples.accesses.shared.id }
        result:
          access: examples.accesses.shared
      ]

    ,

      id: "accesses.create"
      type: "method"
      title: "Create access"
      v2Tag: true
      http: "POST /accesses"
      description: """
                   Creates a new access. You can only create accesses whose permissions are a subset of those granted to your own access token.

                   A created access holds no capability its creator lacks on a stream: `create-only` writes without reading. From open-pryv.io 2.0.0-rc.96 an app access holding `create-only` on a stream can create a shared access with `create-only` (or `none`) on that stream; asking `read`, `contribute` or `manage` there answers `403 forbidden`. Before, an app access could create no access at all on a stream it held at `create-only`.

                   **v2 behaviour change** (Pryv.io ≥ 2.0.0-pre.X): when an `app` access creates a `shared` access scoped under it, the new shared's `expires` (resolved from `expireAfter` if provided) cannot exceed the managing app's `expires`. Violations return `invalid-operation` with `data: { parentExpires, requestedExpires }`. A shared access created by an expiring `app` without `expireAfter` takes the app's `expires`, so it never outlives it. Personal-issued accesses are not subject to this check (personal accesses typically have no `expires`).
                   """
      params:
        description: """
                     An object with the new access's data: see [access](##{dataStructure.getDocId("access")}).
                     """
        properties: [
          key: "randomAlias"
          type: "boolean"
          optional: true
          description: """
                       When `true`, the access is issued a platform-unique, routable alias (`r-` followed by 8 characters) that replaces the username in the returned `apiEndpoint` and in the access-info response. The real username never appears for this access, so accesses handed to different parties cannot be cross-matched back to one account through what the server returns. The resolved value is returned as the access's `alias`.

                       The alias routes like the username on every topology (path-style on a DNSless core, `https://r-xxxxxxxx.<domain>/` where the core answers DNS, across cores on a multi-core platform), survives a backup and restore of the account, and stays held until the access is deleted (an expired access keeps its alias). An account holds at most `accesses.maxAliasesPerAccount` aliases (operator setting, default 1000; its access aliases plus its former usernames); past it the request is refused, see errors.

                       Limit: an alias hides the username from the app, it does not stop an app that already suspects which account it holds from confirming the guess. The token also works under the account's other names, so a call made with it under a guessed username succeeds exactly when the guess is right.
                       """
        ]
      result:
        http: "201 Created"
        properties: [
          key: "access"
          type: "[access](##{dataStructure.getDocId("access")})"
          description: """
                       The created access. When `randomAlias` was set, its `alias` holds the issued alias and `apiEndpoint` is built from the alias.
                       """
        ]
      errors: [
        key: "invalid-item-id"
        http: "400"
        description: """
                     The specified token is invalid (e.g. it's a reserved word such as `null`).
                     """
      ,
        key: "invalid-parameters-format"
        http: "400"
        description: """
                     Among other format errors: a feature permission whose `feature` is not one of the known names (see [access](##{dataStructure.getDocId("access")})). The message names the entry and the known names; `data.feature` and `data.knownFeatures` give them too. Since 2.0.0-rc.90.

                     From 2.0.0-rc.100, also for more `permissions` entries than one access may hold (`data: { field: 'permissions', maxItems }`, 1000 by default) and for a `clientData` over its size limit (`data: { field: 'clientData', maxBytes }`, 64 KiB by default): see [Stored sizes and account quotas](/customer-resources/rate-limiting/#stored-sizes-and-account-quotas).
                     """
      ,
        key: "invalid-operation"
        http: "400"
        description: """
                     With `randomAlias`: the account already holds `accesses.maxAliasesPerAccount` aliases (`data: { maxAliasesPerAccount }`). Delete the accesses the account no longer uses (an expired access keeps its alias until it is deleted), or create the access without `randomAlias`. No alias is reserved by a refused request.

                     Also answered for a permission on an [account stream](/customer-resources/system-streams/) that the access cannot hold (`data.param` names the stream id): an unknown account stream, a hidden account stream, a level other than `read` or `none` on an account field or on the account root stream.

                     Also answered, to a personal access, for a permission whose `streamId` is the name of an account field without its prefix (e.g. `email`, or `:local:email`), with a `defaultName`, when no stream with that id exists (`account-field-name-collision` message, since 2.0.0-rc.90): it would create an ordinary, empty stream instead of giving access to the field. `data.param` is the id sent and `data.accountStreamId` the field's id (e.g. `:system:email`). Nothing is created. Use the prefixed id, or create the stream first with [create stream](##{_getDocId("streams", "streams.create")}).

                     From open-pryv.io 2.0.0-rc.115, also answered with `data.id: 'cmc-reserved-access-name'` for a `name` of the shapes [cross-account messaging](/guides/cross-account-messaging/#reserved-access-names) gives a relationship's accesses (any name starting with `cmc-back-channel-`, any `cmc:<x>:<y>@<z>` or `cmc-member:<x>:<y>@<z>`), for every access, the personal one included, whether such an access exists or not. Choose another name. Before, such a name was taken, or answered `409 item-already-exists` when an access held it.
                     """
      ,
        key: "quota-exceeded"
        http: "403"
        description: """
                     From 2.0.0-rc.100: the account reached its quota of app and shared accesses (`data: { quota: 'accesses', limit }`). Expired accesses count until they are deleted. See [Account quotas](/customer-resources/rate-limiting/#account-quotas).
                     """
      ,
        key: "forbidden"
        http: "403"
        description: """
                     A permission names an internal stream of cross-account messaging (`data.id: 'cmc-protected-stream-grant'`) or of account delegation (`data.id: 'delegation-protected-stream-grant'`), whether the stream exists or not. For every access from 2.0.0-rc.110, the personal one included (app and shared accesses only, and the messaging streams only, before).
                     """
      ]
      examples: [
        params: _.pick(examples.accesses.sharedNew, "name", "permissions")
        result:
          access: examples.accesses.sharedNew
      ]

    ,

      id: "accesses.update"
      type: "method"
      title: "Update access"
      v2Tag: true
      http: "PUT /accesses/{id}"
      description: """
                   Updates the access identified by `{id}`. Each successful update mutates the head row, snapshots the prior state into history, and bumps the access's `serial`. The returned access carries the new wire-format composite id `<base>:<serial>` (or bare `<base>` when never updated).

                   **Mutable fields** (whitelist): `name`, `deviceName`, `permissions`, `expireAfter` / `expires`, `clientData`. Anything else returns `invalid-parameters-format`.

                   **Caller-vs-target matrix**:
                   - `personal` accesses are immutable (no caller can update them).
                   - A `personal` access can update any `app` or `shared` access.
                   - An `app` access can update only the `shared` accesses it directly manages.
                   - `shared` accesses cannot update anything.
                   - No self-update via this method (self-revoke stays available via `accesses.delete`).

                   **Chain rules enforced on update**:
                   - A managed `shared`'s new `permissions` must remain a subset of its managing `app`'s permissions.
                   - Narrowing an `app`'s permissions (or `expires`) is strict-rejected if any managed `shared` would now sit outside the new scope or outlive the new expiry. The error includes `data.offendingChildren: [ids]` so the caller can resolve children first and retry.
                   - A managed `shared`'s `expires` cannot exceed its managing `app`'s `expires` (parent with `expires: null` imposes no cap). A managed `shared` without expiry counts as outliving any expiry: clearing a managed `shared`'s expiry (`expires: null`) under an expiring `app` is refused (`data.requestedExpires: null`), and giving an `app` an expiry while a `shared` it manages has none is refused with `data.offendingChildren`. At authentication, a `shared` without expiry is refused once its managing `app` has expired.

                   **Expiry**: `expireAfter` (seconds, not negative) sets `expires` to the time of the update plus that many seconds; `expires: null` removes the expiry. `deviceName` applies to `app` accesses only, and an OAuth session access (named `oauth:<clientId>`) cannot be renamed.

                   **Composite-id conflict**: the `{id}` must match the current head's `serial`. A stale composite returns `409 stale-resource` with `data: { provided, currentSerial }`; refetch the access via [Get one access](##{_getDocId("accesses", "accesses.getOne")}) and retry with the current head id. Bare `<base>` is only valid on a never-updated access.

                   When the caller is a delegated personal access ([account delegation](/guides/account-delegation/#credentials-of-the-accounts-other-accesses)), the returned access carries `token` and `apiEndpoint` only if the delegated access created it.

                   On success, the server emits an `accessesChanged` socket.io event (coarse-grained) and an `accessUpdated` event with payload `{ type: 'access-updated', accessId, serial }` (fine-grained).
                   """
      params:
        properties: [
          key: "id"
          type: "[identifier](##{dataStructure.getDocId("identifier")})"
          http:
            text: "set in request path"
          description: """
                       The access id (bare or composite) to update.
                       """
        ,
          key: "update"
          type: "object"
          http:
            text: "request body"
          description: """
                       Subset of mutable fields (`name`, `deviceName`, `permissions`, `expireAfter`, `expires: null`, `clientData`). Sent as the HTTP request body, the server wraps it into `params.update`.
                       """
        ]
      result:
        http: "200 OK"
        properties: [
          key: "access"
          type: "[access](##{dataStructure.getDocId("access")})"
          description: """
                       The updated head, with new composite `id` and bumped `serial`.
                       """
        ]
      errors: [
        key: "stale-resource"
        http: "409"
        description: """
                     The provided composite `{id}` does not match the current head's serial. Refetch via `accesses.getOne` and retry. From 2.0.0-rc.100 also when another update of the access was written at the same time (a CMC scope update included): the second one is refused and nothing of it is written, where both could be written under one serial before.
                     """
      ,
        key: "invalid-parameters-format"
        http: "400"
        description: """
                     Among other format errors: `permissions` adds a feature permission whose `feature` is not one of the known names, as for [create access](##{_getDocId("accesses", "accesses.create")}). An unknown name the access already holds may stay, so permissions read from the access can be written back. From 2.0.0-rc.100, also for more `permissions` entries or a larger `clientData` (as merged) than allowed, as for create access; an access already over a limit is refused only what makes it larger.
                     """
      ,
        key: "invalid-operation"
        http: "400"
        description: """
                     Chain rule violation. `data.offendingChildren` lists shared accesses that would be orphaned by a narrowing; `data.parentExpires` / `data.requestedExpires` are set for expiry-chain rejections. Also answered for a permission on an [account stream](/customer-resources/system-streams/) that the access cannot hold, and for a permission named like an account field without its prefix (`account-field-name-collision`), as for [create access](##{_getDocId("accesses", "accesses.create")}).

                     From open-pryv.io 2.0.0-rc.115, also answered with `data.id: 'cmc-reserved-access-name'` for an update that changes the `name` to one of the shapes cross-account messaging reserves, as for create access. An update that keeps the access's stored name passes, and accesses already stored under such names are untouched.
                     """
      ,
        key: "forbidden"
        http: "403"
        description: """
                     Caller is not allowed to update the target (personal access, self-update, app-trying-to-update-a-non-managed-access, or shared caller). From open-pryv.io 2.0.0-rc.102 also when `permissions` holds a `forcedStreams` entry the access does not hold as sent (see [access](##{dataStructure.getDocId("access")})): send it back as read, or leave it out. Also when `permissions` names an internal stream of cross-account messaging (`data.id: 'cmc-protected-stream-grant'`) or of account delegation (`data.id: 'delegation-protected-stream-grant'`), as for [create access](##{_getDocId("accesses", "accesses.create")}): for every caller from 2.0.0-rc.110, the personal one included.
                     """
      ,
        key: "item-already-exists"
        http: "409"
        description: """
                     From open-pryv.io 2.0.0-rc.103: the new `name` (or `deviceName`) is that of another live access of the same type and device name, the answer [create access](##{_getDocId("accesses", "accesses.create")}) gives for the same pair. Nothing is written. Before, the update answered `500 unexpected-error` on PostgreSQL and wrote a second access with the same name on SQLite. An update that leaves `name`, `type` and `deviceName` as they are is not refused, so an access that already shares them with another one (written by an earlier release) can still be updated.
                     """
      ,
        key: "unknown-resource"
        http: "404"
        description: """
                     Access not found or soft-deleted.
                     """
      ]
      examples: [
        params:
          id: examples.accesses.shared.id
          update: { name: "Renamed shared" }
        result:
          access: examples.accesses.shared
      ]

    ,

      id: "accesses.delete"
      type: "method"
      title: "Delete access"
      v2Tag: true
      http: "DELETE /accesses/{id}"
      description: """
                   Deletes the specified access. Personal accesses can delete any access. App accesses can delete shared accesses they created. Deleting an app access deletes the shared ones it created.
                   All accesses can also perform a self-delete unless a forbidden `selfRevoke` permission has been set.

                   Deleting the data grant of a [cross-account messaging](/guides/cross-account-messaging/#revoking) consent withdraws that consent, and the requester is sent `consent/revoke-cmc` (best-effort). The person's `consent/accept-cmc` event then records the withdrawal, `content.withdrawal = { at, by: 'accesses.delete', accessId }`, shortly after this call answers. Requires open-pryv.io 2.0.0-rc.36 or later for the withdrawal record.

                   **v2 behaviour change** (Pryv.io ≥ 2.0.0-pre.X): the `{id}` is composite-aware, pass the composite `<base>:<serial>` you last observed via [Get accesses](##{_getDocId("accesses", "accesses.get")}) or [Get one access](##{_getDocId("accesses", "accesses.getOne")}). A stale composite returns `409 stale-resource` with `data: { provided, currentSerial }`; refetch and retry. Bare `<base>` is only valid on a never-updated access, except for a self-delete: from open-pryv.io 2.0.0-rc.108 an access deleting itself may name its bare base id even when it was updated in place (deleting another access by a stale id is still refused).
                   """
      params:
        properties: [
          key: "id"
          type: "[identifier](##{dataStructure.getDocId("identifier")})"
          http:
            text: "set in request path"
          description: """
                       The id of the access.
                       """
        ]
      result:
        http: "200 OK"
        properties: [
          key: "accessDeletion"
          type: "[item deletion](##{dataStructure.getDocId("item-deletion")})"
          description: """
                       The deletion record.
                       """
        ,
          key: "relatedDeletions"
          type: "array of [item deletions](##{dataStructure.getDocId("item-deletion")})"
          optional: true
          description: """
                       The deletion records of all the shared accesses that were generated from this app token when deleting it
                       """
        ]
      examples: [
        params:
          id: examples.accesses.app.id
        result:
          accessDeletion:
            id: examples.accesses.app.id
          relatedDeletions: [
            id: generateId()
          ,
            id: generateId()
          ]
      ]

    ,

      id: "accesses.checkApp"
      type: "method"
      trustedOnly: true
      title: "Check app authorization"
      http: "POST /accesses/check-app"
      description: """
                   For the app authorization process. Checks if the app requesting authorization already has access with the same permissions (and on the same device, if applicable), and returns details of the requested permissions' streams (for display) if not.

                   Called with a delegated personal access ([account delegation](/guides/account-delegation/#credentials-of-the-accounts-other-accesses)), only an app access that this delegated access created can be a `matchingAccess`; any other existing access is reported as `mismatchingAccess`, without `token` and `apiEndpoint`, so the authorization flow creates the delegate's own access.
                   """
      params:
        properties: [
          key: "requestingAppId"
          type: "string"
          description: """
                       The id of the app requesting authorization.
                       """
        ,
          key: "deviceName"
          type: "string"
          optional: true
          description: """
                       The name of the device running the app requesting authorization, if applicable.
                       """
        ,
          key: "requestedPermissions"
          type: "array of permission request objects"
          description: """
                       An array of permission request objects, which are identical to stream permission objects of [accesses](##{dataStructure.getDocId("access")}) except that each stream permission object must have a `defaultName` property specifying the name the stream should be created with later if missing. A `none` permission is the exception: it never creates a stream, so it needs no `defaultName` (one given is dropped).
                       """
        ]
      result:
        http: "200 OK"
        properties: [
          key: "checkedPermissions"
          type: "array of permission request objects"
          description: """
                       Set if no matching access already exists.
                       A updated copy of the `requestedPermissions` parameter, with the `defaultName` property of stream permissions replaced by `name` for each existing stream (set to the actual name of the item). (For missing streams the `defaultName` property is left untouched.) If streams already exist with the same name but a different `id`, `defaultName` is updated with a valid alternative proposal (in such cases the result also has an `error` property to signal the issue). A `none` permission comes back without `defaultName`, with `name` when its stream exists, and is never given an alternative proposal.
                       """
        ,
          key: "mismatchingAccess"
          type: "[access](##{dataStructure.getDocId("access")})"
          description: """
                       Set if an access already exists for the requesting app, but with different permissions than those requested.
                       """
        ,
          key: "matchingAccess"
          type: "[access](##{dataStructure.getDocId("access")})"
          description: """
                       Set if an access already exists for the requesting app with matching permissions. The existing [access](##{dataStructure.getDocId("access")}).
                       """
        ]
      errors: [
        key: "invalid-parameters-format"
        http: "400"
        description: """
                     Among other format errors: a feature permission whose `feature` is not one of the known names, as for [create access](##{_getDocId("accesses", "accesses.create")}). Since 2.0.0-rc.90. From 2.0.0-rc.100, also for more `requestedPermissions` entries than one access may hold (`data.maxItems`, 1000 by default).
                     """
      ,
        key: "invalid-operation"
        http: "400"
        description: """
                     A requested `streamId` is the name of an account field without its prefix and no stream with that id exists (`account-field-name-collision`, `data.param` and `data.accountStreamId` as for [create access](##{_getDocId("accesses", "accesses.create")})). Reported here, before the consent screen, since 2.0.0-rc.90.
                     """
      ,
        key: "forbidden"
        http: "403"
        description: """
                     From 2.0.0-rc.110: a requested permission names an internal stream of cross-account messaging (`data.id: 'cmc-protected-stream-grant'`) or of account delegation (`data.id: 'delegation-protected-stream-grant'`), whether the stream exists or not, as [create access](##{_getDocId("accesses", "accesses.create")}) would refuse it. Before, the call answered `200` and named the stream in `checkedPermissions`.
                     """
      ]
      examples: []

    ,

      id: "oauth2.clientsValidation"
      type: "method"
      trustedOnly: true
      title: "Current validation of granted OAuth apps"
      http: "POST /oauth2/clients/validation"
      httpOnly: true
      description: """
                   From open-pryv.io 2.0.0-rc.92. For an account app's list of connected apps: for each OAuth app the account granted, the badge the consent screen would show now (see [OAuth control levels](/customer-resources/oauth-app-review/#validation-levels-and-badges)), and whether the app is still served. An app may have lost its review, or been suspended, since the consent stamped its level on the grant (`clientData.oauth.client.validation.level`).

                   Called with the account's **personal** token, in the `Authorization` header or as `userToken` in the body; `username` is always in the body. An app or shared access, and a token obtained through [account delegation](/guides/account-delegation/), are refused. Served by the core that hosts the account. Same CORS as the rest of the OAuth endpoints. Not audited; answered with `Cache-Control: no-store`.

                   Errors follow the OAuth form (`{ error, error_description }`), not the API's error object.

                   An app counts as granted only through the stamps the server writes on the account's accesses (a consent grant's `grantOf`, or an `app` session `oauth:<id>` carrying its `dataGrantId`), never through an access name the account chose. Client ids the account did not grant, unknown ids and removed clients are all left out of the answer, with nothing telling them apart.
                   """
      params:
        properties: [
          key: "username"
          type: "string"
          description: """
                       The account's username.
                       """
        ,
          key: "clientIds"
          type: "array of strings"
          description: """
                       The OAuth client ids to look up (at most 50), as stored on the accesses (`oauth-grant:<clientId>`, `oauth:<clientId>`).
                       """
        ,
          key: "userToken"
          type: "string"
          optional: true
          description: """
                       The account's personal token, when it is not in the `Authorization` header.
                       """
        ]
      result:
        http: "200 OK"
        properties: [
          key: "clients"
          type: "object"
          description: """
                       One entry per granted client id: the `validation` block of the consent offer, `{ level, publisher?, validatedAt? }` (`level`: `appValidated`, `publisherValidated` or `nonValidated`; `publisher`: `{ name?, validated }`), plus `served`: `false` when the client is refused now (suspended, under review, not served on this core, a developer's client while the platform's registration mode is `curated`, or its level's policy is `refuse`).
                       """
        ]
      errors: [
        key: "invalid_request"
        http: "400"
        description: """
                     `clientIds` is not an array of 1 to 256-character ids, or lists more than 50.
                     """
      ,
        key: "invalid_request"
        http: "401"
        description: """
                     No `username` or no token, or they do not resolve to a valid session of the account (an expired personal token included).
                     """
      ,
        key: "access_denied"
        http: "403"
        description: """
                     The token is not a personal token of the account (an app or shared access, a delegated token).
                     """
      ,
        key: "wrong_core"
        http: "421"
        description: """
                     The account is hosted on another core: send the request to the URL given in `coreUrl`.
                     """
      ]
      examples: []
    ]
  ,
    id: "oauth-apps"
    title: "OAuth apps (developer API)"
    description: """
                 From open-pryv.io 2.0.0-rc.94. An account registers and manages its own OAuth applications: registry clients of origin `developer`, owned by the account (its publisher). How to use them, from the draft to the review: [Publish an app](/guides/publish-an-app/); what operators decide: [Review apps and publishers](/customer-resources/oauth-review/).

                 - **Who may call:** the account's personal token, or the token of one of its [delegates](/guides/account-delegation/), on the account's home core. An app token or a shared token (a group membership included) answers `403 forbidden`. A group account's team members draft with plain events instead (below).
                 - **When:** every method answers `451 unavailable-method` unless the platform's registration mode in force is `delegated` (`oauth.clientRegistration.mode`, read at each call).
                 - **Audit:** the acts are recorded in the account's trail, naming their target (`query.clientId`, and for `submit` the `draftEventId`, `draftModified` and `requestReview`), never a registration, a draft's content nor a secret; a delegate's act names the delegate. The three reads are not recorded. In the access [usage counters](##{dataStructure.getDocId("access")}), `submit` and `withdraw` count as writes.
                 - **Errors:** a malformed parameter answers `400 invalid-parameters` (this id, not `invalid-parameters-format`); an application not of this account `404 unknown-resource`; a row that kept changing under the act `409 concurrent-update` (retry); each method lists its own refusals below.
                 - **Limits:** `429 too-many-attempts` with `Retry-After`, the error's `data.id` saying which: `too-many-apps` (applications held, `oauth.clientRegistration.limits.appsPerAccount`, default 20), `too-many-creations` (`creationsPerDay`, default 5), `too-many-rotations` (10 secret rotations a day per client), `too-many-requests` (10 publisher requests a day that change the row).
                 - **An application** (`app`) is answered as its owner sees it: `clientId`, `kind`, the registration fields below, `regions`, `status` (`active`, `suspended` or `review`), `statusLog` (`{ at, from, to, reason, note?, fields? }`, without the reviewers' ids), `testers`, `pending` (a submission waiting: `{ digest, submittedAt, by, eventId, eventModified }`), `hasSecret`, `previousSecretExpiresAt` (while a replaced secret is still accepted), `digest` (its review digest), `reviewStands`, `validation` (the badge the consent screen shows: `{ level, publisher?, validatedAt? }`), `appStreamId` (`:_cmc:apps:pryv-platform-portal:<clientId>`, its stream in the account), `registeredAt`, `updatedAt`. Never a secret hash.
                 - **The registration** (`create`, and a draft's content): `name` (required), `description`, `logoUri`, `clientUri`, `policyUri`, `tosUri`, `contacts`, `softwareId`, `redirectUris` (1 to 20: an absolute `https` URL, or plain `http` on a loopback host; no fragment, no user information, none listed twice, at most 2048 characters; `javascript:`, `data:`, `file:` and private-use schemes are refused), `scope` (the widest scope set, in the installed OAuth extension's grammar), `allowedAudiences` (at least one, each an entry of the platform's `oauth.clientRegistration.audiences` as written, which [get the publisher](#methods-oauth-apps-oauthPublisher-get) answers), `grantTypes` (`authorization_code`, `refresh_token`; both by default), `applicationType`, `subjectType`, `tokenEndpointAuthMethod` (`none` by default, `client_secret_basic`, or `private_key_jwt` with `jwks` or `jwksUri` and `tokenEndpointAuthSigningAlgs`). Any other field is refused (`400 invalid-registration`): the id, the kind, the owner, the regions (copied from the publisher row at creation), the status, the review, the testers and every exception the operator grants its own clients.
                 """
    sections: [
      id: "oauthApps.list"
      type: "method"
      title: "List my OAuth apps"
      http: "GET /oauth-apps"
      description: """
                   The account's applications.
                   """
      result:
        http: "200 OK"
        properties: [
          key: "apps"
          type: "array of objects"
          description: """
                       The applications (see the section above).
                       """
        ]
      errors: [
        key: "unavailable-method"
        http: "451"
        description: """
                     The registration mode in force is not `delegated`.
                     """
      ]
      examples: []
    ,
      id: "oauthApps.get"
      type: "method"
      title: "Get one OAuth app"
      http: "GET /oauth-apps/{clientId}"
      description: """
                   One of the account's applications. The state of a review is here (`statusLog` with the reviewer's note, `pending`, `validation`), not in the decision events of the app's stream.
                   """
      params:
        properties: [
          key: "clientId"
          type: "string"
          http:
            text: "set in request path"
          description: """
                       The client id.
                       """
        ]
      result:
        http: "200 OK"
        properties: [
          key: "app"
          type: "object"
          description: """
                       The application.
                       """
        ]
      errors: [
        key: "unknown-resource"
        http: "404"
        description: """
                     Not an application of this account.
                     """
      ]
      examples: []
    ,
      id: "oauthApps.create"
      type: "method"
      title: "Create an OAuth app"
      http: "POST /oauth-apps"
      description: """
                   Registers an application, at once `active`, at the level its publisher gives (Non-Validated, or Publisher Validated once the publisher is validated): it is usable under that level's policy. A `client_secret_basic` application gets a secret, answered **once** in `clientSecret` (only its hash is stored). Its id is the server's (`dev-<random>`).
                   """
      params:
        description: """
                     The registration (see the section above).
                     """
      result:
        http: "201 Created"
        properties: [
          key: "app"
          type: "object"
          description: """
                       The application.
                       """
        ,
          key: "clientSecret"
          type: "string"
          optional: true
          description: """
                       The secret of a `client_secret_basic` application, answered only here.
                       """
        ]
      errors: [
        key: "invalid-registration"
        http: "400"
        description: """
                     A field refused (`data` lists the problems), an audience the platform does not offer included.
                     """
      ,
        key: "publisher-suspended"
        http: "403"
        description: """
                     The account's publisher is suspended.
                     """
      ,
        key: "publisher-not-validated"
        http: "403"
        description: """
                     Under `whoMayRegister: validatedPublishers` (the default), until a reviewer validates the account's publisher row: ask with [request a publisher validation](#methods-oauth-apps-oauthPublisher-request).
                     """
      ,
        key: "developer-terms-not-accepted"
        http: "403"
        description: """
                     The platform sets developer terms the account has not accepted in their current version (`data`: their `url` and `version`).
                     """
      ,
        key: "too-many-attempts"
        http: "429"
        description: """
                     `data.id` `too-many-apps` or `too-many-creations`, with `Retry-After`.
                     """
      ]
      examples: []
    ,
      id: "oauthApps.submit"
      type: "method"
      title: "Submit a draft"
      http: "POST /oauth-apps/{clientId}/submit"
      description: """
                   Submits a draft of the application (an `oauth-app/draft` event of the app's stream, its content a registration) for the live row and for an app review.

                   - **An App Validated application** (its review stands): nothing is applied; the row gets `pending`, for a reviewer (a second submit replaces it). A draft that leaves the review digest unchanged (only fields the review does not cover, such as `contacts` or `softwareId`) is applied at once without `pending`, unless the application is `suspended` or under `review` (from open-pryv.io 2.0.0-rc.102; before, it was applied there too).
                   - **Otherwise** (Non-Validated, Publisher Validated, a withdrawn review): the draft is applied at once, its status unchanged, and `pending` asks for an app review (`requestReview: false` applies only). A `suspended` application or one under `review` is never changed by a submit: it only gets `pending`.

                   An applied change adds a `statusLog` entry (`reason: developer-submit`, the reviewed `fields` changed). Never taken from a draft: the secret, the owner, the origin, the kind, the regions; a draft may not switch to or from `client_secret_basic`. Refused for a suspended publisher and without the current developer terms.
                   """
      params:
        properties: [
          key: "clientId"
          type: "string"
          http:
            text: "set in request path"
          description: """
                       The client id.
                       """
        ,
          key: "draftEventId"
          type: "string"
          description: """
                       The draft event, on the app's stream, not trashed.
                       """
        ,
          key: "draftModified"
          type: "number"
          description: """
                       The draft's `modified` time as the submitter read it: a draft changed since is refused, so what is applied is what the owner or delegate saw.
                       """
        ,
          key: "requestReview"
          type: "boolean"
          optional: true
          description: """
                       `false`: apply without asking for a review (refused for an App Validated application). Default `true`.
                       """
        ]
      result:
        http: "200 OK"
        properties: [
          key: "app"
          type: "object"
          description: """
                       The application after the submit.
                       """
        ,
          key: "applied"
          type: "boolean"
          description: """
                       Whether the draft was applied to the live row.
                       """
        ,
          key: "pending"
          type: "object"
          nullable: true
          description: """
                       The submission waiting for a reviewer, or `null`.
                       """
        ]
      errors: [
        key: "invalid-draft"
        http: "400"
        description: """
                     Not an `oauth-app/draft` event of the app's stream, or its content refused as a registration.
                     """
      ,
        key: "unknown-draft"
        http: "404"
        description: """
                     No such event, or trashed.
                     """
      ,
        key: "draft-changed"
        http: "409"
        description: """
                     The draft was modified since `draftModified` (`data.modified`, the current value): read it again.
                     """
      ,
        key: "not-applicable"
        http: "400"
        description: """
                     `requestReview: false` for an App Validated application.
                     """
      ,
        key: "publisher-suspended"
        http: "403"
        description: """
                     The account's publisher is suspended.
                     """
      ,
        key: "developer-terms-not-accepted"
        http: "403"
        description: """
                     New developer terms to accept first.
                     """
      ]
      examples: []
    ,
      id: "oauthApps.withdraw"
      type: "method"
      title: "Withdraw a submission"
      http: "POST /oauth-apps/{clientId}/withdraw"
      description: """
                   Clears the waiting submission (`pending`), nothing else: nothing is rolled back. To remove the application, delete it.
                   """
      params:
        properties: [
          key: "clientId"
          type: "string"
          http:
            text: "set in request path"
          description: """
                       The client id.
                       """
        ]
      result:
        http: "200 OK"
        properties: [
          key: "app"
          type: "object"
          description: """
                       The application.
                       """
        ,
          key: "withdrawn"
          type: "boolean"
          description: """
                       `false` when no submission was waiting.
                       """
        ]
      examples: []
    ,
      id: "oauthApps.delete"
      type: "method"
      title: "Delete an OAuth app"
      http: "DELETE /oauth-apps/{clientId}"
      description: """
                   Removes the application and writes its revoke tombstone: every code, refresh token and session of the client is void on every core. Its grants on accounts stay as dead accesses until the operator purges them.
                   """
      params:
        properties: [
          key: "clientId"
          type: "string"
          http:
            text: "set in request path"
          description: """
                       The client id.
                       """
        ]
      result:
        http: "200 OK"
        properties: [
          key: "deleted"
          type: "object"
          description: """
                       `{ clientId, deleted: true }`.
                       """
        ]
      examples: []
    ,
      id: "oauthApps.rotateSecret"
      type: "method"
      title: "Replace an app's secret"
      http: "POST /oauth-apps/{clientId}/rotate-secret"
      description: """
                   A new secret for a `client_secret_basic` application, answered **once**. At most 10 a day per client; from open-pryv.io 2.0.0-rc.102 a rotation that wrote nothing (refused or failed) does not count. A rotation keeps the app's review and badge.
                   """
      params:
        properties: [
          key: "clientId"
          type: "string"
          http:
            text: "set in request path"
          description: """
                       The client id.
                       """
        ,
          key: "keepPreviousSeconds"
          type: "number"
          optional: true
          description: """
                       How long the replaced secret stays accepted, 0 to 30 days in seconds. Default 0.
                       """
        ]
      result:
        http: "200 OK"
        properties: [
          key: "app"
          type: "object"
          description: """
                       The application.
                       """
        ,
          key: "clientSecret"
          type: "string"
          description: """
                       The new secret, answered only here.
                       """
        ]
      errors: [
        key: "not-applicable"
        http: "400"
        description: """
                     The application has no client secret (its `tokenEndpointAuthMethod` is not `client_secret_basic`).
                     """
      ,
        key: "too-many-attempts"
        http: "429"
        description: """
                     `data.id` `too-many-rotations`, with `Retry-After`.
                     """
      ]
      examples: []
    ,
      id: "oauthApps.setTesters"
      type: "method"
      title: "Set an app's testers"
      http: "PUT /oauth-apps/{clientId}/testers"
      description: """
                   Replaces the whole list of testers: the accounts that may consent while the application's level policy is `consent: testers` (the owner always may), on every core. Tester proposals written by team members are never acted on by the server. A username change moves the name in every list ([change username](#methods-account-account-changeUsername) reports a failure as the warning step `oauth-testers`); a deleted account leaves every list.
                   """
      params:
        properties: [
          key: "clientId"
          type: "string"
          http:
            text: "set in request path"
          description: """
                       The client id.
                       """
        ,
          key: "testers"
          type: "array of strings"
          description: """
                       At most 50 usernames of the platform (lower-cased; duplicates and the owner's own name dropped).
                       """
        ]
      result:
        http: "200 OK"
        properties: [
          key: "app"
          type: "object"
          description: """
                       The application, with `testers`.
                       """
        ]
      errors: [
        key: "unknown-testers"
        http: "400"
        description: """
                     Names that are not accounts of the platform (listed in `data`).
                     """
      ,
        key: "publisher-suspended"
        http: "403"
        description: """
                     The account's publisher is suspended.
                     """
      ]
      examples: []
    ,
      id: "oauthPublisher.get"
      type: "method"
      title: "Get my publisher"
      http: "GET /oauth-publisher"
      description: """
                   The account as a publisher of applications, and the platform's developer policy.
                   """
      result:
        http: "200 OK"
        properties: [
          key: "publisher"
          type: "object"
          description: """
                       `status` (`none`, `pending`, `validated` or `suspended`), `displayName`, `regions`, `agreement` (`{ version, acceptedAt }`, the developer terms accepted), `decisions` (`{ at, from, to, reason }`, without the reviewers' ids).
                       """
        ,
          key: "terms"
          type: "object"
          nullable: true
          description: """
                       The developer terms in force, `{ url, version }`, or `null`.
                       """
        ,
          key: "policy"
          type: "object"
          description: """
                       `registration` and `whoMayRegister`.
                       """
        ,
          key: "limits"
          type: "object"
          description: """
                       `appsPerAccount`, `creationsPerDay`.
                       """
        ,
          key: "audiences"
          type: "array of strings"
          description: """
                       The audiences an application may list, exactly as the platform configures them (`oauth.clientRegistration.audiences`), the per-account form `https://{username}.<host>/...` included; `[]` when none or invalid.
                       """
        ]
      errors: [
        key: "publisher-row-unreadable"
        http: "409"
        description: """
                     The account's publisher row cannot be read: a reviewer must set it again.
                     """
      ]
      examples: []
    ,
      id: "oauthPublisher.request"
      type: "method"
      title: "Request a publisher validation"
      http: "POST /oauth-publisher/request"
      description: """
                   Asks the platform's reviewers to validate the account as a publisher, and accepts the developer terms. The row becomes `pending` (from absent, `none` or `pending`) or stays `validated`. A request that changes nothing writes nothing; the row keeps the account's last 10 requests. When a terms version is accepted for the first time, the account also gets an `oauth-publisher/agreement` event on its developer space stream (`:_cmc:apps:pryv-platform-portal`). A new version of the terms is accepted again before the next create or submit.
                   """
      params:
        properties: [
          key: "displayName"
          type: "string"
          optional: true
          description: """
                       The name asked for (at most 128 characters), while the publisher is not validated; a validated publisher's name is the reviewers'.
                       """
        ,
          key: "termsVersion"
          type: "string"
          optional: true
          description: """
                       With developer terms set: their current version, which the account accepts.
                       """
        ]
      result:
        http: "200 OK"
        description: """
                     As [get my publisher](#methods-oauth-apps-oauthPublisher-get).
                     """
      errors: [
        key: "publisher-name-locked"
        http: "400"
        description: """
                     A `displayName` for a validated publisher.
                     """
      ,
        key: "developer-terms-version-mismatch"
        http: "400"
        description: """
                     `termsVersion` is not the current version.
                     """
      ,
        key: "publisher-suspended"
        http: "403"
        description: """
                     The account's publisher is suspended.
                     """
      ,
        key: "too-many-attempts"
        http: "429"
        description: """
                     `data.id` `too-many-requests`: more than 10 requests a day that change the row.
                     """
      ]
      examples: []
    ]
  ,

    id: "getAccessInfo"
    type: "method"
    title: "Access Info"
    http: "GET /access-info"
    description: """
                  Retrieves information about the access in use.
                  """
    result:
      http: "200 OK"
      description: """
            The current [Access properties](##{dataStructure.getDocId("access")}), as well as the properties below.

            Since 2.0.0-rc.90 the access's `clientData` comes back with the user part (the token) of every URL in it removed (scheme, host, path and query kept): it can hold endpoints written there by another account, such as a cross-account messaging counterparty's back-channel, whose tokens are not the holder's to read. The access's own `token` and `apiEndpoint` are still returned. Keep credentials out of `clientData`: an app reading back a URL it stored there gets it without them.

            From open-pryv.io 2.0.0-rc.108 `id`, `createdBy` and `modifiedBy` have the form [Get accesses](##{_getDocId("accesses", "accesses.get")}) returns: `<base>:<serial>` once the access was updated in place (unchanged for an access never updated). Earlier releases returned the bare base id, which [Delete access](##{_getDocId("accesses", "accesses.delete")}) refused; a client comparing these ids with base ids it stored compares the part before `:`.
            """
      properties: [
        key: "calls"
        type: "[key-value](##{dataStructure.getDocId("key-value")})"
        description: "A map of API methods and the number of time each of them was called using the current access."
      ,
        key: "user"
        type: "[key-value](##{dataStructure.getDocId("key-value")})"
        description: """
                     A map of user account properties. `user.username` is the access's `alias` when it has one (the real username is never reported to an aliased access), otherwise the account's current username, also for an access issued before a username change and called under the former name.
                     """
      ,
        key: "delegation"
        type: "object"
        optional: true
        description: """
                     Present only when the access comes from [account delegation](/guides/account-delegation/); absent for every other access. `user.username` stays the account the access lives on.

                     For a delegate token, and for an access granted with one (an app access an auth page created for an account the user controls, and the accesses that app creates in turn): `{ isDelegatedAccess: true, controlledUsername, delegate: { username, hostSlug } }`, plus `grantedVia: "app"` for a granted access. For a control access: `{ kind: "control", controlledUsername, delegate }`.

                     This is the authoritative answer to "is this app acting for a controlled account?": the `delegation` block of an [accepted auth request](#poll-request) is only a display hint.
                     """
        properties: [
          key: "isDelegatedAccess"
          type: "`true`"
          optional: true
          description: """
                       Set for a delegate token and for an access granted through a delegation.
                       """
        ,
          key: "controlledUsername"
          type: "string"
          description: """
                       The controlled account (the account the access lives on).
                       """
        ,
          key: "delegate"
          type: "object"
          description: """
                       The delegate the access acts for: `username`, and `hostSlug` (its core) when known.
                       """
        ,
          key: "grantedVia"
          type: "`app`"
          optional: true
          description: """
                       Set when the access was granted through the delegation rather than being the delegate token itself. Such an access is revoked when the delegate is removed from the controlled account.
                       """
        ,
          key: "kind"
          type: "`control`"
          optional: true
          description: """
                       Set, instead of `isDelegatedAccess`, for a control access.
                       """
        ]
      ]
    examples: [
      params: {}
      result: examples.accesses.info
    ]
  ,
    id: "webhooks"
    title: "Webhooks"
    description: """
                 Methods to retrieve and manipulate [webhooks](##{dataStructure.getDocId("webhook")}). These methods are only allowed for app and personal accesses.
                 """
    sections: [
      id: "webhooks.get"
      type: "method"
      title: "Get webhooks"
      http: "GET /webhooks"
      description: """
                   Gets manageable webhooks. Only returns webhooks that were created by the access, unless you are using a personal access which returns all existing webhooks in the user's account.
                   """
      params:
        properties: [
        ]
      result:
        http: "200 OK"
        properties: [
          key: "webhooks"
          type: "array of [webhooks](##{dataStructure.getDocId("webhook")})"
          description: """
                       All manageable webhooks by the given access, ordered by modified date.
                       """
        ]
      examples: [
        params: {}
        result:
          webhooks: [
            examples.webhooks.simple
          ,
            examples.webhooks.failing
          ]
      ]

    ,
      id: "webhooks.getOne"
      type: "method"
      title: "Get one webhook"
      http: "GET /webhooks/{id}"
      description: """
                   Fetches a specific webhook. Only returns a webhook if it was created by the access, unless you are using a personal access which is allowed to fetch any existing webhook in the user's account.
                   """
      params:
        properties: [
          key: "id"
          type: "[identifier](##{dataStructure.getDocId("identifier")})"
          http:
            text: "set in request path"
          description: """
                       The id of the webhook.
                       """
        ]
      result:
        http: "200 OK"
        properties: [
          key: "webhook"
          type: "[webhook](##{dataStructure.getDocId("webhook")})"
          description: """
                       The webhook.
                       """
        ]
      examples: [
        params: {}
        result:
          webhook: examples.webhooks.simple
      ]

    ,

      id: "webhooks.create"
      type: "method"
      title: "Create webhook"
      http: "POST /webhooks"
      description: """
                   Creates a new webhook. You can only create webhooks with `app` and `shared` accesses. An access carrying the feature permission `{ "feature": "webhooks", "setting": "forbidden" }` cannot create webhooks (`403 forbidden`).

                   Only `url` and `scopes` are accepted; every other field of the [webhook](##{dataStructure.getDocId("webhook")}) (id, state, retry settings, run counters, tracking properties) is set by the server, and sending one is refused. See the webhook's [`url`](##{dataStructure.getDocId("webhook")}) for the destinations a webhook can call.
                   """
      params:
        properties: [
          key: "url"
          type: "string"
          description: """
                       The URL the webhook posts to: `https` or `http`, without credentials (`user:password@`), at most 2048 characters.
                       """
        ,
          key: "scopes"
          type: "object"
          optional: true
          description: """
                       Named scopes restricting the webhook to specific changes: see [webhook](##{dataStructure.getDocId("webhook")}).
                       """
        ]
      result:
        http: "201 Created"
        properties: [
          key: "webhook"
          type: "[webhook](##{dataStructure.getDocId("webhook")})"
          description: """
                       The created webhook, with its signing `secret` (`whsec_` followed by 43 characters). This is the only time the secret is returned (apart from [rotate webhook secret](##{_getDocId("webhooks", "webhooks.rotateSecret")})): store it now. Each call of the webhook carries a `Pryv-Signature` header computed with it; see [verify the signature](/guides/webhooks/#verify-the-signature).
                       """
        ]
      errors: [
        key: "invalid-parameters-format"
        http: "400"
        description: """
                     A field other than `url` and `scopes` is sent, or the `url` is not accepted (not `http(s)`, with credentials, or too long). From open-pryv.io 2.0.0-rc.100 also a scope the access may not hold: an invalid `content` or `clientData` condition (as [get events](#get-events) refuses it; it answered 500), or a CMC or account-delegation internal stream (see [webhook](##{dataStructure.getDocId("webhook")}) `scopes`).
                     """
      ]
      examples: [
        title: "A simple webhook"
        params: _.pick(examples.webhooks.simple, "url")
        result:
          webhook: _.extend({}, examples.webhooks.simple, {secret: examples.webhooks.secrets.created})
      ,
        title: "A scoped webhook (notified only of matching changes)"
        params: _.pick(examples.webhooks.new, "url", "scopes")
        result:
          webhook: _.extend({}, examples.webhooks.new, {secret: examples.webhooks.secrets.created})
      ]

    ,

      id: "webhooks.update"
      type: "method"
      title: "Update webhook"
      http: "PUT /webhooks/{id}"
      description: """
                   Modifies the webhook. You can only modify webhooks with the access that was used to create them, unless you are using a personal token.
                   Updating the `state` to `active` resets the `currentRetries` counter.
                   Refused (`403 forbidden`) for an access carrying the feature permission `webhooks: forbidden`. A webhook owned by such an access does not fire: it is set `inactive` when it next would.

                   **A delegate's personal access** ([account delegation](/guides/account-delegation/#webhooks-of-the-controlled-account)) may update only the webhooks it created (those of the accesses it created), from open-pryv.io 2.0.0-rc.100 (**behaviour change**): on the owner's webhooks it gets `403 forbidden`. The account owner's own personal access is unchanged.

                   From open-pryv.io 2.0.0-rc.100 a refusal of the new `scopes` is answered as such (`400`, as for [create webhook](##{_getDocId("webhooks", "webhooks.create")})); before, any error there was answered `500`.
                   """
      params:
        properties: [
          key: "id"
          type: "[identifier](##{dataStructure.getDocId("identifier")})"
          http:
            text: "set in request path"
          description: """
                       The id of the webhook.
                       """
        ,
          key: "update"
          type: "object"
          http:
            text: "request body"
          description: """
                       New values for the webhook's alterable fields: `state` (`active` or `inactive`) and `scopes` (see [webhook](##{dataStructure.getDocId("webhook")})). Both are optional, and only modified values must be included.
                       """
        ]
      result:
        http: "200 OK"
        properties: [
          key: "webhook"
          type: "[webhook](##{dataStructure.getDocId("webhook")})"
          description: """
                       The updated webhook.
                       """
        ]
      errors: [
        key: "invalid-parameters-format"
        http: "400"
        description: """
                     A `scopes` entry is refused: malformed, more than the platform's limit, an invalid `content` or `clientData` condition, or a CMC or account-delegation internal stream (the last two from open-pryv.io 2.0.0-rc.100).
                     """
      ,
        key: "forbidden"
        http: "403"
        description: """
                     The webhook was not created by this access (and the access is not personal), the access carries `webhooks: forbidden`, or (from open-pryv.io 2.0.0-rc.100) a delegate's personal access did not create the webhook.
                     """
      ,
        key: "item-already-exists"
        http: "409"
        description: """
                     There is already a webhook for this URL created by the given access.
                     """
      ]
      examples: [
        title: "Reactivating a webhook"
        params:
          state: 'active'
        result:
          webhook: examples.webhooks.hasFailed
      ]

    ,

      id: "webhooks.delete"
      type: "method"
      title: "Delete webhook"
      http: "DELETE /webhooks/{id}"
      description: """
                   Deletes the specified webhook. You can only delete webhooks with the access that was used to create them, unless you are using a personal token. From open-pryv.io 2.0.0-rc.100 a delegate's personal access deletes only the webhooks it created (those of the accesses it created): `403 forbidden` on the owner's, as for [update webhook](##{_getDocId("webhooks", "webhooks.update")}).
                   """
      params:
        properties: [
          key: "id"
          type: "[identifier](##{dataStructure.getDocId("identifier")})"
          http:
            text: "set in request path"
          description: """
                       The id of the webhook.
                       """
        ]
      result:
        http: "200 OK"
        properties: [
          key: "webhookDeletion"
          type: "[item deletion](##{dataStructure.getDocId("item-deletion")})"
          description: """
                       The deletion record.
                       """
        ]
      examples: [
        params:
          id: examples.webhooks.new.id
        result: {webhookDeletion:{id:examples.webhooks.new.id}}
      ]

    ,

      id: "webhooks.rotateSecret"
      type: "method"
      title: "Rotate webhook secret"
      http: "POST /webhooks/{id}/rotate-secret"
      description: """
                   Replaces the webhook's signing secret and returns the new one. The replacement is immediate, with no overlap: the next call of the webhook is signed with the new secret only, so the receiver should accept both secrets while it switches. A webhook created before signed calls were introduced has no secret (`signed: false`); this method gives it its first one.

                   The same access rules as [update webhook](##{_getDocId("webhooks", "webhooks.update")}) apply: only the access that created the webhook, or a personal access; a delegate's personal access only on a webhook it created (one of the accesses it created).
                   """
      params:
        properties: [
          key: "id"
          type: "[identifier](##{dataStructure.getDocId("identifier")})"
          http:
            text: "set in request path"
          description: """
                       The id of the webhook.
                       """
        ]
      result:
        http: "200 OK"
        properties: [
          key: "webhook"
          type: "[webhook](##{dataStructure.getDocId("webhook")})"
          description: """
                       The webhook, with its new signing `secret`. No other method returns it: store it now.
                       """
        ]
      errors: [
        key: "forbidden"
        http: "403"
        description: """
                     The webhook was not created by this access (and the access is not personal), or the caller may not see the webhook's credentials.
                     """
      ,
        key: "unknown-resource"
        http: "404"
        description: """
                     No webhook with this id.
                     """
      ]
      examples: [
        params:
          id: examples.webhooks.simple.id
        result:
          webhook: _.extend({}, examples.webhooks.simple, {secret: examples.webhooks.secrets.rotated})
      ]

    ,

      id: "webhooks.test"
      type: "method"
      title: "Test webhook"
      http: "POST /webhooks/{id}/test"
      description: """
                   Sends a post request containing a message called `test` to the URL of the specified webhook's `url`. You can only test webhooks with the access that was used to create them, unless you are using a personal token.

                   The call follows the same rules as the webhook's own calls (destination checked, no redirect followed, platform timeout) and, for a webhook with a secret, carries the same `Pryv-Signature` header. Whatever the reason of a failure, the answer is the same error.

                   Refused (`403 forbidden`) for an access carrying the feature permission `webhooks: forbidden`, and (from open-pryv.io 2.0.0-rc.100) to a delegate's personal access on a webhook it did not create, as for [update webhook](##{_getDocId("webhooks", "webhooks.update")}).
                   """
      params:
        properties: [
          key: "id"
          type: "[identifier](##{dataStructure.getDocId("identifier")})"
          http:
            text: "set in request path"
          description: """
                       The id of the webhook.
                       """
        ]
      result:
        http: "200 OK"
        properties: [
          key: "webhook"
          type: "[webhook](##{dataStructure.getDocId("webhook")})"
          description: """
                       The webhook.
                       """
        ]
      examples: [
        params: {}
        result:
          webhook: examples.webhooks.new
      ]
      errors: [
        key: "unknown-referenced-resource"
        http: "400"
        description: """
                     The call failed: the destination is not accepted, cannot be reached or does not answer in time, or it answers with a status outside 2xx (a redirect included).
                     """
        ]

    ]

  ,

    id: "shared-secrets"
    title: "Shared secrets"
    description: """
                 Hand a secret to a third party by a one-time random **key** instead of
                 embedding the credential (typically an apiEndpoint carrying an access
                 token) in a URL, where it would persist in browser history, `Referer`
                 headers and server access logs.

                 A key is redeemable **exactly once** and expires after a mandatory TTL.
                 The server stores only the `SHA-256` of the key's random half, so the
                 clear key exists only in the creation response and cannot be recovered
                 afterwards.

                 The secret is scrubbed the moment the item stops being pending: when the
                 key is redeemed, when the item is discarded, or on the first retrieval
                 attempt made after the TTL has passed. Expiry is enforced on access, not
                 by a background sweeper, so an item that expires and is never touched
                 again keeps its stored payload until something reaches it or it is
                 removed with [events.delete](##{_getDocId("events", "events.delete")}).

                 The redemption call needs no credentials (the key itself is the
                 credential), so the key always travels in the **request body**, never in
                 the URL.

                 Shared secrets are stored as events under a reserved per-access stream
                 and can be listed with a standard [events.get](##{_getDocId("events", "events.get")})
                 naming that stream explicitly; they never appear in a wildcard query.
                 An access can be barred from creating them with the `secretSharing`
                 feature permission.

                 The feature is optional: on a platform where the operator has disabled
                 it, all three methods below answer `451 unavailable-method`.
                 """
    sections: [

      id: "sharedSecrets.create"
      type: "method"
      title: "Create shared secret"
      http: "POST /shared-secrets"
      description: """
                   Stores a secret and returns a one-time key for it. The `key` is
                   returned **once** and is not recoverable afterwards. Requires an
                   access whose `secretSharing` feature permission is not `forbidden`.

                   From open-pryv.io 2.0.0-rc.106 an item created, consumed or discarded by a [retrieval](##{_getDocId("shared-secrets", "sharedSecrets.retrieve")}), or scrubbed at its expiry, sends `eventsChanged` and notifies the [scopes](#scoped-subscriptions-websockets) that cover it (before, none of these notified). A notification never carries the item. Only the personal token and the creating access can scope on an access's items (`:_shared-secrets:<accessId>`, which exists once that access created its first item); a `*` scope never covers shared secrets, and a scope naming another access's items is refused (`forbidden`). The coarse `eventsChanged` reaches every unscoped listener of the account, including one whose access cannot read the item: it says only that some event changed.
                   """
      params:
        properties: [
          key: "ttl"
          type: "number"
          description: """
                       Seconds the key stays redeemable. Required, must be greater than 0
                       and not exceed the configured maximum (30 days by default).
                       """
        ,
          key: "title"
          type: "string"
          description: """
                       A label shown to the account owner.
                       """
        ,
          key: "onConsumed"
          type: "object"
          description: """
                       `{ message, returnUrl }` returned to whoever presents the key once
                       it is no longer available. `message` is required; the optional
                       `returnUrl` must be an `http(s)` URL (it is followed by an
                       unauthenticated third party).
                       """
        ,
          key: "secret"
          type: "object"
          description: """
                       The payload to hand over: any non-null JSON value. Its serialized
                       size must not exceed the configured maximum (4096 bytes by default).
                       """
        ,
          key: "signature"
          optional: true
          type: "object"
          description: """
                       Optional proof required to redeem. `{ type: "secret", value }`
                       compares a passphrase shared out-of-band; `{ type: "hmac-sha256",
                       value }` verifies an HMAC the redeemer computes from a verifier
                       secret that never reaches the server. For `hmac-sha256`, `value`
                       must be the lowercase-hex `HMAC-SHA256(verifierSecret, randomHalf)`
                       where `randomHalf` is the part of the key after the dot: the server
                       compares the redeemer's proof against this stored string
                       byte-for-byte, so both sides must derive it the same way. A wrong
                       proof discards the secret; a missing one is refused without
                       discarding it.
                       """
        ,
          key: "keyHash"
          optional: true
          type: "string"
          description: """
                       Hex `SHA-256` of a random half you generate yourself (at least 192
                       bits of entropy), for binding an `hmac-sha256` signature to the key
                       before the item exists. When supplied, the response carries no
                       `key`: compose it yourself as `{id}.{yourRandomHalf}`. Omit it to
                       let the server mint and return the key.

                       The random half must be 32 to 128 characters from the base64url
                       alphabet (`A-Za-z0-9_-`); lowercase hex qualifies. Creation only
                       checks the hash, so a half that breaks this rule (standard base64
                       padding, for instance) is accepted here and then fails every
                       redemption with the uniform refusal, leaving a secret that can
                       never be reached.
                       """
        ]
      result:
        http: "201 Created"
        properties: [
          key: "sharedSecret"
          type: "object"
          description: """
                       `{ id, key, status, title, statusHistory, onConsumed, expires }`,
                       plus `signatureType` when a signature was set. `key` is present
                       only when the server minted it (i.e. `keyHash` was not supplied)
                       and is returned this one time only.
                       """
        ]
      errors: [
        key: "invalid-parameters-format"
        http: "400"
        description: """
                     A required field is missing or malformed, including a non-positive or
                     too-long `ttl`, an oversized `secret`, a non-`http(s)` `returnUrl`, or
                     an unknown `signature` type.
                     """
      ,
        key: "forbidden"
        http: "403"
        description: """
                     The access is barred from creating shared secrets by a
                     `secretSharing: forbidden` feature permission.
                     """
      ]

    ,

      id: "sharedSecrets.retrieve"
      type: "method"
      title: "Redeem shared secret"
      http: "POST /shared-secrets/retrieve"
      description: """
                   Redeems a key for its secret. **Unauthenticated** (the key is the
                   credential), so no access token is required. Succeeds exactly once;
                   every later attempt returns the creator's `onConsumed` message. Unknown
                   or malformed keys receive a single uniform refusal that does not reveal
                   whether a given item exists.
                   """
      params:
        properties: [
          key: "key"
          type: "string"
          description: """
                       The one-time key, as returned by (or composed from) the create call.
                       """
        ,
          key: "signature"
          optional: true
          type: "object"
          description: """
                       `{ type, payload }` proof, required only if the secret was created
                       with a signature. For `secret`, `payload` is the passphrase; for
                       `hmac-sha256`, `payload` is the lowercase-hex
                       `HMAC-SHA256(verifierSecret, randomHalf)`, computed over the part
                       of the key after the dot.

                       **A wrong proof discards the secret permanently**; nobody can
                       redeem it afterwards. A *missing* proof is refused without
                       discarding anything, so a client that knows a proof is needed may
                       retry. There is no way to tell from the response that a proof is
                       required: the refusal is byte-identical to the one for an
                       already-consumed item, so the redeemer must learn it from the
                       creator.
                       """
        ]
      result:
        http: "200 OK"
        properties: [
          key: "secret"
          type: "object"
          description: """
                       The stored secret payload.
                       """
        ]
      errors: [
        key: "unknown-resource"
        http: "404"
        description: """
                     The uniform refusal: the key is malformed, names nothing, or does not
                     match the stored hash. It is deliberately the same answer in every
                     case, so it cannot be used to learn whether an item exists, and it
                     never consumes or discards anything.
                     """
      ,
        key: "forbidden"
        http: "403"
        description: """
                     The secret is no longer available (already redeemed, expired, or
                     discarded), or the signature proof was wrong. The response carries the
                     creator's `message` and optional `returnUrl`.
                     """
      ]

    ,

      id: "sharedSecrets.getOne"
      type: "method"
      title: "Get shared secret status"
      http: "POST /shared-secrets/status"
      description: """
                   Returns the status and metadata of a shared secret **without consuming
                   it**. Available to the access that created the secret or to a personal
                   token. Never returns the secret payload. An item past its TTL is
                   reported as expired even before it is redeemed.
                   """
      params:
        properties: [
          key: "key"
          type: "string"
          description: """
                       The one-time key.
                       """
        ]
      result:
        http: "200 OK"
        properties: [
          key: "sharedSecret"
          type: "object"
          description: """
                       `{ id, title, status, statusHistory, onConsumed, expires }`, plus
                       `signatureType` when a signature was set and `expired: true` when
                       the TTL has passed (the reported `status` is then `discarded`,
                       though the stored item is left untouched). Never includes the
                       secret.
                       """
        ]
      errors: [
        key: "unknown-resource"
        http: "404"
        description: """
                     The key is malformed, names nothing, does not match the stored hash,
                     or the caller is neither the access that created the secret nor a
                     personal token. All four give the same answer, so status cannot be
                     used to probe a key.
                     """
      ]

    ]

  ,

    id: "audit"
    title: "Audit"
    description: """
                 The audit trail of an account records each API call made on it. Its rows are read with
                 [events.get](##{_getDocId("events", "events.get")}) on the `:_audit:` streams
                 (`:_audit:access-{accessId}`, `:_audit:action-{methodId}`); the method below computes counts
                 over them. On a platform where the operator has switched the audit trail off, it answers
                 `451 unavailable-method`.
                 """
    sections: [

      id: "audit.getSummary"
      type: "method"
      title: "Get audit summary"
      http: "GET /audit/summary"
      description: """
                   Counts the account's audit rows per hour, day or week over `[fromTime, toTime)`, by method
                   class, with the failed calls as an overlay: an activity chart over any range without
                   listing the rows. Personal accesses only (the account owner's, or a delegate's personal
                   access). Available from 2.0.0-rc.86.

                   Each row counts in one class of its method id, whatever its outcome: `reads`, `writes`,
                   `session` or `other`, the classes of `usage` in the [access](##{dataStructure.getDocId("access")})
                   structure; `total` is their sum. `errors` counts the failed calls among them (a failed
                   `events.get` is one read and one error). The batch envelope (`callBatch`) is not counted;
                   the calls inside a batch are. The figures cover what the platform records: methods the
                   operator's audit filter leaves out are not counted, so they can differ from an access's
                   lifetime `usage` counters. The summary never counts a row that
                   [events.get](##{_getDocId("events", "events.get")}) would not list to the same caller.

                   The answer has one bucket per period of the range, zeros included, in ascending order. The
                   range is not widened: the first and last buckets may be partial, and the first bucket's
                   `time` can be earlier than `fromTime`. A range spans at most 750 buckets (31 days by hour,
                   about 2 years by day). Summaries of one account run one at a time, and only a few run at
                   once on a server: a call that cannot get its turn soon is refused rather than kept
                   waiting.
                   """
      params:
        properties: [
          key: "fromTime"
          type: "[timestamp](##{dataStructure.getDocId("timestamp")})"
          description: """
                       Start of the range (included).
                       """
        ,
          key: "toTime"
          type: "[timestamp](##{dataStructure.getDocId("timestamp")})"
          optional: true
          description: """
                       End of the range (excluded); must be later than `fromTime`. Default: now.
                       """
        ,
          key: "bucket"
          type: "`hour`|`day`|`week`"
          description: """
                       The period of a bucket. Weeks start on Monday.
                       """
        ,
          key: "timezone"
          type: "string"
          optional: true
          description: """
                       IANA time zone name (e.g. `Europe/Zurich`) in which buckets are aligned: local hours,
                       local midnights, local Mondays. A day is 23 or 25 hours long across a daylight saving
                       change. Default: `UTC`.
                       """
        ,
          key: "accessIds"
          type: "array of [identifier](##{dataStructure.getDocId("identifier")})"
          optional: true
          description: """
                       Count only the rows of these accesses (1 to 50 ids, letters, digits, `_`, `:` and `-`).
                       A base id counts every version of the access; a composite id (`{id}:{serial}`) that
                       version only. A row matching several ids counts once; an unknown id counts nothing.
                       Default: the whole trail.
                       """
        ]
      result:
        http: "200 OK"
        properties: [
          key: "summary"
          type: "object"
          description: """
                       `{ bucket, timezone, fromTime, toTime, buckets }`: the effective parameters, and
                       `buckets`, an array of `{ time, total, reads, writes, session, other, errors }` where
                       `time` is the bucket's start.
                       """
        ]
      errors: [
        key: "invalid-parameters-format"
        http: "400"
        description: """
                     A parameter is missing or malformed, the time zone is unknown, `toTime` is not later than
                     `fromTime`, or the range spans more than 750 buckets (`data.maxBuckets`).
                     """
      ,
        key: "forbidden"
        http: "403"
        description: """
                     The access is not a personal access.
                     """
      ,
        key: "invalid-operation"
        http: "400"
        description: """
                     The range holds too many audit rows to be summarised in one call
                     (`data.reason: 'summary-too-large'`): ask for a shorter range. No partial answer is given.
                     """
      ,
        key: "too-many-requests"
        http: "429"
        description: """
                     Too many summaries are pending (for the account or on the server), or the summary was
                     interrupted: retry later. No partial answer is given.
                     """
      ,
        key: "unavailable-method"
        http: "451"
        description: """
                     The audit trail is switched off on this platform.
                     """
      ]
      examples: []

    ]

  ,

    id: "profile"
    title: "Profile sets"
    description: """
                 Methods to read and write profile sets. Profile sets are plain key-value stores of user-level settings.
                 """
    sections: [
      id: "profile.getApp"
      type: "method"
      title: "Get app profile"
      http: "GET /profile/app"
      description: """
                   Gets the app's dedicated profile set, which contains app-level settings for the user. Available to app accesses.
                   """
      result:
        http: "200 OK"
        properties: [
          key: "profile"
          type: "object"
          description: """
                       The app profile set. (Empty if the app never defined any setting.)
                       """
        ]
      examples: [
        params: {}
        result:
          profile: examples.profileSets.app
      ]

    ,

      id: "profile.updateApp"
      type: "method"
      title: "Update app profile"
      http: "PUT /profile/app"
      description: """
                   Adds, updates or delete app profile keys. Available to app accesses.

                   - To add or update a key, just set its value
                   - To delete a key, set its value to `null`

                   Existing keys not included in the update are left untouched.
                   """
      params:
        properties: [
          key: "update"
          type: "object"
          http:
            text: "request body"
          description: """
                       An object with the desired key changes (see above).
                       """
        ]
      result:
        http: "200 OK"
        properties: [
          key: "profile"
          type: "object"
          description: """
                       The updated app profile set.
                       """
        ]
      errors: [
        key: "invalid-parameters-format"
        http: "400"
        description: """
                     Among other format errors, from 2.0.0-rc.100: the profile set, once merged, is over its size limit (64 KiB of JSON by default) and larger than what is stored. `data: { field: 'update', maxBytes }`.
                     """
      ]
      examples: [
        params:
          setting1: "new value",
          setting2: null
        result:
          profile: _.defaults({setting1: "new value"}, _.omit(examples.profileSets.app, "setting2"))
      ]

    ,

      id: "profile.getPublic"
      type: "method"
      title: "Get public profile"
      http: "GET /profile/public"
      description: """
                   Gets the public profile set, which contains the information the user makes publicly available (e.g. avatar image). Available to all accesses.
                   """
      result:
        http: "200 OK"
        properties: [
          key: "profile"
          type: "object"
          description: """
                       The public profile set.
                       """
        ]
      examples: [
        params: {}
        result:
          profile: examples.profileSets.public
      ]

    ,

      id: "profile.updatePublic"
      type: "method"
      title: "Update public profile"
      http: "PUT /profile/public"
      description: """
                   Adds, updates or delete public profile keys. Available to personal accesses.

                   - To add or update a key, just set its value
                   - To delete a key, set its value to `null`

                   Existing keys not included in the update are left untouched.
                   """
      params:
        properties: [
          key: "update"
          type: "object"
          http:
            text: "request body"
          description: """
                       An object with the desired key changes (see above).
                       """
        ]
      result:
        http: "200 OK"
        properties: [
          key: "profile"
          type: "object"
          description: """
                       The updated public profile set.
                       """
        ]
      errors: [
        key: "invalid-parameters-format"
        http: "400"
        description: """
                     Among other format errors, from 2.0.0-rc.100: the profile set, once merged, is over its size limit (64 KiB of JSON by default) and larger than what is stored. `data: { field: 'update', maxBytes }`.
                     """
      ]
      examples: []

    ,

      id: "profile.getPrivate"
      type: "method"
      title: "Get private profile"
      http: "GET /profile/private"
      description: """
                   Gets the private profile set. Available to personal accesses.
                   """
      result:
        http: "200 OK"
        properties: [
          key: "profile"
          type: "object"
          description: """
                       The private profile set.
                       """
        ]
      examples: []

    ,

      id: "profile.updatePrivate"
      type: "method"
      title: "Update private profile"
      http: "PUT /profile/private"
      description: """
                   Adds, updates or delete private profile keys. Available to personal accesses.

                   - To add or update a key, just set its value
                   - To delete a key, set its value to `null`

                   Existing keys not included in the update are left untouched.
                   """
      result:
        http: "200 OK"
        properties: [
          key: "profile"
          type: "object"
          description: """
                       The updated private profile set.
                       """
        ]
      errors: [
        key: "invalid-parameters-format"
        http: "400"
        description: """
                     Among other format errors, from 2.0.0-rc.100: the profile set, once merged, is over its size limit (64 KiB of JSON by default) and larger than what is stored. `data: { field: 'update', maxBytes }`.
                     """
      ]
      examples: []
    ]

  ,

    id: "account"
    title: "Account management"
    trustedOnly: true
    description: """
                 Methods to manage the user's account.
                 """
    sections: [
      id: "account.get"
      type: "method"
      title: "Get account information"
      http: "GET /account"
      description: """
                   Retrieves the user's account information. Most account fields can also be read as events of the account streams.
                   """
      result:
        http: "200 OK"
        properties: [
          key: "account"
          type: "[account information](##{dataStructure.getDocId("account")})"
          description: """
                       The user's account information.
                       """
        ]
      examples: [
        params: {}
        result:
          account: _.omit(examples.users.one, "id", "password")
      ]

    ,

      id: "account.update"
      type: "method"
      title: "Update account information"
      http: "PUT /account"
      description: """
                   Modifies the user's account information, including the `emails` operations (see the errors below). Editable account fields can also be changed as events of the account streams.

                   From open-pryv.io 2.0.0-rc.106 each account field it writes (e.g. `:_system:language`, `:system:email`) and each entry of the emails container (`:_emails:`) its `emails` operations write notify the [scopes](#scoped-subscriptions-websockets) covering them (before, only the coarse `eventsChanged` was sent); a removed address is told as a deletion. The coarse `eventsChanged` is sent once per call that wrote, after its last write (the `add`, `remove` and `resend` operations sent none before), and not when an `emails` operation is refused before any write.
                   """
      params:
        properties: [
          key: "update"
          type: "object"
          http:
            text: "request body"
          description: """
                       New values for the account information's fields: see [account information](##{dataStructure.getDocId("account")}). All fields are optional, and only modified values must be included.
                       """
        ]
      result:
        http: "200 OK"
        properties: [
          key: "account"
          type: "[account information](##{dataStructure.getDocId("account")})"
          description: """
                       The updated account information.
                       """
        ]
      errors: [
        key: "invalid-operation"
        http: "400"
        description: """
                     The update names an account field that is not editable (`data.field`), or an `emails` operation is refused (`data.email`; see the [email verification guide](/guides/email-verification/)).
                     """
      ,
        key: "too-many-requests"
        http: "429"
        description: """
                     From open-pryv.io 2.0.0-rc.100: the changes of which address is primary run one after the other on an account (`email`, the `emails` operations `setPrimary` and `remove`, and `add` or `resend` on an account whose emails record is being created). One that waits more than 10 seconds for another, or whose turn ends before it writes, is refused, with `Retry-After: 5`. The `emails` operations of one call are applied in order: those before the refused one stay applied (an `add` and its mail). Send the rest again.
                     Also when the core's breaker of mails a caller can trigger is reached (`services.email.maxPerHour`) and the call waits for its mail, with `Retry-After`. See [rate limiting](/customer-resources/rate-limiting/).
                     """
      ,
        key: "too-many-attempts"
        http: "429"
        description: """
                     An `emails` `resend` when this account already sent verification mails to `account.emailVerification.addressesPerAccountPerDay` different addresses today (`data.reason: 'account-address-limit'`, `data.email`, `Retry-After`). An `add` past that limit is applied without its mail. See [rate limiting](/customer-resources/rate-limiting/).
                     """
      ]
      examples: [
        params:
          email: examples.users.two.email
        result:
          account: _.omit(examples.users.two, "id", "password")

      ]

    ,

      id: "account.changePassword"
      type: "method"
      title: "Change password"
      http: "POST /account/change-password"
      description: """
                   Modifies the user's password.
                   Enforces password complexity, reuse and minimum age rules if enabled (set via the corresponding platform settings).
                   """
      params:
        properties: [
          key: "oldPassword"
          type: "string"
          description: """
                       The current password.
                       """
        ,
          key: "newPassword"
          type: "string"
          description: """
                       The new password.
                       """
        ]
      result:
        http: "200 OK"
      errors: [
        key: "invalid-operation"
        http: "400"
        description: """
                     The given password does not match, cannot be changed at this time (if password minimum age rule enabled) or the new password was already used recently (if password reuse rule enabled).
                     """
      ,
        key: "invalid-parameters-format"
        http: "400"
        description: """
                     The new password does not match password complexity rules (if enabled).
                     """
      ,
        key: "too-many-attempts"
        http: "429"
        description: """
                     Too many wrong passwords for the account or from the client address: `oldPassword` is not checked until the delay runs out. Retry after the `Retry-After` header (seconds), also given as `error.data.retryAfterSeconds`. See [Limits at a glance](/customer-resources/rate-limiting/#limits-at-a-glance).
                     """
      ,
        key: "too-many-requests"
        http: "429"
        description: """
                     The server is checking too many passwords at once: the password was not changed, and the call does not count as a failed attempt. Retry after the `Retry-After` header (5 seconds), also given as `error.data.retryAfterSeconds`. From open-pryv.io 2.0.0-rc.87.
                     """
      ]
      examples: [
        params:
          oldPassword: examples.users.one.password
          newPassword: "//\\_.:o0o:._//\\"
        result: {}
      ]

    ,
      id: "account.changeUsername"
      type: "method"
      title: "Change username"
      v2Tag: true
      http: "POST /account/change-username"
      description: """
                   Changes the user's username. Requires a personal access token.

                   Every former username stays held by the account as a routable alias: nobody else can register it or take it with a change, and the account cannot take it back as its username. What was issued under the former name keeps working:

                   - **Tokens** issued before the change work under either name; [access-info](#access-info) reports the new (current) username (or the access's own `alias`, for an aliased access).
                   - **Sign-in**: [login](##{_getDocId("auth", "auth.login")}) accepts the former username in its credentials; the session opens under the new one.
                   - **High-frequency series** stored before the change are moved under the new name and are returned under either name.
                   - **Socket.IO**: sockets opened before the change are disconnected (`io server disconnect`); the client reconnects, under either name, and is notified again.
                   - **Routing**: the new name routes on every topology, including a single core that answers DNS itself.

                   The change is atomic towards other accounts: a name taken while it runs is refused (`409 item-already-exists`) before anything is written, and a change that fails part way is undone (`500 unexpected-error`, the account whole under its former name). Two changes of one account sent at once: one applies, the other answers `400 invalid-operation`.

                   The number of changes is capped by the operator setting `auth.usernameChangeLimit` (default 2; `0` disables the change); see [Username changes](##{_getDocId("account", "account.usernameChanges")}) to read the remaining allowance.
                   """
      params:
        properties: [
          key: "newUsername"
          type: "string"
          description: """
                       The new username. Must be available (not used by any account, as a username or as an alias) and not reserved. Names of the shape of an access alias (`r-` followed by 8 letters or digits) are reserved.
                       """
        ]
      result:
        http: "200 OK"
        properties: [
          key: "account"
          type: "[account](##{dataStructure.getDocId("account")})"
          description: """
                       The updated account, carrying the new username.
                       """
        ,
          key: "usernameChangesRemaining"
          type: "number"
          description: """
                       How many further username changes the user may perform.
                       """
        ,
          key: "warnings"
          type: "array of objects"
          description: """
                       The steps of the change that did not complete, as `{ step, message }`. The change itself stands: these steps do not undo it. Always present, empty when every step completed.
                       """
          properties: [
            key: "step"
            type: "`access-index`|`hf-series`|`webhooks`|`oauth-testers`"
            description: """
                         `access-index`: the breach-scope index rows of the accesses still name the former username (repaired by the next resync of that index). `hf-series`: high-frequency series kept under a former username could not be moved (they are moved at the next username change, or by the operator). `webhooks`: the webhooks could not be moved to the new username (they run under it again at the next start of the webhooks service). `oauth-testers` (from open-pryv.io 2.0.0-rc.94, upcoming): the new name could not replace the former one in the tester lists of OAuth applications ([set an app's testers](#methods-oauth-apps-oauthApps-setTesters)); their owners list it again (the former name stays an alias of the account, so no other account can take it).
                         """
          ,
            key: "message"
            type: "string"
            description: """
                         A human-readable description of what did not complete.
                         """
          ]
        ]
      errors: [
        key: "invalid-operation"
        http: "400"
        description: """
                     The new username equals the current one, is reserved, the per-user change limit has been reached (`data: { usernameChangesUsed, usernameChangesLimit }`; `auth.usernameChangeLimit: 0` refuses every change this way), another change of the account is running, or the current username could not be kept as an alias.
                     """
      ,
        key: "item-already-exists"
        http: "409"
        description: """
                     The requested username is already taken by another account or alias, including a name taken while the change was running (nothing is written then).
                     """
      ,
        key: "unexpected-error"
        http: "500"
        description: """
                     A storage failure part way through the change. The steps made are undone: the account stays whole under its former username and the new name is free.
                     """
      ,
        key: "forbidden"
        http: "403"
        description: """
                     The request was not made with a personal access token.
                     """
      ]
      examples: [
        params:
          newUsername: "ada-lovelace"
        result:
          account:
            username: "ada-lovelace"
            email: "ada@pryv.io"
            language: "en"
          usernameChangesRemaining: 1
          warnings: []
      ]

    ,
      id: "account.usernameChanges"
      type: "method"
      title: "Username changes"
      v2Tag: true
      http: "GET /account/username-changes"
      description: """
                   Returns how many username changes the user has performed, the operator-configured limit, and how many remain. Requires a personal access token.
                   """
      params:
        properties: []
      result:
        http: "200 OK"
        properties: [
          key: "usernameChangesUsed"
          type: "number"
          description: """
                       How many username changes have already been performed.
                       """
        ,
          key: "usernameChangesLimit"
          type: "number"
          description: """
                       The maximum number of changes allowed (operator setting, default 2).
                       """
        ,
          key: "usernameChangesRemaining"
          type: "number"
          description: """
                       How many further changes the user may perform.
                       """
        ]
      examples: [
        params: {}
        result:
          usernameChangesUsed: 1
          usernameChangesLimit: 2
          usernameChangesRemaining: 1
      ]

    ,
      id: "account.externalIds.claim"
      type: "method"
      title: "Claim an external id"
      v2Tag: true
      http: "POST /account/external-ids"
      description: """
                   Links a third-party record id (an EHR patient id, for example) to the account, in a namespace registered by the platform administrator. Requires a personal access token. See the [External ids guide](/customer-resources/external-ids/).

                   The caller never sends the record id. It sends a blinded value, `HMAC(K_namespace, recordId)`, computed with its own namespace key, which never reaches the platform. An id belongs to at most one account on the whole platform, and an account holds at most one id per namespace: to change it, use [replace an external id](##{_getDocId("account", "account.externalIds.replace")}).

                   Claims are within a budget per client address (an IPv4 address, or the /64 of an IPv6 address), kept by each core and shared with the [external id lookup](/reference-system/#get-core-holding-an-external-id): at most 10 lookups or refused claims in a one-minute window opened by the first. A refused claim (`409`) counts, a successful one does not. An address over the budget is refused before the claim runs.

                   From open-pryv.io 2.0.0-rc.100 (**behaviour change**) the refusals count whatever the transport (HTTP, a [batch call](#call-batch), socket.io; before, on the HTTP route only), and also per account: at most 10 refused claims a minute per account, past which its claims are refused `429` the same way. Two consequences to plan for:

                   - **A shared address.** Users behind one NAT, or a bridge server claiming for many accounts, share the address budget: ten lookups or refusals from that address refuse every claim from it, successful ones included, for up to a minute. Retry after `Retry-After`.
                   - **A concurrent burst.** Claims sent at the same time each pass the check before any refusal is counted, so a burst can exceed 10 by its concurrency.
                   """
      params:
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
                       The blinded value of the record id: base64url without padding, 16 to 64 bytes once decoded (an HMAC-SHA-256 gives 32 bytes). Handle it like a secret: until an account claims it, holding it is what lets an account claim the id.
                       """
        ]
      result: [
        title: "Result: linked now"
        http: "201 Created"
        properties: [
          key: "externalId"
          type: "[external id](##{dataStructure.getDocId("external-id")})"
          description: """
                       The id now linked to the account (namespace and claim date, never the value).
                       """
        ]
      ,
        title: "Result: already linked"
        http: "200 OK"
        description: """
                     The account already holds that exact value in the namespace: nothing changes (the call is idempotent).
                     """
        properties: [
          key: "externalId"
          type: "[external id](##{dataStructure.getDocId("external-id")})"
          description: """
                       The id the account holds, with its original claim date.
                       """
        ]
      ]
      errors: [
        key: "invalid-parameters-format"
        http: "400"
        description: """
                     The namespace is unknown, or the blinded value is malformed. The error never echoes the value.
                     """
      ,
        key: "forbidden"
        http: "403"
        description: """
                     The request was not made with a personal access token (an app or a shared access is refused).
                     """
      ,
        key: "external-id-already-claimed"
        http: "409"
        description: """
                     The id cannot be linked; `data: { namespace, reason }`. `reason` is `value-taken` when another account, on any core, holds the id (the error never says which), or `namespace-taken` when this account already holds another id in the namespace (use replace).
                     """
      ,
        key: "too-many-attempts"
        http: "429"
        description: """
                     More than 10 lookups or refused claims within one minute from this client address on this core, or (from open-pryv.io 2.0.0-rc.100) more than 10 refused claims within one minute for this account. The claim is not run. Retry after the `Retry-After` header (seconds), also given as `error.data.retryAfterSeconds`.
                     """
      ]
      examples: [
        params:
          namespace: "clinic-ehr"
          blindedValue: "5axJiZtfRrrFmLoDoJc9LWUadGJBz-ByjoE8SAAHBz4"
        resultHTTP: "201 Created"
        result:
          externalId:
            namespace: "clinic-ehr"
            claimedAt: timestamp.now()
      ]

    ,
      id: "account.externalIds.list"
      type: "method"
      title: "List external ids"
      v2Tag: true
      http: "GET /account/external-ids"
      description: """
                   Lists the external ids linked to the account, one per namespace. Requires a personal access token. A blinded value is never returned.
                   """
      params:
        properties: []
      result:
        http: "200 OK"
        properties: [
          key: "externalIds"
          type: "array of [external ids](##{dataStructure.getDocId("external-id")})"
          description: """
                       The account's ids, sorted by namespace. Empty when the account holds none.
                       """
        ]
      errors: [
        key: "forbidden"
        http: "403"
        description: """
                     The request was not made with a personal access token.
                     """
      ]
      examples: [
        params: {}
        result:
          externalIds: [
            namespace: "clinic-ehr"
            claimedAt: timestamp.now("-2d")
          ]
      ]

    ,
      id: "account.externalIds.replace"
      type: "method"
      title: "Replace an external id"
      v2Tag: true
      http: "PUT /account/external-ids/{namespace}"
      description: """
                   Replaces the account's id in the namespace with a new one: the new id is linked, then the old one is released. Requires a personal access token. When the account holds nothing in the namespace, it behaves as [claim an external id](##{_getDocId("account", "account.externalIds.claim")}); when it already holds that exact value, nothing changes.

                   Within the same budgets as the claim (per address and, from open-pryv.io 2.0.0-rc.100, per account, whatever the transport): a refused replace (`409`) counts.
                   """
      params:
        properties: [
          key: "namespace"
          type: "string"
          http:
            text: "set in request path"
          description: """
                       The namespace of the id.
                       """
        ,
          key: "blindedValue"
          type: "string"
          description: """
                       The new blinded value, in the same format as for the claim.
                       """
        ]
      result:
        http: "200 OK"
        properties: [
          key: "externalId"
          type: "[external id](##{dataStructure.getDocId("external-id")})"
          description: """
                       The id now linked to the account.
                       """
        ]
      errors: [
        key: "invalid-parameters-format"
        http: "400"
        description: """
                     The namespace is unknown, or the blinded value is malformed. The error never echoes the value.
                     """
      ,
        key: "forbidden"
        http: "403"
        description: """
                     The request was not made with a personal access token.
                     """
      ,
        key: "external-id-already-claimed"
        http: "409"
        description: """
                     Another account holds the new id (`data: { namespace, reason: "value-taken" }`). The account keeps its old id.
                     """
      ,
        key: "too-many-attempts"
        http: "429"
        description: """
                     More than 10 lookups or refused claims within one minute from this client address on this core, or (from open-pryv.io 2.0.0-rc.100) more than 10 refused claims within one minute for this account. Retry after the `Retry-After` header (seconds).
                     """
      ]
      examples: [
        params:
          namespace: "clinic-ehr"
          blindedValue: "jR7fXv-DjM1dUgHIfs6GlFoQV4XlWyMGD3rbRT0eA5Y"
        result:
          externalId:
            namespace: "clinic-ehr"
            claimedAt: timestamp.now()
      ]

    ,
      id: "account.externalIds.release"
      type: "method"
      title: "Release an external id"
      v2Tag: true
      http: "DELETE /account/external-ids/{namespace}"
      description: """
                   Unlinks the account's id in the namespace. The id can then be claimed again, by any account. Requires a personal access token. Idempotent: the answer is the same when the account held nothing in the namespace.
                   """
      params:
        properties: [
          key: "namespace"
          type: "string"
          http:
            text: "set in request path"
          description: """
                       The namespace of the id to release.
                       """
        ]
      result:
        http: "200 OK"
        properties: [
          key: "released"
          type: "boolean"
          description: """
                       Always `true`.
                       """
        ]
      errors: [
        key: "invalid-parameters-format"
        http: "400"
        description: """
                     The namespace is unknown.
                     """
      ,
        key: "forbidden"
        http: "403"
        description: """
                     The request was not made with a personal access token.
                     """
      ]
      examples: [
        params:
          namespace: "clinic-ehr"
        result:
          released: true
      ]

    ,
      id: "account.addressAliases.create"
      type: "method"
      title: "Create an address alias"
      v2Tag: true
      http: "POST /account/address-aliases"
      description: """
                   Mints an address alias of the account: a name other than its username, `a-` followed by 8 lower-case letters or digits, chosen by the server (nothing is taken from the request). Requires a personal access token.

                   An address alias is an address of the account like its username: the platform routes `https://<alias>.<domain>/` to the account's core. The owner gives it to an app instead of the username, for instance as the base of a [per-user resource](/customer-resources/auth-oauth2/#per-user-resource-addresses); an OAuth consent at that address makes the app's grant adopt it, so the app knows the account by that name only and its tokens are used at that address only. One grant per address alias. An account holds at most 10.
                   """
      params:
        properties: []
      result:
        http: "201 Created"
        properties: [
          key: "addressAlias"
          type: "object"
          description: """
                       The new alias: `alias`, `apiEndpoint` (the account's API at that name, without a token) and `heldBy` (`null`: no access holds it yet).
                       """
        ]
      errors: [
        key: "invalid-operation"
        http: "400"
        description: """
                     The account holds 10 address aliases already (`data.addressAliasesLimit`), or as many aliases of any kind as the platform allows (`data.maxAliasesPerAccount`).
                     """
      ,
        key: "invalid-parameters-format"
        http: "400"
        description: """
                     The request carries a parameter (an alias value, for instance).
                     """
      ,
        key: "forbidden"
        http: "403"
        description: """
                     The request was not made with a personal access token.
                     """
      ]
      examples: [
        params: {}
        result:
          addressAlias:
            alias: "a-7k2m9q4x"
            apiEndpoint: "https://a-7k2m9q4x.pryv.me/"
            heldBy: null
      ]

    ,
      id: "account.addressAliases.list"
      type: "method"
      title: "List the address aliases"
      v2Tag: true
      http: "GET /account/address-aliases"
      description: """
                   Lists the account's address aliases, with the access that holds each one. Requires a personal access token.
                   """
      params:
        properties: []
      result:
        http: "200 OK"
        properties: [
          key: "addressAliases"
          type: "array of objects"
          description: """
                       One per address alias: `alias`, `apiEndpoint` (the account's API at that name, without a token) and `heldBy`: `null` while no access holds it, else `{ accessId, clientId }`, the access that holds it (in practice the OAuth grant that adopted it) and, for a grant, its client.
                       """
        ,
          key: "addressAliasesLimit"
          type: "number"
          description: """
                       The most address aliases an account may hold: 10.
                       """
        ]
      errors: [
        key: "forbidden"
        http: "403"
        description: """
                     The request was not made with a personal access token.
                     """
      ]
      examples: [
        params: {}
        result:
          addressAliases: [
            alias: "a-7k2m9q4x"
            apiEndpoint: "https://a-7k2m9q4x.pryv.me/"
            heldBy:
              accessId: "ckuvfszyz0004p1ld8ho9vk1b"
              clientId: "health-app"
          ,
            alias: "a-p3n8w1rz"
            apiEndpoint: "https://a-p3n8w1rz.pryv.me/"
            heldBy: null
          ]
          addressAliasesLimit: 10
      ]

    ,
      id: "account.addressAliases.delete"
      type: "method"
      title: "Delete an address alias"
      v2Tag: true
      http: "DELETE /account/address-aliases/{alias}"
      description: """
                   Releases the name (it reaches the account no more; a consent adopting it at that moment is refused), then withdraws the grant that holds it, if any: its sessions end, its refresh tokens stop working, the app must ask again. Requires a personal access token.

                   Withdrawing the grant otherwise (deleting its access) releases its address alias too. A grant that expired, or that predates its client's revoke, is replaced at the app's next consent without releasing the alias.
                   """
      params:
        properties: [
          key: "alias"
          type: "string"
          http:
            text: "set in request path"
          description: """
                       The address alias to delete.
                       """
        ]
      result:
        http: "200 OK"
        properties: [
          key: "addressAliasDeletion"
          type: "object"
          description: """
                       `{ alias }`: the deleted alias.
                       """
        ,
          key: "relatedDeletions"
          type: "array of objects"
          description: """
                       `{ id }` of each access deleted with it (the grant that held it and its sessions).
                       """
        ]
      errors: [
        key: "forbidden"
        http: "403"
        description: """
                     The request was not made with a personal access token.
                     """
      ,
        key: "unknown-resource"
        http: "404"
        description: """
                     `alias` is not an address alias of this account.
                     """
      ]
      examples: [
        params:
          alias: "a-7k2m9q4x"
        result:
          addressAliasDeletion:
            alias: "a-7k2m9q4x"
          relatedDeletions: [
            id: "ckuvfszyz0004p1ld8ho9vk1b"
          ]
      ]

    ,
      id: "account.getAutoDeletion"
      type: "method"
      title: "Get auto-deletion"
      v2Tag: true
      http: "GET /account/auto-deletion"
      description: """
                   Returns the account's auto-deletion schedule: the policy in effect and where it comes from, the holder's own setting, the latest use of the account, the deletion date and the reminders. Requires a personal access token; a delegate's token may read it (but not [change it](##{_getDocId("account", "account.setAutoDeletion")})). Reading it is a use of the account, like any call, except while the account is suspended.

                   An account can be deleted at a date its holder chose, or after a period without use, chosen by the holder or preset by the platform. By default a platform has no preset: accounts are never deleted unless their holder asks. A platform preset covers only plain accounts that have an email address (not group accounts, not accounts under a delegation), and its clock starts the first time it applies to the account. Reminder mails are sent before the deletion (by default 60, 30, 7 and 1 day before), and no account is deleted less than the platform's minimum notice (by default 7 days) after its first notice. See [Account auto-deletion](/customer-resources/account-auto-deletion/) for the platform settings.

                   From open-pryv.io 2.0.0-rc.106, a platform may set a grace period (`features.autoDeletion.suspensionGraceDays` in [service info](#service-info)): at the deadline the account is then suspended (`suspended`, `eraseAt`) instead of erased, and erased at the end of the grace unless [reactivated](##{_getDocId("account", "account.reactivate")}). A suspended account still answers this method, on its HTTP route only (not in a [batch call](#methods-callBatch) nor over socket.io).

                   Available when [service info](#service-info) advertises `features.autoDeletion`; otherwise both methods answer `unavailable-method`.
                   """
      params:
        properties: []
      result: _autoDeletionResult
      errors: [
        key: "forbidden"
        http: "403"
        description: """
                     The request was not made with a personal access token.
                     """
      ,
        key: "unavailable-method"
        http: "451"
        description: """
                     The platform has turned the feature off.
                     """
      ]
      examples: [
        title: "An account the holder asked to delete after one year without use"
        params: {}
        result:
          autoDeletion:
            effective:
              source: "user"
              mode: "inactivity"
              inactivityDays: 365
              action: "delete"
            setting:
              mode: "inactivity"
              inactivityDays: 365
              action: "delete"
              updatedAt: timestamp.now("-30d")
            lastActivity:
              personal: timestamp.now("-2d")
              app: timestamp.now("-1h")
              delegate: null
              max: timestamp.now("-2d")
              by: "owner"
            deadline: timestamp.now("+363d")
            deleteAt: timestamp.now("+363d")
            deadlineReason: "inactivity"
            nextReminderAt: timestamp.now("+303d")
            remindersSent: []
            blocked: null
            mail: "available"
            bounds:
              minDays: 90
              maxDays: 3650
              minLeadDays: 14
            userOverride: true
            allowUserOptOut: true
            actions: ["delete"]
      ]

    ,
      id: "account.setAutoDeletion"
      type: "method"
      title: "Set auto-deletion"
      v2Tag: true
      http: "PUT /account/auto-deletion"
      description: """
                   Sets when the account is deleted. Requires a personal access token of the account's own sign-in: a delegate's token is refused, even with the password. Answers the schedule under the new setting, as [get auto-deletion](##{_getDocId("account", "account.getAutoDeletion")}) does.

                   - `mode: "date"` deletes the account at `date`; `mode: "inactivity"` after `inactivityDays` days without use; `mode: "never"` never; `mode: "default"` removes the holder's setting, and the platform's policy (its preset, or none) applies again.
                   - **Password.** A change that arms a schedule or brings the deletion nearer needs the account password in `password`: from no schedule to a date or a period, a shorter period, an earlier date, a switch between `date` and `inactivity`, or back to a platform preset nearer than the holder's own setting. Clearing the schedule or moving the deletion later needs none. The change is judged on the policy in effect, not on the holder's setting alone: leaving `never` for the platform's preset (`mode: "default"`) arms a schedule and needs the password. Wrong passwords count like failed sign-ins.
                   - **What the platform allows** (see `bounds`, `userOverride`, `allowUserOptOut` and `actions` in the answer, and `features.autoDeletion` in [service info](#service-info)): `inactivityDays` between `minDays` and `maxDays` (by default 90 to 3650), a `date` at least `minLeadDays` days from now (by default 14), a chosen date or period only when `userOverride` is true, `never` while a platform preset covers the account only when `allowUserOptOut` is true, `inactivity` only where the platform records account use (`features.autoDeletion.triggers`). The `delete` action is offered only where the holder may delete the account themselves (platform setting `user-account.delete` with `personalToken`): nobody schedules what they could not do directly.
                   - **No reminder possible.** On an account that has no email address, or on a platform that sends no mail, a date or a period is accepted only with `acknowledgeNoReminders: true`.
                   - **Confirmation.** Every change, clearing included, is confirmed by a mail to the account's email address; that mail is the first notice of a schedule. A mail that fails does not fail the change.
                   - **Transfer.** With `action: "transfer"` the account is not deleted at the deadline: a claim window opens, the beneficiary is mailed a claim link and becomes the account's controller ([account delegation](/guides/account-delegation/)) by claiming it with [transfer claim](##{_getDocId("account", "account.transferClaim")}). Setting or changing a transfer (beneficiary, `fallback`, `notifyBeneficiary`, name or date of birth) needs the password, and so does going from `transfer` to `delete`. With `notifyBeneficiary: "atSetup"` the beneficiary is mailed at once, with a link to [decline](##{_getDocId("account", "account.transferDecline")}). In `inactivity` mode, use of the account before a claim cancels the transfer and restarts the clock. At the end of the window without a claim, `fallback` applies: `keep` leaves the account (the setting becomes `never`, or the platform's policy where opting out is not allowed), `delete` erases it as a scheduled deletion would. See [Account auto-deletion](/customer-resources/account-auto-deletion/#transfer-to-a-beneficiary).
                   """
      params:
        properties: [
          key: "mode"
          type: "`default`|`never`|`date`|`inactivity`"
          description: """
                       The setting: `date`, `inactivity`, `never`, or `default` to follow the platform's policy.
                       """
        ,
          key: "date"
          type: "string"
          optional: true
          description: """
                       With `mode: "date"` (required then, refused otherwise): an ISO-8601 instant with a time and an offset or `Z`, for example `2027-06-01T23:59:59+02:00`. A date alone (`2027-06-01`) is refused: it is a different instant in every timezone. To let a user pick a day, convert it to an instant on the client (the end of that day in the user's timezone, say). Answered as a timestamp.
                       """
        ,
          key: "inactivityDays"
          type: "number"
          optional: true
          description: """
                       With `mode: "inactivity"` (required then, refused otherwise): the period without use after which the account is deleted, a whole number of days.
                       """
        ,
          key: "action"
          type: "`delete`|`transfer`"
          optional: true
          description: """
                       With `date` or `inactivity`: what happens at the deadline, `delete` (default) or `transfer`; an action the platform does not offer is refused.
                       """
        ,
          key: "transfer"
          type: "object"
          optional: true
          description: """
                       With `action: "transfer"` (refused otherwise): `email` (required, the beneficiary's address, not the account's own), `notifyBeneficiary` (required: `atSetup` mails the beneficiary now with a decline link, `atTrigger` only when the transfer starts), `fallback` (required: `delete` or `keep`, what happens without a claim; `delete` only where the holder may delete the account), and optionally `name` and `dateOfBirth` (`YYYY-MM-DD`). Name and date of birth are only used by the platform operator to identify a beneficiary the email cannot reach; they are stored encrypted, never answered, and erased when the transfer ends. Sending either replaces both (`""` and `""` remove them); sending neither keeps them for the same beneficiary.
                       """
        ,
          key: "acknowledgeNoReminders"
          type: "`true`"
          optional: true
          description: """
                       Required to set a date or a period on an account that cannot receive reminders (`mail` other than `available`).
                       """
        ,
          key: "password"
          type: "string"
          optional: true
          description: """
                       The account password, required when the change arms a schedule or brings the deletion nearer.
                       """
        ]
      result: _autoDeletionResult
      errors: [
        key: "invalid-parameters-format"
        http: "400"
        description: """
                     A parameter is malformed or unknown: `date` is not an instant with a time and an offset, or `date` / `inactivityDays` is missing for its mode or given with another one, or `transfer` without `action: "transfer"` and a date or a period (`data.param` names it).
                     """
      ,
        key: "auto-deletion-transfer-invalid"
        http: "400"
        description: """
                     The `transfer` settings are not valid; `data.param` names the field (`email`, `notifyBeneficiary`, `fallback`, `dateOfBirth`).
                     """
      ,
        key: "auto-deletion-out-of-bounds"
        http: "400"
        description: """
                     `inactivityDays` is outside the platform's range, or `date` is nearer than `minLeadDays`; `data` names the parameter (`param`) and the bound (`minDays` and `maxDays`, or `minLeadDays`).
                     """
      ,
        key: "auto-deletion-no-email"
        http: "400"
        description: """
                     No reminder can reach the account (`data.reason`: `no-email`, or `mail-not-configured`): send `acknowledgeNoReminders: true` to set it anyway.
                     """
      ,
        key: "forbidden"
        http: "403"
        description: """
                     The request was not made with a personal access token.
                     """
      ,
        key: "auto-deletion-delegate-refused"
        http: "403"
        description: """
                     The request was made with a delegate's token: only the account's own sign-in changes the setting.
                     """
      ,
        key: "account-suspended"
        http: "403"
        description: """
                     From open-pryv.io 2.0.0-rc.106: the account is suspended before its erasure; [reactivate](##{_getDocId("account", "account.reactivate")}) it first.
                     """
      ,
        key: "auto-deletion-password-required"
        http: "403"
        description: """
                     The change arms a schedule or brings the deletion nearer: send the account password in `password`.
                     """
      ,
        key: "auto-deletion-wrong-password"
        http: "403"
        description: """
                     The password does not match; nothing was changed.
                     """
      ,
        key: "auto-deletion-opt-out-not-allowed"
        http: "403"
        description: """
                     `never` while a platform preset covers the account, on a platform that does not allow opting out (`allowUserOptOut: false`).
                     """
      ,
        key: "auto-deletion-override-not-allowed"
        http: "403"
        description: """
                     The platform does not let the holder choose: `data.reason` is `user-override-disabled` (no date or period may be chosen) or `inactivity-unavailable` (the platform does not record account use, so only a date can be set).
                     """
      ,
        key: "auto-deletion-action-not-allowed"
        http: "403"
        description: """
                     The action is not offered on this platform; `data: { action, available }`.
                     """
      ,
        key: "too-many-attempts"
        http: "429"
        description: """
                     Too many wrong passwords for the account or from the client address. Retry after the `Retry-After` header (seconds).
                     """
      ,
        key: "too-many-requests"
        http: "429"
        description: """
                     The server is checking too many passwords at once: the `password` was not checked and nothing was changed, and the call does not count as a failed attempt. Retry after the `Retry-After` header (5 seconds). From open-pryv.io 2.0.0-rc.87.
                     """
      ,
        key: "unavailable-method"
        http: "451"
        description: """
                     The platform has turned the feature off.
                     """
      ]
      examples: [
        title: "Deletion at a fixed date (arming a schedule: the password is required)"
        params:
          mode: "date"
          date: "2027-06-01T23:59:59+02:00"
          password: examples.users.one.password
        result:
          autoDeletion:
            effective:
              source: "user"
              mode: "date"
              date: 1811887199
              action: "delete"
            setting:
              mode: "date"
              date: 1811887199
              action: "delete"
              updatedAt: timestamp.now()
            lastActivity:
              personal: timestamp.now()
              app: null
              delegate: null
              max: timestamp.now()
              by: "owner"
            deadline: 1811887199
            deleteAt: 1811887199
            deadlineReason: "date"
            nextReminderAt: 1811887199 - 60 * 24 * 3600
            remindersSent: []
            blocked: null
            mail: "available"
            bounds:
              minDays: 90
              maxDays: 3650
              minLeadDays: 14
            userOverride: true
            allowUserOptOut: true
            actions: ["delete"]
      ,
        title: "Back to the platform's policy (moving the deletion later: no password)"
        params:
          mode: "default"
        result:
          autoDeletion:
            effective:
              source: "none"
              mode: "never"
              action: "delete"
            setting: null
            lastActivity:
              personal: timestamp.now()
              app: null
              delegate: null
              max: timestamp.now()
              by: "owner"
            deadline: null
            deleteAt: null
            deadlineReason: null
            nextReminderAt: null
            remindersSent: []
            blocked: null
            mail: "available"
            bounds:
              minDays: 90
              maxDays: 3650
              minLeadDays: 14
            userOverride: true
            allowUserOptOut: true
            actions: ["delete"]
      ]

    ,
      id: "account.reactivate"
      type: "method"
      title: "Reactivate"
      v2Tag: true
      http: "POST /account/auto-deletion/reactivate"
      description: """
                   From open-pryv.io 2.0.0-rc.106. Lifts the suspension of an account [suspended before its erasure](/customer-resources/account-auto-deletion/#suspension-before-erasure) (`suspended: true` in [get auto-deletion](##{_getDocId("account", "account.getAutoDeletion")})). Requires a personal access token; no password, since it only moves the erasure later. Signing in alone does not reactivate an account: call this method once signed in. A suspended account answers it on its HTTP route only (not in a [batch call](#methods-callBatch) nor over socket.io).

                   The schedule restarts from now: an `inactivity` schedule with its full period and reminders; a date the holder chose has passed, so that setting is removed (`reactivated.dateCleared: true`) and the platform's policy applies afresh (its preset, or none). A delegate's token may reactivate an `inactivity` schedule, not a date the holder chose. The change is confirmed by a mail to the account's address. A successful reactivation counts as use of the account. The call answers after about half a second (more when an erasure record exists; it checks that the suspension was not written back meanwhile): show it as pending. Answers the schedule, as [get auto-deletion](##{_getDocId("account", "account.getAutoDeletion")}) does, with `reactivated`.
                   """
      params:
        properties: []
      result:
        http: "200 OK"
        properties: _autoDeletionResult.properties.concat([
          {
            key: "reactivated"
            type: "object"
            description: """
                         `dateCleared`: `true` when the holder's own date was removed (it had passed), `false` otherwise.
                         """
          }
        ])
      errors: [
        key: "invalid-operation"
        http: "400"
        description: """
                     `data.reason`: `not-suspended` (the account is not suspended), or `erasure-in-progress` (the erasure has started; it cannot be stopped).
                     """
      ,
        key: "forbidden"
        http: "403"
        description: """
                     The request was not made with a personal access token.
                     """
      ,
        key: "auto-deletion-delegate-refused"
        http: "403"
        description: """
                     The request was made with a delegate's token and the account was suspended at a date its holder chose: only the account's own sign-in reactivates it.
                     """
      ,
        key: "unavailable-method"
        http: "451"
        description: """
                     The platform has turned account auto-deletion off.
                     """
      ]
      examples: [
        title: "Reactivating an account suspended after one year without use"
        params: {}
        result:
          autoDeletion:
            username: examples.users.one.username
            effective:
              source: "user"
              mode: "inactivity"
              inactivityDays: 365
              action: "delete"
            setting:
              mode: "inactivity"
              inactivityDays: 365
              action: "delete"
              updatedAt: timestamp.now("-400d")
            lastActivity:
              personal: timestamp.now("-370d")
              app: null
              delegate: null
              max: timestamp.now("-370d")
              by: "owner"
            deadline: timestamp.now("+365d")
            deleteAt: timestamp.now("+365d")
            deadlineReason: "inactivity"
            nextReminderAt: timestamp.now("+305d")
            remindersSent: []
            blocked: null
            mail: "available"
            bounds:
              minDays: 90
              maxDays: 3650
              minLeadDays: 14
            userOverride: true
            allowUserOptOut: true
            actions: ["delete"]
            suspended: false
            suspendedAt: null
            eraseAt: null
          reactivated:
            dateCleared: false
      ]

    ,

      id: "account.getGroupSettings"
      type: "method"
      title: "Get group settings"
      v2Tag: true
      http: "GET /account/group-settings"
      description: """
                   Returns the settings of a [group account](/guides/group-accounts/): what a member's chat reply discloses to the patient (`memberAttribution`). From open-pryv.io 2.0.0-rc.99. Requires a personal access token: the account owner's, or a delegate administrator's ([account delegation](/guides/account-delegation/)); a membership, an app or a shared access is refused. Any account may read it: an account that never set it, a group or not, answers the default.
                   """
      params:
        properties: []
      result:
        http: "200 OK"
        properties: [
          key: "groupSettings"
          type: "object"
          description: """
                       The settings in effect.
                       """
          properties: [
            key: "memberAttribution"
            type: "`member`|`pseudonym`|`none`"
            description: """
                         What a member's chat reply carries to the patient in `content.sentBy`: `member` (the default, also for a group that never set it) the member's `{ username, host }`; `pseudonym` a stable pseudonym of the member within the group, `{ pseudonym }`; `none` nothing. A stored value this release does not know reads as `none`. See [What a reply discloses](/guides/group-accounts/#what-a-reply-discloses-memberattribution).
                         """
          ]
        ]
      errors: [
        key: "forbidden"
        http: "403"
        description: """
                     The request was not made with a personal access token (the owner's or a delegate administrator's).
                     """
      ]
      examples: [
        params: {}
        result:
          groupSettings:
            memberAttribution: "member"
      ]

    ,

      id: "account.setGroupSettings"
      type: "method"
      title: "Set group settings"
      v2Tag: true
      http: "PUT /account/group-settings"
      description: """
                   Sets what a member's chat reply discloses to the patient, for a [group account](/guides/group-accounts/). From open-pryv.io 2.0.0-rc.99. Requires a personal access token: the account owner's, or a delegate administrator's; a membership, an app or a shared access is refused. The call is audited, and every change is kept as a version of the setting (with the access that made it). It may be set before the group has any member.

                   The mode is applied when a member writes a reply and recorded on the group's copy of that message; delivery, retries included, follows that record, so a change applies to new messages only. A setting that cannot be read when a member writes refuses the write (`500 unexpected-error`) rather than disclose more.

                   Before setting `pseudonym`, check that the event-types catalogue in force on the platform describes `sentBy.pseudonym` (catalogue 1.6.0): a patient core of an earlier release that validates against an older catalogue refuses the pseudonym, and the group's core then sends the message once more without `sentBy`.
                   """
      params:
        properties: [
          key: "memberAttribution"
          type: "`member`|`pseudonym`|`none`"
          description: """
                       `member`: the patient receives `sentBy: { username, host }`, the member's account. `pseudonym`: the patient receives `sentBy: { pseudonym }`, `mp_` and 22 base64url characters, the same for one member across the group's patients and unrelated between groups. `none`: the patient receives no `sentBy`. The group's own copy always keeps the member's account.
                       """
        ]
      result:
        http: "200 OK"
        properties: [
          key: "groupSettings"
          type: "object"
          description: """
                       The settings in effect after the change, as [get group settings](##{_getDocId("account", "account.getGroupSettings")}) answers them.
                       """
          properties: [
            key: "memberAttribution"
            type: "`member`|`pseudonym`|`none`"
            description: """
                         The mode now in effect.
                         """
          ]
        ]
      errors: [
        key: "invalid-parameters-format"
        http: "400"
        description: """
                     `memberAttribution` is missing or not one of the three modes, or the request carries another parameter.
                     """
      ,
        key: "forbidden"
        http: "403"
        description: """
                     The request was not made with a personal access token (the owner's or a delegate administrator's).
                     """
      ]
      examples: [
        params:
          memberAttribution: "pseudonym"
        result:
          groupSettings:
            memberAttribution: "pseudonym"
      ]

    ,

      id: "account.transferClaim"
      type: "method"
      title: "Claim a transferred account"
      v2Tag: true
      http: "POST /account/auto-deletion/transfer-claim"
      description: """
                   Claims an account its holder set to be transferred, with the token of the claim link mailed to the beneficiary (no access token: the link is the credential). Called on the core of the account being transferred (the username in the link), with `claimant`: the account, on any core of the platform, that takes over. Not available inside a batch call. This method requires that the `appId` and `Origin` (or `Referer`) header comply with the [trusted app verification](##{basics.getDocId("trusted-apps-verification")}).

                   The first claim binds the transfer to `claimant` and sends it a delegation invite on the holder's behalf (`status: "invited"`). The claimant accepts it with [accept attach](/guides/account-delegation/) (`delegations.acceptAttach`) on its own core, signed in to its own account; the next claim then completes the transfer (`status: "completed"`): the claimant controls the account, the holder's auto-deletion setting is cleared, the beneficiary's name and date of birth are erased, and both are mailed. A repeat by the same account answers the same; an invite that expired inside the window is sent again; a claimant that already controls the account completes the transfer at once.

                   A valid link always proceeds. Claims with a wrong link count on the client address's budget of failed secrets (as wrong passwords do) and are reported to the holder (`transfer.failedClaims`); they refuse nothing else.
                   """
      params:
        properties: [
          key: "appId"
          type: "string"
          description: """
                       Your app's unique identifier.
                       """
        ,
          key: "token"
          type: "string"
          description: """
                       The token of the claim link.
                       """
        ,
          key: "claimant"
          type: "string"
          description: """
                       The username of the account taking over.
                       """
        ]
      result:
        http: "200 OK"
        properties: [
          key: "transfer"
          type: "object"
          description: """
                       `{ status, username }`: `status` is `invited` (accept the invite on the claimant's core, then claim again) or `completed`; `username` is the transferred account.
                       """
        ]
      errors: [
        key: "auto-deletion-transfer-invalid-link"
        http: "403"
        description: """
                     The token is not valid (unknown, replaced by a newer transfer, or the transfer was cancelled or declined). One answer for all cases.
                     """
      ,
        key: "auto-deletion-transfer-claimed"
        http: "409"
        description: """
                     Another account already claimed this transfer.
                     """
      ,
        key: "auto-deletion-transfer-expired"
        http: "410"
        description: """
                     The claim window has ended.
                     """
      ,
        key: "too-many-attempts"
        http: "429"
        description: """
                     Too many failed secrets from the client address. Retry after the `Retry-After` header (seconds).
                     """
      ]
      examples: [
        params:
          appId: "my-app-id"
          token: "Zc1tPa6iKqZp7oF2b0p3jw0K6RkzN1mWl8E2u3V4x5Y"
          claimant: examples.users.two.username
        result:
          transfer:
            status: "invited"
            username: examples.users.one.username
      ]

    ,

      id: "account.transferDecline"
      type: "method"
      title: "Decline a transfer"
      v2Tag: true
      http: "POST /account/auto-deletion/transfer-decline"
      description: """
                   Declines a transfer, with the token of the decline link mailed to the beneficiary (no access token: the link is the credential). Not available inside a batch call; same trusted app verification as [claim](##{_getDocId("account", "account.transferClaim")}). The holder is mailed and the holder's `fallback` applies: before the deadline the setting becomes a deletion on the same schedule (`delete`) or `never` (`keep`); during the claim window the account is kept at once, or erased at the platform's next pass. Declining again answers the same.
                   """
      params:
        properties: [
          key: "appId"
          type: "string"
          description: """
                       Your app's unique identifier.
                       """
        ,
          key: "token"
          type: "string"
          description: """
                       The token of the decline link.
                       """
        ]
      result:
        http: "200 OK"
        properties: [
          key: "declined"
          type: "`true`"
          description: """
                       The transfer is declined.
                       """
        ]
      errors: [
        key: "auto-deletion-transfer-invalid-link"
        http: "403"
        description: """
                     The token is not valid, or the transfer can no longer be declined. A beneficiary who already claimed may still decline: the delegation invite is withdrawn.
                     """
      ,
        key: "auto-deletion-transfer-claimed"
        http: "409"
        description: """
                     The claimant already accepted the delegation invite: the transfer is completed, a decline comes too late.
                     """
      ]
      examples: [
        params:
          appId: "my-app-id"
          token: "q8Hn2Lr5sT0vW3yZ6bC9dF1gJ4kM7nP0rS3uX6zA2cE"
        result:
          declined: true
      ]

    ,

      id: "account.requestPasswordReset"
      type: "method"
      title: "Request password reset"
      http: "POST /account/request-password-reset"
      description: """
                   Requests the resetting of the user's password. An e-mail containing an expiring reset token (e.g. in a link) will be sent to the user.
                   It goes to the account's (primary) email. From open-pryv.io 2.0.0-rc.99, an account that has none (it never had one, or its only address awaits verification) is answered as when the mail is sent, and no mail is attempted.
                   Each request replaces the account's earlier reset token: only the newest one resets the password. From open-pryv.io 2.0.0-rc.103 this holds for requests sent at the same moment on PostgreSQL too, where two such requests could each leave a valid token.
                   This method requires that the `appId` and `Origin` (or `Referer`) header comply with the [trusted app verification](##{basics.getDocId("trusted-apps-verification")}).
                   """
      params:
        properties: [
          key: "appId"
          type: "string"
          description: """
                       Your app's unique identifier.
                       """
        ]
      result:
        http: "200 OK"
      examples: [
        params:
          appId: "my-app-id"
        result: {}
      ]

    ,

      id: "account.resetPassword"
      type: "method"
      title: "Reset password"
      http: "POST /account/reset-password"
      description: """
                   Resets the user's password, authorizing the request with the given reset token (see [request password reset](##{_getDocId("account", "account.requestPasswordReset")}) ).
                   Enforces password complexity, reuse and minimum age rules if enabled (set via the corresponding platform settings).
                   This method requires that the `appId` and `Origin` (or `Referer`) header comply with the [trusted app verification](##{basics.getDocId("trusted-apps-verification")}).
                   """
      params:
        properties: [
          key: "resetToken"
          type: "string"
          description: """
                       The expiring reset token that was sent to the user after requesting the password reset.
                       """
        ,
          key: "newPassword"
          type: "string"
          description: """
                       The new password.
                       """
        ,
          key: "appId"
          type: "string"
          description: """
                       Your app's unique identifier.
                       """
        ]
      result:
        http: "200 OK"
      errors: [
        key: "invalid-operation"
        http: "400"
        description: """
                     The password cannot be changed at this time (if password minimum age rule enabled), or the new password was already used recently (if password reuse rule enabled).
                     """
      ,
        key: "invalid-parameters-format"
        http: "400"
        description: """
                     The new password does not match password complexity rules (if enabled).
                     """
      ,
        key: "too-many-requests"
        http: "429"
        description: """
                     The server is checking too many passwords at once: the password was not changed. The reset token is single-use and already spent, so request a new password reset after the `Retry-After` header (5 seconds), also given as `error.data.retryAfterSeconds`. From open-pryv.io 2.0.0-rc.87.
                     """
      ]
      examples: [
        params:
          resetToken: "chtplghfp0000hqjx814u6393"
          newPassword: "Dr0ws$4p"
          appId: "my-app-id"
        result: {}
      ]

    ,

      id: "account.verifyEmail"
      type: "method"
      title: "Verify email address"
      v2Tag: true
      http: "POST /account/verify-email"
      httpOnly: true
      description: """
                   Marks an email address of the account as verified, with the token mailed to that address when it was added or resent through the `emails` operations of [update account information](##{_getDocId("account", "account.update")}). The mailed link opens the page set by the platform (`auth.emailVerificationPageURL`) with the `verifyToken` and `username` query parameters; that page calls this method. See the [email verification guide](/guides/email-verification/).

                   From open-pryv.io 2.0.0-rc.99 the mail also carries a short code, `XXXX-XXXX`, which this method accepts as `code` (see [the short code](/guides/email-verification/#the-short-code)). Exactly one of `token` and `code` is expected. A code works once and expires with the link; it dies after `account.emailVerification.codeMaxAttempts` (5) wrong tries, and after `codeFailuresPerDay` (10) wrong tries on one address of the account within a day, codes for that address are refused until the day has passed (the link still works). Verifying by link or by code ends both.

                   From open-pryv.io 2.0.0-rc.106 the entry it marks verified notifies the [scopes](#scoped-subscriptions-websockets) covering the emails container (`:_emails:`, which only the personal token can name in a scope); when that entry is the primary address, its `verification/email` event also notifies the scopes covering `:system:email`.

                   No access token: the mailed token or code is the credential. This method requires that the `appId` and `Origin` (or `Referer`) header comply with the [trusted app verification](##{basics.getDocId("trusted-apps-verification")}).
                   """
      params:
        properties: [
          key: "token"
          type: "string"
          description: """
                       The verification token mailed to the address (the `verifyToken` query parameter of the link). From open-pryv.io 2.0.0-rc.99 it is optional: send `token` or `code`, not both. A value of 16 characters or less sent here is read as a code, so a page with one field can post what the holder pasted.
                       """
          optional: true
        ,
          key: "code"
          type: "string"
          optional: true
          description: """
                       From open-pryv.io 2.0.0-rc.99: the short code printed in the mail (`XXXX-XXXX`, at most 32 characters sent). Case, spaces and dashes are ignored.
                       """
        ,
          key: "email"
          type: "string"
          optional: true
          description: """
                       From open-pryv.io 2.0.0-rc.99, with a code: the address the code was mailed to. Without it, the code is tried on every address of the account awaiting verification, and a wrong value costs one try on each.
                       """
        ,
          key: "appId"
          type: "string"
          description: """
                       Your app's unique identifier.
                       """
        ]
      result:
        http: "200 OK"
        properties: [
          key: "email"
          type: "string"
          description: """
                       The address now verified.
                       """
        ,
          key: "primary"
          type: "boolean"
          optional: true
          description: """
                       From open-pryv.io 2.0.0-rc.99: `true` when the account had no primary email and the address became it; absent otherwise. From 2.0.0-rc.100, also absent when another change of the account's primary address ran meanwhile and the wait for it ended: the address is proved, and the account can make it primary itself (`emails.setPrimary`).
                       """
        ]
      errors: [
        key: "invalid-access-token"
        http: "401"
        description: """
                     The token or code is unknown, expired, already used, spent by wrong tries or belongs to another account: one answer for all of them, with no detail (`The verification code is invalid or expired.` for a code). Offer to send a new email. A code presented while a wrong try on it is still being counted is refused once: retry. From open-pryv.io 2.0.0-rc.100 this is also the answer (never `429`) when the address was removed first by a change running at the same moment, or when the proof could not get its turn behind another change of the account's emails: the link can be opened again; a code is spent, so use the link of the same mail or ask for a new one.
                     """
      ,
        key: "invalid-parameters-format"
        http: "400"
        description: """
                     From open-pryv.io 2.0.0-rc.99: neither `token` nor `code`, or both.
                     """
      ]
      examples: [
        params:
          token: "q8Hn2Lr5sT0vW3yZ6bC9dF1gJ4kM7nP0rS3uX6zA2cE"
          appId: "my-app-id"
        result:
          email: "alice.work@example.com"
      ,
        title: "With the code of the mail"
        params:
          code: "K7M4-P9RX"
          email: "alice.work@example.com"
          appId: "my-app-id"
        result:
          email: "alice.work@example.com"
      ]
    ]
  ,

    id: "delegations"
    title: "Account delegation"
    v2Tag: true
    description: """
                 Methods to manage account delegation: letting one account (a *delegate*, e.g. a parent or guardian) control another (a *controlled account*, e.g. a child or dependent).

                 A controlled account invites a delegate with [invite a delegate](##{_getDocId("delegations", "delegations.requestAttach")}); the delegate accepts with [accept a delegation](##{_getDocId("delegations", "delegations.acceptAttach")}). A delegate may also create a controlled account outright with [create a controlled account](##{_getDocId("delegations", "delegations.createAccount")}), and obtain a delegate access token for an active relationship with [get a delegate token](##{_getDocId("delegations", "delegations.getToken")}). A delegate token is a personal-class token that can do everything on the controlled account **except** remove a delegation: removing a delegation (detach, cancel invite) requires a *genuine* direct login on the controlled account, never a delegated session. From open-pryv.io 2.0.0-rc.98 a delegate token does not act as a delegate either: [get a delegate token](##{_getDocId("delegations", "delegations.getToken")}), [accept a delegation](##{_getDocId("delegations", "delegations.acceptAttach")}) and [create a controlled account](##{_getDocId("delegations", "delegations.createAccount")}) refuse it with `403 delegation-chain-not-allowed` (no delegation chains); inviting another delegate stays allowed. See the [Account delegation guide](/guides/account-delegation/#no-delegation-chains).

                 Requires the `delegation:active` platform setting (default on). All methods below require a personal access token; the genuine-login-only methods additionally reject delegate tokens, and from 2.0.0-rc.98 so do the three methods above. A set of internal core-to-core endpoints under `/delegations/controlled-side/*` handles cross-core handshake delivery and token issuance; they are authorized by plugin-minted marker credentials and are not called directly by clients. From open-pryv.io 2.0.0-rc.107 the internal `/delegations/delegate-side/status` (`delegations.getRelationshipStatus`) lets the controlled account's core ask the delegate's core, with the relationship's notify credential, whether the delegate account still holds the relationship: a relationship is bound to the delegate account, not its name, and one whose delegate account is gone (deleted, or its name registered again by another account) turns `stale` with its delegate token, control credential and non-consent grants removed. See [When the delegate account is gone](/guides/account-delegation/#when-the-delegate-account-is-gone).
                 """
    sections: [
      id: "delegations.requestAttach"
      type: "method"
      title: "Invite a delegate"
      v2Tag: true
      http: "POST /delegations/attach-request"
      description: """
                   Called by a controlled account to invite another account to become its delegate. Creates a pending invite the delegate can accept with [accept a delegation](##{_getDocId("delegations", "delegations.acceptAttach")}). Requires a personal access token.

                   From open-pryv.io 2.0.0-rc.95, an account holding an active administrator role cannot ask for a delegate (`400 invalid-operation`, `data.id: account-holds-admin-role`): its role is revoked first. An account that has a delegate is never an administrator (see [First boot and administrators](/customer-resources/administrators/#no-administration-while-delegated)).

                   From open-pryv.io 2.0.0-rc.99, an invite expires 30 days after it is made (`expiresAt`): an expired invite is no longer listed and no longer blocks a new invite to the same delegate. Expired invites are deleted, at most 200 per write, on the requesting account by its next call of this method, and on the delegate's account by the next invite it receives, accepts or refuses; [cancel a sent invite](##{_getDocId("delegations", "delegations.cancelInvite")}) and the lists delete none. Pending invites are limited: an account holds at most 50 pending invites received as a delegate and 20 sent (platform settings `delegation.maxPendingInvitesReceived` / `delegation.maxPendingInvitesSent`); past either this method answers `429 delegation-too-many-pending-invites`. An account already holding 1000 or more pending invites (written before that release) is refused every new invite the same way, whatever the configured limit, until enough of them have expired and been deleted. Invites sent for an [account transfer](/customer-resources/account-auto-deletion/#transfer-to-a-beneficiary) are outside both limits. See [Limits](/guides/account-delegation/#limits).
                   """
      params:
        properties: [
          key: "delegateUsername"
          type: "string"
          description: """
                       The username of the account being invited to control this one.
                       """
        ]
      result:
        http: "201 Created"
        properties: [
          key: "delegation"
          type: "object"
          description: """
                       The created relationship: `relId`, `delegate` (`{ username }`), `status` (`"invite"`), and the `requestedAt` / `expiresAt` Unix timestamps.
                       """
        ]
      errors: [
        key: "delegation-unknown-username"
        http: "404"
        description: """
                     The delegate account does not exist.
                     """
      ,
        key: "delegation-self-not-allowed"
        http: "400"
        description: """
                     An account may not delegate to itself.
                     """
      ,
        key: "delegation-already-exists"
        http: "409"
        description: """
                     A pending or active delegation to this delegate already exists.
                     """
      ,
        key: "delegation-too-many-pending-invites"
        http: "429"
        description: """
                     From 2.0.0-rc.99: one side holds as many pending invites as it may (or, for an account already holding 1000 or more older ones, until they are deleted). `data.side` is `"received"` (the delegate holds too many invites awaiting its answer: it must accept or refuse some first; this tells the requesting account that the named account is at its limit) or `"sent"` (this account sent too many: cancel some first; `data.limit` gives the limit).
                     """
      ,
        key: "delegation-delivery-failed"
        http: "503"
        description: """
                     The invite could not be delivered to the delegate's core, or that core refused it for another reason than the pending-invite limit (until 2.0.0-rc.98 every refusal by the delegate's core was answered this way). From 2.0.0-rc.96 the answer carries no `data.cause` (the detail is in the core's log); `data.peerStatus` when the peer answered with an error status.
                     """
      ,
        key: "invalid-operation"
        http: "400"
        description: """
                     From 2.0.0-rc.95: `data.id: account-holds-admin-role`, the account holds an active administrator role.
                     """
      ]
      examples: [
        params:
          delegateUsername: "parent"
        result:
          delegation:
            relId: "ckz3n8x7k0000qzrmf9a1b2c3"
            delegate:
              username: "parent"
            status: "invite"
            requestedAt: 1631000000
            expiresAt: 1633592000
      ]

    ,

      id: "delegations.acceptAttach"
      type: "method"
      title: "Accept a delegation"
      v2Tag: true
      http: "POST /delegations/controlled/{username}/accept"
      description: """
                   Called by an invited delegate to accept a pending delegation from the controlled account `{username}`. Idempotent: re-accepting an already active relationship returns the settled record. Requires a personal access token; from open-pryv.io 2.0.0-rc.98 a delegate token is refused (`403 delegation-chain-not-allowed`).
                   """
      params:
        properties: [
          key: "username"
          type: "string"
          http:
            text: "set in request path"
          description: """
                       The username of the controlled account whose invite is being accepted.
                       """
        ]
      result:
        http: "200 OK"
        properties: [
          key: "delegation"
          type: "object"
          description: """
                       The now-active relationship: `relId`, `controlled` (`{ username, hostSlug }`), `status` (`"active"`) and `activatedAt`.
                       """
        ]
      errors: [
        key: "delegation-not-found"
        http: "404"
        description: """
                     No pending invite from that controlled account.
                     """
      ,
        key: "delegation-invite-expired"
        http: "410"
        description: """
                     The invite has expired or is no longer valid on the controlled account. From 2.0.0-rc.99 an invite not answered within its 30 days is refused this way without calling the controlled account's core, and is removed: the controlled account invites again. From 2.0.0-rc.102 an invite the controlled account no longer holds (for example a cancel that did not reach this core) is removed from this account's list too.
                     """
      ,
        key: "delegation-delivery-failed"
        http: "503"
        description: """
                     The controlled account's core could not be reached to confirm activation. From 2.0.0-rc.96 the answer carries no `data.cause` (the detail is in the core's log); `data.peerStatus` when the peer answered with an error status.
                     """
      ,
        key: "delegation-chain-not-allowed"
        http: "403"
        description: """
                     From 2.0.0-rc.98: called with a delegate token. Accepting an invite needs a sign-in of the account itself (no delegation chains).
                     """
      ]
      examples: [
        params:
          username: "childaccount"
        result:
          delegation:
            relId: "ckz3n8x7k0000qzrmf9a1b2c3"
            controlled:
              username: "childaccount"
              hostSlug: "pryv-me"
            status: "active"
            activatedAt: 1631000500
      ]

    ,

      id: "delegations.refuseAttach"
      type: "method"
      title: "Refuse a delegation"
      v2Tag: true
      http: "POST /delegations/controlled/{username}/refuse"
      description: """
                   Called by an invited delegate to decline a pending delegation from the controlled account `{username}`. Requires a personal access token.

                   From open-pryv.io 2.0.0-rc.99 it acts on a pending invite only: on an active or stale relationship it answers `404 delegation-not-found` and changes nothing. Before, it also removed the delegate's record of an active relationship, leaving the controlled account with an active delegate nobody could use. An active relationship ends by the controlled account's [remove a delegate](##{_getDocId("delegations", "delegations.detachDelegate")}).
                   """
      params:
        properties: [
          key: "username"
          type: "string"
          http:
            text: "set in request path"
          description: """
                       The username of the controlled account whose invite is being refused.
                       """
        ]
      result:
        http: "200 OK"
      errors: [
        key: "delegation-not-found"
        http: "404"
        description: """
                     No pending invite from that controlled account (from 2.0.0-rc.99, also when the relationship is active or stale).
                     """
      ]
      examples: [
        params:
          username: "childaccount"
        result: {}
      ]

    ,

      id: "delegations.cancelInvite"
      type: "method"
      title: "Cancel a sent invite"
      v2Tag: true
      http: "POST /delegations/delegates/{username}/cancel"
      description: """
                   Called by a controlled account to cancel a pending invite it sent to `{username}`. Because cancelling removes a relationship record, it requires a *genuine* direct login on the controlled account: a delegate token is refused.

                   From open-pryv.io 2.0.0-rc.102, an invite cancelled while the delegate accepts it leaves the delegate nothing: a delegate token it obtained meanwhile, the accesses granted with that token and the control access are removed with the invite. The same holds when [remove a delegate](##{_getDocId("delegations", "delegations.detachDelegate")}) ends a pending invite.
                   """
      params:
        properties: [
          key: "username"
          type: "string"
          http:
            text: "set in request path"
          description: """
                       The username of the invited delegate whose pending invite is being cancelled.
                       """
        ]
      result:
        http: "200 OK"
      errors: [
        key: "delegation-genuine-login-required"
        http: "403"
        description: """
                     The request used a delegate (or non-personal) token. A genuine login on the controlled account is required.
                     """
      ]
      examples: [
        params:
          username: "parent"
        result: {}
      ]

    ,

      id: "delegations.listDelegates"
      type: "method"
      title: "List delegates"
      v2Tag: true
      http: "GET /delegations/delegates"
      description: """
                   Lists the delegates that control this account (from the controlled account's view). Requires a personal access token.
                   """
      result:
        http: "200 OK"
        properties: [
          key: "delegates"
          type: "array of objects"
          description: """
                       One entry per delegate: `relId`, `delegate` (`{ username, hostSlug }`), `status` (`"invite"` | `"active"` | `"stale"`), `requestedAt`, `activatedAt`, `lastTokenIssuedAt` and `origin`.
                       `origin` (from open-pryv.io 2.0.0-rc.93) tells how the relationship was made: `"created"` (the delegate created this account, see [create a controlled account](##{_getDocId("delegations", "delegations.createAccount")})) or `"attached"` (this account invited an existing delegate, whatever the relationship's `status`). It is read-only, set by the platform when the relationship is made; relationships made by an earlier release get the value from their history.
                       From 2.0.0-rc.99 an invite not answered within its 30 days is left out, except an invite sent for an account transfer.
                       From 2.0.0-rc.107, after answering, the call checks up to 10 active relationships not checked in the last day (an undecided one at most once an hour): a delegate account found gone shows `stale` from the next call on, its token, control credential and non-consent grants removed (see [When the delegate account is gone](/guides/account-delegation/#when-the-delegate-account-is-gone)).
                       """
        ,
          key: "truncated"
          type: "boolean"
          optional: true
          description: """
                       From 2.0.0-rc.99: `true` when the account holds more relationships of one status than one answer carries (20 000); absent otherwise.
                       """
        ]
      examples: [
        params: {}
        result:
          delegates: [
            relId: "ckz3n8x7k0000qzrmf9a1b2c3"
            delegate:
              username: "parent"
              hostSlug: "pryv-me"
            status: "active"
            requestedAt: 1631000000
            activatedAt: 1631000500
            lastTokenIssuedAt: 1631004000
            origin: "attached"
          ]
      ]

    ,

      id: "delegations.listControlled"
      type: "method"
      title: "List controlled accounts"
      v2Tag: true
      http: "GET /delegations/controlled"
      description: """
                   Lists the accounts this account controls as a delegate (from the delegate's view). Requires a personal access token.
                   """
      result:
        http: "200 OK"
        properties: [
          key: "controlled"
          type: "array of objects"
          description: """
                       One entry per controlled account: `relId`, `controlled` (`{ username, hostSlug }`), `status` (`"invite"` | `"active"` | `"stale"`), `requestedAt`, `activatedAt` and `origin`.
                       `origin` (from open-pryv.io 2.0.0-rc.93) tells how the relationship was made: `"created"` (this account created the controlled account, see [create a controlled account](##{_getDocId("delegations", "delegations.createAccount")})) or `"attached"` (the controlled account invited this account, whatever the relationship's `status`). It is read-only, set by the platform when the relationship is made; relationships made by an earlier release get the value from their history.
                       From 2.0.0-rc.99 an invite not answered within its 30 days is left out. Relationships are read by status, so an active one is always listed whatever the number of pending invites the account received (until 2.0.0-rc.98, more than 1000 invites hid the older relationships).
                       From 2.0.0-rc.107, after answering, the call checks up to 10 active relationships not checked in the last day (an undecided one at most once an hour): one the controlled account no longer holds shows `stale` from the next call on.
                       """
        ,
          key: "truncated"
          type: "boolean"
          optional: true
          description: """
                       From 2.0.0-rc.99: `true` when the account holds more relationships of one status than one answer carries (20 000); absent otherwise.
                       """
        ]
      examples: [
        params: {}
        result:
          controlled: [
            relId: "ckz3n8x7k0000qzrmf9a1b2c3"
            controlled:
              username: "childaccount"
              hostSlug: "pryv-me"
            status: "active"
            requestedAt: 1631000000
            activatedAt: 1631000500
            origin: "attached"
          ]
      ]

    ,

      id: "delegations.createAccount"
      type: "method"
      title: "Create a controlled account"
      v2Tag: true
      http: "POST /delegations/controlled"
      description: """
                   Called by a delegate to create a brand-new controlled account, active from birth, with this account as its delegate. The new account has no email and no usable password unless supplied, so it is reachable only through its delegates until someone sets real credentials. On a multi-core platform the target core defaults to the delegate's own core. Requires a personal access token; from open-pryv.io 2.0.0-rc.98 a delegate token is refused (`403 delegation-chain-not-allowed`).

                   From open-pryv.io 2.0.0-rc.99 the creation follows the registration policy of the core that creates the account: where registration needs an [invitation token](/reference-admin/#invitation-tokens), so does this method (`invitationToken`; a stored token is consumed, and given back when the creation fails), and while the platform setup is pending it answers `403 forbidden`, as registration does (checked by the core the request reaches and again by the core that creates the account). A platform may opt out (`delegation.accountCreation.followRegistrationPolicy: false`). One account creates at most 20 accounts a day (`delegation.accountCreation.maxPerDay`), whatever the policy; a failed creation does not count, except one refused for a wrong invitation token or for an email held by another account, which both count. The email address given is not proved, also on a platform that requires a verified email at registration. See [Limits](/guides/account-delegation/#limits).
                   """
      params:
        properties: [
          key: "username"
          type: "string"
          description: """
                       The username for the new controlled account. Must be available and not reserved.
                       """
        ,
          key: "email"
          type: "string"
          optional: true
          description: """
                       Optional e-mail address for the new account. From open-pryv.io 2.0.0-rc.99 (at most 300 characters), on a platform whose registration requires a proved address it is stored as the account's email only with `emailProof`; without it the account is created with no email, the address is recorded as pending (it reserves nothing) and a verification mail is sent to it: its holder makes it the account's email by proving it. The setting of the core that creates the account decides (`account.emailVerification.requireAtRegistration`). On other platforms it is stored as given. See [the email address of a controlled account](/guides/account-delegation/#the-email-address-of-a-controlled-account).
                       """
        ,
          key: "emailProof"
          type: "string"
          optional: true
          description: """
                       From open-pryv.io 2.0.0-rc.99: the proof that the holder controls `email`, from [verify an email challenge](/reference-system/#verify-an-email-challenge), as a registration sends it. Used where registration requires a proved address, ignored elsewhere. It is consumed once the creation is complete: a creation that fails leaves it usable for a retry.
                       """
        ,
          key: "password"
          type: "string"
          optional: true
          description: """
                       Optional password. When omitted, the account has no usable password and is reachable only via its delegates until one is set.
                       """
        ,
          key: "core"
          type: "string"
          optional: true
          description: """
                       Optional target core (its id or URL) on a multi-core platform. Defaults to the delegate's own core.
                       """
        ,
          key: "language"
          type: "string"
          optional: true
          description: """
                       Optional language of the new account: a language tag of 1 to 5 characters (`en`, `pt-BR`).
                       """
        ,
          key: "invitationToken"
          type: "string"
          optional: true
          description: """
                       From 2.0.0-rc.99: an invitation token, where the platform's registration needs one. Ignored where registration is open, or where the platform opted out.
                       """
        ]
      result:
        http: "201 Created"
        properties: [
          key: "delegation"
          type: "object"
          description: """
                       The active relationship to the new account: `relId`, `controlled` (`{ username, hostSlug }`), `status` (`"active"`) and `activatedAt`.
                       """
        ,
          key: "emailStatus"
          type: "string"
          optional: true
          description: """
                       From open-pryv.io 2.0.0-rc.99, when `email` was given: `"proved"` (the account's email, proved by `emailProof`), `"asserted"` (the account's email, the platform asks no proof) or `"pending"` (not the account's email until its holder proves it). Also absent when the core that creates the account runs an earlier release, which stores the address without proof.
                       """
        ,
          key: "emailVerificationSent"
          type: "boolean"
          optional: true
          description: """
                       With `emailStatus: "pending"` only: whether the verification mail went out. `false` when that mail is off or not configured on the core that created the account, a mail budget is used, a creation mailed the same address within `account.emailVerification.resendCooldownMs`, or the mail could not be delivered: send it later with `account.update { emails: { resend: [address] } }` and a token of the account.
                       """
        ]
      errors: [
        key: "delegation-unknown-username"
        http: "400"
        description: """
                     A username for the new account is required.
                     """
      ,
        key: "delegation-self-not-allowed"
        http: "400"
        description: """
                     An account may not delegate to itself.
                     """
      ,
        key: "delegation-unknown-core"
        http: "400"
        description: """
                     The requested target core is unknown to this platform.
                     """
      ,
        key: "delegation-username-taken"
        http: "409"
        description: """
                     The requested username is already taken.
                     """
      ,
        key: "item-already-exists"
        http: "409"
        description: """
                     From 2.0.0-rc.99: another account holds the email address given, `data: { email }`, as registration answers it (until 2.0.0-rc.98 it was answered `delegation-username-taken`). Counts toward the daily creation limit.
                     """
      ,
        key: "invitationToken-invalid"
        http: "400"
        description: """
                     From 2.0.0-rc.99: the platform's registration needs an invitation token, and none or an unknown one was given. Nothing is created; counts toward the daily creation limit.
                     """
      ,
        key: "forbidden"
        http: "403"
        description: """
                     From 2.0.0-rc.99: the platform setup is pending, registration is not open yet (on the core the request reaches or on the core that creates the account).
                     """
      ,
        key: "delegation-too-many-accounts-created"
        http: "429"
        description: """
                     From 2.0.0-rc.99: this account created as many accounts in a day as it may. The answer carries `Retry-After` and `data: { limit, retryAfterSeconds }`.
                     """
      ,
        key: "delegation-creation-failed"
        http: "502"
        description: """
                     The target core could not create the account, or it created it but this account's record of it could not be written (tried twice). From 2.0.0-rc.96 the answer carries no `data.cause` (the detail is in the core's log). From 2.0.0-rc.102, in the second case an account on this account's own core is removed (its username is free again, an invitation token it used is given back) and the message says it was not kept; an account created on another core is kept, with its relationship, and its owner can end that relationship.
                     """
      ,
        key: "delegation-chain-not-allowed"
        http: "403"
        description: """
                     From 2.0.0-rc.98: called with a delegate token. Creating a controlled account needs a sign-in of the account itself (no delegation chains).
                     """
      ,
        key: "forbidden"
        http: "403"
        description: """
                     From open-pryv.io 2.0.0-rc.99, with `data.emailVerificationRequired: true`: `emailProof` is not valid for `email` (wrong, expired or already used), on a platform whose registration requires a proved address. Nothing is created and no invitation token is used.
                     """
      ,
        key: "invalid-parameters-format"
        http: "400"
        description: """
                     From open-pryv.io 2.0.0-rc.99: `email` (300 characters), `emailProof` (256) or `language` (a language tag of 1 to 5 characters) is not a string within these bounds; `data.param` names it.
                     """
      ]
      examples: [
        params:
          username: "childaccount"
          language: "en"
        result:
          delegation:
            relId: "ckz3n8x7k0000qzrmf9a1b2c3"
            controlled:
              username: "childaccount"
              hostSlug: "pryv-me"
            status: "active"
            activatedAt: 1631000500
      ]

    ,

      id: "delegations.getToken"
      type: "method"
      title: "Get a delegate token"
      v2Tag: true
      http: "POST /delegations/controlled/{username}/token"
      description: """
                   Called by a delegate to obtain a delegate access token for an active controlled account `{username}`. The returned token is a personal-class token over the controlled account, and its `apiEndpoint` points at the controlled account's core so the delegate's client talks to that core directly. Re-issuing while the session is alive returns the same token. Requires a personal access token; from open-pryv.io 2.0.0-rc.98 a delegate token is refused (`403 delegation-chain-not-allowed`): a delegate token does not reach the accounts the controlled account itself manages.

                   The token is the delegate's session on the account, shared by every client of the same delegate: a client must not call `auth/logout` with it (that ends it for the delegate's other clients too) and asks for a token again when a call answers `invalid-access-token`. From open-pryv.io 2.0.0-rc.95 a token asked for after that session ended (a logout, the idle expiry) works, on the same delegate access, and `apiEndpoint` always carries the answered token; two clients asking at once get the same live token. On 2.0.0-rc.93 and rc.94 such a token was refused by every route until the delegate was detached and attached again.

                   From open-pryv.io 2.0.0-rc.107 each request checks that this account still holds the relationship (the controlled account's core asks this account's core through the relationship's own credential): a relationship is bound to the delegate account, not its name. A delegate that changed its username gets its token under the new name and the former one (until 2.0.0-rc.106: `410 delegation-not-active`, and its entry turned `stale`). See [When the delegate account is gone](/guides/account-delegation/#when-the-delegate-account-is-gone).
                   """
      params:
        properties: [
          key: "username"
          type: "string"
          http:
            text: "set in request path"
          description: """
                       The username of the active controlled account to get a token for.
                       """
        ]
      result:
        http: "200 OK"
        properties: [
          key: "token"
          type: "string"
          description: """
                       The delegate access token (a personal-class token over the controlled account).
                       """
        ,
          key: "apiEndpoint"
          type: "string"
          description: """
                       The controlled account's API endpoint (token embedded), to be used directly against its core.
                       """
        ]
      errors: [
        key: "delegation-not-found"
        http: "404"
        description: """
                     No delegation relationship with that controlled account.
                     """
      ,
        key: "delegation-not-active"
        http: "410"
        description: """
                     The relationship is not active (for example it was detached on the controlled account); this account's entry is marked `stale`. From 2.0.0-rc.102 this is also answered when the relationship ended while the token was issued (no token is kept), and the entry is marked `stale` when the controlled account answers that the relationship ended, not only when it refuses the control credential. From 2.0.0-rc.107 the entry is marked `stale` only on such an answer (the control credential refused, or `410 delegation-not-active`), and this is also answered when the check made at the request finds this account no longer holds the relationship.
                     """
      ,
        key: "delegation-delivery-failed"
        http: "503"
        description: """
                     The controlled account's core could not be reached to issue a token. From 2.0.0-rc.96 the answer carries no `data.cause` (the detail is in the core's log); `data.peerStatus` when the peer answered with an error status. From 2.0.0-rc.107 also answered for any other refusal by the controlled account's core than an ended relationship (the controlled account suspended, a mismatch, a forbidden call): the entry stays `active` (until 2.0.0-rc.106 any 401 or 403 marked it `stale`).
                     """
      ,
        key: "delegation-chain-not-allowed"
        http: "403"
        description: """
                     From 2.0.0-rc.98: called with a delegate token. Getting a delegate token needs a sign-in of the account itself (no delegation chains).
                     """
      ]
      examples: [
        params:
          username: "childaccount"
        result:
          token: "cwyz8k2p90000356mexampletok"
          apiEndpoint: "https://cwyz8k2p90000356mexampletok@childaccount.pryv.me/"
      ]

    ,

      id: "delegations.detachDelegate"
      type: "method"
      title: "Detach a delegate"
      v2Tag: true
      http: "DELETE /delegations/delegates/{username}"
      description: """
                   Called by a controlled account to remove a delegate `{username}`. This is the authoritative teardown: it kills the delegate's token and control access on this account, then best-effort notifies the delegate; a still-pending invite is cancelled instead. Because it removes a delegation relationship, it requires a *genuine* direct login on the controlled account: a delegate token is refused.
                   """
      params:
        properties: [
          key: "username"
          type: "string"
          http:
            text: "set in request path"
          description: """
                       The username of the delegate to detach.
                       """
        ,
          key: "keepAccessIds"
          type: "array of strings"
          optional: true
          description: """
                       The ids of the consent grants (cross-account messaging data grants) the delegate gave for this account that the account owner keeps. Over HTTP, repeat the query parameter: `?keepAccessIds=<id>&keepAccessIds=<id>`. Nothing is kept by default.

                       From open-pryv.io 2.0.0-rc.100 each id must be the grant's current one, as [get accesses](##{_getDocId("accesses", "accesses.get")}) returns it: with its serial (`<base>:<serial>`) once the grant was updated, bare only when it never was. A grant updated while the call runs is not kept.

                       A kept grant becomes the account owner's own consent: its delegation lineage (`clientData.delegation`) is removed, `access-info` no longer reports a delegation, the requester is told nothing, and its accept event records `content.ownerConfirmedAt` (seconds). A grant not kept is deleted, its requester receives `consent/revoke-cmc`, and its accept event records `content.withdrawal = { at, by: 'delegation-detach', relId }` (the same server-owned record the other ways of ending a consent write, see [Revoking](/guides/cross-account-messaging/#revoking)). The other accesses granted through the delegation are deleted whatever this list holds.
                       """
        ]
      result:
        http: "200 OK"
      errors: [
        key: "delegation-invalid-keep-list"
        http: "400"
        description: """
                     `keepAccessIds` is not an array of ids, or one of its ids is not a consent grant given through the relationship being removed, or (from 2.0.0-rc.100) is not the current id of one. Nothing is written; `error.data.accessId` names the first id refused, with `error.data.currentSerial` when the id is outdated: read the grants again. An empty list is never refused for this.
                     """
      ,
        key: "delegation-genuine-login-required"
        http: "403"
        description: """
                     The request used a delegate (or non-personal) token. A genuine login on the controlled account is required to remove a delegation.
                     """
      ,
        key: "delegation-not-found"
        http: "404"
        description: """
                     No delegation relationship with that delegate.
                     """
      ]
      examples: [
        params:
          username: "parent"
        result: {}
      ]

    ,

      id: "delegations.dismissControlled"
      type: "method"
      title: "Dismiss a stale controlled entry"
      v2Tag: true
      http: "DELETE /delegations/controlled/{username}"
      description: """
                   Called by a delegate to remove a `stale` controlled-account entry from its own list (local housekeeping after the relationship ended on the controlled account). This removes no authority and never touches the controlled account. Only a `stale` entry may be dismissed. Requires a personal access token.
                   """
      params:
        properties: [
          key: "username"
          type: "string"
          http:
            text: "set in request path"
          description: """
                       The username of the controlled account entry to dismiss.
                       """
        ]
      result:
        http: "200 OK"
      errors: [
        key: "delegation-not-found"
        http: "404"
        description: """
                     No delegation relationship with that controlled account.
                     """
      ,
        key: "delegation-mirror-not-stale"
        http: "409"
        description: """
                     The relationship is still invite or active; only a stale entry can be dismissed.
                     """
      ]
      examples: [
        params:
          username: "childaccount"
        result: {}
      ]
    ]
  ,

    id: "cmc-reach"
    title: "Relationship reach"
    v2Tag: true
    description: """
                 From open-pryv.io 2.0.0-rc.111. Methods of the **requesting** account of [cross-account messaging](/guides/cross-account-messaging/) relationships: an application the account authorized lists the relationships it may reach, by ids that carry no identity, and obtains through the consent grant the **accepting** account gave a short-lived read-only access on that account. See [Relationship reach](/guides/cross-account-messaging/#relationship-reach) for the switches (the relationship's `reach` feature, set on both the offer and the accept of a delegable invite; the caller; the cores), what the accepting account sees and when a reach access ends.

                 Every method needs `cmc.reach.enabled: true` on this core (else `400 invalid-operation`, `data.id: cmc-reach-disabled`). Listing and reaching relationships need an access that may reach relationships: the personal access, or an access holding `{ "feature": "relationshipReach", "setting": "allowed" }` (see the [access data structure](##{dataStructure.getDocId("access")})); else `403 forbidden`, `data.id: cmc-reach-forbidden`. Such an access reaches the relationships whose scope stream it **anchors**: one of its permission entries at `read` or above names that stream or a stream above it under `:_cmc:apps:`. For an OAuth session, or an access a session created, the consent grant is judged too, read at each call: it must hold the feature and anchor the scope (it is the **principal**, which pays the budgets and owns the reach accesses). [Get a relationship's reach id](##{_getDocId("cmc-reach", "cmc.reachId")}) (from 2.0.0-rc.114) is judged by the read permission on the relationship record instead. A launch context's reach id restricts every method to one counterparty. All are available in [batch calls](#methods-callBatch).
                 """
    sections: [
      id: "cmc.reachRoster"
      type: "method"
      title: "List reachable relationships"
      v2Tag: true
      http: "GET /cmc/reach/roster"
      description: """
                   The relationships of this account the caller anchors, as the requesting side, ordered by `since`, in pages. Each call takes one ask token of the principal (`cmc.reach.askRatePerMinute`, `cmc.reach.askBurst`). The ids are derived under a key of the account: the answer never holds an endpoint, a token, a username, a host, an access id or a stream id of the counterparty.
                   """
      params:
        properties: [
          key: "scope"
          type: "string"
          optional: true
          description: """
                       A scope id (`g` + 26 characters) from `scopes`: list that scope only. A scope the caller does not anchor answers an empty page.
                       """
        ,
          key: "limit"
          type: "number"
          optional: true
          description: """
                       Entries per page: an integer from 1 to 1000, default 500.
                       """
        ,
          key: "after"
          type: "string"
          optional: true
          description: """
                       The opaque `next` of the previous page.
                       """
        ]
      result:
        http: "200 OK"
        properties: [
          key: "scopes"
          type: "array of objects"
          description: """
                       The scopes of the relationships the caller anchors, `{ id, name }`: `id` the scope id (`g` + 26 characters), `name` the scope stream's name on this account, or `null`.
                       """
        ,
          key: "entries"
          type: "array of objects"
          description: """
                       One entry per relationship of this page.
                       """
          properties: [
            key: "id"
            type: "string"
            description: """
                         `p` + 26 characters: the counterparty, the same in every scope of this account, meaningless outside it. Pass it to [reach a relationship](##{_getDocId("cmc-reach", "cmc.reachAccess")}).
                         """
          ,
            key: "scope"
            type: "string"
            description: """
                         `g` + 26 characters: the scope stream the relationship lives on (an `id` of `scopes`).
                         """
          ,
            key: "state"
            type: "string"
            description: """
                         `active` (a live relationship record and a completed handshake) or `ended`.
                         """
          ,
            key: "delegable"
            type: "boolean"
            description: """
                         The invite asked `accessType: 'app'`.
                         """
          ,
            key: "reach"
            type: "boolean"
            description: """
                         This side's resolved value of the relationship's `reach` feature.
                         """
          ,
            key: "sameCore"
            type: "boolean"
            description: """
                         The counterparty is hosted on this core (same identity host, and its name resolves on this core).
                         """
          ,
            key: "since"
            type: "number"
            description: """
                         When the relationship was accepted, in Unix seconds.
                         """
          ]
        ,
          key: "next"
          type: "string"
          nullable: true
          description: """
                       The cursor of the next page (pass it as `after`), or `null` on the last page.
                       """
        ]
      errors: [
        key: "invalid-operation"
        http: "400"
        description: """
                     `data.id: cmc-reach-disabled`: `cmc.reach.enabled` is off on this core.
                     """
      ,
        key: "forbidden"
        http: "403"
        description: """
                     `data.id: cmc-reach-forbidden`: the caller, or its consent grant, may not reach relationships (no `relationshipReach: allowed`).
                     """
      ,
        key: "too-many-requests"
        http: "429"
        description: """
                     `data.id: cmc-reach-rate-limited`: the principal's budget of calls is spent. Retry after the `Retry-After` header (also `data.retryAfterSeconds`).
                     """
      ,
        key: "invalid-parameters-format"
        http: "400"
        description: """
                     A parameter is not of the expected form (an unknown parameter, a `limit` outside 1 to 1000, a `scope` that is not a reach id).
                     """
      ]
      examples: [
        params:
          limit: 2
        result:
          scopes: [
            id: "gm4zq2r6t3vx5ka7bc2de4fg6hj"
            name: "Cohort 2026"
          ]
          entries: [
            id: "pk3vq7m2xr4tn6ab5cd2ef7gh3i"
            scope: "gm4zq2r6t3vx5ka7bc2de4fg6hj"
            state: "active"
            delegable: true
            reach: true
            sameCore: true
            since: 1797000000
          ]
          next: null
      ]

    ,

      id: "cmc.reachId"
      type: "method"
      title: "Get a relationship's reach id"
      v2Tag: true
      http: "GET /cmc/reach/id"
      description: """
                   From open-pryv.io 2.0.0-rc.114. The roster ids of one relationship of this account, named by the id of its record event (`consent/relationship-cmc`, the `relationshipEventId` that `listRelationships` of `@pryv/cmc` returns): the same `id` and `scope` as in [list reachable relationships](##{_getDocId("cmc-reach", "cmc.reachRoster")}). For an application that shows relationships from their records and hands one to a tool that reaches it by its roster id (for example, a practitioner launch for one patient from a dashboard).

                   Any access that reads the record event may call it, by the rule of [get one event](##{_getDocId("events", "events.getOne")}): the personal access, an access with `read` on the relationship's scope stream (or a stream above it), a `shared` access limited by its managing access (`accesses.childClip: enforce`) as long as that one reads the stream too. `relationshipReach: allowed` is **not** needed. An access under an OAuth registry client's consent, and any OAuth session holding `relationshipReach`, does not read relationship records: it is answered `404` and uses the roster. A launch context's reach id restricts the answer to that counterparty.

                   Each call takes one ask token of the principal, as the roster does, before the record is read. It creates no access and never answers an endpoint, a token, a username, a host or a stream id of the counterparty. An ended relationship whose reach is still true, or one whose handshake is not completed, is answered with `state: "ended"` (from open-pryv.io 2.0.0-rc.115; before, read `state` on the record).
                   """
      params:
        properties: [
          key: "relationshipEventId"
          type: "string"
          description: """
                       The id of a relationship record event: `cmcrl_` + 32 hexadecimal digits, with an optional `_1` to `_3` suffix.
                       """
        ]
      result:
        http: "200 OK"
        properties: [
          key: "entry"
          type: "object"
          description: """
                       The relationship's values in the roster.
                       """
          properties: [
            key: "id"
            type: "string"
            description: """
                         The counterparty's roster `id` (`p` + 26 characters). Pass it to [reach a relationship](##{_getDocId("cmc-reach", "cmc.reachAccess")}).
                         """
          ,
            key: "scope"
            type: "string"
            description: """
                         The roster `scope` (`g` + 26 characters): the scope stream the relationship lives on.
                         """
          ,
            key: "state"
            type: "string"
            description: """
                         From open-pryv.io 2.0.0-rc.115. `active` or `ended`, as in the roster: `active` when the relationship record is live and the relationship's handshake is completed, else `ended` (an ended relationship whose reach is still true is answered, not refused).
                         """
          ,
            key: "delegable"
            type: "boolean"
            description: """
                         From open-pryv.io 2.0.0-rc.115. As in the roster: whether the invite asked a delegable grant.
                         """
          ,
            key: "reach"
            type: "boolean"
            description: """
                         This side's resolved value of the relationship's `reach` feature, read on the live relationship access; always `true` (a relationship without reach is answered `404`).
                         """
          ,
            key: "sameCore"
            type: "boolean"
            description: """
                         The counterparty is hosted on this core (same identity host, and its name resolves on this core).
                         """
          ]
        ]
      errors: [
        key: "unknown-resource"
        http: "404"
        description: """
                     One answer for every refusal, with the same message for the same id and no `data`: the event does not exist, is not a relationship record (another type, a membership, not on its scope stream), is not readable by the caller, the relationship has no reach, or the caller's launch restriction names another counterparty.
                     """
      ,
        key: "invalid-operation"
        http: "400"
        description: """
                     `data.id: cmc-reach-disabled`: `cmc.reach.enabled` is off on this core.
                     """
      ,
        key: "too-many-requests"
        http: "429"
        description: """
                     `data.id: cmc-reach-rate-limited`: the principal's budget of calls is spent (`cmc.reach.askRatePerMinute`, `cmc.reach.askBurst`). Retry after the `Retry-After` header (also `data.retryAfterSeconds`).
                     """
      ,
        key: "invalid-parameters-format"
        http: "400"
        description: """
                     `relationshipEventId` is missing or not of the expected form, or an unknown parameter.
                     """
      ]
      examples: [
        params:
          relationshipEventId: "cmcrl_3f9a1c7e5b2d4086a1e9c3b7d5f20a64"
        result:
          entry:
            id: "pk3vq7m2xr4tn6ab5cd2ef7gh3i"
            scope: "gm4zq2r6t3vx5ka7bc2de4fg6hj"
            reach: true
            sameCore: true
      ]

    ,

      id: "cmc.reachAccess"
      type: "method"
      title: "Reach a relationship"
      v2Tag: true
      http: "POST /cmc/reach/access"
      description: """
                   A short-lived read-only access on the accepting account of a relationship, created through its consent grant, within the grant as it stands (read live), `read` only, with `accessCreation`, `webhooks` and `secretSharing` forbidden. The same principal, relationship and permission set get the same access back while it has `cmc.reach.minTtl` left (`reused: true`).

                   Nothing leaves this core before the bound is read. In order: one ask token of the principal; the shape of the request; the launch restriction; the relationship (anchored by the caller and by its principal, handshake completed); this side's copy (`reach` true, invite `accessType: 'app'`); `cmc.reach.sameCoreOnly` (true by default: a counterparty on another core is unavailable); the peer-host policy; the in-flight lock (a second call for the same principal and relationship waits up to `cmc.reach.inFlightWaitMs`); one mint token (`cmc.reach.ratePerMinute`, `cmc.reach.mintBurst`); then the bound, the grant read live through itself. Each outcome is audited (`cmc.reach.minted`, `cmc.reach.reused`; `cmc.reach.refused` on syslog), never with the token, the endpoint or the counterparty's name.
                   """
      params:
        properties: [
          key: "id"
          type: "string"
          description: """
                       A roster `id` (`p` + 26 characters), from [list reachable relationships](##{_getDocId("cmc-reach", "cmc.reachRoster")}).
                       """
        ,
          key: "scope"
          type: "string"
          optional: true
          description: """
                       The roster `scope` of the relationship. Required when the counterparty is reached in several scopes.
                       """
        ,
          key: "permissions"
          type: "array of objects"
          optional: true
          description: """
                       `[{ streamId, level: 'read' }]` (1 to 1000 entries) on named data streams the consent grant reads. Default: every stream the grant reads.
                       """
        ,
          key: "expireAfter"
          type: "number"
          optional: true
          description: """
                       Seconds, within `cmc.reach.minTtl` and `cmc.reach.maxTtl` of this core (60 and 7200 by default). Default `cmc.reach.defaultTtl` (300). The accepting core admits at most its own `cmc.reach.maxTtl`.
                       """
        ]
      result:
        http: "200 OK"
        properties: [
          key: "access"
          type: "object"
          description: """
                       The reach access on the accepting account.
                       """
          properties: [
            key: "id"
            type: "string"
            description: """
                         Its id on the accepting account.
                         """
          ,
            key: "apiEndpoint"
            type: "string"
            description: """
                         Its [API endpoint](#api-endpoint), token included. Answered once, never stored, logged or audited: keep it in memory for the time you read.
                         """
          ,
            key: "expires"
            type: "number"
            description: """
                         Its expiry, in Unix seconds. A reused access keeps its own, which may be later than the `expireAfter` of the call that reuses it.
                         """
          ]
        ,
          key: "reused"
          type: "boolean"
          description: """
                       `true` when a live access of the same principal, relationship and permission set was answered again.
                       """
        ]
      errors: [
        key: "invalid-operation"
        http: "400"
        description: """
                     `data.id`: `cmc-reach-disabled` (`cmc.reach.enabled` is off on this core); `cmc-reach-unavailable` (this caller cannot reach this entry now: unknown id, not anchored, no reach, not delegable, handshake pending, another core with `sameCoreOnly`, outside the launch restriction; one answer, no detail, on purpose); `cmc-reach-scope-required` (the counterparty is reached in several scopes: name one); `cmc-reach-permissions-not-subset` (a permission that is not `read` on a named data stream, one the grant does not read, or a grant with no readable stream); `cmc-reach-expiry-out-of-range` (`expireAfter` outside `minTtl` and `maxTtl`).
                     """
      ,
        key: "forbidden"
        http: "403"
        description: """
                     `data.id: cmc-reach-forbidden`: the caller, or its consent grant, may not reach relationships (no `relationshipReach: allowed`).
                     """
      ,
        key: "too-many-requests"
        http: "429"
        description: """
                     `data.id`: `cmc-reach-rate-limited` (the principal's budget of calls or of new accesses is spent; with `data.reason: 'accepting-core-cap'` and `Retry-After: 60`, from 2.0.0-rc.112, the accepting core already holds as many live reach accesses of this relationship as its `cmc.reach.maxLivePerGrant` allows, 32 by default) or `cmc-reach-in-flight` (another call for the same principal and relationship is running). Retry after the `Retry-After` header (also `data.retryAfterSeconds`).
                     """
      ,
        key: "api-unavailable"
        http: "502"
        description: """
                     `data.id: cmc-reach-peer-rejected`: the accepting core refused the access (`data.peerErrorId`, `data.httpStatus`). A refusal because the relationship's copy there says `reach: false` also turns this side's copy off.
                     """
      ,
        key: "api-unavailable"
        http: "503"
        description: """
                     `data.id: cmc-reach-peer-unreachable`: the accepting core cannot be reached, is not a platform this one exchanges with, or an earlier reach access of the relationship is still being removed or could not be recorded (`Retry-After` when known).
                     """
      ,
        key: "invalid-parameters-format"
        http: "400"
        description: """
                     A parameter is not of the expected form (no `id`, an unknown parameter, an `id` or `scope` that is not a reach id).
                     """
      ]
      examples: [
        params:
          id: "pk3vq7m2xr4tn6ab5cd2ef7gh3i"
          expireAfter: 600
        result:
          access:
            id: "ckreach0000000000000000001"
            apiEndpoint: "https://ckreachtoken0000000000000@bob.pryv.me/"
            expires: 1797000600
          reused: false
      ]
    ]
  ]

# Returns the in-doc id of the given method, for safe linking from other doc sections
exports.getDocId = (methodId) ->
  result = null
  exports.sections.forEach((section) ->
    methodSection = _.find(section.sections, (subSection) -> subSection.id == methodId)
    if methodSection
      result = helpers.getDocId(exports.id, section.id, methodId)
  )
  return result || throw new Error("Unknown method id")
