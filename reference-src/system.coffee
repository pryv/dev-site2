examples = require("./examples")
helpers = require("./helpers")
_ = require("lodash")

# For use within the data declaration here; external callers use `getDocId` (which checks validity)
_getDocId = (sectionId, subsectionId, methodId) ->
  return helpers.getDocId("system", sectionId, subsectionId, methodId)

module.exports = exports =
  id: "system"
  title: "System-level API"
  sections: [
    id: "basics"
    title: "Basics"
    description: """
                 This document describes Pryv.io's **system-level** API, allowing developers to create and manage user accounts.
                 """
    sections: [
      id: "services-involved"
      title: "Services involved"
      description: """
                   Unlike user account data, which is fully managed by the core server hosting each account, managing the accounts themselves (e.g. retrieval, creation, deletion) is handled by the core servers *and* the central register server (AKA user account directory).
                   A color tag on the API method indicates the server to which you should make the request.

                   - The **core servers** own the account management processes, i.e. data creation and deletion
                   - The **register server** maintains the list of account usernames and their hosting locations; it helps account management by providing checks (for creation) and is notified of all relevant changes by the core servers.
                   """
    ,
      id: "endpoint-url"
      title: "API endpoint"
      description: """
                   The methods are called via HTTPS on the register or core server depending on the method:

                   - Register: `https://reg.{domain}` or `https://{hostname}/reg` for DNS-less setup.
                   - Core: `https://{core-subdomain}.{domain}` or `https://{hostname}` for DNS-less setup.

                   You can adapt the examples with "API" selector in the top navigation bar.
                  """
    ,
      id: "account-creation"
      title: "Account creation"
      description: """
                   The steps for creating a new Pryv.io account are the following:

                   1. The client calls the register server to get a list of available hostings (core server locations), see [Get Hostings](/reference-system/#get-hostings).
                   2. The client calls the URL under "availableCore" for the hosting it chose with the desired new account data, see [Create user](#create-user).
                   3. Data is verified.
                   4. If validation passes, the user is saved and an authenticated apiEndpoint is returned to the caller. See [app guidelines](/guides/app-guidelines/).

                  **(DEPRECATED)** Please use the new account creation flow described above.

                   1. Client calls the register server to get a list of available hostings (core server locations), see [Get Hostings](#get-hostings).
                   2. Client calls register server with desired new account data (including which core server should host the account), see [Create user](#create-user).
                   3. register server verifies data, hands it over to specified core server if OK
                   4. Core server verifies data, creates account if OK (sending welcome email to user), returns status (including created account id) to register server
                   5. register server updates directory if OK, returns status to client
                   """
    ]
  ,
    id: "api-methods"
    title: "API methods"
    description: """
                 """
    sections: [
      id: "admin"
      title: "Admin"
      adminOnly: true
      description: """
                  Methods for platform administration.

                  These calls are limited to accredited persons and are flagged as `Admin only`.

                  Admin api calls are tagged with <span class="admin-tag"><span title="Admin Only" class="label">A</span></span>

                  They must carry the admin key in the HTTP `Authorization` header (the platform setting `auth.adminAccessKey`), or, from open-pryv.io 2.0.0-rc.91, an administrator session (`Authorization: AdminSession <token>`) holding the method's permission, given below for the core methods. A call without a valid credential answers `404 unknown-resource`, as if the route did not exist. Credentials, break-glass scope and step-up are described in the [Admin API reference](/reference-admin/#authentication); roles and permissions in [Roles, scopes and local policy](/customer-resources/admin-roles/).
                  """
      sections: [
        id: "users.get"
        type: "method"
        title: "Get users"
        http: "GET /system/admin/users"
        httpOnly: true
        server: "core"
        description: """
                    Get the list of all users registered on the platform. An administrator session needs `users:read`. From open-pryv.io 2.0.0-rc.117 a [script token](/reference-admin/#script-tokens) holding `users:read` on this core reaches it too (`Authorization: AdminToken ...`, on a core whose file sets `admin.scriptTokens.accept: true`): it lists the accounts of the core that answers. From 2.0.0-rc.92 the list can be read in pages, and the call is recorded in the core's [platform trail](/customer-resources/admin-audit/) (a `search` as its keyed hash).
                    """
        params:
          properties: [
            key: "limit"
            type: "number"
            optional: true
            http:
              text: "query parameter"
            description: """
                        From 2.0.0-rc.92: the page size, 1 to 1000. Without `limit`, `skip` and `search`, every user, as before.
                        """
          ,
            key: "skip"
            type: "number"
            optional: true
            http:
              text: "query parameter"
            description: """
                        From 2.0.0-rc.92: the users to skip.
                        """
          ,
            key: "search"
            type: "string"
            optional: true
            http:
              text: "query parameter"
            description: """
                        From 2.0.0-rc.92: a username prefix, at most 64 characters.
                        """
          ]
        result:
          http: "200 OK"
          properties: [
            key: "users"
            type: "array of objects"
            description: """
                        One object per user: `username`, `id`, `email` and `language`, plus `core`, the URL of the core that hosts the account, on a multi-core platform.
                        """
          ,
            key: "total"
            type: "number"
            optional: true
            description: """
                        With `limit`, `skip` or `search`: the number of users matching `search` (all of them without it), before `skip` and `limit`.
                        """
          ]
        examples: [
          title: "Fetching the users list for a Pryv.io platform"
          params: {}
          result:
            users: [
              username: examples.users.three.username
              id: examples.users.three.id
              email: examples.users.three.email
              language: examples.users.three.language
            ,
              username: examples.users.four.username
              id: examples.users.four.id
              email: examples.users.four.email
              language: examples.users.four.language
            ]
        ]
      ,
        id: "servers.get"
        type: "method"
        title: "Get core servers"
        http: "GET /admin/servers"
        httpOnly: true
        server: "register"
        description: """
                    Get the list of all core servers with the number of users on them.
                    """
        params:
          properties: []
        result:
          http: "200 OK"
          properties: [
            key: "servers"
            type: "object"
            description: """
                        Object mapping each available core server to its user count.
                        """
          ]
        examples: [
          title: "Fetching the core servers list for a Pryv.io platform"
          params: {}
          result:
            servers: examples.register.usersCount
        ]
      ,
        id: "servers.users.get"
        type: "method"
        title: "Get users on core server"
        http: "GET /admin/servers/{serverName}/users"
        httpOnly: true
        server: "register"
        description: """
                    Get the list of all users registered on a specific core server.
                    """
        params:
          properties: [
            key: "serverName"
            type: "string"
            http:
              text: "set in request path"
            description: """
                        The core server: its id, its url as `GET /admin/servers` lists it (with or without the final slash), or that url's host. From open-pryv.io 2.0.0-rc.101 it must name one core exactly, and any other value answers an empty list; before, a fragment of a core url, such as the platform domain, listed the accounts of the first core whose url held it.
                        """
          ]
        result:
          http: "200 OK"
          properties: [
            key: "users"
            type: "array"
            description: """
                        Array of user data.
                        """
          ]
        examples: [
          title: "Fetching the users list for a specifc core server."
          params: {
            serverName: examples.users.three.server
          }
          result:
            users: [
                examples.users.three,
            ],
        ]
      ,
        id: "servers.rename"
        type: "method"
        title: "Rename core server"
        http: "GET /admin/servers/{srcServerName}/rename/{dstServerName}"
        httpOnly: true
        server: "register"
        description: """
                    Rename a core server, thus reassigning the users from srcServer to dstServer.
                    """
        params:
          properties: [
            key: "srcServerName"
            type: "string"
            http:
              text: "set in request path"
            description: """
                        The current name of the core server to rename.
                        """
          ,
            key: "dstServerName"
            type: "string"
            http:
              text: "set in request path"
            description: """
                        The new name of the core server.
                        """
          ]
        result:
          http: "200 OK"
          properties: [
            key: "count"
            type: "number"
            description: """
                        The count of reassigned users.
                        It can be 0 if `srcServerName` did not match any existing core server.
                        """
          ,
            key: "externalIds"
            type: "number"
            description: """
                        The number of [external-id](#external-ids) index rows moved to the new core name (from open-pryv.io 2.0.0-rc.60). Run the rename with the renamed core stopped: a claim it commits after the rename would still carry the old name.
                        """
          ]
        errors: [
          key: "INVALID_DATA"
          http: "400"
          description: """
                      The server name (source or destination) is invalid because of an unrecognized format.
                      """
        ]
        examples: [
          title: "Renaming a core server."
          params: {
            srcServerName: examples.register.servers[0]
            dstServerName: examples.register.servers[1]
          }
          result:
            count: 1
            externalIds: 0
        ]
      ,
        id: "external-ids"
        title: "External ids"
        adminOnly: true
        description: """
                    Namespaces of [external ids](/customer-resources/external-ids/) and the release of an id claimed by the wrong account. Served by every core under `/system/admin/` (not by the register server), with the admin key or an administrator session holding `extId:read` (the reads), `extId:write` (namespace changes) or `extId:release` (a release). The guide explains the model, the blinding and the procedures.
                    """
        sections: [
          id: "extIdNamespaces.list"
          type: "method"
          title: "List external-id namespaces"
          http: "GET /system/admin/ext-id-ns"
          httpOnly: true
          server: "core"
          description: """
                      Lists the namespaces of the platform (from open-pryv.io 2.0.0-rc.58). The salt of a namespace is never returned. Not audited (a read).
                      """
          params:
            properties: []
          result:
            http: "200 OK"
            properties: [
              key: "namespaces"
              type: "array of objects"
              description: """
                          One object per namespace, ordered by name: `namespace` (the name), `createdAt` (a [timestamp](/reference/#data-structure-timestamp)), `label` (shown to users on the auth page) and `defaultMode` (`hint` or `forced`).
                          """
            ]
          examples: [
            title: "Listing the namespaces"
            params: {}
            result:
              namespaces: [
                namespace: "clinic-ehr"
                createdAt: 1792800000
                label: "Clinic patient record"
                defaultMode: "hint"
              ]
          ]
        ,
          id: "extIdNamespaces.get"
          type: "method"
          title: "Get an external-id namespace"
          http: "GET /system/admin/ext-id-ns/{namespace}"
          httpOnly: true
          server: "core"
          description: """
                      Gets one namespace (from open-pryv.io 2.0.0-rc.58), never its salt. Not audited (a read).
                      """
          params:
            properties: [
              key: "namespace"
              type: "string"
              http:
                text: "set in request path"
              description: """
                          The namespace name.
                          """
            ]
          result:
            http: "200 OK"
            properties: [
              key: "namespace"
              type: "object"
              description: """
                          `namespace`, `createdAt`, `label` and `defaultMode`, as in the list.
                          """
            ]
          errors: [
            key: "invalid-parameters-format"
            http: "400"
            description: """
                        The name does not follow the namespace name rule.
                        """
          ,
            key: "unknown-resource"
            http: "404"
            description: """
                        No namespace has this name.
                        """
          ]
          examples: [
            title: "Getting a namespace"
            params:
              namespace: "clinic-ehr"
            result:
              namespace:
                namespace: "clinic-ehr"
                createdAt: 1792800000
                label: "Clinic patient record"
                defaultMode: "hint"
          ]
        ,
          id: "extIdNamespaces.set"
          type: "method"
          title: "Create or update an external-id namespace"
          http: "PUT /system/admin/ext-id-ns/{namespace}"
          httpOnly: true
          server: "core"
          description: """
                      Creates the namespace, or updates its label or default mode (from open-pryv.io 2.0.0-rc.58). On creation the server generates the namespace's salt; it never changes afterwards and is never returned. Answers `201 Created` on creation, `200 OK` on an update. Audited, without a user.
                      """
          params:
            properties: [
              key: "namespace"
              type: "string"
              http:
                text: "set in request path"
              description: """
                          The namespace name: 2 to 63 characters, lowercase letters, digits and `-`, starting with a letter or a digit (`^[a-z0-9][a-z0-9-]{1,62}$`).
                          """
            ,
              key: "label"
              type: "string"
              optional: true
              description: """
                          The name shown to users on the auth page, 1 to 80 characters. Defaults to the namespace name on creation; unchanged on an update when omitted.
                          """
            ,
              key: "defaultMode"
              type: "`hint`|`forced`"
              optional: true
              description: """
                          The mode of an auth request or a registration that carries an id of this namespace without a `mode`. Defaults to `hint` on creation; unchanged on an update when omitted. `forced` is honoured from open-pryv.io 2.0.0-rc.59.
                          """
            ]
          result:
            http: "201 Created"
            properties: [
              key: "namespace"
              type: "object"
              description: """
                          The namespace after the call: `namespace`, `createdAt`, `label` and `defaultMode` (no salt). The same body comes with `200 OK` on an update.
                          """
            ]
          errors: [
            key: "invalid-parameters-format"
            http: "400"
            description: """
                        The name, the label or the default mode does not follow the rules above.
                        """
          ]
          examples: [
            title: "Creating a namespace"
            params:
              namespace: "clinic-ehr"
              label: "Clinic patient record"
            result:
              namespace:
                namespace: "clinic-ehr"
                createdAt: 1792800000
                label: "Clinic patient record"
                defaultMode: "hint"
          ]
        ,
          id: "extIdNamespaces.delete"
          type: "method"
          title: "Delete an external-id namespace"
          http: "DELETE /system/admin/ext-id-ns/{namespace}"
          httpOnly: true
          server: "core"
          description: """
                      Deletes the namespace (from open-pryv.io 2.0.0-rc.58). Refused while any account holds an id of the namespace, unless `force` is set: then only the namespace row goes, and each core's reconcile (`bin/reconcile-user-cores.js --ext-ids`) reports its local ids of that namespace and keeps them. A deleted salt cannot be recovered: every id of the namespace is orphaned. Answers `204 No Content`. Audited, without a user.
                      """
          params:
            properties: [
              key: "namespace"
              type: "string"
              http:
                text: "set in request path"
              description: """
                          The namespace name.
                          """
            ,
              key: "force"
              type: "boolean"
              optional: true
              http:
                text: "query parameter"
              description: """
                          `true` to delete the namespace even though ids of it are held.
                          """
            ]
          result:
            http: "204 No Content"
          errors: [
            key: "invalid-parameters-format"
            http: "400"
            description: """
                        The name does not follow the namespace name rule.
                        """
          ,
            key: "unknown-resource"
            http: "404"
            description: """
                        No namespace has this name.
                        """
          ,
            key: "external-id-namespace-in-use"
            http: "409"
            description: """
                        Accounts hold ids of the namespace and `force` is not set.
                        """
          ]
          examples: []
        ,
          id: "extIdRelease"
          type: "method"
          title: "Release an external id claimed by the wrong account"
          http: "POST /system/admin/ext-id/release"
          httpOnly: true
          server: "core"
          description: """
                      Removes the link between an id and the account that holds it, so the right account can claim it (from open-pryv.io 2.0.0-rc.60). Send it to the core that holds the id; another core answers `307` with that core in `server` (and the `Location` header) to the admin key: send the call again there. From open-pryv.io 2.0.0-rc.96 an administrator session gets `400 invalid-operation` with `data.homeCoreUrl` (the core to ask) instead: a browser following a `307` to another origin drops the session's `Authorization` header. From open-pryv.io 2.0.0-rc.101, when the platform has no usable address for that core (none, or one that leads back to the core that answers), both get `503 api-unavailable` instead (before, a `307` back to the same core or to `null/`, or an empty or self-naming `data.homeCoreUrl`). The answer never names the account.

                      The account that held the id gets an `account.externalIds.adminRelease` entry in its own audit trail (the namespace and the reason, never the value) and, when the platform sends mail, the `external-id-released` mail with the namespace label and the reason (setting `services.email.sendExternalIdReleased`, `services.email.enabled.externalIdReleased` up to 2.0.0-rc.90; template `services.email.externalIdReleasedTemplate`). The holder reads the reason as written: keep it factual and free of anyone else's data. A failed mail does not undo the release. The call itself is audited without a user. See the guide, [Releasing an id claimed by the wrong account](/customer-resources/external-ids/#releasing-an-id-claimed-by-the-wrong-account).
                      """
          params:
            properties: [
              key: "namespace"
              type: "string"
              description: """
                          The namespace of the id.
                          """
            ,
              key: "blindedValue"
              type: "string"
              description: """
                          The blinded value of the id, computed as for a claim.
                          """
            ,
              key: "reason"
              type: "string"
              description: """
                          Why the id is released, 1 to 500 characters, shown to the account that held it.
                          """
            ]
          result:
            http: "200 OK"
            properties: [
              key: "released"
              type: "`true`"
              description: """
                          The id was released.
                          """
            ,
              key: "notified"
              type: "`mail`|`audit-only`"
              description: """
                          `mail` when the mail to the account was sent, `audit-only` when only its audit trail records the release: mail not configured, the notice switched off, the account has no email address, the send failed, or (from open-pryv.io 2.0.0-rc.100) its stored address is held by another account now (an account restored from an older backup), as for the password reset and the MFA change notice.
                          """
            ]
          errors: [
            key: "invalid-parameters-format"
            http: "400"
            description: """
                        A parameter is missing or malformed, or the namespace does not exist (the value is never echoed).
                        """
          ,
            key: "invalid-operation"
            http: "400"
            description: """
                        From 2.0.0-rc.96, to an administrator session: another core holds the id (`data.homeCoreUrl`).
                        """
          ,
            key: "unknown-resource"
            http: "404"
            description: """
                        No account holds this id (from 2.0.0-rc.96 with `data.id: 'unknown-external-id'`; the message is unchanged). Also when this core's index names it for an account that no longer exists here: the reconcile (`bin/reconcile-user-cores.js --ext-ids`) cleans such a row.
                        """
          ,
            key: "api-unavailable"
            http: "503"
            description: """
                        From open-pryv.io 2.0.0-rc.101: another core holds the id and the platform has no usable address for it (none, or one that leads back to the core that answers). Nothing is released; retry later, or set that core's `core.url` (or `dns.domain`).
                        """
          ]
          examples: [
            title: "Releasing an id"
            params:
              namespace: "clinic-ehr"
              blindedValue: "<blinded value>"
              reason: "Claimed by the wrong account; the patient will link it again."
            result:
              released: true
              notified: "mail"
          ]
        ]
      ,
        id: "autoDeletion"
        title: "Account auto-deletion"
        adminOnly: true
        description: """
                    Support actions on an account's [auto-deletion](/customer-resources/account-auto-deletion/) schedule (from open-pryv.io 2.0.0-rc.90). Served under `/system/admin/` with the admin key or an administrator session holding `autoDeletion:clear`, by the core that hosts the account.
                    """
        sections: [
          id: "autoDeletion.reset"
          type: "method"
          title: "Stop a pending deletion"
          http: "POST /system/admin/auto-deletion/clear"
          httpOnly: true
          server: "core"
          description: """
                      For a holder who cannot sign in in time (in hospital, travelling) and whose account is about to be deleted or transferred. By default the schedule **restarts**: its clock starts again from now, as a sign-in would, with its full period, reminders and minimum notice; the policy that applies (your preset or the holder's own period) does not change. A holder's own **date** has no clock to restart and is refused unless `removeSetting` is set. Send it to the core that hosts the account; another core answers `307` with that core in `server` (and the `Location` header) to the admin key, and from open-pryv.io 2.0.0-rc.96 `400 invalid-operation` with `data.homeCoreUrl` to an administrator session. From open-pryv.io 2.0.0-rc.101, when the platform has no usable address for that core (none, or one that leads back to the core that answers), both get `503 api-unavailable` instead.

                      `removeSetting: true` removes the holder's own schedule (date or period), after which your platform's policy applies again from now. That schedule is the holder's own erasure request: use it only on their verified request. A "never" setting is never removed.

                      A transfer claim window not claimed yet is cancelled, as a use of the account would cancel it, and the beneficiary is told; a pending claim invite is withdrawn first. Once the claimant controls the account the transfer is done: it is completed and the call answers `409`. An erasure already started, or starting while the call runs, is not stopped (`400`, `data.reason: "erasure-in-progress"`).

                      Every change is mailed to the holder with the `reason` as written (template `account-deletion-scheduled`, variables `BY_OPERATOR` and `OPERATOR_REASON`; platforms seeded earlier must set that template again first, or the mail ends with the advice to change the password) and recorded in the account's own audit trail (`account.autoDeletion.resetByAdmin`). The call itself is audited without a user. A call that finds nothing pending changes nothing and answers `cleared: false`.
                      """
          params:
            properties: [
              key: "username"
              type: "string"
              description: """
                          The account.
                          """
            ,
              key: "reason"
              type: "string"
              description: """
                          Why the schedule is reset, 1 to 500 characters, shown to the holder as written: keep it factual, plain text, free of anyone else's data.
                          """
            ,
              key: "removeSetting"
              type: "boolean"
              optional: true
              description: """
                          Remove the holder's own schedule instead of restarting it. Default `false`.
                          """
            ]
          result:
            http: "200 OK"
            properties: [
              key: "cleared"
              type: "boolean"
              description: """
                          `true` when something changed; `false` when nothing was pending (a repeated call is harmless).
                          """
            ,
              key: "removedSetting"
              type: "boolean"
              description: """
                          The holder's own schedule was removed.
                          """
            ,
              key: "transferCancelled"
              type: "boolean"
              description: """
                          An open transfer claim window was cancelled.
                          """
            ,
              key: "was"
              type: "object"
              description: """
                          The schedule before the call: `source`, `mode`, `action`, `deleteAt`, and from open-pryv.io 2.0.0-rc.106 `suspended` (`true` when the account was [suspended before its erasure](/customer-resources/account-auto-deletion/#suspension-before-erasure): the reset lifted the suspension).
                          """
            ,
              key: "autoDeletion"
              type: "object"
              description: """
                          The schedule after the call, same fields.
                          """
            ,
              key: "notified"
              type: "`mail`|`audit-only`|`none`"
              description: """
                          `mail` when the holder was mailed; `audit-only` when only the account's audit trail records it (no address, mail off or the send failed); `none` when nothing was written.
                          """
            ]
          errors: [
            key: "invalid-parameters-format"
            http: "400"
            description: """
                        A parameter is missing or malformed.
                        """
          ,
            key: "invalid-operation"
            http: "400"
            description: """
                        `data.reason`: `date-schedule` (a holder's own date without `removeSetting`) or `erasure-in-progress`. From 2.0.0-rc.96, to an administrator session: another core hosts the account (`data.homeCoreUrl`).
                        """
          ,
            key: "unknown-resource"
            http: "404"
            description: """
                        No such account.
                        """
          ,
            key: "auto-deletion-transfer-claimed"
            http: "409"
            description: """
                        The claimant already controls the account: the transfer was completed.
                        """
          ,
            key: "api-unavailable"
            http: "503"
            description: """
                        A pending claim invite could not be removed on this core (a storage error); nothing changed, the call can be repeated. From open-pryv.io 2.0.0-rc.101 also when another core hosts the account and the platform has no usable address for it (none, or one that leads back to the core that answers): retry later, or set that core's `core.url` (or `dns.domain`).
                        """
          ,
            key: "unavailable-method"
            http: "451"
            description: """
                        Account auto-deletion is turned off on this platform.
                        """
          ]
          examples: [
            title: "Restarting a schedule"
            params:
              username: "jane"
              reason: "Hospital stay reported to support on 2027-02-03; the account stays open."
            result:
              cleared: true
              removedSetting: false
              transferCancelled: false
              notified: "mail"
          ]
        ]
      ,
        id: "erasures"
        title: "Erasures"
        adminOnly: true
        description: """
                    The [erasure ledger](/customer-resources/backup/#proof-of-erasure-the-erasure-ledger): one durable record per erased account, kept in the platform database after the account is gone (since open-pryv.io 2.0.0-rc.89). A record names the account only by keyed hashes of its user id and username. Served by every core under `/system/admin/` with the admin key or an administrator session holding `erasures:read`; any core answers for the whole platform. Both calls are reads, audited without a user. There is no delete call: records leave only after `accountErasure.ledger.retentionDays`.
                    """
        sections: [
          id: "erasures.list"
          type: "method"
          title: "List erasures"
          http: "GET /system/admin/erasures"
          httpOnly: true
          server: "core"
          description: """
                      Lists the erasure records with an erasure time at or after `since`, oldest first (ordered by `deletedAt`, then `userIdHash`), one page at a time. Pass the answer's `next` as `after` to get the next page.

                      A record can arrive after later ones were listed (merged from a backup, written by a core whose clock lags, an erasure completed by a later sweep pass). A forwarder polling with `since` must overlap its windows (for example `since` = its last poll minus a day) and drop the `userIdHash` + `deletedAt` pairs it already holds.
                      """
          params:
            properties: [
              key: "since"
              type: "number"
              optional: true
              http:
                text: "query parameter"
              description: """
                          Only the erasures that ended at or after this time, in milliseconds since the epoch. Defaults to `0` (all).
                          """
            ,
              key: "limit"
              type: "number"
              optional: true
              http:
                text: "query parameter"
              description: """
                          The page size, a whole number from 1 to 1000. Defaults to 200.
                          """
            ,
              key: "after"
              type: "string"
              optional: true
              http:
                text: "query parameter"
              description: """
                          The `next` value of the previous page.
                          """
            ]
          result:
            http: "200 OK"
            properties: [
              key: "erasures"
              type: "array of objects"
              description: """
                          One object per erased account: `userIdHash` and `usernameHash` (hex HMAC-SHA256 of the user id and of the lowercased username), `keyId` (the key they were made with), `startedAt` and `deletedAt` (milliseconds since the epoch), `trigger` (`holder`, `admin`, `date`, `inactivity`, `transfer-fallback`, `unfinished-registration`, `creation-undone` (a delegated account creation rolled back or undone), `ledger-replay`, or `unknown` for an erasure started by an earlier version; `transfer-fallback` and `unfinished-registration` from open-pryv.io 2.0.0-rc.90, `creation-undone` from 2.0.0-rc.104), `coreId`, `stepsCompleted`, `auditMode` (`erase` or `keep`), `attempts`, `serverVersion`, `v` (the record version); `restoredAt` when the account was restored since with `--restore-erased`; `firstDeletedAt` and `firstTrigger` when `bin/erasures.js --replay` erased again an account a storage restore brought back (the first erasure's date and trigger); `managedData` (`none`, `erased` or `retained`: what became of the account's [managed data](#managed-storage), from open-pryv.io 2.0.0-rc.97; absent on rows written by a core without the managed store or by an earlier release). Never a username, an email or account data.
                          """
            ,
              key: "next"
              type: "string"
              description: """
                          The cursor of the next page, `null` on the last one.
                          """
            ]
          errors: [
            key: "invalid-parameters-format"
            http: "400"
            description: """
                        `since` is not a time in milliseconds, `limit` is not a whole number from 1 to 1000, or `after` is not a `next` value.
                        """
          ]
          examples: [
            title: "Listing the erasures since a date"
            params:
              since: 1793577600000
              limit: 2
            result:
              erasures: [
                userIdHash: "3f9c2a7d41e8b06c5d12f0a9e7b3c4d58a6e1f20b9c7d3e4f5a60718293a4b5c"
                v: 1
                keyId: "a1b2c3d4"
                usernameHash: "7e1d9c3b5a2f40e8d6c1b7a9f3e5d2c40b8a6f1e9d3c7b5a2f4e0d8c6b1a9f3e"
                startedAt: 1793640000000
                deletedAt: 1793640004210
                trigger: "holder"
                coreId: "core-1"
                stepsCompleted: ["deleteUserFiles", "deleteHFData", "deleteAttachments", "deleteAuditDataStorage", "deleteUser", "deleteAuditDataStorageAgain", "deleteAuditData", "dropHFDataAgain"]
                auditMode: "erase"
                attempts: 1
                serverVersion: "2.0.0"
              ]
              next: "1793640004210:3f9c2a7d41e8b06c5d12f0a9e7b3c4d58a6e1f20b9c7d3e4f5a60718293a4b5c"
          ]
        ,
          id: "erasures.lookup"
          type: "method"
          title: "Look up an erasure"
          http: "POST /system/admin/erasures/lookup"
          httpOnly: true
          server: "core"
          description: """
                      Tells whether an account of this user id, or of this username (any case), was erased, and when. A POST so that the id or name looked up stays out of URLs and access logs. The name is the one the account held when erased: its aliases are not matched. A name used again by a later account only answers that an account of this name was erased at that time.

                      Records written under another key (a key change, for example an admin-key rotation without `accountErasure.ledger.hmacKey` set, or cores with different keys) cannot be matched; the answer counts them in `otherKeyRecords`. When that count is not 0, `erased: false` is not a proof.
                      """
          params:
            properties: [
              key: "userId"
              type: "string"
              optional: true
              description: """
                          The user id of the account. Give exactly one of `userId` or `username`.
                          """
            ,
              key: "username"
              type: "string"
              optional: true
              description: """
                          The username of the account, in any case.
                          """
            ]
          result:
            http: "200 OK"
            properties: [
              key: "erased"
              type: "boolean"
              description: """
                          `true` when at least one record matches.
                          """
            ,
              key: "erasures"
              type: "array of objects"
              description: """
                          The matching records, as in [List erasures](#list-erasures); empty when none.
                          """
            ,
              key: "keyId"
              type: "string"
              description: """
                          The id of the key the lookup matched with (the `keyId` of the records it can find).
                          """
            ,
              key: "otherKeyRecords"
              type: "number"
              description: """
                          The number of records written under another key, which no lookup can match.
                          """
            ]
          errors: [
            key: "invalid-parameters-format"
            http: "400"
            description: """
                        Neither or both of `userId` and `username`, an empty value, or another property.
                        """
          ]
          examples: [
            title: "Looking up an account by username"
            params:
              username: "jane-doe"
            result:
              erased: true
              erasures: [
                userIdHash: "3f9c2a7d41e8b06c5d12f0a9e7b3c4d58a6e1f20b9c7d3e4f5a60718293a4b5c"
                v: 1
                keyId: "a1b2c3d4"
                usernameHash: "7e1d9c3b5a2f40e8d6c1b7a9f3e5d2c40b8a6f1e9d3c7b5a2f4e0d8c6b1a9f3e"
                startedAt: 1793640000000
                deletedAt: 1793640004210
                trigger: "holder"
                coreId: "core-1"
                stepsCompleted: ["deleteUserFiles", "deleteHFData", "deleteAttachments", "deleteAuditDataStorage", "deleteUser", "deleteAuditDataStorageAgain", "deleteAuditData", "dropHFDataAgain"]
                auditMode: "erase"
                attempts: 1
                serverVersion: "2.0.0"
              ]
              keyId: "a1b2c3d4"
              otherKeyRecords: 0
          ]
        ]
      ,
        id: "managed-storage"
        title: "Managed storage"
        adminOnly: true
        description: """
                    The [managed store](/customer-resources/managed-storage/) of each account: streams and events the platform controls (stream ids `:_managed:...`), and the managed data an erased account left behind (the **retained data**). From open-pryv.io 2.0.0-rc.97, while `managedStorage.active` is true; otherwise every route below answers `404 unknown-resource`.

                    Served under `/system/admin/managed-storage/` by **the core that hosts the account** (or, for retained data, the core that hosted it): an account of another core, or an unknown one, answers `404`, as `DELETE /system/users/{username}` does. Each core keeps its own managed data and judges whether an account still exists on its own accounts only.

                    Called with an administrator session (`Authorization: AdminSession <token>`, see [setup and administrators](https://github.com/pryv/open-pryv.io/blob/master/docs/setup-and-administrators.md)) holding the permission each route names, or with the admin key when `auth.adminAccessKeyScope` is `full` (none of these routes is `break-glass`). `managedStorage:write` and `managedStorage:delete` need a recent second factor: without one, a session gets `403 forbidden` with `data.stepUp: true` (renew it with `POST /system/admin/session/step-up`, then repeat the call). A credential that is refused answers `404`, as an unknown route does.

                    Answers are never cached (`Cache-Control: no-store`). Every call is recorded in the platform trail with the account (its user id and the keyed hash of its username), never a token nor event content; the method ids are `system.managedStorage.<method>` (`getAccount`, `createRoot`, `deleteRoot`, `listRetained`, `lookupRetained`, `getRetainedStreams`, `getRetainedEvents`, `deleteRetained`). An unknown parameter is refused with `400 invalid-parameters-format`.
                    """
        sections: [
          id: "managedStorage.getAccount"
          type: "method"
          title: "Get managed storage status"
          http: "GET /system/admin/managed-storage/accounts/{username}"
          httpOnly: true
          server: "core"
          description: """
                      Whether the account is enabled (it holds a root platform access) and how much managed data it holds. Permission `managedStorage:read`. From open-pryv.io 2.0.0-rc.117 also a [script token](/reference-admin/#script-tokens) (`Authorization: AdminToken ...`, on a core whose file sets `admin.scriptTokens.accept: true`) holding `managedStorage:read` on this core: the only managed-storage route a token reaches. From a script, the root comes from `node bin/admin.js managed-storage root create <username> --json` on the account's core.
                      """
          params:
            properties: [
              key: "username"
              type: "string"
              http:
                text: "set in request path"
              description: """
                          The account, on this core.
                          """
            ]
          result:
            http: "200 OK"
            properties: [
              key: "enabled"
              type: "boolean"
              description: """
                          `true` when the account holds a root platform access.
                          """
            ,
              key: "userId"
              type: "string"
              description: """
                          The account's user id: the retained data of the account, once erased, is addressed by it.
                          """
            ,
              key: "streams"
              type: "number"
              description: """
                          The number of managed streams of the account.
                          """
            ,
              key: "events"
              type: "number"
              description: """
                          The number of managed events of the account.
                          """
            ]
          errors: [
            key: "unknown-resource"
            http: "404"
            description: """
                        No such account on this core, or the managed store is not active.
                        """
          ]
          examples: [
            title: "Reading the status of an account"
            params:
              username: "alice"
            result:
              enabled: true
              userId: "cm4f2x8k10000a1b2c3d4e5f6"
              streams: 3
              events: 412
          ]
        ,
          id: "managedStorage.createRoot"
          type: "method"
          title: "Create the root platform access"
          http: "POST /system/admin/managed-storage/accounts/{username}/root"
          httpOnly: true
          server: "core"
          description: """
                      Creates the account's root platform access, or answers the existing one (same id and token): the call is idempotent. The root is an `app` access named `platform:root`, without expiry, holding `manage` on the store root `:_managed:`. With it the platform creates the managed streams (standard [create stream](/reference/#methods-streams-streams-create)) and the `shared` accesses of its services (standard [create access](/reference/#methods-accesses-accesses-create)). Platform accesses are hidden from every other access of the account (see the [access](/reference/#data-structure-access) structure).

                      Permission `managedStorage:write`, recent second factor. The answer carries a token: hand it to the platform service directly and keep it out of logs. There is no token rotation: a leaked root is revoked with [Delete the root platform access](#delete-the-root-platform-access), which also revokes the accesses it created, then minted again.
                      """
          params:
            properties: [
              key: "username"
              type: "string"
              http:
                text: "set in request path"
              description: """
                          The account, on this core.
                          """
            ]
          result:
            http: "200 OK"
            properties: [
              key: "userId"
              type: "string"
              description: """
                          The account's user id. Keep it: the retained data of the account, once erased, is addressed by it.
                          """
            ,
              key: "access"
              type: "object"
              description: """
                          The root access: `id`, `token` and `apiEndpoint`.
                          """
            ]
          errors: [
            key: "unknown-resource"
            http: "404"
            description: """
                        No such account on this core, or the managed store is not active.
                        """
          ,
            key: "forbidden"
            http: "403"
            description: """
                        The administrator session's second factor is not recent enough (`data.stepUp: true`).
                        """
          ]
          examples: [
            title: "Enabling an account"
            params:
              username: "alice"
            result:
              userId: "cm4f2x8k10000a1b2c3d4e5f6"
              access:
                id: "cl9q7w3e20001z9y8x7w6v5u4"
                token: "cl9q7w3e30002t5r4e3w2q1p0"
                apiEndpoint: "https://cl9q7w3e30002t5r4e3w2q1p0@alice.pryv.me/"
          ]
        ,
          id: "managedStorage.deleteRoot"
          type: "method"
          title: "Delete the root platform access"
          http: "DELETE /system/admin/managed-storage/accounts/{username}/root"
          httpOnly: true
          server: "core"
          description: """
                      Deletes the account's root platform access and every access it created. The managed data stays. A running core may still accept a deleted token until its access cache expires (`caching.accessMaxAgeSeconds`, 60 seconds by default). Permission `managedStorage:write`, recent second factor.
                      """
          params:
            properties: [
              key: "username"
              type: "string"
              http:
                text: "set in request path"
              description: """
                          The account, on this core.
                          """
            ]
          result:
            http: "200 OK"
            properties: [
              key: "userId"
              type: "string"
              description: """
                          The account's user id.
                          """
            ,
              key: "accessDeletion"
              type: "object"
              description: """
                          The deleted root: `{ id }`.
                          """
            ,
              key: "relatedDeletions"
              type: "array of objects"
              description: """
                          The accesses the root had created, deleted with it: `[{ id }]`.
                          """
            ]
          errors: [
            key: "unknown-resource"
            http: "404"
            description: """
                        No such account on this core, the account holds no root, or the managed store is not active.
                        """
          ,
            key: "forbidden"
            http: "403"
            description: """
                        The administrator session's second factor is not recent enough (`data.stepUp: true`).
                        """
          ]
          examples: [
            title: "Revoking the platform accesses of an account"
            params:
              username: "alice"
            result:
              userId: "cm4f2x8k10000a1b2c3d4e5f6"
              accessDeletion:
                id: "cl9q7w3e20001z9y8x7w6v5u4"
              relatedDeletions: [
                id: "cl9r1t2y30003m4n5b6v7c8x9"
              ]
          ]
        ,
          id: "managedStorage.listRetained"
          type: "method"
          title: "List retained data"
          http: "GET /system/admin/managed-storage/retained"
          httpOnly: true
          server: "core"
          description: """
                      Lists the retained data of this core: the managed data of the erased accounts it held, kept under a retention record (`managedStorage.onUserDelete: keep`, the default), oldest erasure first, and the orphan managed data the retention sweep adopted. An id that is again a live account of this core (an account restored over data retained under its id) is left out. Permission `managedStorage:read`.
                      """
          params:
            properties: [
              key: "limit"
              type: "number"
              optional: true
              http:
                text: "query parameter"
              description: """
                          The page size, a whole number from 1 to 1000. Defaults to 200.
                          """
            ,
              key: "skip"
              type: "number"
              optional: true
              http:
                text: "query parameter"
              description: """
                          The number of records to skip. Defaults to 0.
                          """
            ]
          result:
            http: "200 OK"
            properties: [
              key: "retained"
              type: "array of objects"
              description: """
                          One view per retention record: `userId`; `deletedAt` (the erasure time, seconds since the epoch); `retainedAt` (when the record was last written, seconds); `coreId`; `usernameHash` and `usernameHashKeyId` (the keyed hash of the username and the key it was made with, as in the [erasure ledger](#erasures); never the username itself); `origin` (`orphan` for data the sweep adopted as orphan, null for data retained by an account erasure); `deletedAtSource` (orphans only: `ledger` when `deletedAt` comes from the erasure ledger, `adoption` when it is the adoption time; null otherwise); `streams` and `events` (counts of the data kept).
                          """
            ,
              key: "total"
              type: "number"
              description: """
                          The number of retention records of this core.
                          """
            ]
          errors: [
            key: "invalid-parameters-format"
            http: "400"
            description: """
                        `limit` or `skip` out of range, or another parameter.
                        """
          ,
            key: "unknown-resource"
            http: "404"
            description: """
                        The managed store is not active.
                        """
          ]
          examples: [
            title: "Listing the retained data"
            params:
              limit: 1
            result:
              retained: [
                userId: "cm4f2x8k10000a1b2c3d4e5f6"
                deletedAt: 1796000000
                retainedAt: 1796000001
                coreId: "core-1"
                usernameHash: "7e1d9c3b5a2f40e8d6c1b7a9f3e5d2c40b8a6f1e9d3c7b5a2f4e0d8c6b1a9f3e"
                usernameHashKeyId: "a1b2c3d4"
                streams: 3
                events: 412
              ]
              total: 1
          ]
        ,
          id: "managedStorage.lookupRetained"
          type: "method"
          title: "Look up retained data"
          http: "POST /system/admin/managed-storage/retained/lookup"
          httpOnly: true
          server: "core"
          description: """
                      Finds the retained data of an erased account by its user id, or by its username (any case). A POST so that the id or name stays out of URLs and access logs. A username is matched through the keyed hash of the [erasure ledger](#erasures), under the current key only, and may match several erased accounts: the answer is a list. Permission `managedStorage:read`.
                      """
          params:
            properties: [
              key: "userId"
              type: "string"
              optional: true
              description: """
                          The user id of the erased account. Give exactly one of `userId` or `username`.
                          """
            ,
              key: "username"
              type: "string"
              optional: true
              description: """
                          The username the account held when erased, in any case.
                          """
            ]
          result:
            http: "200 OK"
            properties: [
              key: "retained"
              type: "array of objects"
              description: """
                          The matching views, as in [List retained data](#list-retained-data).
                          """
            ]
          errors: [
            key: "invalid-parameters-format"
            http: "400"
            description: """
                        Neither or both of `userId` and `username`, an empty value, or another property.
                        """
          ,
            key: "unknown-resource"
            http: "404"
            description: """
                        No retained data matches, or the managed store is not active.
                        """
          ]
          examples: [
            title: "Looking up by user id"
            params:
              userId: "cm4f2x8k10000a1b2c3d4e5f6"
            result:
              retained: [
                userId: "cm4f2x8k10000a1b2c3d4e5f6"
                deletedAt: 1796000000
                retainedAt: 1796000001
                coreId: "core-1"
                usernameHash: "7e1d9c3b5a2f40e8d6c1b7a9f3e5d2c40b8a6f1e9d3c7b5a2f4e0d8c6b1a9f3e"
                usernameHashKeyId: "a1b2c3d4"
                streams: 3
                events: 412
              ]
          ]
        ,
          id: "managedStorage.getRetainedStreams"
          type: "method"
          title: "Get retained streams"
          http: "GET /system/admin/managed-storage/retained/{userId}/streams"
          httpOnly: true
          server: "core"
          description: """
                      The managed stream tree of an erased account, trashed streams included, ids as the API shows them (`:_managed:...`). Retained data is read-only. Permission `managedStorage:read`.
                      """
          params:
            properties: [
              key: "userId"
              type: "string"
              http:
                text: "set in request path"
              description: """
                          The user id of the erased account.
                          """
            ]
          result:
            http: "200 OK"
            properties: [
              key: "streams"
              type: "array of objects"
              description: """
                          The tree of the managed streams, as [streams](/reference/#data-structure-stream).
                          """
            ]
          errors: [
            key: "unknown-resource"
            http: "404"
            description: """
                        No retained data under this id (an unknown id, a live account of this core, an id of another form), or the managed store is not active.
                        """
          ]
          examples: [
            title: "Reading the stream tree"
            params:
              userId: "cm4f2x8k10000a1b2c3d4e5f6"
            result:
              streams: [
                id: ":_managed:ai-usage"
                name: "AI usage"
                parentId: ":_managed:"
                children: [
                  id: ":_managed:ai-usage-llm"
                  name: "LLM calls"
                  parentId: ":_managed:ai-usage"
                  children: []
                ]
              ]
          ]
        ,
          id: "managedStorage.getRetainedEvents"
          type: "method"
          title: "Get retained events"
          http: "GET /system/admin/managed-storage/retained/{userId}/events"
          httpOnly: true
          server: "core"
          description: """
                      The managed events of an erased account (any state but deleted), stream ids as the API shows them. Permission `managedStorage:read`.
                      """
          params:
            properties: [
              key: "userId"
              type: "string"
              http:
                text: "set in request path"
              description: """
                          The user id of the erased account.
                          """
            ,
              key: "streams"
              type: "array of strings"
              optional: true
              http:
                text: "query parameter"
              description: """
                          A JSON list, or one stream id, of the managed store (alias spellings accepted); descendants included. The store root `:_managed:` means the whole store. An id of another store is refused with `400 invalid-parameters-format`. Defaults to the whole store.
                          """
            ,
              key: "types"
              type: "array of strings"
              optional: true
              http:
                text: "query parameter"
              description: """
                          Only events of these types.
                          """
            ,
              key: "fromTime"
              type: "number"
              optional: true
              http:
                text: "query parameter"
              description: """
                          Only events at or after this time, in seconds since the epoch.
                          """
            ,
              key: "toTime"
              type: "number"
              optional: true
              http:
                text: "query parameter"
              description: """
                          Only events at or before this time, in seconds since the epoch.
                          """
            ,
              key: "limit"
              type: "number"
              optional: true
              http:
                text: "query parameter"
              description: """
                          A whole number from 1 to 10000. Defaults to 1000.
                          """
            ,
              key: "skip"
              type: "number"
              optional: true
              http:
                text: "query parameter"
              description: """
                          The number of events to skip.
                          """
            ,
              key: "sortAscending"
              type: "boolean"
              optional: true
              http:
                text: "query parameter"
              description: """
                          `true` for the oldest first.
                          """
            ]
          result:
            http: "200 OK"
            properties: [
              key: "events"
              type: "array of objects"
              description: """
                          The events, as [events](/reference/#data-structure-event).
                          """
            ]
          errors: [
            key: "invalid-parameters-format"
            http: "400"
            description: """
                        A malformed parameter, a stream id of another store, or another parameter.
                        """
          ,
            key: "unknown-resource"
            http: "404"
            description: """
                        No retained data under this id, or the managed store is not active.
                        """
          ]
          examples: [
            title: "Reading the AI usage of an erased account"
            params:
              userId: "cm4f2x8k10000a1b2c3d4e5f6"
              streams: '[":_managed:ai-usage"]'
              limit: 1
            result:
              events: [
                id: "cm4f3a1b20005q6w7e8r9t0y1"
                streamIds: [":_managed:ai-usage-llm"]
                type: "count/generic"
                content: 1532
                time: 1795990000
                created: 1795990000
                createdBy: "cl9r1t2y30003m4n5b6v7c8x9"
                modified: 1795990000
                modifiedBy: "cl9r1t2y30003m4n5b6v7c8x9"
              ]
          ]
        ,
          id: "managedStorage.deleteRetained"
          type: "method"
          title: "Purge retained data"
          http: "DELETE /system/admin/managed-storage/retained/{userId}"
          httpOnly: true
          server: "core"
          description: """
                      Purges the retained data of an erased account and its retention record, for good. Permission `managedStorage:delete`, recent second factor. Without a call, `managedStorage.retentionDays` (when set) purges the data its erasure is older than.
                      """
          params:
            properties: [
              key: "userId"
              type: "string"
              http:
                text: "set in request path"
              description: """
                          The user id of the erased account.
                          """
            ]
          result:
            http: "200 OK"
            properties: [
              key: "retainedDeletion"
              type: "object"
              description: """
                          `{ userId }` of the purged data.
                          """
            ]
          errors: [
            key: "unknown-resource"
            http: "404"
            description: """
                        No retained data under this id, or the managed store is not active.
                        """
          ,
            key: "forbidden"
            http: "403"
            description: """
                        The administrator session's second factor is not recent enough (`data.stepUp: true`).
                        """
          ]
          examples: [
            title: "Purging the retained data of an account"
            params:
              userId: "cm4f2x8k10000a1b2c3d4e5f6"
            result:
              retainedDeletion:
                userId: "cm4f2x8k10000a1b2c3d4e5f6"
          ]
        ]
      ,
        id: "config.effective.get"
        type: "method"
        title: "Get the effective configuration"
        http: "GET /system/admin/config/effective"
        httpOnly: true
        server: "core"
        description: """
                    The configuration the answering core runs with (from open-pryv.io 2.0.0-rc.90), one entry per key with the layer that set it, secrets redacted. For a record of processing activities or an impact assessment (the technical measures in force), a configuration baseline, or comparing cores. It shows configured values, not that a control works. Per core and per API worker: call each core (see `GET /system/admin/cores`); values only the master process sets are not in it. Audited without a user, logged, never cached (`Cache-Control: no-store`). An administrator session needs `configEffective:read`. From 2.0.0-rc.92, a value held in the [platform store](/customer-resources/platform-configuration/) is reported with source `platform-db`.

                    **Entries.** `keys` maps each dotted path (`http.port`, `oauth.signingKeys.0.kid`; a `.` inside a name is written `\\.`) to `{ value, source, scope }`, sorted. `source` is the layer that set the value: `default-file`, `base-file` (the `--config` or `NODE_ENV` file), `override-file`, `bootstrap-file`, `env`, `argv`, `derived` (computed at boot), `service-info`, `shipped-plugin`, `built-in`, or `platform-db` for an observability value a platform setting decides. `scope` is `platform` when every core of the platform is expected to hold the same value, `core` when it differs by design (host, ports, paths, local credentials, local tuning). Only the sections of the shipped `default-config.yml` (plus `service`, `serviceInfoUrl`, `accessState`) are reported: other environment variables and command-line flags never are, and unknown top-level keys of the configuration files are listed by name in `configMeta.unknownTopLevelKeys`.

                    **Redaction.** A secret, or a subtree that can carry credentials (SMS provider endpoints, telemetry headers, data-store settings, OAuth extension options), is `{ redacted: true, class, set, type }` with optionally `placeholder: true` (the value is a template one such as `REPLACE ME`), `size` (entries of a redacted list or subtree) and `fingerprint`: 12 hex characters of an HMAC keyed by `auth.filesReadTokenSecret` over the path and the value. Equal values on two cores show the same fingerprint; a guessed value cannot be tested against it without `auth.filesReadTokenSecret`. Every entry that hides all or part of its value carries one (a sanitised URL too), except `auth.adminAccessKey` and `auth.filesReadTokenSecret`. No fingerprint at all when `auth.filesReadTokenSecret` is a placeholder, a value published with the server's development or test configuration, or shorter than 16 characters (`configMeta.secretFingerprints: false`). The protection of the fingerprints rests on that secret: use 32 or more random characters (`openssl rand -base64 32`). `class` is `secret`, `opaque`, `unclassified` (a key no rule names, such as an unknown member of the OAuth, syslog or data-store settings, or a shown key whose name looks like a secret), `value-pattern` (a value that contains a configured secret or its base64 or URL-encoded form, a PEM block, a `Bearer`/`Basic` credential, a JWT, key-like material or a `user:password@host` shape, or a URL that does not parse cleanly), `shape-mismatch` (a value where the defaults hold a section, or the reverse) or `unsupported-type`. A shown URL loses its credentials, query values, `;` parameters and fragment (`sanitized: true`); some URLs (service endpoints) show their origin only.

                    **Files report** (from open-pryv.io 2.0.0-rc.99). `files` says, for every key set in this core's own files, environment or command line, what that line does now that the platform store can hold values: `removable` (it changes nothing: its value is the default, or the platform store value this core applies), `movable` (the platform store can hold it) or `floor` (it stays in this core's files), with the `reason` and the `layers` that set it. No value is in it. See [Slimming a core's files](/customer-resources/platform-configuration/#slimming-a-cores-files). `keys` and the digests are unchanged by it.

                    **Digests.** `configMeta.digests.platform` and `.full` are the SHA-256 (hex) of the canonical JSON of `{ format, keys }` (object keys sorted in UTF-16 code unit order, as JavaScript sorts strings; no whitespace), the entries without `source` and `scope`: `platform` over the `platform` entries, to compare cores, and `full` over all entries, to compare a core with an earlier snapshot. Anyone holding the document can recompute them. Redacted values enter the digests through their fingerprints, so without fingerprints (`secretFingerprints: false`) a change of a hidden value does not change them.
                    """
        params:
          properties: [
            key: "digest"
            type: "boolean"
            optional: true
            http:
              text: "query parameter"
            description: """
                        `true` answers `configMeta` only (no `keys`), for a cheap drift check. Defaults to `false`.
                        """
          ]
        result:
          http: "200 OK"
          properties: [
            key: "configMeta"
            type: "object"
            description: """
                        `format` (`pryv-effective-config/1`), `coreId`, `apiVersion`, `snapshotAt` (ISO 8601), `digestAlgorithm` (`sha256`), `digests` (`full`, `platform`), `secretFingerprints`, `sourceFiles` (the file name of each file layer), `unknownTopLevelKeys`.
                        """
          ,
            key: "keys"
            type: "object"
            description: """
                        The entries, as described above. Absent with `digest=true`.
                        """
          ,
            key: "files"
            type: "object"
            optional: true
            description: """
                        From 2.0.0-rc.99: the files report, `{ <key>: { status, reason, layers } }`, `status` one of `removable`, `movable`, `floor`, `layers` the layers that set the key, the one in force first (`override-file`, `bootstrap-file`, `host-config`, `argv`, `env`, `base-file`). A subtree reported as one redacted entry in `keys` is one key here, and an array is one key. Absent with `digest=true`, and when the report could not be made (`keys` are still answered).
                        """
          ]
        errors: [
          key: "invalid-parameters-format"
          http: "400"
          description: """
                      `digest` is not `true` or `false`, or another parameter is given.
                      """
        ,
          key: "api-unavailable"
          http: "503"
          description: """
                      The platform storage is unreachable, so the observability values cannot be resolved.
                      """
        ]
        examples: [
          title: "Reading the effective configuration"
          params: {}
          result:
            configMeta:
              format: "pryv-effective-config/1"
              coreId: "core-1"
              apiVersion: "2.0.0"
              snapshotAt: "2026-11-22T10:00:00.000Z"
              digestAlgorithm: "sha256"
              digests:
                full: "399cfbab106b6c9b6b9e7f0d058796d85d14c919636ddb58c8433ea1f956310b"
                platform: "ea771f00af26080946a9b9b7f86071d331b6fbc913c593604a2ac3ca690d3435"
              secretFingerprints: true
              sourceFiles:
                "override-file": "override-config.yml"
                "default-file": "default-config.yml"
              unknownTopLevelKeys: []
            keys:
              "auth.adminAccessKey":
                redacted: true
                class: "secret"
                set: true
                type: "string"
                source: "override-file"
                scope: "platform"
              "dns.domain":
                value: "example.com"
                source: "override-file"
                scope: "platform"
              "http.port":
                value: 3000
                source: "default-file"
                scope: "core"
              "services.email.smtp.auth.pass":
                redacted: true
                class: "secret"
                set: true
                type: "string"
                fingerprint: "9f2c1a77b0e4"
                source: "override-file"
                scope: "core"
        ]
      ]
    ,
      id: "service"
      title: "Service"
      description: """
                  Methods for collecting service information such as details about the platform and the API, connected apps or hostings (core server locations).
                  """
      sections: [
        id: "hostings.get"
        type: "method"
        title: "Get hostings"
        http: "GET /hostings"
        httpOnly: true
        server: "register"
        description: """
                    Get the list of all available hostings for data storage locations.

                    The keys of the `hostings` objects are the values the `hosting` parameter of [Create user](#create-user) accepts. On a multi-core platform, a core configured without a hosting (`core:hosting`) belongs to the hosting `default`; without a `hostings` configuration the only key listed is `default`, and it stands for any core. Cores of different hostings may fall under different rules (a jurisdiction, a regulation): from open-pryv.io 2.0.0-rc.90 a registration for a hosting that no available core serves is refused rather than placed on another core.

                    From open-pryv.io 2.0.0-rc.106 the hierarchy can be held once for the whole platform in the platform store (key `hostings`, which replaces the configuration files' value on every core: see [The hostings hierarchy](/customer-resources/platform-configuration/#the-hostings-hierarchy)), and an administrator can close a core to new accounts ([Open or close a core to new accounts](/reference-admin/#open-or-close-a-core-to-new-accounts)): a hosting whose cores are all closed is listed with `available: false`.

                    From open-pryv.io 2.0.0-rc.108, `availableCore` is the URL of a core of the hosting whose address the answering core knows (never its own URL for another core, never empty): a hosting none of whose cores has a known address (on a platform without `dns.domain`, a core that joined moments ago) is listed with `available: false` until it has one; retry.
                    """
        params:
          properties: []
        result:
          http: "200 OK"
          properties: [
            key: "regions"
            type: "Object"
            description: """
                        Object containing multiple regions, containing themselves multiple zones, containing themselves multiple **hostings**.
                        You need to use the `availableCore` URL as endpoint for the [Create user API method](#create-user).
                        """
          ]
        examples: [
          title: "Fetching the hostings for a Pryv.io platform"
          params: {}
          result:
            examples.register.hostings[0]
        ]
      ,
        id: "apps.get"
        type: "method"
        title: "Get apps"
        http: "GET /apps"
        httpOnly: true
        server: "register"
        description: """
                    Retrieve the list of applications connected to the platform.
                    """
        params:
          properties: []
        result:
          http: "200 OK"
          properties: [
            key: "apps"
            type: "array"
            description: """
                        An array listing all the applications connected to the Pryv.io platform.
                        """
          ]
        examples: [
          title: "Retrieving the list of applications connected to the platform."
          params: {}
          result:
            "apps": examples.register.apps
        ]
      ,
        id: "apps.getOne"
        type: "method"
        title: "Get app"
        http: "GET /apps/{appid}"
        httpOnly: true
        server: "register"
        description: """
                    Retrieve information about a given application.
                    """
        params:
          properties: [
            key: "appid"
            type: "string"
            http:
              text: "set in request path"
            description: """
                        The id of the application to look for.
                        """
          ]
        result:
          http: "200 OK"
          properties: [
            key: "app"
            type: "object"
            description: """
                        An object listing information about the given application.
                        """
          ]
        examples: [
          title: "Retrieving information about a given application."
          params: {}
          result:
            "app": examples.register.apps[0]
        ]
      ]
    ,
      id: "users"
      title: "Users"
      description: """
                  Methods for managing users.
                  """
      sections: [
        id: "users.create"
        type: "method"
        title: "Create user"
        http: "POST /users"
        httpOnly: true
        server: "core"
        description: """
                    Creates a new user account. The method's parameters can be customized with the [system streams configuration](/customer-resources/system-streams/).
                    Enforces password complexity rules if enabled (set via the corresponding platform settings).

                    Before Pryv.io 1.6, this route was served by the register server on `/user`
                    """
        params:
          properties: [
            key: "appId"
            type: "string"
            description: """
                        Your app's unique identifier.
                        """
          ,
            key: "username"
            type: "string"
            description: """
                        The user's username.
                        """
          ,
            key: "password"
            type: "string"
            description: """
                        The user's password, 6 to 100 characters (`password-invalid` otherwise; from open-pryv.io 2.0.0-rc.102 its message states these bounds, it said 5 to 23 before).
                        """
          ,
            key: "email"
            type: "string"
            description: """
                          The user's e-mail address, used for password retrieval.
                          """
          ,
            key: "invitationToken"
            type: "string"
            optional: true
            description: """
                          An invitation token, necessary when users registration is limited to a specific set of users.
                          Platform administrators may limit users registration by configuring a list of authorized invitation tokens.
                          If this is not the case, users registration is open to everyone and this parameter can be omitted.

                          """
          ,
            key: "language"
            type: "string"
            optional: true
            description: """
                          The user's preferred language as a 2-letter ISO language code.
                          """
          ,
            key: "referer"
            type: "string"
            optional: true
            description: "A referer id potentially used for analytics."
          ,
            key: "emailProof"
            type: "string"
            optional: true
            description: """
                          The proof that the holder controls `email`, from [verify an email challenge](#verify-an-email-challenge). Required on platforms that require email verification at registration; ignored otherwise.
                          """
          ,
            key: "hosting"
            type: "string"
            optional: true
            description: """
                          (Multi-core platform) The key of the hosting to create the account in, as [Get hostings](#get-hostings) lists them. The account is created on an available core of that hosting, whichever core received the request. Without it, the account is placed on any available core. From open-pryv.io 2.0.0-rc.90, a hosting that no available core serves refuses the registration with `400 invalid-parameters-format` (see below) before anything is reserved; earlier releases created the account on the core that received the request, whatever its hosting.
                          """
          ,
            key: "externalId"
            type: "object"
            optional: true
            description: """
                          A record id of your system to link to the new account: `{ namespace, blindedValue, mode? }`, as in the `externalId` of the [auth request](/reference/#auth-request) (see [External ids](/customer-resources/external-ids/)). An id nobody holds is linked to the new account. An id another account holds leaves the new account unlinked in `hint` mode (send the user to sign in with the account that holds it), and refuses the registration with `409 external-id-already-claimed` in `forced` mode, before anything is reserved. A malformed value or an unknown namespace refuse the registration before anything is reserved. Requires an open-pryv.io release later than 2.0.0-rc.56, and 2.0.0-rc.59 or later for the `forced` mode (an older core refuses it with `invalid-parameters-format`).
                          """
          ]
        result:
          http: "200 OK"
          properties: [
            key: "username"
            type: "string"
            description: """
                          A confirmation of the user's username.
                          """
          ,
            key: "apiEndpoint"
            type: "string"
            description: """
                         The apiEndpoint to reach this account. It includes a personal access token.
                         """
          ,
            key: "externalIdLinked"
            type: "boolean"
            optional: true
            description: """
                         Present when the registration carried an `externalId`: `true` when the id is now linked to the new account, `false` when another account holds it or it could not be linked.
                         """
          ]
        errors: [
          key: "invalid-parameters-format"
          http: "400"
          description: """
                      A parameter is missing or malformed, the password does not match password complexity rules (if enabled), or the `externalId` is malformed or names an unknown namespace (`data.param` names the field, never the value). For the registration fields, each entry of the `data` array carries a `code` naming the field and the fault: `appid-invalid`, `username-required`, `username-invalid`, `password-required`, `password-invalid`, `email-required`, `email-invalid`, `invitationToken-invalid`, `referer-invalid` or `language-invalid` (with `message` and `param`).

                      (Multi-core platform, from open-pryv.io 2.0.0-rc.90) No available core serves the requested `hosting`: `data: { param: 'hosting', reason }`, where `reason` is `hosting-unknown` (no core of the platform has this hosting) or `hosting-unavailable` (its cores take no new account). Nothing is reserved. Choose a hosting [Get hostings](#get-hostings) lists as available, or leave `hosting` out.
                      """
        ,
          key: "forbidden"
          http: "403"
          description: """
                      The platform requires email verification at registration and `emailProof` is missing, expired or not for this `email` (`data.emailVerificationRequired: true`).
                      """
        ,
          key: "external-id-already-claimed"
          http: "409"
          description: """
                      (`externalId` in `forced` mode) Another account holds the id (`data: { namespace, reason: 'value-taken' }`, never which account). Nothing is reserved: send the user to sign in with the account that holds it. From open-pryv.io 2.0.0-rc.101 also when another account of this core claims the id between the check and the account write: the registration is refused with everything it reserved given back (before, the account was created unlinked, `externalIdLinked: false`). The id is linked before the account is written in this mode, so a core that stops between the two (a crash) leaves the id claimed by no account: every forced registration with it answers this error until the operator runs `bin/reconcile-user-cores.js --ext-ids` on that core, which releases it.
                      """
        ,
          key: "cross-core-registration-failed"
          http: "503"
          description: """
                      (Multi-core platform) The registration landed on one core for another core's hosting, and that core could not take it: it is unreachable, or it refused the forward itself. Nothing is created; retry later. A refusal of the registration by that core (e.g. `409 item-already-exists`) is answered as that core answered it. From open-pryv.io 2.0.0-rc.62 (earlier releases answer `500 unexpected-error` in these cases, and for any refusal by the other core).

                      From open-pryv.io 2.0.0-rc.108, also when the core answering has no usable address for the selected core yet (on a platform without `dns.domain`, a core that joined moments ago), or only its own: nothing is sent and nothing is created. Up to 2.0.0-rc.107 such a registration could be created for good on the core that received it.
                      """
        ,
          key: "too-many-requests"
          http: "429"
          description: """
                      The server is hashing too many passwords at once: nothing is created and the username stays free. Retry after the `Retry-After` header (5 seconds), also given as `error.data.retryAfterSeconds`. From open-pryv.io 2.0.0-rc.87.
                      """
        ,
          key: "api-unavailable"
          http: "503"
          description: """
                      (Multi-core platform, from open-pryv.io 2.0.0-rc.90) The platform database did not answer within the wait (a leader change, or the core cannot reach it), so the core could not check the username, the invitation or the hosting. Retry after the `Retry-After` header (2 seconds). See [api-unavailable](/reference/#basics-errors-usual-errors).
                      """
        ]
        examples: [
          title: "Creating a user."
          params:
            appId: examples.register.appids[0]
            username: examples.users.two.username
            password: examples.users.two.password
            email: examples.users.two.email
            invitationToken: examples.register.invitationTokens[0]
            language: examples.register.languageCodes[0]
            referer: examples.register.referers[0]
          result:
            username: examples.users.two.username
            apiEndpoint: examples.users.two.apiEndpoint.pryvLab
        ]
      ,
        id: "username.check"
        type: "method"
        title: "Check username"
        http: "GET /{username}/check_username"
        httpOnly: true
        server: "register"
        description: """
                    Check the availability and validity of a given username. On a DNS-less setup the route is `https://{hostname}/reg/{username}/check_username`.
                    """
        params:
          properties: [
            key: "username"
            type: "string"
            http:
              text: "set in request path"
            description: """
                        The username to check.
                        """
          ]
        result:
          http: "200 OK"
          properties: [
            key: "reserved"
            type: "boolean"
            description: """
                        `true` if registration would refuse the username: an account holds it (as its username or a former one), or the platform answers that name itself (reserved names, DNS records). `false` otherwise.

                        From open-pryv.io 2.0.0-rc.100 the reserved names include the first segment of every account route: `access-info`, `accesses`, `delegations`, `events`, `oauth-apps`, `oauth-publisher`, `shared-secrets`, `streams`, `webhooks` joined `account`, `profile` and the others. An existing account of such a name keeps working by path (`https://{hostname}/events/events`) and restores from a backup; on its own host (`https://events.<domain>/events`) that path is read as the account's root.
                        """
          ]
        errors: [
          key: "invalid-parameters-format"
          http: "400"
          description: """
                      The username is malformed: the `data` array entry carries `code: 'username-invalid'`.
                      """
        ]
        examples: [
          title: "Checking availability and validity of a given username"
          params: {
            username: examples.users.two.username
          }
          result:
            reserved: false
        ,
          title: "Special case where the username is part of the reserved list."
          params: {
            username: examples.users.reserved.username
          }
          result:
            reserved: true
        ]
      ,
        id: "emails.check"
        type: "method"
        title: "Check email existence"
        http: "GET /{email}/check_email"
        httpOnly: true
        server: "register"
        description: """
                    Check whether an account holds an email address. Every call counts in a lookup budget per client address, shared with the other public email lookups. On a DNS-less setup the route is `https://{hostname}/reg/{email}/check_email`.
                    """
        params:
          properties: [
            key: "email"
            type: "string"
            http:
              text: "set in request path"
            description: """
                        The email address to check.
                        """
          ]
        result:
          http: "200 OK"
          properties: [
            key: "reserved"
            type: "boolean"
            description: """
                        `false`: no account holds the address (an address an account holds answers `409 item-already-exists`).
                        """
          ]
        errors: [
          key: "invalid-parameters-format"
          http: "400"
          description: """
                      The address is malformed: the `data` array entry carries `code: 'email-invalid'`.
                      """
        ,
          key: "item-already-exists"
          http: "409"
          description: """
                      An account holds the address (`data.email`).
                      """
        ,
          key: "too-many-attempts"
          http: "429"
          description: """
                      The email-lookup budget of this client address is spent. Retry after the `Retry-After` header (seconds).
                      """
        ]
        examples: [
          title: "Checking the existence of an account's email address."
          params: {
            email: examples.users.two.email
          }
          result:
            reserved: false
        ]
      ,
        id: "emailChallenge.request"
        type: "method"
        title: "Request an email challenge"
        http: "POST /email-challenge"
        httpOnly: true
        server: "register"
        description: """
                    First step of the email verification at registration, on platforms where the operator requires a proved address before an account is created (`account.emailVerification.requireAtRegistration`, off by default). Mails a one-time code to the address; exchange it with [verify an email challenge](#verify-an-email-challenge) for the `emailProof` that [create user](#create-user) then requires. See the [email verification guide](/guides/email-verification/).

                    The code has 10 characters (8 before 2.0.0-rc.90), shown as `XXXXX-XXXXX`; it is single-use and short-lived (10 minutes by default). Requesting a new code invalidates the previous one for that address. No authentication; the limits are kept per address. On a DNS-less setup the route is `https://{hostname}/reg/email-challenge`.
                    """
        params:
          properties: [
            key: "email"
            type: "string"
            description: """
                        The address to prove.
                        """
          ,
            key: "language"
            type: "string"
            optional: true
            description: """
                        The language of the mail, as a 2-letter ISO language code (the platform's default language otherwise).
                        """
          ]
        result:
          http: "200 OK"
          properties: [
            key: "sent"
            type: "boolean"
            description: """
                        `true`: the code was mailed.
                        """
          ]
        errors: [
          key: "invalid-parameters-format"
          http: "400"
          description: """
                      The address is malformed, or the mail server refused it for good (`data: { email, reason: 'recipient-rejected' }`; the challenge is released).
                      """
        ,
          key: "forbidden"
          http: "403"
          description: """
                      The platform does not require email verification at registration (`data.emailVerificationRequired: false`).
                      """
        ,
          key: "item-already-exists"
          http: "409"
          description: """
                      An account already holds the address (`data.email`).
                      """
        ,
          key: "too-many-attempts"
          http: "429"
          description: """
                      A limit was reached: `data.reason` is `cooldown` (wait `data.retryAfterSeconds`, also in the `Retry-After` header), `daily-limit` or `failure-budget` (come back later). The lookups of the address also count in the per-client-address email-lookup budget.
                      """
        ]
        examples: [
          title: "Requesting a code."
          params:
            email: examples.users.two.email
            language: "en"
          result:
            sent: true
        ]
      ,
        id: "emailChallenge.verify"
        type: "method"
        title: "Verify an email challenge"
        http: "POST /email-challenge/verify"
        httpOnly: true
        server: "register"
        description: """
                    Second step of the email verification at registration: exchanges the code mailed by [request an email challenge](#request-an-email-challenge) for an `emailProof`, to pass to [create user](#create-user) (or, from open-pryv.io 2.0.0-rc.99, to [create a controlled account](/reference/#methods-delegations-delegations-createAccount)). The proof is bound to the address and expires (30 minutes by default). The separator and the case of the code do not matter. In a cluster the code verifies on any core. On a DNS-less setup the route is `https://{hostname}/reg/email-challenge/verify`.
                    """
        params:
          properties: [
            key: "email"
            type: "string"
            description: """
                        The address the code was sent to.
                        """
          ,
            key: "code"
            type: "string"
            description: """
                        The code, as the holder typed it.
                        """
          ]
        result:
          http: "200 OK"
          properties: [
            key: "emailProof"
            type: "string"
            description: """
                        The proof to pass as `emailProof` to [create user](#create-user).
                        """
          ]
        errors: [
          key: "invalid-access-token"
          http: "401"
          description: """
                      The code is wrong, unknown or expired (one answer for all). `data.attemptsRemaining` says how many tries the pending code has left.
                      """
        ,
          key: "forbidden"
          http: "403"
          description: """
                      The platform does not require email verification at registration (`data.emailVerificationRequired: false`).
                      """
        ,
          key: "too-many-attempts"
          http: "429"
          description: """
                      The attempts on the code are spent (`data.reason: 'exhausted'`): the code is discarded, request a new one.
                      """
        ]
        examples: [
          title: "Exchanging a code for a proof."
          params:
            email: examples.users.two.email
            code: "K7M4-P9RX"
          result:
            emailProof: "chtplghfp0000hqjx814u6393"
        ]
      ,
        id: "email.username.get"
        type: "method"
        title: "Get username from email"
        http: "GET /{email}/username"
        httpOnly: true
        server: "register"
        description: """
                    Get the username of a Pryv.io account according to the given email. No setting turns it off: the lookups of an address are counted per client address, with the other public email lookups (`check_email`, `uid`, `/reg/cores?email=`, the registration email challenge), 30 a minute, past which the call answers `429` with `Retry-After`.

                    On multi-node platforms that store identifiers pseudonymised, a node that does not host the requested account answers with a `307` redirect to the account's home node — the home node URL is also returned in a `{ "server": "<url>" }` JSON body for clients that do not follow redirects automatically. The home node resolves and returns the username. Clients that follow redirects (including the official libraries) handle this transparently; single-node platforms answer directly without a redirect.
                    """
        params:
          properties: [
            key: "email"
            type: "string"
            http:
              text: "set in request path"
            description: """
                        The email address to look for.
                        """
          ]
        result:
          http: "200 OK"
          properties: [
            key: "username"
            type: "string"
            description: """
                        The username linked to the given email.
                        """
          ]
        errors: [
          key: "unknown-email"
          http: "404"
          description: """
                      The given email address is unknown (unregistered).
                      """
        ,
          key: "api-unavailable"
          http: "503"
          description: """
                      (Multi-core platform, from open-pryv.io 2.0.0-rc.101) The platform has no usable address for the core that hosts the account: no url known for it, or one that leads back to the core that answers (its own url in any spelling: letter case, an explicit default port, a final slash; or its configured `core.url`), as when that core has no `core.url` and the platform no `dns.domain`. No redirect is sent; retry later. The same answer is given by `GET /reg/{email}/uid` and by `GET` or `POST /reg/{username}/server`. Before, these routes redirected to the core that answers, to `null/` or to a relative path.
                      """
        ]
        examples: [
          title: "Retrieving a username from a given email."
          params: {
            email: examples.users.two.email
          }
          result:
            "username": examples.users.two.username
        ]
      ,

        id: "cores.get"
        type: "method"
        title: "Get core"
        http: "GET /cores"
        httpOnly: true
        server: "register"
        description: """
                    Get the core of a Pryv.io account according to the given username or email. You must provide **only** one of them.

                    **By email the answer is a core URL only**, never an API endpoint naming the account (from open-pryv.io 2.0.0-rc.100, **behaviour change**): on a multi-core platform the core of the account holding the address, otherwise this core's own URL, for a known address as for an unknown one. Before, a single core answered the account's API endpoint (holding its username) in cleartext mode, and `404` for a known address in hashed mode. To learn the username, use [get username from email](#get-username-from-email). By email the lookup is counted with the other public email lookups (30 a minute per client address, then `429`). Lookups by username are unchanged.
                    """
        params:
          properties: [
            key: "username"
            type: "string"
            description: """
                        The username to look for.
                        """
          ,
            key: "email"
            type: "string"
            description: """
                        The email to look for. When using the email parameter, you will always get a core URL returned, even if no such email is registered.
                        This is meant to prevent email discovery.
                        """
          ]
        result:
          http: "200 OK"
          properties: [
            key: "core"
            type: "object"
            description: "The core by username"
          ]
        errors: [
          key: "api-unavailable"
          http: "503"
          description: """
                      (Multi-core platform, from open-pryv.io 2.0.0-rc.108) The account's core has no usable address on the core answering (none known yet, as for a core that joined moments ago on a platform without `dns.domain`, or one that leads back to the core that answers), by username or by email. No wrong URL is answered; retry later.
                      """
        ]
        examples: [
          title: "Retrieving the core URL for a given username."
          params: {
            username: "trench"
          }
          result:
            core:
              url: "https://co1.pryv.me/"
        ,
          title: "Retrieving the core URL for a non-existing email."
          params: {
            email: "adam-gibson@replacement.tech"
          }
          result:
            core:
              url: "https://co3.pryv.me/"
        ]
      ,

        id: "extIdCores.get"
        type: "method"
        title: "Get core holding an external id"
        http: "POST /ext-id/cores"
        httpOnly: true
        server: "register"
        description: """
                    Get the base URL of the core holding an [external id](/customer-resources/external-ids/): the core of the one account that claimed it. It never tells which account. No authentication. On a DNS-less setup the route is `https://{hostname}/reg/ext-id/cores`.

                    It is a `POST` so the blinded value never appears in a URL. An unknown namespace and an id nobody claimed give the same answer, `404 unknown-resource`.

                    Every lookup counts toward a budget per client address (an IPv4 address, or the /64 of an IPv6 address), kept by each core and shared with the refused claims of [claim an external id](/reference/#claim-an-external-id): at most 10 in a one-minute window opened by the first. Past it the lookup is refused with `429 too-many-attempts` until the window ends. The address is read through `http.trustedProxies`. Users behind one NAT, or a bridge server, share that budget with their claims (see [claim an external id](/reference/#claim-an-external-id)). From open-pryv.io 2.0.0-rc.100 the method (`auth.extIdCores`) is refused inside a batch call or over socket.io (`invalid-operation`), as the email lookups are: through them the budget did not apply.
                    """
        params:
          properties: [
            key: "namespace"
            type: "string"
            description: """
                        The namespace of the id.
                        """
          ,
            key: "blindedValue"
            type: "string"
            description: """
                        The blinded value of the record id, `HMAC(K_namespace, recordId)`: base64url without padding, 16 to 64 bytes once decoded.
                        """
          ]
        result:
          http: "200 OK"
          properties: [
            key: "server"
            type: "string"
            description: """
                        The base URL of the core holding the id.
                        """
          ]
        errors: [
          key: "invalid-parameters-format"
          http: "400"
          description: """
                      The blinded value is malformed. The error never echoes the value.
                      """
        ,
          key: "unknown-resource"
          http: "404"
          description: """
                      The namespace is unknown, or no account holds the id (from open-pryv.io 2.0.0-rc.96 with `data.id: 'unknown-external-id'`, the same for both).
                      """
        ,
          key: "too-many-attempts"
          http: "429"
          description: """
                      More than 10 lookups or refused claims within one minute from this client address on this core. The id is not looked up. Retry after the `Retry-After` header (seconds), also given as `error.data.retryAfterSeconds`.
                      """
        ,
          key: "api-unavailable"
          http: "503"
          description: """
                      (Multi-core platform, from open-pryv.io 2.0.0-rc.108) The id is held by an account of another core, and the core answering has no usable address for that core (none known yet, as for a core that joined moments ago on a platform without `dns.domain`, or its own). Never an empty URL; retry later.
                      """
        ]
        examples: [
          title: "Finding the core that holds an external id."
          params:
            namespace: "clinic-ehr"
            blindedValue: "5axJiZtfRrrFmLoDoJc9LWUadGJBz-ByjoE8SAAHBz4"
          result:
            server: "https://co1.pryv.me/"
        ]
      ,

        id: "users.delete"
        type: "method"
        title: "Delete user"
        http: "DELETE /users/{username}"
        httpOnly: true
        trustedOnly: true
        server: "core"
        description: """
                    Deletes a user account. This method must be enabled in the platform configuration. You should fetch the URL of the core where the user data is stored using the [Get core](#get-core) method.
                    - When performed by the account owner, this method requires a personal token.
                    - For platform administrators, please refer to [its Delete user method](/reference-admin/#delete-a-user-full).
                    - For Open Pryv.io users, this method requires to provide the [auth:adminAccessKey](https://github.com/pryv/open-pryv.io#config) as `Authorization` header.
                    """
        params:
          properties: [
            key: "username"
            type: "string"
            http:
              text: "set in request path"
            description: """
                          The username of the account to delete.
                          """
          ]
        result:
          http: "200 OK"
          properties: [
            key: "userDeletion"
            type: "object"
            description: """
                          The deleted user.
                          """
          ]
        examples: [
          title: "Deleting a user."
          params:
            username: "mark-kaminski"
          result:
            userDeletion:
              username: "mark-kaminski"
        ]

      ,

        id: "access.create"
        type: "method"
        title: "Create access request"
        http: "POST /reg/access"
        httpOnly: true
        server: "register"
        description: """
                    Creates a new access authorization request. The requesting app calls this method, then polls
                    the returned URL until the user accepts or refuses the request.
                    This implements the Pryv.io OAuth-like authorization flow.
                    """
        params:
          properties: [
            key: "requestingAppId"
            type: "string"
            description: """
                        The id of the app requesting access.
                        """
          ,
            key: "requesterDisplay"
            type: "object"
            optional: true
            description: """
                        How the auth page names the app: `{ name, logoUri?, purpose? }`. `name` and `purpose` are a text or a map of texts by language code (1 to 32 languages); the caps count the stored form (trimmed, NFC-normalised) in UTF-16 code units: `name` 1 to 64, with at least one letter or digit, `purpose` 1 to 140. Refused characters, in the text as sent: control, format (zero-width, bidi, and the zero-width joiner and non-joiner on purpose), private-use, surrogate, unassigned, line and paragraph separators, and variation selectors (U+FE0F is allowed only after a symbol or emoji). `logoUri` is an https URL without user information or fragment, stored and served in its canonical URL form (as a browser parses it, an international host in its `xn--` form), at most 2048 characters in that form. Self-declared and unverified: the auth page shows the name with a fixed "not verified" note and the raw `requestingAppId`, and prefers the platform's app catalog entry when there is one (see the [auth request](/reference/#auth-request)). A malformed value is a `400 invalid-parameters` naming the key, never the value; `null` is the same as not sending it; unknown keys inside are ignored. With `access.requesterDisplay: off` (default `declared`) a well-formed value is accepted and ignored, a malformed one still refused. A `logoUri` whose host (`host`, or `host:port` for a port other than 443), matched on the canonical form, is not in `access.logoHosts` (default empty) is dropped. The request's size ceiling (`access:maxRequestBytes`) still applies. Not kept on the created access. Requires open-pryv.io 2.0.0-rc.94 or later.
                        """
          ,
            key: "requestedPermissions"
            type: "array of permission objects"
            description: """
                        The permissions requested by the app.
                        """
          ,
            key: "returnURL"
            type: "string"
            optional: true
            description: """
                        An optional URL to redirect the user to after accepting or refusing.
                        Absent, `false` or `"false"` means no redirect (the app polls). Otherwise an absolute URL with no
                        `user:password@` part and a scheme other than `javascript:`, `data:`, `vbscript:` or
                        `blob:`; when the platform binds the requesting app to its origins (`access.returnOrigins`), it
                        must also be on one of them. A refused value answers `400 invalid-parameters` with
                        `data.param: "returnURL"`, before any request is created.
                        """
          ,
            key: "clientData"
            type: "object"
            optional: true
            description: """
                        Optional metadata the requesting app wants to attach to the request.
                        """
          ,
            key: "token"
            type: "string"
            optional: true
            description: """
                        A token the app chooses for the access; the auth page applies it through [create access](/reference/#methods-accesses-accesses-create). Omit it to get a generated one (25 characters). Since 2.0.0-rc.90 a token shorter than 16 characters after slugification is refused up front with `400 invalid-parameters`, before the user signs in, rather than failing after consent.
                        """
          ,
            key: "credentialHandoff"
            type: "string"
            optional: true
            description: """
                        Ask that the token be delivered through a one-time shared secret rather than returned in the poll. The only accepted value is `shared-secret`; anything else is a `400 invalid-parameters`. When the server understands it, the `ACCEPTED` poll carries a `handoff` key instead of `token` (see [Poll access request](#poll-access-request)) and the 201 echoes `credentialHandoff` back. An older core drops the field and echoes nothing, so the request degrades to inline `token` delivery.
                        """
          ,
            key: "pollChallenge"
            type: "string"
            optional: true
            description: """
                        The poll proof, as in OAuth PKCE (RFC 7636, method `S256`): the base64url (no padding) SHA-256 of the ASCII bytes of a random verifier the app keeps secret, exactly 43 characters of `A-Z a-z 0-9 - _`. The verifier is 43 to 128 characters of `A-Z a-z 0-9 - . _ ~` (32 random bytes in base64url give 43). When the core stores the challenge, the granted credential (the `token`, the token-bearing `apiEndpoint` or the `handoff` key) is delivered only to a [poll](#poll-access-request) that shows the verifier in the `Pryv-Poll-Verifier` request header: the key alone, which travels in the auth page URL and in the app's return URL, no longer collects it. The verifier never goes in a URL nor to the auth page, and the core keeps only the challenge. Any other value is a `400 invalid-parameters` with `data.param: "pollChallenge"`; `null` is the same as not sending it. The 201 echoes `pollChallengeMethod: 'S256'` when the challenge was stored; an older core drops the field and echoes nothing, and the request then works as without it: send the header only after the echo. Recommended for every request; required when the platform sets `access.requirePollChallenge` (see the errors below). Not covered by the proof: a `token` the app chooses and an `externalId.blindedValue` stay in the pending (`NEED_SIGNIN`) poll body, which the auth page reads with the key alone (prefer a generated token); deciding the request takes only the key unless the auth page claimed it (the decide proof, see [Accept/Refuse access request](#acceptrefuse-access-request)); and the one-time hand-off secret is not bound to the verifier (its key leaves the core only in a verified poll, then is redeemed with that key alone, as before). From open-pryv.io 2.0.0-rc.106.
                        """
          ,
            key: "pollChallengeMethod"
            type: "string"
            optional: true
            description: """
                        `S256`, the default and only method (there is no `plain`). Another value (`s256` included), or the method sent without `pollChallenge`, is a `400 invalid-parameters` with `data.param: "pollChallengeMethod"`. From open-pryv.io 2.0.0-rc.106.
                        """
          ,
            key: "cmcInvites"
            type: "array of invite objects"
            optional: true
            description: """
                        [Cross-account messaging](/guides/cross-account-messaging/#consent-invites-in-the-authorisation-request) invites the user should answer on the auth page, next to the app access: 1 to 8 entries `{ capabilityUrl, mandatory?, for?, accessName? }`, with no other key. `capabilityUrl` is an absolute `http` or `https` URL of at most 2048 characters; `mandatory` a boolean (default `false`); `for` `self` (default) or `target` (the account the access is granted for, when the user acts for an account they manage); `accessName` the name of the data grant minted by accepting the invite, 1 to 256 characters, stored as sent (the server does not use it; the auth page passes it to the accept). A malformed list is a `400 invalid-parameters`. The request's size ceiling (`access:maxRequestBytes`) still applies. The 201 echoes the normalised list only when the server understood it; an older core drops the field. Requires open-pryv.io 2.0.0-rc.32 or later; `accessName` requires open-pryv.io 2.0.0-rc.36 or later, and an older core refuses an entry carrying it with `400 invalid-parameters`.
                        """
          ,
            key: "actAs"
            type: "string"
            optional: true
            description: """
                        Who the access may be granted for, when the user controls other accounts through [account delegation](/guides/account-delegation/#granting-an-app-access-for-a-controlled-account): `allow` (the default behaviour when omitted), `deny` (the signed-in account only) or a username to preselect. Any other value is a `400 invalid-parameters`.
                        """
          ,
            key: "actAsManagedOnly"
            type: "boolean"
            optional: true
            description: """
                        `true` when the access must be granted for an account the user manages, never for the signed-in account. Requires `actAs` (`allow` or a username): `true` without `actAs` or with `actAs: 'deny'`, or a value that is not a boolean, is a `400 invalid-parameters`; `false` is the same as not sending it. A hint the auth page enforces, not the server: the reference auth page lists only managed accounts and, when none can be used, refuses with `reasonId: 'MANAGED_ACCOUNT_UNAVAILABLE'`. The 201 echoes `actAsManagedOnly: true` only when the server understood it; an older core drops the field. Requires open-pryv.io 2.0.0-rc.36 or later.
                        """
          ]
        result:
          http: "201 Created"
          properties: [
            key: "status"
            type: "string"
            description: """
                        The current status of the request (`NEED_SIGNIN`).
                        """
          ,
            key: "key"
            type: "string"
            description: """
                        The polling key. Use it to poll and to build the auth URL.
                        """
          ,
            key: "poll"
            type: "string"
            description: """
                        The full URL to poll for status updates.
                        """
          ,
            key: "poll_rate_ms"
            type: "number"
            description: """
                        The recommended polling interval in milliseconds.
                        """
          ,
            key: "credentialHandoff"
            type: "string"
            optional: true
            description: """
                        Echoed as `shared-secret` only when the request carried it and the server understood it. Its absence tells the app it will receive inline `token` delivery.
                        """
          ,
            key: "pollChallengeMethod"
            type: "string"
            optional: true
            description: """
                        Echoed as `S256` only when the request carried a `pollChallenge` and the server stored it: polls must then show the verifier in the `Pryv-Poll-Verifier` header to collect the credential. Its absence (an older core) means the request works as without a challenge; send no header then. From open-pryv.io 2.0.0-rc.106.
                        """
          ,
            key: "cmcInvites"
            type: "array of invite objects"
            optional: true
            description: """
                        Echoed, normalised (`mandatory` and `for` filled in, `accessName` only on an entry that carried it), only when the request carried `cmcInvites` and the server understood them. The `NEED_SIGNIN` poll carries the same list for the auth page.
                        """
          ,
            key: "actAsManagedOnly"
            type: "`true`"
            optional: true
            description: """
                        Echoed as `true` only when the request carried `actAsManagedOnly: true` and the server understood it. The `NEED_SIGNIN` poll carries it too, for the auth page.
                        """
          ,
            key: "requesterDisplay"
            type: "object"
            optional: true
            description: """
                        Echoed as stored (texts trimmed and NFC-normalised, `logoUri` in its canonical URL form, or left out when dropped for its host) only when the request carried it and the server stored it. Absent from an older core and when `access.requesterDisplay` is `off`. The `NEED_SIGNIN` poll carries the same value for the auth page.
                        """
          ]
        errors: [
          key: "poll-challenge-required"
          http: "400"
          description: """
                      The platform requires a poll proof on every access request (`access.requirePollChallenge: true`, advertised as `features.accessRequestPollChallenge.required` in [service info](/reference/#service-info)) and the request carried no `pollChallenge` (`data.param: "pollChallenge"`). Nothing is created. From open-pryv.io 2.0.0-rc.106.
                      """
        ]

      ,

        id: "access.poll"
        type: "method"
        title: "Poll access request"
        http: "GET /reg/access/{key}"
        httpOnly: true
        server: "register"
        description: """
                    Polls the status of a pending access request. The requesting app calls this periodically
                    until it receives `ACCEPTED`, `REFUSED`, or `ERROR`.

                    Possible statuses: `NEED_SIGNIN` (waiting), `ACCEPTED` (token issued), `REFUSED`, `ERROR`.

                    A request that no read has opened yet lives `access.unopenedRequestTtl` seconds (600 by default); the first read opens it and gives it the full hour. By default any read opens it, the app's own polls included. With `access.openedOnlyByAuthPage: true` (default `false`) only a read carrying `authPage=1`, as the auth page sends it, opens the request, so an app polling a request no user has looked at no longer keeps it alive for the hour. Turn the setting on only once the platform's auth page sends the flag (the reference auth page of app-web-user-account does); with an auth page that does not, every request ends at the unopened life.

                    **Poll proof** (from open-pryv.io 2.0.0-rc.106). On a request created with a `pollChallenge` (see [Create access request](#create-access-request)), the credential is delivered only to a poll that shows the verifier in the `Pryv-Poll-Verifier` header:

                    | State | No header | The right verifier | A wrong or malformed verifier |
                    |---|---|---|---|
                    | `NEED_SIGNIN` | as without a challenge (the auth page reads it so) | the same | `401 invalid-poll-verifier` |
                    | `ACCEPTED` | `200 { "status": "ACCEPTED", "pollChallengeMethod": "S256" }` and nothing else; the retention window does not start | the full `ACCEPTED` body; the retention window starts | `401 invalid-poll-verifier` |
                    | `REFUSED` / `ERROR` | as without a challenge | the same | `401 invalid-poll-verifier` |

                    A wrong verifier changes nothing in the request: no attempt is counted, and a poll with the right verifier still succeeds afterwards. An unknown or expired key answers `400 unknown-access-key` first, whatever the header. On a request without a challenge the header is ignored and every answer is as before. In a browser the header makes the poll a preflighted request (one more `OPTIONS`, cached by the browser).

                    **Decide proof** (from open-pryv.io 2.0.0-rc.106; for auth pages). The key also decides the request (see [Accept/Refuse access request](#acceptrefuse-access-request)), and it travels in the auth page URL, its access logs, the `Referer`, browser history and screen shares. An auth page can bind the request to itself on its first read: it makes a random verifier (32 random bytes in base64url), keeps it, and sends its SHA-256 (base64url, no padding, 43 characters, method `S256`) in the `Pryv-Decide-Challenge` request header of its `GET /reg/access/{key}?authPage=1`. The request is then **claimed**, and only a post that shows the verifier in `Pryv-Decide-Verifier` can decide it:

                    | State of the request | No `Pryv-Decide-Challenge` | A challenge |
                    |---|---|---|
                    | `NEED_SIGNIN`, not claimed | as before | the challenge is stored (this read also opens the request, whatever `access.openedOnlyByAuthPage` says and with or without `authPage=1`); the body as before plus `decideChallengeMethod: 'S256'` |
                    | `NEED_SIGNIN`, claimed with the same challenge | as before (the app's polls) | the body plus `decideChallengeMethod: 'S256'` again (a reload of the page) |
                    | `NEED_SIGNIN`, claimed with another challenge | as before (the app's polls) | `409 access-request-claimed`, nothing changed |
                    | `ACCEPTED`, `REFUSED`, `ERROR` | as before | as before: the header is ignored |

                    A malformed challenge (not 43 characters of `A-Z a-z 0-9 - _`, empty, or repeated) on a pending request answers `400 invalid-parameters` with `data.param: "Pryv-Decide-Challenge"` and stores nothing. The `decideChallengeMethod` echo is the page's signal: an older core ignores the header and echoes nothing, and the page then decides as before, without the verifier. The challenge is never served back and cannot be changed or removed; there is no unclaim. Keep the verifier for the whole sign-in (the reference page keeps it in the browser's storage for the request's hour, keyed by the poll URL, so a reload or a password reset in another tab can still decide), send it only to the poll URL it was made for, and never put it in a URL. The app's polls are not affected. In a browser the header makes the read a preflighted request.

                    A claim protects the decision, not the reads: a read without the header still serves the pending body to a key holder, and, once the request is accepted, its credential too unless the app sent a poll proof (`pollChallenge`, above). The two proofs add up: the poll proof lets only the requesting app collect the credential, the decide proof lets only the auth page that opened the request decide it.

                    What it does not cover: whoever opens the auth URL first claims the request, so a key holder who acts before the user's page loads (a key read live from a proxy log, an intercepted link sent to another device) can still claim and decide it; a request can still be refused, or claimed and left, before the user's page claims it (the user then starts again from the app); a link scanner or preview service that runs the page's script spends the link (the user then meets the "already opened" answer); and code running in the auth page's origin can read the verifier. Requests that no page claims (an older auth page, app-web-auth3, a third-party page) are decided with the key alone, as before, unless the platform sets `access.requireDecideProof` (see [Accept/Refuse access request](#acceptrefuse-access-request)). The reference auth page of app-web-user-account claims every request it opens, from its next release. Service info advertises `features.accessRequestDecideProof: { methods: ['S256'], required }`.
                    """
        params:
          properties: [
            key: "key"
            type: "string"
            http:
              text: "set in request path"
            description: """
                        The polling key returned by [Create access request](#create-access-request).
                        """
          ,
            key: "authPage"
            type: "string"
            optional: true
            description: """
                        `1`, sent by the auth page only, as a query parameter: marks the read as the auth page's, which opens the request when the platform sets `access.openedOnlyByAuthPage`. Requesting apps do not send it.
                        """
          ,
            key: "Pryv-Poll-Verifier"
            type: "string"
            optional: true
            http:
              text: "request header"
            description: """
                        (Request created with a `pollChallenge`) The verifier whose SHA-256 is the request's challenge: 43 to 128 characters of `A-Z a-z 0-9 - . _ ~`, sent as a request header, never in the URL. Needed to collect an `ACCEPTED` request's credential (see the poll proof table in the method description); not needed to read a pending, refused or failed request. The auth page never has it and never sends it. From open-pryv.io 2.0.0-rc.106.
                        """
          ,
            key: "Pryv-Decide-Challenge"
            type: "string"
            optional: true
            http:
              text: "request header"
            description: """
                        (Auth page only) The decide proof's challenge: the base64url (no padding) SHA-256 of the ASCII bytes of a verifier the auth page keeps, exactly 43 characters of `A-Z a-z 0-9 - _` (method `S256`). On a pending request it claims the request (see the decide proof table in the method description); ignored on a decided one. Requesting apps never send it. From open-pryv.io 2.0.0-rc.106.
                        """
          ]
        result:
          http: "200 OK"
          properties: [
            key: "status"
            type: "string"
            description: """
                        The current status.
                        """
          ,
            key: "username"
            type: "string"
            description: """
                        (When `ACCEPTED`) The username that granted the access.
                        """
          ,
            key: "token"
            type: "string"
            description: """
                        (When `ACCEPTED`, inline delivery) The personal or app token. Absent when the request asked for `credentialHandoff: 'shared-secret'` and the server delivers a `handoff` instead.
                        """
          ,
            key: "apiEndpoint"
            type: "string"
            description: """
                        (When `ACCEPTED`) The API endpoint for subsequent requests. Token-less when a `handoff` is delivered.
                        """
          ,
            key: "handoff"
            type: "object"
            optional: true
            description: """
                        (When `ACCEPTED` and the request asked for `credentialHandoff`) A one-time credential hand-off in place of `token`, shaped `{ "type": "shared-secret", "key": "<eventId>.<random>" }`. Retrieve the credential exactly once with `POST {apiEndpoint}shared-secrets/retrieve` (body `{ "key": "<key>" }`, unauthenticated), which returns `{ "secret": { "username", "token", "apiEndpoint" } }`; a second retrieve answers `403 shared-secret-unavailable`. See [Shared secrets](/reference/#methods-shared-secrets).
                        """
          ,
            key: "cmcInvites"
            type: "array"
            optional: true
            description: """
                        (When `NEED_SIGNIN`) The request's normalised `cmcInvites`, with `accessName` on the entries that carried it, for the auth page. (When `ACCEPTED`) The outcome the auth page posted for each invite, in the request's order: `{ acceptEventId, dataGrantAccessId?, acceptedFor?: 'self' }`, `{ declined: true }` or `{ reason }`, carried with inline and hand-off delivery alike. The outcomes are a hint from the auth page, not verified by the server; each requester learns the truth from its own inbox. Absent when the request carried no invites or the page posted no outcomes.
                        """
          ,
            key: "actAsManagedOnly"
            type: "`true`"
            optional: true
            description: """
                        (When `NEED_SIGNIN`) `true` when the request asked that the access be granted for an account the user manages only. Absent otherwise, and never on `ACCEPTED`.
                        """
          ,
            key: "requesterDisplay"
            type: "object"
            optional: true
            description: """
                        (When `NEED_SIGNIN`) The request's stored `requesterDisplay` (`name`, `logoUri` in its canonical form when its host is allowed, `purpose`), for the auth page. Absent when the request carried none or the server did not store it, and never on `ACCEPTED`, `REFUSED` or `ERROR`. The auth page's acceptance or refusal cannot set or change it.
                        """
          ,
            key: "pollChallengeMethod"
            type: "string"
            optional: true
            description: """
                        (When `ACCEPTED`, on a request created with a `pollChallenge`, polled without the `Pryv-Poll-Verifier` header) The request was accepted and its credential is withheld: the body is `{ "status": "ACCEPTED", "pollChallengeMethod": "S256" }` only. Poll again with the verifier to collect it. Absent from the verified answer and from every other answer. From open-pryv.io 2.0.0-rc.106.
                        """
          ,
            key: "decideChallengeMethod"
            type: "string"
            optional: true
            description: """
                        (When `NEED_SIGNIN`, only to a read that carried the `Pryv-Decide-Challenge` the request is bound to) `S256`: the request is claimed by this challenge; send the verifier in the `Pryv-Decide-Verifier` header of the decision. Absent from every read without the header (the app's polls) and from an older core, which ignores the header: decide without the verifier then. From open-pryv.io 2.0.0-rc.106.
                        """
          ,
            key: "reasonId"
            type: "string"
            optional: true
            description: """
                        (When `REFUSED` or `ERROR`) The reason code the auth page posted. `REFUSED_MANDATORY_CONSENT` means the user declined a mandatory invite of `cmcInvites`; `MANDATORY_CONSENT_FAILED` that a mandatory invite could not be accepted (`message` names the invite and the error id); `MANAGED_ACCOUNT_UNAVAILABLE` that the request asked for `actAsManagedOnly` and the user had no managed account to grant the access for (`message` names the cause).
                        """
          ]
        errors: [
          key: "invalid-poll-verifier"
          http: "401"
          description: """
                      (Request created with a `pollChallenge`) The `Pryv-Poll-Verifier` header does not match the challenge, or is malformed. Answered in every state; the request is left unchanged. From open-pryv.io 2.0.0-rc.106.
                      """
        ,
          key: "access-request-claimed"
          http: "409"
          description: """
                      (Read with `Pryv-Decide-Challenge`) The pending request was already claimed by another challenge: another browser, device or tab opened the auth URL first. Nothing is changed. An auth page shows the user that the link was already opened elsewhere and sends them back to the app to start again, rather than a consent screen it could not complete. From open-pryv.io 2.0.0-rc.106.
                      """
        ,
          key: "invalid-parameters"
          http: "400"
          description: """
                      (Read with `Pryv-Decide-Challenge` on a pending request) The challenge is not 43 characters of `A-Z a-z 0-9 - _`, is empty or is repeated (`data.param: "Pryv-Decide-Challenge"`). Nothing is stored. From open-pryv.io 2.0.0-rc.106.
                      """
        ,
          key: "unknown-access-key"
          http: "400"
          description: """
                      No live request has this key: it never existed, it expired, or it was decided and already collected past the retention window. Also the answer of a key polled on another core than the one that created it: poll the `poll` URL the creation returned.
                      """
        ]

      ,

        id: "access.update"
        type: "method"
        title: "Accept/Refuse access request"
        http: "POST /reg/access/{key}"
        httpOnly: true
        server: "register"
        description: """
                    Updates the state of an access request. Called by the auth page after the user has
                    signed in and accepted or refused the permissions.

                    On a request whose `externalId` is in `forced` mode, `ACCEPTED` is checked before anything is written: the token must be an app access of `username` and that account must hold the id (see the `externalId` of the [auth request](/reference/#auth-request)). The token is posted inline; a `handoff` or `externalIdDeclined` field is refused with `invalid-parameters` (HTTP 400). A refused acceptance leaves the request `NEED_SIGNIN`.

                    On a request created with a `pollChallenge` (from open-pryv.io 2.0.0-rc.106), the answer carries the outcome only: `{ "status": "ACCEPTED" }`, or `status`, `reasonId` and `message` for `REFUSED` and `ERROR`; never `token`, `apiEndpoint`, `handoff` or `username`, also when the same decision is posted again. The credential then leaves the core only in a poll that shows the verifier. This call cannot remove or change the challenge, and a different decision on a decided request is still refused (HTTP 409). The poll proof protects the collection of the credential, not the decision: for that, see the decide proof below.

                    **Decide proof** (from open-pryv.io 2.0.0-rc.106). On a request an auth page claimed with `Pryv-Decide-Challenge` (see [Poll access request](#poll-access-request)), every post (`ACCEPTED`, `REFUSED` and `ERROR`, the first decision and the replay of a decided request alike) must show the verifier in the `Pryv-Decide-Verifier` request header. The check runs right after the key is looked up, before any other check of the body:

                    | Request | No verifier | The right verifier | A wrong, malformed, empty or repeated verifier |
                    |---|---|---|---|
                    | not claimed | as before | as before (the header is ignored) | as before (the header is ignored) |
                    | not claimed, `access.requireDecideProof: true` | `400 decide-proof-required` | `400 decide-proof-required` | `400 decide-proof-required` |
                    | claimed | `401 invalid-decide-verifier` | as before | `401 invalid-decide-verifier` |

                    A refused post leaves the request as it was (still pending, still claimed), and counts no attempt. On a decided, claimed request, the replay of the same decision without the verifier answers 401 rather than the stored outcome, and a different decision without it answers 401 rather than 409. A request claimed while a post without the verifier was being processed is not decided by that post (401). The key alone, which travels in the auth page URL, therefore no longer accepts or refuses a claimed request.

                    `access.requireDecideProof` (per core, default `false`) refuses every decision on a request no auth page claimed; turn it on only once every auth page of the platform claims requests (see [Require a decide proof on access requests](/customer-resources/pryv.io-setup/#require-a-decide-proof-on-access-requests-optional)). Service info advertises `features.accessRequestDecideProof: { methods: ['S256'], required }`.

                    **`apiEndpoint` check** (from open-pryv.io 2.0.0-rc.106). The poll serves the `apiEndpoint` posted with `ACCEPTED` to the app, which then talks to it, so it should not be a host of the poster's choosing. When it is posted (inline token, a hand-off the core converts, or a hand-off the page created), the core compares it with the account's endpoint built from the platform's `service.api` for the posted `username` (`https://{username}.domain/` or `https://host/{username}/`): protocol, host (port included, case aside) and path (trailing slash and case aside) must match; the token part (`https://token@...`) and a query made of a single `auth` parameter are not compared; any other query, any fragment, or a `username` that is not a plain account name (letters, digits, hyphens) is a mismatch. With `access.checkApiEndpoint: 'log'` (the default) a mismatching endpoint is stored as posted and the core logs a warning naming the request by reference and the part that differs, never the value; with `'enforce'` the post is refused with `invalid-parameters` (HTTP 400, `data.param: "apiEndpoint"`) and the request stays pending. A platform without a `service.api` template holding `{username}` is not checked. Post the endpoint the platform gives for the account (from its [service information](/reference/#service-info) `api`), not one built from an access alias or another host.
                    """
        params:
          properties: [
            key: "key"
            type: "string"
            http:
              text: "set in request path"
            description: """
                        The polling key.
                        """
          ,
            key: "status"
            type: "string"
            description: """
                        The new status: `ACCEPTED`, `REFUSED` or `ERROR`. Any other value is refused with `invalid-parameters` (HTTP 400); `REDIRECTED` is no longer accepted since open-pryv.io 2.0.0-rc.36.
                        """
          ,
            key: "username"
            type: "string"
            description: """
                        (Required when `ACCEPTED`) The username granting the access.
                        """
          ,
            key: "token"
            type: "string"
            description: """
                        (Required when `ACCEPTED`) The token for the access.
                        """
          ,
            key: "apiEndpoint"
            type: "string"
            optional: true
            description: """
                        (With `ACCEPTED`) The account's API endpoint, served to the app in the `ACCEPTED` poll. From open-pryv.io 2.0.0-rc.106 it is compared with the platform's endpoint for `username` (see the `apiEndpoint` check above): a mismatch is logged (`access.checkApiEndpoint: 'log'`, the default) or refused (`'enforce'`).
                        """
          ,
            key: "Pryv-Decide-Verifier"
            type: "string"
            optional: true
            http:
              text: "request header"
            description: """
                        (Request claimed with `Pryv-Decide-Challenge`) The verifier whose SHA-256 is the claim's challenge: 43 to 128 characters of `A-Z a-z 0-9 - . _ ~`, as a request header, never in the URL or the body. Required on every post on a claimed request; send it only when the auth page's read echoed `decideChallengeMethod`, and only to the poll URL it was made for. Ignored on a request no page claimed. From open-pryv.io 2.0.0-rc.106.
                        """
          ,
            key: "cmcInvites"
            type: "array of outcome objects"
            optional: true
            description: """
                        (Only with `ACCEPTED`, only on a request that carried `cmcInvites`) One outcome per invite of the request, in its order: `{ acceptEventId, dataGrantAccessId?, acceptedFor?: 'self' }`, `{ declined: true }` or `{ reason }` (ids and reasons at most 256 characters). A list of the wrong length or shape, or one sent with another status or on a request without invites, is a `400 invalid-parameters` and the request is left unchanged. Served back as `cmcInvites` in the `ACCEPTED` bodies.
                        """
          ,
            key: "reasonId"
            type: "string"
            optional: true
            description: """
                        (With `REFUSED` or `ERROR`) A reason code, stored as given. The reference auth page posts `REFUSED_MANDATORY_CONSENT` when the user declined a mandatory invite of `cmcInvites`, before it writes anything, `MANDATORY_CONSENT_FAILED` when a mandatory invite could not be accepted, with a `message` naming the invite and the platform's error id, and `MANAGED_ACCOUNT_UNAVAILABLE` when the request carried `actAsManagedOnly` and no account the user manages could be used, with a `message` naming the cause.
                        """
          ]
        result:
          http: "200 OK"
          properties: [
            key: "status"
            type: "string"
            description: """
                        The updated status. On a request created with a `pollChallenge`, the answer carries nothing else for `ACCEPTED` (see above).
                        """
          ]
        errors: [
          key: "invalid-decide-verifier"
          http: "401"
          description: """
                      (Request claimed by an auth page) The post carried no `Pryv-Decide-Verifier`, or one that does not match the claim's challenge (wrong, malformed, empty or repeated). Answered for every status, first decision and replay alike; the request is left unchanged. An auth page that gets it has lost its verifier, or another page claimed the request: it sends the user back to the app to start again. From open-pryv.io 2.0.0-rc.106.
                      """
        ,
          key: "decide-proof-required"
          http: "400"
          description: """
                      The core requires a decide proof (`access.requireDecideProof: true`, advertised as `features.accessRequestDecideProof.required` in [service info](/reference/#service-info)) and no auth page claimed this request (`data.param: "Pryv-Decide-Challenge"`). Answered whatever verifier is sent; the request is left unchanged. The auth page in use does not send `Pryv-Decide-Challenge`. From open-pryv.io 2.0.0-rc.106.
                      """
        ,
          key: "invalid-parameters"
          http: "400"
          description: """
                      A malformed post (a missing or unknown `status`, `ACCEPTED` without `username` or credential, and the like), the request being left unchanged. From open-pryv.io 2.0.0-rc.106 also, with `access.checkApiEndpoint: 'enforce'`, an `apiEndpoint` that is not the platform's endpoint for `username` (`data.param: "apiEndpoint"`).
                      """
        ,
          key: "external-id-mismatch"
          http: "400"
          description: """
                      (`forced` mode) The token is not an app access of `username` (`data.reason: 'token-invalid'`), or the account does not hold the id (`data.reason: 'not-holder'`, which counts in the [external id lookup](#get-core-holding-an-external-id) budget).
                      """
        ,
          key: "external-id-check-unavailable"
          http: "503"
          description: """
                      (`forced` mode) The holder check could not run (`data.reason` says why). Retry.
                      """
        ,
          key: "too-many-attempts"
          http: "429"
          description: """
                      (`forced` mode) The client address is over the external id budget. The request is left unchanged.
                      """
        ]

      ,

        id: "invitationtoken.check"
        type: "method"
        title: "Check invitation token"
        http: "POST /access/invitationtoken/check"
        httpOnly: true
        server: "register"
        description: """
                    Checks whether an invitation token is valid. Returns plain text `true` or `false`.
                    Used when user registration is limited to holders of valid invitation tokens.

                    Every check counts toward a budget per client address (an IPv4 address, or the /64 of an IPv6 address), kept by each core: at most 10 checks in a one-minute window opened by the first. Past it the check is refused with `429 too-many-attempts` until the window ends. The address is read through `http.trustedProxies`.
                    """
        params:
          properties: [
            key: "invitationtoken"
            type: "string"
            description: """
                        The invitation token to verify.
                        """
          ]
        result:
          http: "200 OK"
          properties: [
            key: ""
            type: "string"
            description: """
                        Plain text: `true` if valid, `false` otherwise.
                        """
          ]
        errors: [
          key: "too-many-attempts"
          http: "429"
          description: """
                      More than 10 checks within one minute from this client address (an IPv6 address counts toward its /64) on this core. The token is not checked. Retry after the `Retry-After` header (seconds), also given as `error.data.retryAfterSeconds`.
                      """
        ]

      ,

        id: "invitations.list"
        type: "method"
        title: "List invitation tokens"
        http: "GET /reg/admin/invitations"
        httpOnly: true
        adminOnly: true
        server: "register"
        description: """
                    Lists all invitation tokens configured on the platform. Requires admin authorization.
                    """
        result:
          http: "200 OK"
          properties: [
            key: "invitations"
            type: "array"
            description: """
                        The list of invitation tokens.
                        """
          ]

      ,

        id: "invitations.generate"
        type: "method"
        title: "Generate invitation tokens"
        http: "GET /reg/admin/invitations/post"
        httpOnly: true
        adminOnly: true
        server: "register"
        description: """
                    Generates new invitation tokens. Requires admin authorization.
                    """
        params:
          properties: [
            key: "count"
            type: "number"
            http:
              text: "query parameter"
            description: """
                        Number of tokens to generate (default: 1).
                        """
          ,
            key: "message"
            type: "string"
            optional: true
            http:
              text: "query parameter"
            description: """
                        Optional description for the generated tokens.
                        """
          ]
        result:
          http: "200 OK"
          properties: [
            key: "data"
            type: "object"
            description: """
                        The generated invitation tokens.
                        """
          ]

      ,

        id: "dns.records"
        type: "method"
        title: "Update DNS records"
        http: "POST /reg/records"
        httpOnly: true
        adminOnly: true
        server: "register"
        description: """
                    Admin endpoint for updating runtime DNS entries (e.g. ACME challenge records for SSL
                    certificate provisioning). Records are persisted to PlatformDB and propagated to all
                    cores in a multi-core deployment. Requires admin authorization.

                    DNS records are answered before usernames, so a new record under the name of an
                    existing account is refused with `409 item-already-exists` (an existing record can
                    still be updated), and a record name cannot be registered as a username.

                    From open-pryv.io 2.0.0-rc.98 records hold `mx` and `caa` too, the subdomain `@` holds
                    the bare domain's records, and a write is checked by the zone's guards, as for the
                    administrator-session route [Set a DNS record](/reference-admin/#set-a-dns-record):
                    see [DNS configuration](/customer-resources/dns-config/#guards).
                    """
        params:
          properties: [
            key: "subdomain"
            type: "string"
            description: """
                        The subdomain to set records for; from 2.0.0-rc.98, `@` for the bare domain.
                        """
          ,
            key: "records"
            type: "object"
            description: """
                        The DNS records to set: keys `a`, `aaaa`, `txt` (a string or a list of strings, at most 32 values per key) and `cname`, in lower case (e.g. `{ "txt": ["challenge-value"] }`). From 2.0.0-rc.98 also `mx` (`[{ priority, exchange }]`) and `caa` (`[{ flags, tag, value }]`), and at `@` the keys `a`, `aaaa`, `txt`, `mx`, `caa`, `ns`, `soa`: see [Set a DNS record](/reference-admin/#set-a-dns-record) for their rules.
                        """
          ,
            key: "acknowledge"
            type: "array of strings"
            optional: true
            description: """
                        From 2.0.0-rc.98: guards passed knowingly, `caa-blocks-certificates` or `ns-delegates-away`. Any other name answers `400`.
                        """
          ]
        result:
          http: "200 OK"
          properties: [
            key: "subdomain"
            type: "string"
            description: """
                        The subdomain.
                        """
          ,
            key: "records"
            type: "object"
            description: """
                        The records stored.
                        """
          ,
            key: "status"
            type: "string"
            description: """
                        `ok` on success.
                        """
          ,
            key: "warnings"
            type: "array of strings"
            optional: true
            description: """
                        From 2.0.0-rc.98, when a guard only warns (a CAA set that does not name `letsencrypt.org` while the platform renews its certificates with another ACME directory).
                        """
          ]
        errors: [
          key: "invalid-parameters"
          http: "400"
          description: """
                      The body is not an object, `subdomain` or `records` is missing or of the wrong type, the record is not a valid DNS record (the message names the first problem), or `acknowledge` holds an unknown name.
                      """
        ,
          key: "dns-cores-not-ready"
          http: "409"
          description: """
                      From 2.0.0-rc.98: a write of `@`, `mx` or `caa` while a core-info row carries no `release` (`data.cores`).
                      """
        ,
          key: "dns-caa-blocks-certificates"
          http: "409"
          description: """
                      From 2.0.0-rc.98: a CAA set that would stop the platform's Let's Encrypt renewal; repeat with `acknowledge: ["caa-blocks-certificates"]` if intended.
                      """
        ,
          key: "would-lock-out"
          http: "409"
          description: """
                      From 2.0.0-rc.98: an `@` NS set that reaches no core running the DNS server; repeat with `acknowledge: ["ns-delegates-away"]` if intended.
                      """
        ,
          key: "unknown-resource"
          http: "404"
          description: """
                      The admin key is missing or wrong.
                      """
        ,
          key: "item-already-exists"
          http: "409"
          description: """
                      The subdomain has no record yet and an account holds that name.
                      """
        ,
          key: "unexpected-error"
          http: "500"
          description: """
                      The record could not be stored.
                      """
        ]
      ,

        id: "dns.records.delete"
        type: "method"
        title: "Delete DNS records"
        http: "DELETE /reg/records/{subdomain}"
        httpOnly: true
        adminOnly: true
        server: "register"
        description: """
                    Admin endpoint removing the runtime DNS entries of a subdomain set with [update DNS records](#update-dns-records). The removal is persisted to PlatformDB and propagated to all cores in a multi-core deployment. Requires admin authorization (a missing or wrong key answers `404`, like the other admin routes).
                    """
        params:
          properties: [
            key: "subdomain"
            type: "string"
            http:
              text: "set in request path"
            description: """
                        The subdomain whose records are removed.
                        """
          ]
        result:
          http: "200 OK"
          properties: [
            key: "subdomain"
            type: "string"
            description: """
                        The subdomain.
                        """
          ,
            key: "status"
            type: "string"
            description: """
                        `deleted` on success.
                        """
          ]
        errors: [
          key: "unknown-resource"
          http: "404"
          description: """
                      No DNS record for this subdomain (or the admin key is missing or wrong).
                      """
        ,
          key: "unexpected-error"
          http: "500"
          description: """
                      The record could not be removed.
                      """
        ]
      ]
    ,

    ]
  ]
