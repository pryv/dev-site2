examples = require("./examples")
helpers = require("./helpers")
_ = require("lodash")
timestamp = require('unix-timestamp')

# For use within the data declaration here; external callers use `getDocId` (which checks validity)
_getDocId = (typeId) ->
  return helpers.getDocId("data-structure", typeId)

# Quick macro; `notes` optionally appends a type-specific sentence to `createdBy` / `modifiedBy`
changeTrackingProperties = (typeName, notes = {}) ->
  withNote = (text, note) -> if note then "#{text} #{note}" else text
  return [
    key: "created"
    type: "[timestamp](#data-structure-timestamp)"
    readOnly: true
    description: "The time the #{typeName} was created."
  ,
    key: "createdBy"
    type: "[identifier](#data-structure-identifier)"
    readOnly: true
    description: withNote("The id of the access used to create the #{typeName}.", notes.createdBy)
  ,
    key: "modified"
    type: "[timestamp](#data-structure-timestamp)"
    readOnly: true
    description: "The time the #{typeName} was last modified."
  ,
    key: "modifiedBy"
    type: "[identifier](#data-structure-identifier)"
    readOnly: true
    description: withNote("The id of the last access used to modify the #{typeName}.", notes.modifiedBy)
  ]

module.exports = exports =
  id: "data-structure"
  title: "Data structure"
  description: ""
  sections: [
    id: "event"
    title: "Event"
    description: """
                 See also: [core concepts](/concepts/#events).
                 """
    properties: [
      key: "id"
      type: "[identifier](##{_getDocId("identifier")})"
      unique: true
      readOnly: "(except at creation)"
      description: """
                   The identifier ([collision-resistant cuid](https://usecuid.org/)) for the event. Automatically generated if not set when creating the event.
                   """
    ,
      key: "streamIds"
      type: "array of [identifier](##{_getDocId("identifier")})"
      description: """
                   The ids of the belonging streams.
                   """
    ,
      key: "streamId"
      type: "[identifier](##{_getDocId("identifier")})"
      description: """
                   **(DEPRECATED)** Please use streamIds instead.

                   The id of the first element of the streamIds array.
                   """
    ,
      key: "time"
      type: "[timestamp](##{_getDocId("timestamp")})"
      description: """
                   The event's time. For period events, this is the time the event started. Automatically set to the server time if not provided when creating the event.
                   """
    ,
      key: "duration"
      type: "[timestamp](##{_getDocId("timestamp")})"
      optional: true
      nullable: true
      description: """
                   If present and non-zero, indicates that the event is a period event. **Running period events have a duration set to `null`**. **A duration set to zero is equivalent to no duration**.
                   """
    ,
      key: "type"
      type: "string"
      description: """
                   The type of the event. See the [event type directory](/event-types/#directory) for a list of standard types.
                   """
    ,
      key: "content"
      type: "any type"
      optional: true
      description: """
                   The `type`-specific content of the event, if any.

                   From open-pryv.io 2.0.0-rc.100 at most 10 MiB by default (the UTF-8 bytes of its JSON; `limits.events.maxContentBytes`, see [Stored sizes and account quotas](/customer-resources/rate-limiting/#stored-sizes-and-account-quotas)). Pictures and other media belong in attachments, not in `content` as base64, which makes them 4/3 of their size.
                   """
    ,
      key: "tags"
      type: "array of strings"
      optional: "(always present in read items)"
      description: """
                   **(DEPRECATED)** Please use streamIds instead.

                   The tags associated with the event.
                   """
    ,
      key: "description"
      type: "string"
      optional: true
      description: """
                   User description or comment for the event.
                   """
    ,
      key: "attachments"
      type: "array of attachment objects"
      optional: true
      readOnly: true
      description: """
                   An array describing the files attached to the event. Each item has the following structure:
                   """
      properties: [
        key: "id"
        type: "[identifier](##{_getDocId("identifier")})"
        description: """
                     The file's id. The attached file's URL is obtained by appending this id to the event's resource URL.
                     """
      ,
        key: "fileName"
        type: "string"
        description: """
                     The file's name as uploaded.
                     """
      ,
        key: "type"
        type: "string"
        description: """
                     The MIME type of the file.
                     """
      ,
        key: "size"
        type: "number"
        description: """
                     The size of the file, in bytes.
                     """
      ,
        key: "readToken"
        type: "string"
        description: """
                     The auth token to pass in the query string when reading the file (instead of the regular `auth` parameter). The token is unique for the file and the access used to read it. This is a security measure in situations where it is impractical to use the `Authorization` HTTP header and/or where the file's URL is likely to be exposed. See also events method [get attachment](#methods-events-events-getAttachment).
                     """
      ,
        key: "integrity"
        type: "[integrity](##{_getDocId("integrity")})"
        optional: true
        readOnly: true
        description: """
                     Integrity check for attachment object.
                     """
      ]
    ,
      key: "clientData"
      type: "[key-value](##{_getDocId("key-value")})"
      optional: true
      description: """
                   Additional client data for the event.
                   """
    ,
      key: "trashed"
      type: "boolean"
      optional: true
      description: """
                   `true` if the event is in the trash.
                   """
    ,
      key: "integrity"
      type: "[integrity](##{_getDocId("integrity")})"
      optional: true
      readOnly: true
      description: """
                   Integrity check for event object.
                   """
    ].concat(changeTrackingProperties("event", {
      createdBy: "Reads `system` for an event the server writes itself on the user's behalf (consent inbox copies and scope-update records, account email records, delegation records). Such events carry `created`, `modified` and `modifiedBy` like any other, so `events.get` with `modifiedSince` returns them. Since open-pryv.io 2.0.0-rc.48; events of this kind written by an earlier version get these fields when the operator runs the one-time repair."
      modifiedBy: "Reads `system` when the server itself made the last change (for example a consent request or trigger status, a consent withdrawal or a delegation record); the change also sets `modified`, so a `modifiedSince` sync returns the event. Since open-pryv.io 2.0.0-rc.48."
    }))
    examples: [
      title: "A picture"
      content: examples.events.picture
    ,
      title: "An activity"
      content: examples.events.activity
    ,
      title: "A position"
      content: examples.events.position
    ]

  ,

    id: "stream"
    title: "Stream"
    description: """
                 See also: [core concepts](/concepts/#streams).
                 """
    properties: [
      key: "id"
      type: "[identifier](##{_getDocId("identifier")})"
      unique: true
      readOnly: "(except at creation)"
      description: """
                   The identifier for the stream. Automatically generated if not set when creating the stream. An id made only of lowercase letters, digits and dashes (1 to 100 characters) is kept exactly as given; any other id is **slugified** (e.g. `pas encodé de bleu!` becomes `pas-encode-de-bleu`).

                   A stream of the [managed store](/customer-resources/managed-storage/) (from open-pryv.io 2.0.0-rc.97, where the platform runs one) has an id starting with `:_managed:` and a parent in that store (the store root is `:_managed:`); an unprefixed id with a managed parent, or a `:_managed:` id without `parentId`, is refused (`invalid-request-structure`), and a stream cannot move to or from another store.
                   """
    ,
      key: "name"
      type: "string"
      unique: "among siblings"
      description: """
                   A name identifying the stream for users. The name must be unique among the stream's siblings in the streams tree structure.
                   """
    ,
      key: "parentId"
      type: "[identifier](##{_getDocId("identifier")})"
      optional: true
      nullable: true
      description: """
                   The identifier of the stream's parent, if any. A value of `null` indicates that the stream has no parent (i.e. root stream).
                   """
    ,
      key: "clientData"
      type: "[key-value](##{_getDocId("key-value")})"
      optional: true
      description: """
                   Additional client data for the stream.
                   """
    ,
      key: "children"
      type: "array of streams"
      readOnly: true
      description: """
                   The stream's sub-streams, if any. This field cannot be set in requests creating a new streams: streams are created individually by design.
                   """
    ,
      key: "trashed"
      type: "boolean"
      optional: true
      description: """
                   `true` if the stream is in the trash.
                   """
    ].concat(changeTrackingProperties("stream"))
    examples: [
      title: "A structure for activities"
      content: examples.streams.activities
    ]

  ,

    id: "access"
    title: "Access"
    description: """
                 See also: [core concepts](/concepts/#accesses).
                 """
    properties: [
      key: "id"
      type: "[identifier](##{_getDocId("identifier")})"
      unique: true
      readOnly: true
      description: """
                   The identifier for the access.
                   """
    ,
      key: "token"
      type: "string"
      unique: true
      readOnly: "(except at creation)"
      description: """
                   The token identifying the access. Automatically generated if not set when creating the access (25 characters); **slugified if necessary**. A token chosen at creation must be at least 16 characters after slugification, otherwise the call fails with `invalid-parameters-format` (since 2.0.0-rc.90; existing accesses keep their tokens whatever their length). A token is a bearer credential: a short one can be guessed.
                   """
    ,
      key: "apiEndpoint"
      type: "string"
      readOnly: true
      description: """
                   The API endpoint with the access' authorization token. See [app guidelines](/guides/app-guidelines/). When the access has an `alias`, the endpoint is built from the alias instead of the username.
                   """
    ,
      key: "alias"
      type: "string"
      readOnly: true
      optional: true
      description: """
                   A platform-unique, routable de-identifying name (`r-` followed by 8 characters) substituted for the username in this access's `apiEndpoint` and in the access-info response. Set by passing `randomAlias: true` when creating the access; released when the access is deleted (an expired access keeps its alias until then). The alias routes on every topology and is kept by a backup and restore of the account. It hides the username from the holder of the access, but does not stop a holder who suspects which account it is from confirming the guess (see `randomAlias` in [create access](/reference/#methods-accesses-accesses-create)).
                   """
    ,
      key: "type"
      type: "`personal`|`app`|`shared`"
      readOnly: "(except at creation)"
      optional: true
      description: """
                   The type — or usage — of the access. Default: `shared`.
                   """
    ,
      key: "name"
      type: "string"
      unique: "per type and device"
      description: """
                   The name identifying the access for the user. (For personal and app access, the name is used as a technical identifier and not shown as-is to the user.)

                   Can be changed with [update access](#methods-accesses-accesses-update), except on an OAuth session access (named `oauth:<clientId>`).

                   Names starting with `platform:` (any letter case) are reserved to the platform accesses of the [managed store](/customer-resources/managed-storage/) (from open-pryv.io 2.0.0-rc.97): any other creator or update is refused (`403 forbidden`), and the server prefixes the name of an access a platform access creates.
                   """
    ,
      key: "deviceName"
      type: "string"
      optional: true
      unique: "per type and name"
      description: """
                   For app accesses only. The name of the client device running the app, if applicable. Can be changed with [update access](#methods-accesses-accesses-update).
                   """
    ,
      key: "permissions"
      type: "array of permission objects"
      description: """
                   Ignored for personal accesses. If permission levels conflict (e.g. stream set to "manage" and child stream set to "contribute"), the child stream level applies. Can be changed with [update access](#methods-accesses-accesses-update), within the chain rules it enforces. Each permission object has the following structure:
                   """
      properties: [
        key: [ "streamId", "tag"]
        type: "[identifier](##{_getDocId("identifier")}) | string"
        description: """
                     To be used with `level` property only.
                     The id of the stream or the tag the permission applies to, or `*` for all streams/tags. Stream permissions are recursively applied to child streams.

                     `*` does not cover the [managed store](/customer-resources/managed-storage/) (`:_managed:` streams): a permission on it names its streams, or the store root `:_managed:`, explicitly. The holder's personal access and every access it creates hold at most what the platform's managed-store policy gives.

                     A stream permission may name a stream that does not exist yet: it is stored as given and applies once a stream with that id is created. To have the stream created along with the permission, add a `defaultName` (the name to give it); [create access](#methods-accesses-accesses-create) and [update access](#methods-accesses-accesses-update) called with a personal access then create it (at the root of its store) or untrash it, and `defaultName` is not stored. A `none` permission never creates nor untrashes its stream, with or without `defaultName`.
                     """
      ,
        key: "level"
        type: "`read`|`contribute`|`manage`|`create-only`|`none`"
        description: """
                     Used only with `streamId` or `tag` permissions.
                     The level of access to the stream. With `contribute`, one can see and manipulate events for the stream/tag (and child streams for stream permissions); with `manage`, one can in addition create, modify and delete child streams.

                     The `create-only` level - only available for stream-based permissions - allows to read the stream and create events on it and its children.

                     The `none` level withholds the stream and its children from an access whose other permissions would cover them (`*` or a parent stream).
                     """
      ,
        key: [ "feature"]
        type: "`selfRevoke`|`secretSharing`|`webhooks`|`accessCreation`|`selfAudit`|`relationshipReach`"
        description: """
                     To be used only with `setting` property.
                     - `selfRevoke`: with `forbidden`, the access cannot call `accesses.delete {id}` on itself (self revocation).
                     - `secretSharing`: with `forbidden`, the access cannot create one-time shared secrets.
                     - `webhooks`: with `forbidden`, the access cannot create, update or test webhooks, and the webhooks it owns do not fire.
                     - `accessCreation`: with `forbidden`, the access cannot create accesses nor webhooks; it still manages the accesses it created.
                     - `selfAudit`: with `forbidden`, the access has no read permission on its own audit stream (`:_audit:access-{id}`). From open-pryv.io 2.0.0-rc.101 an app access carrying `selfAudit: allowed` may create a child with `selfAudit: forbidden` (it only narrows the child), as an app access without a `selfAudit` setting already could; it was refused `403`.
                     - `relationshipReach` (from open-pryv.io 2.0.0-rc.111): the one feature denied by default. Only `allowed` gives it (the personal access holds it implicitly): the access may then list and reach the relationships its `:_cmc:apps:` entries cover, with the [relationship reach](/guides/cross-account-messaging/#relationship-reach) methods. An access gives `allowed` to an access it creates only when it holds it itself; `forbidden` is always accepted. A consent offer, scope request or scope update cannot grant it to a counterparty.

                     The set of names is closed. Since 2.0.0-rc.90, any other name is refused where permissions are submitted ([create access](#methods-accesses-accesses-create), [update access](#methods-accesses-accesses-update), [check app authorization](#methods-accesses-accesses-checkApp), with `400 invalid-parameters-format`); an access that already holds such a name keeps it and works as before.

                     An access carrying `secretSharing`, `webhooks` or `accessCreation` as `forbidden` passes the entry on to every access it creates; asking for `allowed` on such a child is refused.

                     **Forced streams.** An access migrated from a v1 platform may hold `{ "feature": "forcedStreams", "streams": [...] }` (its former tag permissions): its event reads are limited to events that are also in those streams. The entry is set by the server only: a request cannot ask for it. From open-pryv.io 2.0.0-rc.102 a shared access created or updated by an access holding forced streams gets the same entry (the union of its creator's), and reads show it. [Update access](#methods-accesses-accesses-update) keeps the entry: the permissions may be sent back as read, or without it, but an entry the access does not hold as sent (a new one, changed streams, a `setting`) is refused with `403 forbidden`. Before that release a child access did not get it and could read events outside those streams: operators list such accesses with `bin/access-scope-audit.js` (read only) and recreate them, or update them with the access that created them.
                     """
      ,
        key: "setting"
        type: "`forbidden`|`allowed`"
        description: """
                     To be used only with `feature` permission.
                     `forbidden` restricts the access as described for each feature. `allowed` is the default and the explicit form of it.
                     """
      ]
    ,
      key: "lastUsed"
      type: "[timestamp](#data-structure-timestamp)"
      optional: true
      readOnly: true
      description: "The time the access was last used."
    ,
      key: "usage"
      type: "object"
      optional: true
      readOnly: true
      description: """
                   Approximate lifetime call counts of the access, per method and summed by class (from 2.0.0-rc.84). Returned only to a personal access (the account owner's, or a delegate's personal access) by [get accesses](#methods-accesses-accesses-get) (deletion records included) and [get one access](#methods-accesses-accesses-getOne) (current head only, never on an older version or a `history` snapshot); absent when access tracking is off on the platform (`accessTracking.isActive`), and never returned to app or shared callers. Refused at creation and update.

                   The counts are approximate, not a billing figure: they are written asynchronously after each reply (a call can go uncounted if the server stops in between), and a [batch call](#methods-callBatch) counts its inner calls, never itself. An access that was never used reports zeros.

                   Classes, first match wins (`last` is the part of the method id after its last dot; a method id without a dot is its own `last`):
                   1. `auth.*`, `mfa.*`, `oauth.*`, `sso.*` are `session`;
                   2. `read` when `last` starts with `get`, `list`, `check` or `retrieve`, or is `info`, `usernameChanges`, `controlledStatus` or `extIdHolds`;
                   3. `write` when `last` starts with `create`, `update`, `delete`, `set`, `replace`, `claim`, `release`, `change`, `accept`, `refuse`, `cancel`, `detach`, `dismiss`, `issue`, `notify`, `request`, `reset`, `verify`, `test`, `transfer`, `deactivate`, `erase` or `rotate` (and, from 2.0.0-rc.94, upcoming, `submit` or `withdraw`: the [developer API](#methods-oauth-apps)'s `oauthApps.submit` and `oauthApps.withdraw`), or is `adminRelease` or `extIdRelease`;
                   4. anything else is `other`.

                   The same classes count the audit trail over time in [get audit summary](#methods-audit-audit-getSummary) (from 2.0.0-rc.86).

                   `usage` is not part of the access's [integrity](##{_getDocId("integrity")}): `@pryv/stable-object-representation` leaves it out from version 1.2.0 on, like `lastUsed`, `calls` and `apiEndpoint`, which are not hashed either; with an older version of the library, remove `usage` before hashing.
                   """
      properties: [
        key: "total"
        type: "number"
        description: """
                     The sum of every counted call.
                     """
      ,
        key: "reads"
        type: "number"
        description: """
                     Calls of the `read` class.
                     """
      ,
        key: "writes"
        type: "number"
        description: """
                     Calls of the `write` class.
                     """
      ,
        key: "session"
        type: "number"
        description: """
                     Calls of the `session` class.
                     """
      ,
        key: "other"
        type: "number"
        description: """
                     Calls of no other class.
                     """
      ,
        key: "byMethod"
        type: "object"
        description: """
                     The count per method, keyed by method id, e.g. `{ "events.get": 12, "events.create": 3 }`.
                     """
      ]
    ,
      key: "expireAfter"
      type: "number"
      optional: true
      description: """
        If set, controls access expiry in seconds.
        When given a number in this attribute (positive or zero), the access will expire (and not be usable anymore) after this many seconds.
        [Update access](#methods-accesses-accesses-update) also accepts it and sets `expires` to the time of the update plus this many seconds.
        """
    ,
      key: "expires"
      type: "[timestamp](#data-structure-timestamp)"
      optional: true
      description: """
        If the access was set to expire: The timestamp after which the access
        will be deactivated.
        It is computed from `expireAfter`; [update access](#methods-accesses-accesses-update) accepts only `null` here, which removes the expiry.
        """
    ,
      key: "deleted"
      type: "[timestamp](#data-structure-timestamp)"
      optional: true
      readOnly: true
      description: """
        If the access has been deleted: The timestamp of the deletion.
        """
    ,
      key: "clientData"
      type: "[key-value](##{_getDocId("key-value")})"
      optional: true
      description: """
                   Additional client data for the access. It can be set at creation and changed later with [update access](#methods-accesses-accesses-update), for the accesses that method lets the caller update. An update merges the given keys into the stored ones as described in [key-value](##{_getDocId("key-value")}) (a key set to `null` is removed), and `clientData: null` removes all keys.

                   The `dpop` key is reserved for the sender-constrained (DPoP) key binding that the OAuth token endpoint writes: a create request that supplies it is refused, and an update that would add, change or remove it (including `clientData: null` on a bound access) is refused.

                   The `delegation` key is reserved: the server sets it on the accesses [account delegation](/guides/account-delegation/) manages and on the accesses granted through a delegation, a request that supplies it is refused, and it is kept when the rest of `clientData` is updated.

                   The `managedStorage` key is reserved: the server writes it on the platform accesses of the [managed store](/customer-resources/managed-storage/) (`{ role: "root" }`, or `{ role: "child", rootId }` on an access the root created). A create or update body that supplies it is refused (`403 forbidden`), whoever sends it, and it is kept when the rest of `clientData` is updated. Platform accesses are hidden from every other access of the account: not listed by [get accesses](#methods-accesses-accesses-get), `unknown-resource` to the other access methods, never matched by [check app authorization](#methods-accesses-accesses-checkApp), no `accessesChanged` notification. They hold stream permissions of the managed store only (`invalid-operation` otherwise), no `randomAlias`, and `webhooks` and `secretSharing` as `forbidden`.
                   """
    ,
      key: "integrity"
      type: "[integrity](##{_getDocId("integrity")})"
      optional: true
      readOnly: true
      description: """
                   Integrity check for access object.
                   """
    ].concat(changeTrackingProperties("access"))
    examples: [
      title: "An app access"
      content: examples.accesses.app
    ,
      title: "An app access with create-only and forbidden selfRevoke permissions"
      content: examples.accesses.createOnly
    ]

  ,

    id: "account"
    title: "Account information"
    trustedOnly: true
    description: """
                 User account information.
                 """
    properties: [
      key: "username"
      type: "string"
      unique: true
      readOnly: true
      description: """
                   The user's username.
                   """
    ,
      key: "email"
      type: "string"
      unique: true
      description: """
                   The user's contact e-mail address.
                   """
    ,
      key: "language"
      type: "string"
      description: """
                   The user's preferred language as a 2-letter ISO language code.
                   """
    ,
      key: "storageUsed"
      type: "object"
      description: """
                   The storage size used by the user account, as last computed: the core computes it in the background, about 15 minutes after it starts and then periodically (daily by default), so it does not reflect the most recent changes. Before 2.0.0-rc.84, both figures stayed at `0` unless the platform operator scheduled that computation.
                   """
      properties: [
        key: "dbDocuments"
        type: "number"
        description: """
                     Bytes used by documents (records) in the database.
                     """
      ,
        key: "attachedFiles"
        type: "number"
        description: """
                     Bytes used by attached files.
                     """
      ]
    ,
      key: "quotas"
      type: "object"
      optional: true
      readOnly: true
      description: """
                   From open-pryv.io 2.0.0-rc.100, when the platform sets at least one [account quota](/customer-resources/rate-limiting/#account-quotas): one entry per quota set, `events`, `attachmentBytes`, `accesses`, each `{ limit, used }`. `used` is counted up to one above the limit for `events` and `accesses`: `limit + 1` means above it. The field is absent when no quota is set, and when a figure cannot be counted.
                   """
    ]
    examples: []

  ,
    id: "external-id"
    title: "External id"
    trustedOnly: true
    description: """
                 A third-party record id (an EHR patient id, for example) linked to the account, in a namespace registered by the platform administrator. An account holds at most one id per namespace, and an id belongs to at most one account on the whole platform. The id itself is never stored or returned: the platform only receives a blinded value computed by the caller, and returns only the namespace and the claim date. See the [External ids guide](/customer-resources/external-ids/).
                 """
    properties: [
      key: "namespace"
      type: "string"
      readOnly: true
      description: """
                   The namespace of the id: 2 to 63 characters, lower-case letters, digits and `-`, starting with a letter or a digit.
                   """
    ,
      key: "claimedAt"
      type: "[timestamp](##{_getDocId("timestamp")})"
      readOnly: true
      description: """
                   The time the account claimed the id.
                   """
    ]
    examples: []

  ,
    id: "high-frequency-series"
    title: "HF series"
    description: """
                 High-frequency series are collections of homogenous data points.

                 To store a HF series in Pryv.io, you must first [create a HF event](#create-hf-event).

                 Series data is encoded in the "flatJSON" format:
                 - Each data point in a series has a `"deltaTime"` field that indicates its time difference, since the holder event's [timestamp](#data-structure-timestamp).
                   If a `"timestamp"` field is instead provided, the corresponding `"deltaTime"` will be automatically computed from the holder event's timestamp.
                 - For [types](/event-types/#directory) that store a single value (e.g. "mass/kg"), a single additional field named `"value"` is created.
                 - Types that contain multiple properties (e.g. "position/wgs84") will have many fields, whose names can be inferred from the [type reference](/event-types/#position).
                 - Optional fields can either be provided or not; omitted values will be set as null.
                 """
    properties: [
      key: "format"
      type: "string"
      description: """
                   The data format (for now only "flatJSON" format is supported).
                   """
    ,
      key: "fields"
      type: "Array of fields"
      description: """
                   The "fields" array lists all the fields that you will be providing in the "points" array, including the "deltaTime" field in first position.
                   If the data type contains a single field (ex.: mass/kg), the second field is "value", otherwise, it is the list of fields with the required ones first.
                   """
    ,
      key: "points"
      type: "Array of data points"
      description: """
                   The "points" array contains the data points, each data point is represented by a simple array.
                   This makes the bulk of the message (your data points) very space-efficient; values are encoded positionally.
                   The first value corresponds to the first field, and so on.
                   """
    ]
    examples: [
      title: "High-frequency series for the type 'mass/kg', encoded as flatJSON"
      content: examples.events.series.mass
    ,
      title: "High-frequency series for the type 'position/wgs84', encoded as flatJSON"
      content: examples.events.series.position
    ]
  ,
    id: "webhook"
    title: "Webhook"
    description: """
                 Webhooks provide push notifications to web servers using HTTP POST requests.

                 Once created, they will run, executing a HTTP POST request to the provided URL for each [data change](#with-webhooks) in the user account.

                 When the webhooks service is booted, it will send a `webhooksServiceBoot` message to all active webhooks. This allows to query the API for potentially missed notifications during its down time.

                 Only the app access used to create the webhook or a personal access can retrieve and modify it. This is meant to separate the responsibilities between the actor that sets the webhooks and the one(s) that consume the data following the webhook setup.

                 A webhook has a signing secret (`whsec_` followed by 43 characters), returned once by [create webhook](#methods-webhooks-webhooks-create) and by [rotate webhook secret](#methods-webhooks-webhooks-rotateSecret), never by any other method. Each call of a webhook with a secret carries a `Pryv-Signature: t=<unix seconds>,v1=<hex>` header, where `v1` is the HMAC-SHA256, keyed with the whole secret string (UTF-8), of `t`, a `.` and the exact bytes of the request body. See [verify the signature](/guides/webhooks/#verify-the-signature) for the receiver's side.


                 """
    properties: [
      key: "id"
      type: "[identifier](##{_getDocId("identifier")})"
      readOnly: true
      description: """
                   The identifier of the Webhook.
                   """
    ,
      key: "accessId"
      type: "[identifier](##{_getDocId("identifier")})"
      readOnly: true
      description: """
                   The identifier of the access that was used to create the Webhook.
                   """
    ,
      key: "url"
      type: "string"
      unique: "per app access"
      readOnly: "(except at creation)"
      description: """
                   The URL where the HTTP POST requests will be made. To identify the source of the webhook on your notifications server, you can use the `url`'s hostname, path or query parameters. For example:

                   ```json
                   {
                     "url": "https://${username}.my-notifications.com/${my-secret}/?param1=value1&param2=value2"
                   }
                   ```

                   The URL must use `https` or `http`, carry no credentials (`user:password@`) and be at most 2048 characters long. At each call, the host is resolved and the call is not made when an address is not public: loopback, private networks, carrier-grade NAT, link-local (including cloud metadata services), unique-local or link-local IPv6, unspecified, multicast, broadcast or otherwise reserved. A platform can allow given hosts or ranges on its private network (`webhooks.allowedPrivateHosts`). Redirects are not followed (a `3xx` answer is a failed call), and a call without an answer within the platform's timeout (10 seconds by default, `webhooks.requestTimeoutMs`) is a failed call.
                   """
    ,
      key: "minIntervalMs"
      type: "number"
      readOnly: true
      description: """
                   The webhooks run rate is throttled by a minimum interval between HTTP calls in milliseconds, sending an array of changes that occured during this period. Its value is set by the platform admin.
                   """
    ,
      key: "maxRetries"
      type: "number"
      readOnly: true
      description: """
                   In case of failure to send a request, the webhook will retry `maxRetries` times at a growing interval of time before becoming `inactive` after too many successive failures. Its value is set by the platform admin.
                   """
    ,
      key: "currentRetries"
      type: "number"
      readOnly: true
      description: """
                   The number of retries iterations since the last failed HTTP call. This number is 0 if the last HTTP call was successful.
                   """
    ,
      key: "state"
      type: "`active`|`inactive`"
      description: """
                   The current state of the Webhook. An inactive Webhook will not make any HTTP call when changes occur. It must be activated using the [update webhook](#methods-webhooks-webhooks-update) method. Set by the server at creation (`active`); alterable with an update.
                   """
    ,
      key: "signed"
      type: "boolean"
      readOnly: true
      description: """
                   `true` when the webhook has a signing secret, so its calls carry the `Pryv-Signature` header. A webhook created before signed calls were introduced has none (`false`) until [rotate webhook secret](#methods-webhooks-webhooks-rotateSecret) gives it one. The secret itself is never part of the webhook as read.
                   """
    ,
      key: "runCount"
      type: "number"
      readOnly: true
      description: """
                   The number of times the Webhook has been run, including failures.
                   """
    ,
      key: "failCount"
      type: "number"
      readOnly: true
      description: """
                   The number of times the Webhook has failed HTTP calls. Failed runs are HTTP requests that received a response with a status outside of the 200-299 range (redirects are not followed), no response in time, or were not made because the destination is not accepted.
                   """
    ,
      key: "lastRun"
      type: "Run object"
      readOnly: true
      description: """
                   Represents the last Webhook call, comprised of its HTTP response status and timestamp.
                   """
      properties: [
        key: "status"
        type: "number"
        description: """
                     The HTTP response status of the call.
                     """
      ,
        key: "timestamp"
        type: "[timestamp](#data-structure-timestamp)"
        description: """
                     The time the call was started.
                     """
      ]
    ,
      key: "runs"
      type: "array of Run objects"
      readOnly: true
      description: """
                   Array of Run objects in inverse chronological order (newest first) which allows to monitor a webhook's health. Its length is set by the platform admin.
                   """
    ,
      key: "scopes"
      type: "object"
      optional: true
      description: """
                   Optional map of **named scopes** that restrict the webhook to specific changes. When omitted, the webhook fires on every change in the account (default, unfiltered behaviour).

                   Each entry is keyed by a name you choose and has the shape `{ kind, query }`:

                   - `kind` — one of `events` (default), `streams` or `accesses`.
                   - `query` — a filter shaped like the parameters of the matching read method: an [events.get](#get-events) query for `events` (`streams`, `types`, `content`, `clientData`), a `{ streams }` query for `streams`, or an accesses filter for `accesses`.

                   A scoped webhook receives notifications **only** for changes matching one of its scopes. Instead of the coarse `eventsChanged` / `streamsChanged` messages, the [data changes payload](#with-webhooks) then carries the **matched scope keys** — so your endpoint knows *which* subscription fired without inspecting the data:

                   ```json
                   {
                     "scopes": {
                       "newReadings": { "kind": "events", "query": { "streams": ["measurements"], "types": ["mass/kg"] } },
                       "structure":   { "kind": "streams", "query": { "streams": ["measurements"] } }
                     }
                   }
                   ```

                   An `accesses` scope may list `accessIds`. An update gives an access a new versioned id (`{id}:{serial}`): from open-pryv.io 2.0.0-rc.101 a listed id, with or without its serial, matches every version of that access; before, only the listed version matched, so an update of the access was never notified (its deletion was).

                   `scopes` is alterable: include it in an [update webhook](#methods-webhooks-webhooks-update) call to change the subscriptions of an existing webhook.

                   **Streams a scope cannot name** (from open-pryv.io 2.0.0-rc.100, **behaviour change**): the internal streams of cross-account messaging and account delegation (`:_cmc:_internal…`, `:_delegation:_internal…`), as a bare id, `streamId`, `any` or `all`, with or without the do-not-expand marker `!`. [Get events](#get-events) never returns those records, and a scope's match told about them. Refused `400 invalid-parameters-format` on create and update. A stored scope naming one is dropped at the webhook's next rescope (below); a webhook left without scopes is set `inactive`.

                   **Rescope.** The scopes are resolved again after a stream is created, moved, trashed or deleted, and after the webhook's access changes. From open-pryv.io 2.0.0-rc.100 only a scope the access is refused (an error answer below 500) is dropped there; any other failure (storage, an unexpected error) is logged and the stored scopes are kept. Before, it dropped the scope for good and could set the webhook `inactive`.
                   """
    ].concat(changeTrackingProperties("webhook"))
    examples: [
      title: "A simple Webhook"
      content: examples.webhooks.simple
    ]
  ,

    id: "item-deletion"
    title: "Item deletion"
    description: """
                 A record of a deleted item for sync purposes.
                 """
    properties: [
      key: "id"
      type: "[identifier](##{_getDocId("identifier")})"
      description: """
                   The identifier of the deleted item.
                   """
    ,
      key: "deleted"
      type: "[timestamp](#data-structure-timestamp)"
      optional: true
      description: """
                   The time the item was deleted.
                   """
    ]
    examples: []

  ,

    id: "key-value"
    title: "Key-value"
    description: """
                 An object (key-value map) for client apps to store additional data about the containing item (stream, event, etc.), such as a color, a reference to an associated icon, or other app-specific metadata.

                 ### Adding, updating and removing client data

                 When the containing item is updated, additional data fields can be added, updated and removed as follows:

                 - To add or update a field, just set its value; for example: `{"clientData": {"keyToAddOrUpdate": "value"}}`
                 - To delete a field, set its value to `null`; for example: `{"clientData": {"keyToDelete": null}}`

                 Fields you don't specify in the update are left untouched.

                 ### Naming convention

                 The convention is that each app names the keys it uses with an `{app-id}:` prefix. For example, an app with id "riki" would store its data in fields such as `"riki:key": "some value"`.
                 """
    examples: []

  ,

    id: "error"
    title: "Error"
    description: ""
    properties: [
      key: "id"
      type: "string"
      description: """
                   Identifier for the error.
                   """
    ,
      key: "message"
      type: "string"
      description: """
                   A human-readable description of the error.
                   """
    ,
      key: "data"
      type: "any type"
      optional: true
      description: """
                   Additional machine-readable details (specified for each error if relevant).
                   """
    ,
      key: "subErrors"
      type: "array of errors"
      optional: true
      description: """
                   Lists the detailed causes of the main error, if any.
                   """
    ]
    examples: []

  ,

    id: "streams-query"
    title: "streams query"
    description: """
                 The `streams` parameter for [events.get](#get-events) query accepts an **array** of streamIds or a **streams query** for more complex requests.

                 **Syntax:**

                 The streams query must have at least one `any` property, with an optional `not`:

                 ```json
                 { "any": ["streamA", "streamB"], "all": ["streamC"], "not": ["streamD"] }
                 ```

                 - **any**: any streamId must match
                 - **all**: all streamIds must match
                 - **not**: none of the streamIds must match

                 The returned events will be those matching all of the provided criteria.

                 `all` and `not` only narrow `any`. From open-pryv.io 2.0.0-rc.105, a query whose `any` part resolves to no stream (every id it names is also in `not`, or is trashed while the query does not ask for trashed streams) matches nothing, whatever its `all` part names (in an array of queries, such a group matches nothing and the other groups keep their matches). The same holds for the queries of socket.io and webhook scopes.

                 **Example:**

                 To select all the events that are in `activity` or `nutrition`, tagged in `health`, but not in `private`:

                 ```json
                 {
                   "any": ["activity", "nutrition"],
                   "all": ["health"],
                   "not": ["private"]
                 }
                 ```

                 **Format:**

                 The JSON object representing the query must be sent [stringified](https://developer.mozilla.org/en-US/docs/Web/JavaScript/Reference/Global_Objects/JSON/stringify) when passed as query parameter in a `GET /events` HTTP call.
                 It can be sent as-is for [batch](#call-batch) and [socket.io](#call-with-websockets) calls.
                 """
    examples: []

  ,

    id: "content-query"
    title: "Content query"
    description: """
                 The `content` and `clientData` parameters of [events.get](#get-events) each accept an **array of conditions** on the corresponding event field. All conditions (across both parameters) must match (AND); they combine freely with the other query parameters (`streams`, `types`, time bounds, paging).

                 **Condition syntax:**

                 Each condition is an object with a `path` and exactly **one** operator:

                 ```json
                 [
                   { "path": "drug.codes.atc", "in": ["G03DA04", "B01AC06"] },
                   { "path": "taken", "eq": true }
                 ]
                 ```

                 - **path**: dot-separated segments addressing a value inside the field (segments match `[a-zA-Z0-9_:-]+`, so colon-namespaced `clientData` keys are queryable), or the reserved **`$`** addressing the field's root value (for scalar content, e.g. `{"path": "$", "gte": 12}`). No array indices or wildcards.
                 - **eq** / **neq**: equals / exists-and-differs (string, number or boolean; `null` is not allowed — use `exists`)
                 - **in**: equals any of the listed values (array of strings, numbers or booleans)
                 - **exists**: `true` — a value is present at the path; `false` — no value at the path
                 - **gt**, **gte**, **lt**, **lte**: numeric comparison (non-numeric values never match)
                 - **prefix**: string value starts with the given prefix (covers hierarchical code classes, e.g. ATC `"G03DA"`)

                 **Matching is strict on JSON types**: `{"eq": true}` matches JSON `true` only — never `1` nor `"true"`; numbers never match numeric strings. A missing path never matches any operator (use `{"exists": false}` to select absence). Only current event versions are considered.

                 **Availability and performance:**

                 Content queries work on every supporting deployment without any setup (engines scan). Operators can declare frequently-queried paths in `storages.contentIndexes` to create acceleration indexes, for example `storages.contentIndexes: [{ field: clientData, path: sourceKey }]` for an import that de-duplicates on `clientData.sourceKey`. The setting stays in each core's configuration file (not the platform store), so declare the same paths on every core. Declaration changes are reconciled at startup and never affect results, only speed. On PostgreSQL the indexes are led by the account (from 2.0.0-rc.115): declare paths whose values are selective within an account.

                 Support is advertised by `features.contentQueries: true` in [service info](#service-info); older servers reject the parameters with a `400` error. Custom data stores declare their (possibly partial) support per field and operator; the declaration is visible to clients in the `clientData` of the store's root stream under `pryv-datastore:supports`, and unsupported conditions are rejected with an `invalid-operation` error rather than returning unfiltered results.

                 **Cross-references between events (convention):**

                 To reference source events (e.g. events derived from a document), set outbound references under the **`related`** key of the referencing event's `clientData`, mapping each referenced event id to a free-form relation label:

                 ```json
                 { "clientData": { "related": { "ck...sourceEventId": "derived-from" } } }
                 ```

                 The reverse direction ("all events created from this one") is an ordinary content query: `[{"path": "related.ck...sourceEventId", "exists": true}]` on `clientData`. This is a documented convention, not a schema: events carry only the references their author asserted, and event integrity is unaffected.

                 **Format:**

                 Like the streams query, the conditions array must be sent [stringified](https://developer.mozilla.org/en-US/docs/Web/JavaScript/Reference/Global_Objects/JSON/stringify) when passed as a query parameter in a `GET /events` HTTP call, and as-is for [batch](#call-batch) and [socket.io](#call-with-websockets) calls.
                 """
    examples: []

  ,

    id: "identifier"
    title: "Item identifier"
    description: """
                 A string uniquely identifying an item for a given user. For some types of items (e.g. "structural" ones such as streams), the identifier can be optionally set by API clients; otherwise it is generated by the server. **Event ids are always [collision-resistant cuids](https://usecuid.org/).**
                 """
    examples: []

  ,

    id: "timestamp"
    title: "Timestamp"
    description: """
                 A positive floating-point number representing a number of seconds since any reference date and time, **independently from the time zone**. Because date and time synchronization between server time and client time is done by the client simply comparing the current server timestamp with its own, the reference date and time does not actually matter (but we do use standard Unix epoch time).
                 """
    examples: [
      title: "Getting a valid timestamp:"
      content: """
               - JavaScript: `Date.now() / 1000`
               - PHP (5+): `microtime(true)`
               """
    ]

  ,

    id: "integrity"
    title: "Integrity"
    description: """
                 An integrity hash computed from the JSON object it is contained in.
                 The hash is prefixed with the data structure it is computed for, as well as a representation version.

                 The integrity of an access verifies on the object the API returns, also after the access has been updated (from 2.0.0-rc.84): hash it with `@pryv/stable-object-representation`, which leaves out `integrity`, `lastUsed`, `calls`, `apiEndpoint` and, from version 1.2.0 on, `usage` (with an older version, remove `usage` first). A copy returned without credentials (token removed, counterparty URLs rewritten, as in `accessDeletions` or an app's listing of accesses it does not hold the token of) cannot be re-hashed by its receiver: the value is the server's record, which a holder of the credentials can verify after restoring them.

                 An item written while the platform computes no integrity for its kind (`integrity.isActive.events` or `.accesses` off) carries none. From open-pryv.io 2.0.0-rc.101 this holds for updates too: an event or access updated while integrity is off loses the `integrity` it had (the response carries none), so once integrity is on again it reads as missing, not as a mismatch, until its next update. Before, it kept the earlier value, which no longer matched the item. Values left stale by an earlier release are not changed.
                 """
    examples: [
      title: "A hash computed for an event with representation version 0:"
      content: """
               `EVENT:0:sha256-kxPeUwkkZfOyQmbvp0ObmHLhBYhioUjNFSzP3c25qSs=`
               """
    ]
  ]

# Returns the in-doc id of the given type, for safe linking from other doc sections
exports.getDocId = (typeId) ->
  typeSection = _.find(exports.sections, (type) -> type.id == typeId)
  if typeSection
    return helpers.getDocId(exports.id, typeId)
  else
    throw new Error("Unknown type id")
