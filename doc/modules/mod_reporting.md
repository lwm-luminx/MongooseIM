# mod_reporting

## Module Description

This module implements [XEP-0377: Spam Reporting](https://xmpp.org/extensions/xep-0377.html).
A user blocks a JID with a [XEP-0191](./mod_blocking.md) block command and attaches a `<report/>` to the blocked item,
with a reason (`urn:xmpp:reporting:spam` or `urn:xmpp:reporting:abuse`), the stanza IDs of the offending messages and an optional text.

The JID is blocked as usual. Then the server sends each report as a `normal` message, from the reporter's domain,
to every configured recipient, such as a moderator account or an external component that feeds a moderation queue:

```xml
<message from="localhost" to="moderation@localhost" type="normal" id="...">
  <user-report xmlns="urn:xmpp:mongooseim:reporting:0"
               reporter="alice@localhost" reported="spammer@example.com">
    <report xmlns="urn:xmpp:reporting:1" reason="urn:xmpp:reporting:spam">
      <stanza-id xmlns="urn:xmpp:sid:0" by="alice@localhost" id="28482-98726-73623"/>
      <text xml:lang="en">Never came trouble to my house like this.</text>
    </report>
  </user-report>
  <no-store xmlns="urn:xmpp:hints"/>
</message>
```

Only the elements defined by XEP-0377 are forwarded, and never the reported messages themselves:
moderators can look them up in the archive by their stanza IDs.

The module advertises `urn:xmpp:reporting:1` in the server's disco features.
It needs [`mod_blocking`](./mod_blocking.md), which runs the `user_reported` hook for each reported item.

## Options

### `modules.mod_reporting.recipients`
* **Syntax:** array of strings, JIDs
* **Default:** `[]`
* **Example:** `recipients = ["moderation@example.com"]`

JIDs that receive the reports. With no recipients, reports are only passed to the `user_reported` hook.

## Example configuration

```toml
[modules.mod_blocking]

[modules.mod_reporting]
  recipients = ["moderation@example.com"]
```
