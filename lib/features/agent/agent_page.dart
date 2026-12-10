import '../map/property_map.dart';
import '../market/recommendation_list.dart';
import '../../data/market_feed.dart';
import '../../data/guest_agent.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import 'guest_agent_message.dart';
import '../../data/agent_mortgage_fixture.dart';
import '../../data/agent_mortgage_transport.dart';
import '../generative_ui/protocol.dart';
import 'agent_fixture_message.dart';

import 'package:flutter/foundation.dart';

import '../generative_ui/demo_page.dart';
import '../../core/app_language.dart';

import 'package:flutter/material.dart';

import '../../core/catalog.dart';
import '../../data/app_state.dart';

import '../../widgets/property_cards/property_cards.dart';
import '../../ui.dart'
    hide
        PropertyCard,
        SmallPropertyCard,
        LargePropertyCard,
        PropertyTable,
        PropertyTableRow,
        PropertyPhoto,
        FavoriteButton,
        LockedListingSurface,
        PropertyCarousel;

class AgentPage extends StatefulWidget {
  const AgentPage({
    super.key,
    required this.state,
    required this.onOpen,
    required this.onMap,
    required this.navigation,
    this.keyboardVisible = false,
    this.onMapQuery,
  });
  final AppState state;
  final void Function(Property, List<Property>) onOpen;
  final ValueChanged<List<Property>> onMap;
  final ValueChanged<Query>? onMapQuery;
  final Widget navigation;
  final bool keyboardVisible;
  @override
  State<AgentPage> createState() => _AgentPageState();
}

class _AgentPageState extends State<AgentPage>
    with SingleTickerProviderStateMixin {
  late final reveal = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 320),
  );
  final input = TextEditingController(),
      historySearch = TextEditingController();
  final inputFocus = FocusNode(), historyFocus = FocusNode();
  final scroll = ScrollController();
  String id = DateTime.now().microsecondsSinceEpoch.toString();
  List<String> messages = [];
  List<GuestAgentMessage> guestMessages = [];
  final Map<String, GuestAgentReply<Property>> guestReplies = {};
  final restoredPreviews = <String, Future<List<Property>>>{};
  final guestClock = Stopwatch();
  GuestAgentMessage? pendingGuest;
  bool get guest =>
      widget.state.repository is ApiRepository &&
      !widget.state.mortgageFixtureEnabled;

  List<Map<String, dynamic>> fixtureSnapshots = [];
  List<int> fixtureTurns = [];
  UiProtocol? fixtureProtocol;
  List<Property> results = [];
  bool busy = false, allSuggestions = false, dragging = false;
  int generation = 0;
  String? error;
  @override
  void initState() {
    super.initState();
    if (widget.state.mortgageHttpEnabled) {
      id = AgentMortgageFixture.identity('conversation');
    }
    input.addListener(searchChanged);
    inputFocus.addListener(focusChanged);
    historySearch.addListener(searchChanged);
    final adapter = widget.state.mortgageFixture;
    if (adapter != null) {
      adapter.protocol.then((value) {
        if (mounted) setState(() => fixtureProtocol = value);
      });
    }
    if (widget.state.mortgageHttpEnabled) refreshHistory();
  }

  Future<void> refreshHistory() async {
    try {
      await widget.state.refreshRemoteHistory();
      if (mounted) setState(() {});
    } catch (e) {
      if (mounted) {
        setState(
          () => error = e is MortgageTransportError
              ? e.toString()
              : 'Remote conversation history unavailable.',
        );
      }
    }
  }

  void watchSnapshots(int request, int turn) {
    widget.state.mortgageFixture?.onSnapshot = (snapshot) {
      if (!mounted || request != generation) return;
      setState(() {
        id = snapshot['clientConversationId'] as String? ?? id;
        final index = fixtureSnapshots.indexWhere(
          (s) => s['message']['id'] == snapshot['message']['id'],
        );
        if (index < 0) {
          fixtureSnapshots.add(snapshot);
          fixtureTurns.add(turn);
        } else {
          fixtureSnapshots[index] = snapshot;
        }
      });
    };
  }

  void stopTransport() {
    final adapter = widget.state.mortgageFixture;
    adapter?.onSnapshot = null;
    adapter?.cancel();
  }

  @override
  void deactivate() {
    generation++;
    busy = false;
    stopTransport();
    super.deactivate();
  }

  void saveConfirmed() => widget.state.saveConversation(
    id,
    messages,
    fixtureSnapshots: fixtureSnapshots,
    fixtureTurns: fixtureTurns,
    guestMessages: guestMessages,
  );

  Future<void> recalculate(
    Map<String, dynamic> snapshot,
    Map<String, dynamic> parameters,
  ) async {
    final adapter = widget.state.mortgageFixture!;
    if (busy) throw StateError('Agent is busy');
    final request = ++generation;
    setState(() {
      busy = true;
      error = null;
    });
    watchSnapshots(request, fixtureTurns[fixtureSnapshots.indexOf(snapshot)]);
    adapter.restore(snapshot);
    try {
      final next = await adapter.recalculate(
        messageId: snapshot['message']['id'] as String,
        clientInteractionId: AgentMortgageFixture.identity('interaction'),
        expectedMessageVersion: snapshot['messageVersion'] as int,
        parameters: parameters,
      );
      if (!mounted || request != generation) return;
      setState(() {
        final index = fixtureSnapshots.indexWhere(
          (s) => s['message']['id'] == next['message']['id'],
        );
        if (index >= 0) fixtureSnapshots[index] = next;
      });
      saveConfirmed();
      if (adapter.remote && next['status'] != 'completed') {
        throw MortgageTransportError('run ${next['status']}');
      }
    } on FixtureConflict catch (conflict) {
      if (mounted && request == generation) {
        setState(() {
          final index = fixtureSnapshots.indexWhere(
            (s) => s['message']['id'] == snapshot['message']['id'],
          );
          if (index >= 0) fixtureSnapshots[index] = conflict.snapshot;
        });
        saveConfirmed();
      }
      rethrow;
    } catch (e) {
      if (mounted && request == generation) {
        setState(
          () => error = e is MortgageTransportError
              ? e.toString()
              : 'Mortgage confirmation unavailable.',
        );
      }
      rethrow;
    } finally {
      if (mounted && request == generation) setState(() => busy = false);
    }
  }

  void focusChanged() {
    if (mounted) setState(() {});
  }

  void searchChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    generation++;
    stopTransport();
    reveal.dispose();
    inputFocus.removeListener(focusChanged);
    historySearch.removeListener(searchChanged);
    input.dispose();
    historySearch.dispose();
    inputFocus.dispose();
    historyFocus.dispose();
    scroll.dispose();
    super.dispose();
  }

  void openHistory({bool search = false}) {
    if (widget.state.mortgageHttpEnabled) refreshHistory();
    inputFocus.unfocus();
    reveal.forward();
    if (search) historyFocus.requestFocus();
  }

  void closeHistory() {
    historyFocus.unfocus();
    reveal.reverse();
  }

  void newConversation() {
    stopTransport();
    setState(() {
      generation++;
      busy = false;
      id = widget.state.mortgageHttpEnabled
          ? AgentMortgageFixture.identity('conversation')
          : DateTime.now().microsecondsSinceEpoch.toString();
      messages = [];
      guestMessages = [];
      guestReplies.clear();
      restoredPreviews.clear();
      pendingGuest = null;
      fixtureSnapshots = [];
      fixtureTurns = [];
      results = [];
      error = null;
      input.clear();
    });
    closeHistory();
  }

  Future<void> send(String text) async {
    if (busy || text.trim().isEmpty) return;
    if (guest) {
      await sendGuest(text);
      return;
    }
    final request = ++generation;
    final turn = messages.length;
    setState(() {
      busy = true;
      error = null;
      messages.add(widget.state.mortgageHttpEnabled ? text : text.trim());
      input.clear();
      results = [];
    });
    saveConfirmed();
    inputFocus.unfocus();
    try {
      final adapter = widget.state.mortgageFixture;
      if (adapter != null) {
        watchSnapshots(request, turn);
        final next = await adapter.submit(
          id,
          adapter.remote ? text : text.trim(),
        );
        if (!mounted || request != generation) return;
        setState(() {
          final index = fixtureSnapshots.indexWhere(
            (s) => s['message']['id'] == next['message']['id'],
          );
          if (index < 0) {
            fixtureSnapshots.add(next);
            fixtureTurns.add(turn);
          } else {
            fixtureSnapshots[index] = next;
          }
          busy = false;
        });
        saveConfirmed();
        if (adapter.remote) {
          // Socket completions can arrive after the composer's send frame.
          // Reveal the confirmed reply only after its final layout is installed.
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && request == generation && scroll.hasClients) {
              scroll.jumpTo(scroll.position.maxScrollExtent);
            }
          });
        }
        return;
      }
      final list = await widget.state.repository.ask(text);
      if (mounted && request == generation) {
        setState(() {
          results = list;
          busy = false;
        });
      }
    } catch (e) {
      if (mounted && request == generation) {
        setState(() {
          error = e.toString();
          busy = false;
        });
      }
    }
    if (mounted) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && scroll.hasClients) {
          scroll.animateTo(
            scroll.position.maxScrollExtent,
            duration: const Duration(milliseconds: 240),
            curve: Curves.easeOutCubic,
          );
        }
      });
    }
  }

  Future<void> sendGuest(String text) async {
    guestClock
      ..reset()
      ..start();
    final question = pendingGuest?.content == text.trim()
        ? pendingGuest!
        : GuestAgentMessage.user(text);
    final request = ++generation;
    final conversation = id;
    setState(() {
      busy = true;
      error = null;
      pendingGuest = question;
      if (!guestMessages.any((m) => m.id == question.id)) {
        guestMessages.add(question);
        messages.add(question.content);
      }
      input.clear();
    });
    saveConfirmed();
    inputFocus.unfocus();
    revealGuestTurn(request);
    try {
      final reply = await (widget.state.repository as ApiRepository).guestTurn(
        conversationId: conversation,
        question: question,
        context: List.of(guestMessages),
      );
      if (!mounted || request != generation || id != conversation) return;
      setState(() {
        guestMessages.add(reply.message);
        guestReplies[reply.message.id] = reply;
        pendingGuest = null;
        busy = false;
      });
      saveConfirmed();
      revealGuestTurn(request);
    } catch (e) {
      if (!mounted || request != generation || id != conversation) return;
      setState(() {
        error = e.toString();
        busy = false;
      });
      revealGuestTurn(request);
    }
  }

  void revealGuestTurn(int request) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && request == generation && scroll.hasClients) {
        scroll.jumpTo(scroll.position.maxScrollExtent);
      }
    });
  }

  void openGuestMap(Query query) {
    if (widget.onMapQuery != null) {
      widget.onMapQuery!(query);
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          body: PropertyMap(
            properties: const [],
            query: query,
            config: const AppConfig(),
            state: widget.state,
            schools: false,
            onOpen: (p) => widget.onOpen(p, [p]),
            onSchoolProperties: (_) {},
          ),
        ),
      ),
    );
  }

  void viewAllGuestResults(Map<String, dynamic> selection) {
    final query = Query(selection: selection);
    final navigator = Navigator.of(context);
    final agentRoute = ModalRoute.of(context)!;
    void showMap(Query target) {
      if (!mounted) return;
      navigator.popUntil((route) => route == agentRoute);
      openGuestMap(target);
    }

    navigator.push(
      MaterialPageRoute<void>(
        builder: (_) => RecommendationListPage(
          state: widget.state,
          definition: RecommendationDefinition('agent', '搜索结果', 'table', [
            RecommendationSource('搜索结果', query: query),
          ]),
          emptyTitle: '暂无匹配房源',
          onMap: (_) => showMap(query),
          onMapQuery: showMap,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final sidebarWidth = (box.maxWidth * .84).clamp(248.0, 460.0);
      return AnimatedBuilder(
        animation: reveal,
        builder: (context, _) {
          final progress = Curves.easeOutCubic.transform(reveal.value);
          return PopScope(
            canPop: reveal.value == 0,
            onPopInvokedWithResult: (didPop, _) {
              if (!didPop) closeHistory();
            },
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onHorizontalDragDown: (d) {
                dragging = d.localPosition.dx < 30 || reveal.value > 0;
              },
              onHorizontalDragStart: (d) {
                if (dragging) {
                  inputFocus.unfocus();
                  reveal.stop();
                }
              },
              onHorizontalDragUpdate: (d) {
                if (dragging) {
                  reveal.value = (reveal.value + d.delta.dx / sidebarWidth)
                      .clamp(0, 1);
                }
              },
              onHorizontalDragEnd: (d) {
                if (!dragging) return;
                dragging = false;
                if (d.primaryVelocity! > 350 ||
                    (d.primaryVelocity! >= -350 && reveal.value > .4)) {
                  reveal.forward();
                } else {
                  reveal.reverse();
                }
              },
              child: Stack(
                children: [
                  Positioned(
                    left: 0,
                    top: 0,
                    bottom: 0,
                    width: sidebarWidth,
                    child: IgnorePointer(
                      ignoring: reveal.value == 0,
                      child: ExcludeSemantics(
                        excluding: reveal.value == 0,
                        child: history(),
                      ),
                    ),
                  ),
                  Transform.translate(
                    key: const Key('agent-foreground'),
                    offset: Offset(sidebarWidth * progress, 0),
                    child: ClipRRect(
                      key: const Key('agent-moving-surface'),
                      borderRadius: BorderRadius.circular(26 * progress),
                      child: Container(
                        decoration: BoxDecoration(
                          border: reveal.value > 0
                              ? Border.all(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .outlineVariant
                                      .withValues(alpha: .6),
                                )
                              : null,
                        ),
                        child: Atmosphere(
                          child: Stack(
                            children: [
                              ExcludeSemantics(
                                excluding: reveal.value > 0,
                                child: IgnorePointer(
                                  ignoring: reveal.value > 0,
                                  child: foreground(),
                                ),
                              ),
                              if (reveal.value > 0)
                                Positioned.fill(
                                  child: GestureDetector(
                                    key: const Key('close-agent-history'),
                                    behavior: HitTestBehavior.opaque,
                                    onTap: closeHistory,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      );
    },
  );
  Widget history() {
    final items = widget.state.conversations.where(
      (c) => c.messages.any(
        (m) =>
            m.toLowerCase().contains(historySearch.text.trim().toLowerCase()),
      ),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: LText(
                  'Youju',
                  style: TextStyle(
                    fontSize: 25,
                    fontWeight: FontWeight.w500,
                    letterSpacing: -.5,
                  ),
                ),
              ),
              IconButton(
                tooltip: tr(context, '关闭历史'),
                onPressed: closeHistory,
                icon: const Icon(Icons.chevron_left_rounded),
              ),
            ],
          ),
          const SizedBox(height: 26),
          LText(
            widget.state.mortgageHttpEnabled
                ? 'Authorized remote history'
                : '对话历史 · 保存在此设备',
            style: const TextStyle(fontSize: 12),
          ),
          if (widget.state.mortgageHttpEnabled && error != null) Text(error!),
          const SizedBox(height: 14),
          Expanded(
            child: ListView(
              children: [
                ...items.map(
                  (c) => ListTile(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 2,
                      vertical: 4,
                    ),
                    leading: const Icon(
                      Icons.chat_bubble_outline_rounded,
                      size: 19,
                    ),
                    title: LText(
                      c.messages.firstOrNull ?? '新对话',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 14),
                    ),
                    onTap: () async {
                      if (guest && c.id == id) {
                        closeHistory();
                        return;
                      }
                      stopTransport();
                      final request = ++generation;
                      setState(() {
                        busy = false;
                        error = null;
                      });
                      var selected = c;
                      if (widget.state.mortgageHttpEnabled) {
                        try {
                          selected = await widget.state.remoteConversation(
                            c.id,
                          );
                        } catch (e) {
                          if (mounted && request == generation) {
                            setState(
                              () => error = e is MortgageTransportError
                                  ? e.toString()
                                  : 'Remote conversation messages unavailable.',
                            );
                          }
                          return;
                        }
                        if (!mounted || request != generation) return;
                      }
                      setState(() {
                        generation++;
                        busy = false;
                        id = selected.id;
                        if (widget.state.mortgageHttpEnabled &&
                            selected.fixtureSnapshots.isNotEmpty) {
                          id =
                              selected
                                      .fixtureSnapshots
                                      .last['clientConversationId']
                                  as String? ??
                              id;
                        }
                        messages = List.of(selected.messages);
                        guestMessages = List.of(selected.guestMessages);
                        if (guest && guestMessages.isEmpty) {
                          guestMessages = messages
                              .map(GuestAgentMessage.user)
                              .toList();
                        }
                        guestReplies.clear();
                        restoredPreviews.clear();
                        pendingGuest = null;
                        fixtureSnapshots = selected.fixtureSnapshots
                            .map(fixtureCopy)
                            .toList();
                        fixtureTurns =
                            selected.fixtureTurns.length ==
                                fixtureSnapshots.length
                            ? List.of(selected.fixtureTurns)
                            : List.generate(fixtureSnapshots.length, (i) => i);
                        results = [];
                        error = null;
                      });
                      closeHistory();
                    },
                  ),
                ),
                if (items.isEmpty)
                  const Padding(
                    padding: EdgeInsets.only(top: 20),
                    child: LText('这里会留下你的找房对话', style: TextStyle(fontSize: 13)),
                  ),
                const SizedBox(height: 24),
                LText(
                  widget.state.mortgageHttpEnabled
                      ? 'Isolated review session'
                      : '登录与云同步尚未接入',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
          Row(
            children: [
              Expanded(
                child: GlassPanel(
                  radius: 26,
                  child: TextField(
                    controller: historySearch,
                    focusNode: historyFocus,
                    decoration: InputDecoration(
                      hintText: tr(context, '搜索历史'),
                      prefixIcon: Icon(Icons.search, size: 19),
                      filled: false,
                      border: InputBorder.none,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filledTonal(
                tooltip: tr(context, '新对话'),
                onPressed: newConversation,
                icon: const Icon(Icons.edit_outlined),
              ),
            ],
          ),
          const SizedBox(height: 12),
        ],
      ),
    );
  }

  Widget foreground() {
    // Scaffold has already removed viewInsets from its body MediaQuery.
    // The shell passes the original keyboard state, so it is consumed once.
    final keyboard = widget.keyboardVisible;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: Row(
            children: [
              GlassPanel(
                radius: 26,
                child: IconButton(
                  tooltip: tr(context, '对话历史'),
                  onPressed: () => openHistory(),
                  icon: const Icon(Icons.menu_rounded, size: 23),
                ),
              ),
              const Spacer(),
              GlassPanel(
                radius: 26,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: tr(context, '搜索历史'),
                      onPressed: () => openHistory(search: true),
                      icon: const Icon(Icons.search_rounded, size: 22),
                    ),
                    IconButton(
                      tooltip: tr(context, '新对话'),
                      onPressed: newConversation,
                      icon: const Icon(Icons.edit_outlined, size: 21),
                    ),
                    if (kDebugMode)
                      IconButton(
                        tooltip: 'Generative UI · DEVELOPMENT MOCK',
                        icon: const Icon(Icons.widgets_outlined),
                        onPressed: () {
                          generation++;
                          Navigator.push(
                            context,
                            MaterialPageRoute<void>(
                              builder: (_) => const GenerativeUiDemoPage(),
                            ),
                          );
                        },
                      ),
                    AppearanceMenu(
                      mode: widget.state.theme,
                      onChanged: widget.state.setTheme,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (widget.state.mock) const DevelopmentLabel(),
        if (widget.state.mortgageFixtureEnabled &&
            !widget.state.mortgageHttpEnabled)
          const Text(
            'LOCAL TEST \u00b7 synthetic mortgage-review-3 \u00b7 no real account',
          ),
        if (widget.state.mortgageHttpEnabled &&
            error != null &&
            messages.isEmpty)
          Text(error!),
        Expanded(
          child: messages.isEmpty
              ? LayoutBuilder(
                  builder: (context, box) => SingleChildScrollView(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(minHeight: box.maxHeight),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(24, 20, 24, 28),
                            child: LText(
                              '关于家的每一个问题。',
                              style: TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w500,
                                color: Theme.of(
                                  context,
                                ).colorScheme.onSurface.withValues(alpha: .68),
                              ),
                            ),
                          ),
                          suggestions(),
                          const SizedBox(height: 16),
                        ],
                      ),
                    ),
                  ),
                )
              : ListView(
                  controller: scroll,
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
                  children: [
                    if (guest)
                      for (final message in guestMessages)
                        GuestAgentBubble(
                          key: ValueKey(
                            'agent-guest-${message.role}:${message.id}',
                          ),
                          message: message,
                          reply: guestReplies[message.id],
                          restore: () => restoredPreviews.putIfAbsent(
                            message.id,
                            () => (widget.state.repository as ApiRepository)
                                .restoreAgentPreview(message),
                          ),
                          retryRestore: () => setState(
                            () => restoredPreviews.remove(message.id),
                          ),
                          state: widget.state,
                          onOpen: (p, list) {
                            generation++;
                            busy = false;
                            widget.onOpen(p, list);
                          },
                          onMap: (selection) {
                            generation++;
                            busy = false;
                            openGuestMap(Query(selection: selection));
                          },
                          onViewAll: viewAllGuestResults,
                        ),
                    for (
                      var turn = 0;
                      !guest && turn < messages.length;
                      turn++
                    ) ...[
                      Align(
                        alignment: Alignment.centerRight,
                        child: Padding(
                          padding: const EdgeInsets.only(left: 32, bottom: 20),
                          child: GlassPanel(
                            radius: 22,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 12,
                            ),
                            child: Text(messages[turn]),
                          ),
                        ),
                      ),
                      for (
                        var index = 0;
                        index < fixtureSnapshots.length;
                        index++
                      )
                        if (fixtureProtocol != null &&
                            fixtureTurns[index] == turn)
                          AgentFixtureMessage(
                            key: ValueKey<String>(
                              'agent-fixture-assistant:${fixtureSnapshots[index]['message']['id']}',
                            ),
                            snapshot: fixtureSnapshots[index],
                            protocol: fixtureProtocol!,
                            state: widget.state,
                            onSubmit: (parameters) => recalculate(
                              fixtureSnapshots[index],
                              parameters,
                            ),
                          ),
                    ],
                    if (widget.state.mock &&
                        !widget.state.mortgageFixtureEnabled)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 18),
                        child: LText(
                          '开发样例回复 · 未执行 AI 推理；以下为固定样例，不代表真实搜索结果。',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                    if (busy && !guest)
                      Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          children: [const CircularProgressIndicator()],
                        ),
                      ),
                    if (error != null)
                      StateMessage(
                        title: 'Agent 暂不可用',
                        detail: error!,
                        retry: busy
                            ? null
                            : () =>
                                  send(pendingGuest?.content ?? messages.last),
                      ),
                    if (results.isNotEmpty) ...[
                      PropertyTable(
                        properties: results.take(2).toList(),
                        state: widget.state,
                        onOpen: (p) => widget.onOpen(p, results),
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 10,
                        children: [
                          OutlinedButton(
                            onPressed: () => showAll(),
                            child: LText('查看全部 (${results.length})'),
                          ),
                          TextButton(
                            onPressed: () => widget.onMap(results),
                            child: const LText('查看地图'),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
        ),
        if (busy && guest) GuestAgentWait(clock: guestClock),
        SafeArea(
          top: false,
          bottom: !keyboard,
          minimum: EdgeInsets.fromLTRB(16, 0, 16, keyboard ? 8 : 12),
          child: GlassPanel(
            radius: 34,
            padding: const EdgeInsets.all(6),
            tint: Theme.of(context).brightness == Brightness.dark
                ? const Color(0xC51A1B20)
                : const Color(0xDDFBFBFB),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [composer(), if (!keyboard) widget.navigation],
            ),
          ),
        ),
      ],
    );
  }

  Widget suggestions() => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16),
    child: Column(
      children: [
        for (final item in [
          ('Toronto 百万以内', Icons.home_work_outlined),
          ('地铁附近两居室', Icons.train_outlined),
          ('适合家庭的三卧', Icons.cottage_outlined),
          if (allSuggestions) ('比较不同社区', Icons.explore_outlined),
          if (allSuggestions) ('查看租房选择', Icons.key_outlined),
        ])
          ListTile(
            dense: true,
            contentPadding: const EdgeInsets.symmetric(horizontal: 8),
            minVerticalPadding: 10,
            leading: Icon(
              item.$2,
              size: 21,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
            title: LText(
              item.$1,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w400),
            ),
            onTap: busy ? null : () => send(tr(context, item.$1)),
          ),
        ListTile(
          dense: true,
          contentPadding: const EdgeInsets.symmetric(horizontal: 8),
          leading: const Icon(Icons.grid_view_rounded, size: 21),
          title: LText(
            allSuggestions ? '收起找房灵感' : '查看全部找房灵感',
            style: const TextStyle(fontSize: 15),
          ),
          onTap: () => setState(() => allSuggestions = !allSuggestions),
        ),
      ],
    ),
  );
  Widget composer() => AnimatedSize(
    duration: const Duration(milliseconds: 220),
    curve: Curves.easeOutCubic,
    alignment: Alignment.bottomCenter,
    child: GlassPanel(
      key: const Key('agent-composer'),
      radius: 28,
      tint: Theme.of(context).brightness == Brightness.dark
          ? const Color(0xB52B2C32)
          : const Color(0xDDF1F2F2),
      padding: const EdgeInsets.fromLTRB(14, 10, 10, 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Semantics(
            container: true,
            child: TextField(
              key: const Key('agent-input'),
              enabled: !busy,
              controller: input,
              focusNode: inputFocus,
              minLines: inputFocus.hasFocus ? 2 : 1,
              maxLines: 4,
              textInputAction: TextInputAction.newline,
              keyboardType: TextInputType.multiline,
              style: const TextStyle(fontSize: 16, height: 1.5),
              decoration: InputDecoration(
                hintText: tr(context, '询问 Youju'),
                filled: false,
                contentPadding: EdgeInsets.fromLTRB(4, 5, 4, 8),
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
              ),
            ),
          ),
          Row(
            children: [
              IconButton(
                tooltip: tr(context, '添加附件'),
                onPressed: () => notice(context, '附件上传尚未接入'),
                icon: const Icon(Icons.add_rounded, size: 25),
              ),
              const Spacer(),
              LText('对话', style: Theme.of(context).textTheme.bodySmall),
              const SizedBox(width: 10),
              IconButton.filledTonal(
                tooltip: tr(context, '发送'),
                onPressed: busy || input.text.trim().isEmpty
                    ? null
                    : () => send(input.text),
                style: IconButton.styleFrom(
                  backgroundColor: Theme.of(
                    context,
                  ).colorScheme.onSurface.withValues(alpha: .13),
                ),
                icon: const Icon(Icons.arrow_upward_rounded, size: 22),
              ),
            ],
          ),
        ],
      ),
    ),
  );
  void showAll() => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => SizedBox(
      height: MediaQuery.sizeOf(context).height * .8,
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Padding(
            padding: EdgeInsets.only(bottom: 16),
            child: LText('全部推荐房源', style: TextStyle(fontSize: 20)),
          ),
          PropertyTable(
            properties: results,
            state: widget.state,
            onOpen: (p) {
              Navigator.pop(context);
              widget.onOpen(p, results);
            },
          ),
        ],
      ),
    ),
  );
}
