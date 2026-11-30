# mod_muc

## Module Description

This module implements [XEP-0045: Multi-User Chat](http://xmpp.org/extensions/xep-0045.html) (MUC).
It's a common XMPP group chat solution.
This extension consists of two Erlang modules: `mod_muc` and `mod_muc_room`, the latter being the room code itself.
Note that only `mod_muc` needs to be enabled in the configuration file.

### Message moderation

Rooms support [XEP-0425: Moderated Message Retraction](https://xmpp.org/extensions/xep-0425.html) (`urn:xmpp:message-moderate:1`).
An occupant with the `moderator` role can retract any message in the room by its [stanza ID](https://xmpp.org/extensions/xep-0359.html):

```xml
<iq type='set' to='room@muc.example.com' id='retract-1'>
  <moderate id='stanza-id-1' xmlns='urn:xmpp:message-moderate:1'>
    <retract xmlns='urn:xmpp:message-retract:1'/>
    <reason>Spam</reason>
  </moderate>
</iq>
```

The room removes the message from its history and sends the retraction to all occupants from the room's bare JID:

```xml
<message type='groupchat' from='room@muc.example.com' id='...'>
  <retract id='stanza-id-1' xmlns='urn:xmpp:message-retract:1'>
    <moderated by='room@muc.example.com/moderator-nick' xmlns='urn:xmpp:message-moderate:1'/>
    <reason>Spam</reason>
  </retract>
  <store xmlns='urn:xmpp:hints'/>
</message>
```

The retraction message is archived like other room messages, so clients catching up with MAM learn about it, and it updates the occupants' inboxes.
When [MUC archiving](mod_mam.md#enable-muc-message-archive) is enabled with the `rdbms` backend and message retraction, the message is also replaced with a tombstone in the room archive.
The tombstone keeps the author's `muc#user` item, occupant ID and message correction element, if any.
Any moderation elements in the occupants' own messages are removed, so only the room can announce a moderation.
The feature is advertised only when room messages get stanza IDs, i.e. with MUC archiving or `mod_stanzaid`.
If the message is found neither in the archive nor in the room history, the request fails with `item-not-found`.
Other occupants get a `forbidden` error.

Administrators can do the same with the `muc.moderateMessage` command of the [GraphQL admin API](../graphql-api/Admin-GraphQL.md) (or `mongooseimctl muc moderateMessage`).
In this case the moderator is the room itself.

Rooms also implement the optimisation from [XEP-0410: MUC Self-Ping (Schrödinger's Chat)](https://xmpp.org/extensions/xep-0410.html):
when a joined occupant pings its own occupant JID, the room answers on the client's behalf,
and a user who is no longer joined gets a `not-acceptable` error, so the client knows it has to rejoin.

## Options

### `modules.mod_muc.host`
 * **Syntax:** string, a valid subdomain
 * **Default:** `"conference.@HOST@"`
 * **Example:** `host = "group.@HOST@"`

Subdomain for MUC service to reside under. `@HOST@` is replaced with each served domain.

### `modules.mod_muc.backend`
 * **Syntax:** string, one of `"mnesia"` or `"rdbms"`
 * **Default:** `"mnesia"`
 * **Example:** `backend = "rdbms"`

Storage backend to store rooms and settings persistently.

### `modules.mod_muc.online_backend`
 * **Syntax:** string, one of `"mnesia"` or `"cets"`
 * **Default:** `"mnesia"`
 * **Example:** `online_backend = "cets"`

Backend to use to register and find online rooms. Queried when routing stanzas to the rooms.

!!! Warning
    The corresponding [internal database](../configuration/internal-databases.md) has to be enabled.

### `modules.mod_muc.access`
 * **Syntax:** non-empty string
 * **Default:** `"all"`
 * **Example:** `access = "muc"`

Access Rule to determine who is allowed to use the MUC service.

### `modules.mod_muc.access_create` 
 * **Syntax:** non-empty string
 * **Default:** `"all"`
 * **Example:** `access_create = "muc_create"`
 
Access Rule to determine who is allowed to create rooms.

### `modules.mod_muc.access_admin` 
 * **Syntax:** non-empty string
 * **Default:** `"none"`
 * **Example:** `access_admin = "muc_create"`

Access Rule to determine who is the administrator in all rooms.

Note: Setting this option to `"all"` results in every user being considered a MUC admin. This means that they cannot be added to a room, since it would mean changing their affiliation to `member` which can't be done for a global admin. However, any user is then free to send and receive messages from any room.

### `modules.mod_muc.access_persistent`
 * **Syntax:** non-empty string
 * **Default:** `"all"`
 * **Example:** `access_persistent = "none"`
 
Access Rule to determine who is allowed to make the rooms persistent.
In order to change this parameter, the user must not only match the Access Rule but also be the owner of the room.

### `modules.mod_muc.history_size` 
 * **Syntax:** non-negative integer
 * **Default:** `20`
 * **Example:** `history_size = 30`

Room message history to be kept in RAM. After node restart, the history is lost.

### `modules.mod_muc.room_shaper` 
 * **Syntax:** non-empty string
 * **Default:** `"none"`
 * **Example:** `room_shaper = "muc_room_shaper"`

Limits per-room data throughput with traffic shaper.

### `modules.mod_muc.max_room_id` 
 * **Syntax:** non-negative integer or the string `"infinity"`
 * **Default:** `"infinity"`
 * **Example:** `max_room_id = 30`
 
Maximum room username length (in JID).

### `modules.mod_muc.max_room_name` 
 * **Syntax:** non-negative integer or the string `"infinity"`
 * **Default:** `"infinity"`
 * **Example:** `max_room_name = 30`

Maximum room name length.

### `modules.mod_muc.max_room_desc` 
 * **Syntax:** non-negative integer or the string `"infinity"`
 * **Default:** `"infinity"`
 * **Example:** `max_room_desc = 140`
 
Maximum room description length.

### `modules.mod_muc.max_room_vcard_size`
 * **Syntax:** non-negative integer, bytes
 * **Default:** `65536`
 * **Example:** `max_room_vcard_size = 262144`

Maximum size of a room's own vCard, which holds the room avatar ([XEP-0486: MUC Avatars](https://xmpp.org/extensions/xep-0486.html)).
Room owners set it with a vCard-temp IQ to the room JID; anyone can read it.
When the photo changes, occupants get a presence from the room JID with the new hash,
and the room's disco#info includes it in the `muc#roominfo_avatarhash` field.

### `modules.mod_muc.min_message_interval` 
 * **Syntax:** non-negative integer
 * **Default:** `0`
 * **Example:** `min_message_interval = 1`

Minimal interval (in seconds) between messages processed by the room.

### `modules.mod_muc.min_presence_interval` 
 * **Syntax:** non-negative integer
 * **Default:** `0`
 * **Example:** `min_presence_interval = 1`
 
Minimal interval (in seconds) between presences processed by the room.

### `modules.mod_muc.max_users` 
 * **Syntax:** positive integer
 * **Default:** `200`
 * **Example:** `max_users = 100`

Absolute maximum user count per room on the node.

### `modules.mod_muc.max_users_admin_threshold` 
 * **Syntax:** positive integer
 * **Default:** `5`
 * **Example:** `max_users_admin_threshold = 10`

When the server checks if a new user can join a room and they are an admin,
`max_users_admin_threshold` is added to `max_users` during occupant limit check.

### `modules.mod_muc.user_message_shaper`
 * **Syntax:** non-empty string
 * **Default:** `"none"`
 * **Example:** `user_message_shaper = "muc_user_msg_shaper"`

Shaper for user messages processed by a room (global for the room).

### `modules.mod_muc.user_presence_shaper`
 * **Syntax:** non-empty string
 * **Default:** `"none"`
 * **Example:** `user_presence_shaper = "muc_user_presence_shaper"`

Shaper for user presences processed by a room (global for the room).

### `modules.mod_muc.max_user_conferences` 
 * **Syntax:** non-negative integer
 * **Default:** `10`
 * **Example:** `max_user_conferences = 5`

Specifies the number of rooms that a user can occupy simultaneously.

### `modules.mod_muc.http_auth_pool`
 * **Syntax:** non-empty string
 * **Default:** `"none"`
 * **Example:** `http_auth_pool = "external_auth"`

If an external HTTP service is chosen to check passwords for password-protected rooms,
this option specifies the HTTP pool name to use (see [External HTTP Authentication](#external-http-authentication) below).

### `modules.mod_muc.load_permanent_rooms_at_startup`
  * **Syntax:** boolean
  * **Default:** `false`
  * **Example:** `load_permanent_rooms_at_startup = true`
 
Load all rooms at startup. Because it can be unsafe when there are many rooms,
it is disabled by default.

### `modules.mod_muc.occupant_id`
 * **Syntax:** boolean
 * **Default:** `false`
 * **Example:** `occupant_id = true`

Enables [XEP-0421: Occupant identifiers for semi-anonymous MUCs](https://xmpp.org/extensions/xep-0421.html) in all rooms.
The room then adds an `<occupant-id xmlns='urn:xmpp:occupant-id:0'/>` element to every presence and message it sends on behalf of an occupant, replacing any such element sent by the client.
The ID stays the same for a user (identified by the real bare JID) in a room, also when they change their nickname or join again, and differs between rooms.
It is derived from the real JID with a random salt stored with the room, so other occupants can't learn the real JID from it.
It lets clients tell whether two messages come from the same person, e.g. for message corrections and retractions.
Both the rooms and the MUC service advertise the `urn:xmpp:occupant-id:0` feature.
When this option is disabled, `occupant-id` elements sent by clients are still removed, so that they cannot be forged.

### `modules.mod_muc.hats`
  * **Syntax:** boolean
  * **Default:** `false`
  * **Example:** `hats = true`

Enables [XEP-0317: Hats](https://xmpp.org/extensions/xep-0317.html) in the rooms of this service.
See [Hats](#hats-xep-0317) below.

### `modules.mod_muc.scoped_hats`
  * **Syntax:** boolean
  * **Default:** `false`
  * **Example:** `scoped_hats = true`

Enables [scoped hats](../open-extensions/scoped-hats.md), hats that only some occupants see,
in the rooms of this service. It has an effect only when [`hats`](#modulesmod_muchats) is enabled too.
See [Scoped hats](#scoped-hats) below.

### `modules.mod_muc.hibernate_timeout` 
 * **Syntax:** non-negative integer or the string `"infinity"`
 * **Default:** `90000` (milliseconds, 90 seconds)
 * **Example:** `hibernate_timeout = 60000`

Timeout (in milliseconds) defining the inactivity period after which the room's process should be hibernated.

### `modules.mod_muc.hibernated_room_check_interval` 
 * **Syntax:** non-negative integer or the string `"infinity"`
 * **Default:** `"infinity"`
 * **Example:** `hibernated_room_check_interval = 120000`

Interval defining how often the hibernated rooms will be checked (a timer is global for a node).

### `modules.mod_muc.hibernated_room_timeout` 
 * **Syntax:** non-negative integer or the string `"infinity"`
 * **Default:** `"infinity"`
 * **Example:** `hibernated_room_timeout = 120000`

A time after which a hibernated room is stopped (deeply hibernated).
 See [MUC performance optimisation](#performance-optimisations).
 
### `modules.mod_muc.default_room`
 * **Syntax:** A TOML table of options described below
 * **Default:** Default room options
 * **Example:**

```toml
  [modules.mod_muc.default_room]
    password_protected = true
    description = "An example description."
    
    [[modules.mod_muc.default_room.affiliations]]
        user = "alice"
        server = "localhost"
        resource = "resource1"
        affiliation = "member"
```

or:

```toml
  default_room.password_protected = true
  default_room.description = "An example description."

  [[modules.mod_muc.default_room.affiliations]]
    user = "alice"
    server = "localhost"
    resource = "resource1"
    affiliation = "member"
```

Available room configuration options to be overridden in the initial state:

* `modules.mod_muc.default_room.title`
    * **Syntax:** string
    * **Default:** `""`
    * **Example:** `title = "example_title"` 
   
    Room title, short free text.
   
* `modules.mod_muc.default_room.description`
    * **Syntax:** string
    * **Default:** `""`
    * **Example:** `description = "An example description."` 
 
    Room description, long free text.

* `modules.mod_muc.default_room.allow_change_subj` 
    * **Syntax:** boolean
    * **Default:** `true`
    * **Example:** `allow_change_subj = false` 

    Allow all occupants to change the room subject.
    
* `modules.mod_muc.default_room.allow_query_users` 
    * **Syntax:** boolean
    * **Default:** `true`
    * **Example:** `allow_query_users = false`
    
    Allow occupants to send IQ queries to other occupants.
    
* `modules.mod_muc.default_room.allow_private_messages` 
    * **Syntax:** boolean
    * **Default:** `true`
    * **Example:** `allow_private_messages = false`

    Allow private messaging between occupants.
    
* `modules.mod_muc.default_room.allow_visitor_status` 
    * **Syntax:** boolean
    * **Default:** `true`
    * **Example:** `allow_visitor_status = false`

    Allow occupants to use text statuses in presences.
    When disabled, text is removed by the room before broadcasting.
    
* `modules.mod_muc.default_room.allow_visitor_nickchange` 
    * **Syntax:** boolean
    * **Default:** `true`
    * **Example:** `allow_visitor_nickchange = false`
    
    Allow occupants to change nicknames.
    
* `modules.mod_muc.default_room.public` 
    * **Syntax:** boolean
    * **Default:** `true`
    * **Example:** `public = false`
    
    Room is included in the list available via Service Discovery.

* `modules.mod_muc.default_room.public_list` 
    * **Syntax:** boolean
    * **Default:** `true`
    * **Example:** `public_list = false`

    Member list can be fetched by non-members.

* `modules.mod_muc.default_room.persistent` 
    * **Syntax:** boolean
    * **Default:** `false`
    * **Example:** `persistent = true`

    Room will be stored in DB and survive even when the last occupant leaves or the node is restarted.

* `modules.mod_muc.default_room.moderated` 
    * **Syntax:** boolean
    * **Default:** `true`
    * **Example:** `moderated = false`

    Only occupants with a "voice" can send group chat messages.

* `modules.mod_muc.default_room.members_by_default`
    * **Syntax:** boolean
    * **Default:** `true`
    * **Example:** `members_by_default = false`
 
    All new occupants are members by default, unless they have a different affiliation assigned.

* `modules.mod_muc.default_room.members_only` 
    * **Syntax:** boolean
    * **Default:** `false`
    * **Example:** `members_only = true`

    Only users with a member affiliation can join the room.

* `modules.mod_muc.default_room.allow_user_invites` 
    * **Syntax:** boolean
    * **Default:** `false`
    * **Example:** `allow_user_invites = true`

    Allow ordinary members to send mediated invitations.

* `modules.mod_muc.default_room.allow_multiple_sessions` 
    * **Syntax:** boolean
    * **Default:** `false`
    * **Example:** `allow_multiple_sessions = true`

    Allow multiple user session to use the same nick.

* `modules.mod_muc.default_room.password_protected` 
    * **Syntax:** boolean
    * **Default:** `false`
    * **Example:** `password_protected = true`
    
    Room is protected with a password.

* `modules.mod_muc.default_room.password` 
    * **Syntax:** string
    * **Default:** `""`
    * **Example:** `password = "secret"`
    
    Room password is required upon joining.
    This option has no effect when `password_protected` is `false`.

* `modules.mod_muc.default_room.anonymous` 
    * **Syntax:** boolean
    * **Default:** `true`
    * **Example:** `anonymous = false`

    Room is anonymous, meaning occupants can't see each others real JIDs, except for the room moderators.

* `modules.mod_muc.default_room.max_users` 
    * **Syntax:** positive integer
    * **Default:** `200`
    * **Example:** `max_users = 100`

    Maximum user count per room. Admins and the room owner are not affected.

* `modules.mod_muc.default_room.maygetmemberlist` 
    * **Syntax:** array of non-empty strings
    * **Default:** `[]`
    * **Example:** `maygetmemberlist = ["moderator"]`
    
    An array of roles and/or privileges that enable retrieving the room's member list.

* `modules.mod_muc.default_room.message_retention`
    * **Syntax:** non-negative integer, seconds
    * **Default:** `0`
    * **Example:** `message_retention = 604800`

    Messages older than this are deleted from the room's archive ([`mod_mam`](mod_mam.md) with a backend that supports deleting, e.g. `rdbms`) and are left out of the history sent to new occupants.
    `0` keeps messages.
    Room owners can change it with the `muc#roomconfig_message_retention` field of the room configuration form, and admins with `messageRetention` in the GraphQL room configuration.
    A running room deletes expired messages when the setting changes and then periodically (every `message_retention` seconds, between one minute and one hour);
    a stopped room does it when it is started again, before it serves any request.
    The room's disco#info includes the value as `muc#roominfo_message_retention`.

* `modules.mod_muc.default_room.affiliations` 
    * **Syntax:** array of tables with keys:
        * `user` - non-empty string,
        * `server` - string, a valid domain,
        * `resource` - string,
        * `affiliation` - non-empty string
    * **Default:** `[]`
    * **Example:**
    
```toml
[[modules.mod_muc.default_room.affiliations]]
  user = "alice"
  server = "localhost"
  resource = "resource1"
  affiliation = "member"

[[modules.mod_muc.default_room.affiliations]]
  user = "bob"
  server = "localhost"
  resource = "resource2"
  affiliation = "owner"
```

This is the default list of affiliations set for every new room.

* `modules.mod_muc.default_room.subject` 
    * **Syntax:** string
    * **Default:** `""`
    * **Example:** `subject = "Lambda days"`

    A default subject for new room.

* `modules.mod_muc.default_room.subject_author`
    * **Syntax:** string
    * **Default:** `""`
    * **Example:** `subject_author = "Alice"`

    A nick name of the default subject's author.

## Example Configuration

```toml
[modules.mod_muc]
  host = "muc.example.com"
  access = "muc"
  access_create = "muc_create"
  http_auth_pool = "my_auth_pool"
  default_room.password_protected = true
  
  [[modules.mod_muc.default_room.affiliations]]
    user = "alice"
    server = "localhost"
    resource = "resource1"
    affiliation = "member"

  [[modules.mod_muc.default_room.affiliations]]
    user = "bob"
    server = "localhost"
    resource = "resource2"
    affiliation = "owner"
```

## Performance optimisations

Each room is represented by an Erlang process with its own state and can consume memory even if it's not used.
In large installations with many rooms, this might cause performance issues.
To address that problem MongooseIM has 2 levels of MUC rooms memory optimisations.

### Room's process hibernation

By default, the room's process is hibernated by the Erlang VM 90 seconds after the last activity.
This timeout can be modified by `hibernate_timeout` option.

### Room deep hibernation

MongooseIM introduces an additional option of deep hibernation for unused rooms.
This optimisation works only for persistent rooms as only these can be restored on demand.
The improvement works as follows:

1. All room processes are traversed at a chosen `hibernated_room_check_interval`.
1. If a `hibernated_room_timeout` is exceeded, a "stop" signal is sent to an unused room.
1. The room's process is stopped only if there are no online users or if the only one is its owner.
If the owner is online, a presence of a type unavailable is sent to it indicating that the room's process is being terminated.

The room's process can be recreated on demand, for example when a presence sent to it, or the owner wants to add more users to the room.

## Hats (XEP-0317)

When the `hats` option is enabled, each room can define hats: roles with a URI, a title and an optional hue,
such as "Host" or "Moderator on duty".
Hats are given to users by their bare JID, so they apply to every session of that user in the room.
A hat can only be given to a user who has an affiliation in the room (member, admin or owner),
and the user's hats are taken off when that affiliation is removed, for example when the account is deleted.
The room adds a `<hats xmlns='urn:xmpp:hats:0'/>` element listing the user's hats to every presence it broadcasts
for that user, and advertises the `urn:xmpp:hats:0` feature in its disco#info.
Any `hats` element sent by a client in its own presence is always removed, including on nick changes,
so users cannot put on hats themselves.
When a hat is defined, changed or taken off, the room broadcasts the new presence of every affected occupant.

Hats are stored together with the room configuration, so they persist with persistent rooms.

Hats are managed with the admin GraphQL API in the `muc` category:
`setRoomHat`, `removeRoomHat`, `assignRoomHat`, `unassignRoomHat` and `listRoomHats`.
The ad-hoc commands described in the XEP are not supported.
Like other room administration operations, these only work on rooms whose process is running,
so a room stopped by [deep hibernation](#room-deep-hibernation) has to be woken up first.

### Scoped hats

When the `scoped_hats` option is enabled as well, a hat defined in a room can also be worn for an audience:
a list of users who are the only ones to see it.
A *pairwise* hat, which two users see only on each other, is a mutual assignment with an audience of one.
This is an extension of XEP-0317 described in the [Scoped Hats ProtoXEP](../open-extensions/scoped-hats.md).

The room adds a `<scoped-hats xmlns='urn:xmpp:scoped-hats:0'/>` element with the scoped hats
only to the presences of the wearer that it sends to the audience, and advertises the `urn:xmpp:scoped-hats:0` feature.
Nobody sees their own scoped hats, and hats the user also wears for the whole room are not repeated.
When scoped hats change, the wearer's presence is sent again only to the affected viewers,
so the other occupants can't tell that anything changed.
Like room-wide hats, the wearer and the whole audience need an affiliation in the room,
the assignments are removed with the affiliation of either of them,
and clients can't add `scoped-hats` elements to their own presence.

Scoped hats are managed with `assignScopedRoomHat` and `unassignScopedRoomHat`,
and listed in the `scopedAssignments` field of `listRoomHats`.

## External HTTP Authentication

MUC rooms can be protected by a password that is set by the room owner.
Note that MongooseIM supports another custom solution, where each attempt to enter or create a room requires the password to be checked by an external HTTP service.
To enable this option, you need to:

* Configure an [HTTP connection pool](../configuration/outgoing-connections.md#http-options).
* Set the name of the connection pool as the value of the `http_auth_pool` option of `mod_muc`.
* Enable the `password_protected` default room option (without setting the password itself).

Whenever a user tries to enter or create a room, the server will receive a GET request to the `check_password` path.
It should return a 200 response with a JSON object `{"code": Code, "msg": Message}` in the response body.
If the server returns something else, an error presence will be sent back to the client.

* `Code` is the status code: 0 indicates a successful authentication, any other value means the authentication failed.
* `Message` is a string containing the message to be sent back to the XMPP client indicating the reason for a failed authentication.
 When authentication succeeds it is ignored and can contain anything ( eg. the string `"OK"`).

**Example:**

```toml
[outgoing_pools.http.my_auth_pool]
  strategy = "available_worker"
  connection.host = "http://my_server:8000"

[modules.mod_muc]
  host = "muc.example.com"
  access = "muc"
  access_create = "muc_create"
  http_auth_pool = "my_auth_pool"
  default_room.password_protected = true
```

## Metrics

If you'd like to learn more about metrics in MongooseIM, please visit [MongooseIM metrics](../operation-and-maintenance/MongooseIM-metrics.md) page.

Prometheus metrics have a `host_type` label associated with these metrics.
Since Exometer doesn't support labels, the host types, or word `global`, are part of the metric names, depending on the [`instrumentation.exometer.all_metrics_are_global`](../configuration/instrumentation.md#instrumentationexometerall_metrics_are_global) option.

=== "Prometheus"

  | Name | Type | Description (when it gets incremented) |
  | ---- | ---- | -------------------------------------- |
  | `mod_muc_deep_hibernations_count` | counter | A room process is stopped (applies only to persistent rooms). |
  | `mod_muc_process_recreations_count` | counter | A room process is recreated from a persisted state. |
  | `mod_muc_hibernations_count` | counter | A room process becomes hibernated (garbage collected and put in wait state). |
  | `mod_muc_rooms_hibernated` | gauge | How many rooms are in hibernated state. Does not include rooms in "deep hibernation". This metric is updated periodically, every [`instrumentation.probe_interval`](../configuration/instrumentation.md#instrumentationprobe_interval). |
  | `mod_muc_rooms_online` | gauge | How many rooms have running processes (includes rooms in a hibernated state). This metric is updated periodically, every [`instrumentation.probe_interval`](../configuration/instrumentation.md#instrumentationprobe_interval). |

=== "Exometer"

  | Name | Type | Description (when it gets incremented) |
  | ---- | ---- | -------------------------------------- |
  | `[HostType, mod_muc_deep_hibernations, count]` | spiral | A room process is stopped (applies only to persistent rooms). |
  | `[HostType, mod_muc_process_recreations, count]` | spiral | A room process is recreated from a persisted state. |
  | `[HostType, mod_muc_hibernations, count]` | spiral | A room process becomes hibernated (garbage collected and put in wait state). |
  | `[HostType, mod_muc_rooms, hibernated]` | gauge | How many rooms are in hibernated state. Does not include rooms in "deep hibernation". This metric is updated periodically, every [`instrumentation.probe_interval`](../configuration/instrumentation.md#instrumentationprobe_interval). |
  | `[HostType, mod_muc_rooms, online]` | gauge | How many rooms have running processes (includes rooms in a hibernated state). This metric is updated periodically, every [`instrumentation.probe_interval`](../configuration/instrumentation.md#instrumentationprobe_interval). |
