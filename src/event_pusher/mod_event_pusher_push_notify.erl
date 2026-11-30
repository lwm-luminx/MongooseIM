-module(mod_event_pusher_push_notify).
-moduledoc """
Per-chat notification settings (XEP-0492) and mentions, for push rule conditions.

A user's setting for a chat is the `<notify xmlns="urn:xmpp:notification-settings:1"/>`
element in the extensions of their XEP-0402 bookmark of that chat, stored in their
`urn:xmpp:bookmarks:1` PEP node. Push notifications go to phones, so the most specific
setting for the `client`/`phone` identity is used, as the XEP describes.

A message mentions the user when it has a XEP-0372 mention reference to their bare JID,
or a XEP-0461 reply to one of their messages.
""".

-xep([{xep, 492}, {version, "0.1.0"}]).

-export([setting/2, is_mention/2]).
-export([bookmark_setting/1]).

-ignore_xref([bookmark_setting/1]).

-include("jlib.hrl").
-include("mod_pubsub.hrl").

-define(NS_BOOKMARKS, ~"urn:xmpp:bookmarks:1").
-define(NS_NOTIFY, ~"urn:xmpp:notification-settings:1").
-define(NS_REFERENCE, ~"urn:xmpp:reference:0").
-define(NS_REPLY, ~"urn:xmpp:reply:0").
-define(PUSH_IDENTITY, {~"client", ~"phone"}).

-type setting() :: always | on_mention | never | unset.
-export_type([setting/0]).

-doc "The recipient's notification setting for the chat with `ChatJID` (a room or a contact).".
-spec setting(jid:jid(), jid:jid()) -> setting().
setting(Recipient, ChatJID) ->
    case pep_is_available(Recipient) of
        true ->
            ItemId = jid:to_bare_binary(ChatJID),
            case mod_pubsub_api:get_items(jid:to_bare(Recipient), ?NS_BOOKMARKS,
                                          #{item_ids => [ItemId]}) of
                {ok, [#item{payload = Payload} | _]} -> bookmark_setting(Payload);
                _ -> unset
            end;
        false ->
            unset
    end.

-spec pep_is_available(jid:jid()) -> boolean().
pep_is_available(#jid{lserver = LServer}) ->
    case mongoose_domain_api:get_domain_host_type(LServer) of
        {ok, HostType} -> gen_mod:is_loaded(HostType, mod_pubsub);
        {error, not_found} -> false
    end.

-doc "Reads the setting from a bookmark payload, choosing the element for phones.".
-spec bookmark_setting(exml:element() | [exml:element()]) -> setting().
bookmark_setting([Payload | _]) ->
    bookmark_setting(Payload);
bookmark_setting(#xmlel{} = Conference) ->
    Notify = exml_query:path(Conference, [{element, ~"extensions"},
                                          {element_with_ns, ~"notify", ?NS_NOTIFY}]),
    case Notify of
        undefined -> unset;
        #xmlel{children = Children} -> choose_setting([El || El = #xmlel{} <- Children])
    end;
bookmark_setting(_) ->
    unset.

-spec choose_setting([exml:element()]) -> setting().
choose_setting(Elements) ->
    {Category, Type} = ?PUSH_IDENTITY,
    Ranked = [{specificity(El, Category, Type), El} || El <- Elements,
                                                        to_setting(El) =/= unset],
    case lists:reverse(lists:keysort(1, [R || R = {Rank, _} <- Ranked, Rank > 0])) of
        [{_, Best} | _] -> to_setting(Best);
        [] -> unset
    end.

%% 3: category and type match, 2: category matches, 1: fallback element, 0: other identity
-spec specificity(exml:element(), binary(), binary()) -> 0..3.
specificity(El, Category, Type) ->
    case {exml_query:attr(El, ~"identity-category"), exml_query:attr(El, ~"identity-type")} of
        {Category, Type} -> 3;
        {Category, undefined} -> 2;
        {undefined, undefined} -> 1;
        _ -> 0
    end.

-spec to_setting(exml:element()) -> setting().
to_setting(#xmlel{name = ~"always"}) -> always;
to_setting(#xmlel{name = ~"on-mention"}) -> on_mention;
to_setting(#xmlel{name = ~"never"}) -> never;
to_setting(_) -> unset.

-doc "Is the recipient mentioned in the message, or replied to?".
-spec is_mention(jid:jid(), exml:element()) -> boolean().
is_mention(Recipient, Packet) ->
    BareRecipient = jid:to_bare(jid:to_lower(Recipient)),
    MentionUris = [Uri || Ref <- exml_query:subelements_with_name_and_ns(Packet, ~"reference",
                                                                         ?NS_REFERENCE),
                          exml_query:attr(Ref, ~"type") =:= ~"mention",
                          Uri <- [exml_query:attr(Ref, ~"uri")], is_binary(Uri)],
    ReplyTos = [To || Reply <- exml_query:subelements_with_name_and_ns(Packet, ~"reply", ?NS_REPLY),
                      To <- [exml_query:attr(Reply, ~"to")], is_binary(To)],
    lists:any(fun(Uri) -> is_jid_of(xmpp_uri_jid(Uri), BareRecipient) end, MentionUris)
        orelse lists:any(fun(To) -> is_jid_of(jid:from_binary(To), BareRecipient) end, ReplyTos).

-spec xmpp_uri_jid(binary()) -> jid:jid() | error.
xmpp_uri_jid(<<"xmpp:", Rest/binary>>) ->
    [JID | _] = binary:split(Rest, ~"?"),
    jid:from_binary(uri_string:percent_decode(JID));
xmpp_uri_jid(_) ->
    error.

-spec is_jid_of(jid:jid() | error, jid:simple_jid()) -> boolean().
is_jid_of(#jid{} = JID, BareRecipient) ->
    jid:to_bare(jid:to_lower(JID)) =:= BareRecipient;
is_jid_of(error, _) ->
    false.
