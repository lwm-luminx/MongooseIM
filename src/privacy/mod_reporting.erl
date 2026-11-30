%% @doc XEP-0377: Spam Reporting.
%%
%% A user can attach a `<report/>' to an item of a XEP-0191 block command.
%% `mod_blocking' blocks the JID as usual and runs the `user_reported' hook
%% for every reported item (so `mod_blocking' has to be enabled too); this module forwards each report as a message to
%% the configured `recipients' (for example a moderation service or a
%% component), so that the report reaches people who can act on it.
%%
%% Only what the reporter sent is forwarded: the reported JID, the reason,
%% the optional text and the stanza IDs of the reported messages. Message
%% contents stay in the archives, where moderators can look them up.
-module(mod_reporting).

-xep([{xep, 377}, {version, "0.3.1"}]).

-behaviour(gen_mod).
-behaviour(mongoose_module_metrics).

-export([start/2, stop/1, hooks/1, supported_features/0, config_spec/0]).
-export([disco_local_features/3, user_reported/3]).

-ignore_xref([user_reported/3]).

-include("mongoose.hrl").
-include("jlib.hrl").
-include("mongoose_config_spec.hrl").

-define(NS_REPORT_WRAPPER, <<"urn:xmpp:mongooseim:reporting:0">>).

-spec start(mongooseim:host_type(), gen_mod:module_opts()) -> ok.
start(_HostType, _Opts) ->
    ok.

-spec stop(mongooseim:host_type()) -> ok.
stop(_HostType) ->
    ok.

-spec supported_features() -> [atom()].
supported_features() ->
    [dynamic_domains].

-spec config_spec() -> mongoose_config_spec:config_section().
config_spec() ->
    #section{items = #{<<"recipients">> => #list{items = #option{type = binary,
                                                                 validate = jid},
                                                 validate = unique}},
             defaults = #{<<"recipients">> => []}}.

-spec hooks(mongooseim:host_type()) -> gen_hook:hook_list().
hooks(HostType) ->
    [{disco_local_features, HostType, fun ?MODULE:disco_local_features/3, #{}, 99},
     {user_reported, HostType, fun ?MODULE:user_reported/3, #{}, 50}].

-spec disco_local_features(mongoose_disco:feature_acc(), map(), map()) ->
    {ok, mongoose_disco:feature_acc()}.
disco_local_features(Acc = #{node := <<>>}, _, _) ->
    {ok, mongoose_disco:add_features([?NS_REPORTING], Acc)};
disco_local_features(Acc, _, _) ->
    {ok, Acc}.

-spec user_reported(ok, Params, gen_hook:extra()) -> {ok, ok} when
      Params :: #{reporter := jid:jid(), reported := jid:jid(), report := exml:element()}.
user_reported(Acc, #{reporter := Reporter, reported := Reported, report := Report},
              #{host_type := HostType}) ->
    Recipients = gen_mod:get_module_opt(HostType, ?MODULE, recipients),
    Server = jid:make_noprep(<<>>, Reporter#jid.lserver, <<>>),
    Message = report_message(Reporter, Reported, Report),
    [route_report(Server, Recipient, Message) || Recipient <- Recipients],
    {ok, Acc}.

-spec route_report(jid:jid(), binary(), exml:element()) -> mongoose_acc:t().
route_report(Server, RecipientBin, Message) ->
    Recipient = jid:from_binary(RecipientBin),
    Packet = jlib:replace_from_to(Server, Recipient, Message),
    mongoose_router:route(mongoose_acc:new(Server, Recipient, Packet, ?LOCATION)).

-spec report_message(jid:jid(), jid:jid(), exml:element()) -> exml:element().
report_message(Reporter, Reported, Report) ->
    #xmlel{name = <<"message">>,
           attrs = #{<<"type">> => <<"normal">>, <<"id">> => mongoose_bin:gen_from_crypto()},
           children = [#xmlel{name = <<"user-report">>,
                              attrs = #{<<"xmlns">> => ?NS_REPORT_WRAPPER,
                                        <<"reporter">> => jid:to_bare_binary(Reporter),
                                        <<"reported">> => jid:to_binary(Reported)},
                              children = [sanitize_report(Report)]},
                       #xmlel{name = <<"no-store">>, attrs = #{<<"xmlns">> => ?NS_HINTS}}]}.

%% Keep only the elements XEP-0377 defines, so that nothing else rides along
-spec sanitize_report(exml:element()) -> exml:element().
sanitize_report(#xmlel{attrs = Attrs} = Report) ->
    Reason = maps:get(<<"reason">>, Attrs, <<"urn:xmpp:reporting:spam">>),
    StanzaIds = [El || El = #xmlel{name = <<"stanza-id">>} <- Report#xmlel.children,
                       exml_query:attr(El, <<"xmlns">>) =:= ?NS_STANZAID],
    Texts = exml_query:subelements(Report, <<"text">>),
    #xmlel{name = <<"report">>,
           attrs = #{<<"xmlns">> => ?NS_REPORTING, <<"reason">> => Reason},
           children = StanzaIds ++ Texts}.
