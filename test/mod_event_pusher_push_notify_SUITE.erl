-module(mod_event_pusher_push_notify_SUITE).
-compile([export_all, nowarn_export_all]).

-include_lib("eunit/include/eunit.hrl").
-include_lib("exml/include/exml.hrl").

all() ->
    [no_notify_element_is_unset,
     fallback_element_is_used,
     phone_identity_is_preferred,
     client_category_beats_fallback,
     other_identities_are_ignored,
     unknown_elements_are_ignored,
     mention_reference_to_recipient,
     mention_reference_to_someone_else,
     reference_of_other_type_is_no_mention,
     reply_to_recipient,
     no_mention].

init_per_suite(Config) ->
    {ok, _} = application:ensure_all_started(jid),
    Config.

end_per_suite(Config) ->
    Config.

%% XEP-0492 settings

no_notify_element_is_unset(_) ->
    ?assertEqual(unset, setting(conference([]))),
    ?assertEqual(unset, setting(#xmlel{name = ~"conference"})).

fallback_element_is_used(_) ->
    ?assertEqual(never, setting(conference([el(~"never", #{})]))),
    ?assertEqual(always, setting(conference([el(~"always", #{})]))),
    ?assertEqual(on_mention, setting(conference([el(~"on-mention", #{})]))).

phone_identity_is_preferred(_) ->
    %% The example from the XEP: phones notify on mention
    Settings = [el(~"never", #{~"identity-category" => ~"client", ~"identity-type" => ~"pc"}),
                el(~"on-mention", #{~"identity-category" => ~"client",
                                    ~"identity-type" => ~"phone"}),
                el(~"on-mention", #{~"identity-category" => ~"gateway"}),
                el(~"always", #{})],
    ?assertEqual(on_mention, setting(conference(Settings))).

client_category_beats_fallback(_) ->
    Settings = [el(~"always", #{}),
                el(~"never", #{~"identity-category" => ~"client"})],
    ?assertEqual(never, setting(conference(Settings))).

other_identities_are_ignored(_) ->
    Settings = [el(~"never", #{~"identity-category" => ~"client", ~"identity-type" => ~"pc"})],
    ?assertEqual(unset, setting(conference(Settings))).

unknown_elements_are_ignored(_) ->
    Settings = [el(~"sometimes", #{}), el(~"on-mention", #{})],
    ?assertEqual(on_mention, setting(conference(Settings))).

%% Mentions

mention_reference_to_recipient(_) ->
    Msg = message([reference(~"mention", ~"xmpp:Alice@localhost")]),
    ?assert(is_mention(~"alice@localhost/phone", Msg)).

mention_reference_to_someone_else(_) ->
    Msg = message([reference(~"mention", ~"xmpp:bob@localhost")]),
    ?assertNot(is_mention(~"alice@localhost/phone", Msg)).

reference_of_other_type_is_no_mention(_) ->
    Msg = message([reference(~"data", ~"xmpp:alice@localhost")]),
    ?assertNot(is_mention(~"alice@localhost/phone", Msg)).

reply_to_recipient(_) ->
    Reply = #xmlel{name = ~"reply", attrs = #{~"xmlns" => ~"urn:xmpp:reply:0",
                                               ~"to" => ~"alice@localhost/laptop",
                                               ~"id" => ~"msg-1"}},
    ?assert(is_mention(~"alice@localhost/phone", message([Reply]))).

no_mention(_) ->
    ?assertNot(is_mention(~"alice@localhost/phone", message([]))).

%% Helpers

setting(Payload) ->
    mod_event_pusher_push_notify:bookmark_setting(Payload).

is_mention(Recipient, Msg) ->
    mod_event_pusher_push_notify:is_mention(jid:from_binary(Recipient), Msg).

conference(Settings) ->
    Notify = #xmlel{name = ~"notify", attrs = #{~"xmlns" => ~"urn:xmpp:notification-settings:1"},
                    children = Settings},
    #xmlel{name = ~"conference", attrs = #{~"xmlns" => ~"urn:xmpp:bookmarks:1"},
           children = [#xmlel{name = ~"extensions", children = [Notify]}]}.

el(Name, Attrs) ->
    #xmlel{name = Name, attrs = Attrs}.

reference(Type, Uri) ->
    #xmlel{name = ~"reference", attrs = #{~"xmlns" => ~"urn:xmpp:reference:0",
                                           ~"type" => Type, ~"uri" => Uri}}.

message(Children) ->
    #xmlel{name = ~"message", attrs = #{~"type" => ~"chat"},
           children = [#xmlel{name = ~"body", children = [#xmlcdata{content = ~"hi"}]} | Children]}.
