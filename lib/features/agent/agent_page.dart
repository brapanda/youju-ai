import 'package:flutter/material.dart';
import '../../core/catalog.dart';
import '../../data/app_state.dart';

import '../../ui.dart';

class AgentPage extends StatefulWidget {
  const AgentPage({
    super.key,
    required this.state,
    required this.onOpen,
    required this.onMap,
    required this.navigation,
    this.keyboardVisible = false,
  });
  final AppState state;
  final void Function(Property, List<Property>) onOpen;
  final ValueChanged<List<Property>> onMap;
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
  List<Property> results = [];
  bool busy = false, allSuggestions = false, dragging = false;
  int generation = 0;
  String? error;
  @override
  void initState() {
    super.initState();
    inputFocus.addListener(focusChanged);
    historySearch.addListener(searchChanged);
  }

  void focusChanged() {
    if (mounted) setState(() {});
  }

  void searchChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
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
    inputFocus.unfocus();
    reveal.forward();
    if (search) historyFocus.requestFocus();
  }

  void closeHistory() {
    historyFocus.unfocus();
    reveal.reverse();
  }

  void newConversation() {
    setState(() {
      generation++;
      busy = false;
      id = DateTime.now().microsecondsSinceEpoch.toString();
      messages = [];
      results = [];
      error = null;
      input.clear();
    });
    closeHistory();
  }

  Future<void> send(String text) async {
    if (busy || text.trim().isEmpty) return;
    final request = ++generation;
    setState(() {
      busy = true;
      error = null;
      messages.add(text.trim());
      input.clear();
      results = [];
    });
    widget.state.saveConversation(id, messages);
    inputFocus.unfocus();
    try {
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
                child: Text(
                  'Youju',
                  style: TextStyle(
                    fontSize: 25,
                    fontWeight: FontWeight.w500,
                    letterSpacing: -.5,
                  ),
                ),
              ),
              IconButton(
                tooltip: '关闭历史',
                onPressed: closeHistory,
                icon: const Icon(Icons.chevron_left_rounded),
              ),
            ],
          ),
          const SizedBox(height: 26),
          const Text('对话历史 · 保存在此设备', style: TextStyle(fontSize: 12)),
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
                    title: Text(
                      c.messages.firstOrNull ?? '新对话',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 14),
                    ),
                    onTap: () {
                      setState(() {
                        generation++;
                        busy = false;
                        id = c.id;
                        messages = List.of(c.messages);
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
                    child: Text('这里会留下你的找房对话', style: TextStyle(fontSize: 13)),
                  ),
                const SizedBox(height: 24),
                Text(
                  '登录与云同步尚未接入',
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
                    decoration: const InputDecoration(
                      hintText: '搜索历史',
                      prefixIcon: Icon(Icons.search, size: 19),
                      filled: false,
                      border: InputBorder.none,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filledTonal(
                tooltip: '新对话',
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
                  tooltip: '对话历史',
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
                      tooltip: '搜索历史',
                      onPressed: () => openHistory(search: true),
                      icon: const Icon(Icons.search_rounded, size: 22),
                    ),
                    IconButton(
                      tooltip: '新对话',
                      onPressed: newConversation,
                      icon: const Icon(Icons.edit_outlined, size: 21),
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
                            child: Text(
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
                    ...messages.map(
                      (m) => Align(
                        alignment: Alignment.centerRight,
                        child: Padding(
                          padding: const EdgeInsets.only(left: 32, bottom: 20),
                          child: GlassPanel(
                            radius: 22,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 12,
                            ),
                            child: Text(m),
                          ),
                        ),
                      ),
                    ),
                    if (widget.state.mock)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 18),
                        child: Text(
                          '开发样例回复 · 未执行 AI 推理；以下为固定样例，不代表真实搜索结果。',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                    if (busy)
                      const Padding(
                        padding: EdgeInsets.all(24),
                        child: Center(child: CircularProgressIndicator()),
                      ),
                    if (error != null)
                      StateMessage(title: 'Agent 暂不可用', detail: error!),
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
                            child: Text('查看全部 (${results.length})'),
                          ),
                          TextButton(
                            onPressed: () => widget.onMap(results),
                            child: const Text('查看地图'),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
        ),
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
            title: Text(
              item.$1,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w400),
            ),
            onTap: busy ? null : () => send(item.$1),
          ),
        ListTile(
          dense: true,
          contentPadding: const EdgeInsets.symmetric(horizontal: 8),
          leading: const Icon(Icons.grid_view_rounded, size: 21),
          title: Text(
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
          TextField(
            key: const Key('agent-input'),
            controller: input,
            focusNode: inputFocus,
            minLines: inputFocus.hasFocus ? 2 : 1,
            maxLines: 4,
            textInputAction: TextInputAction.newline,
            keyboardType: TextInputType.multiline,
            style: const TextStyle(fontSize: 16, height: 1.5),
            decoration: const InputDecoration(
              hintText: '询问 Youju',
              filled: false,
              contentPadding: EdgeInsets.fromLTRB(4, 5, 4, 8),
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
            ),
          ),
          Row(
            children: [
              IconButton(
                tooltip: '添加附件',
                onPressed: () => notice(context, '附件上传尚未接入'),
                icon: const Icon(Icons.add_rounded, size: 25),
              ),
              const Spacer(),
              Text('对话', style: Theme.of(context).textTheme.bodySmall),
              const SizedBox(width: 10),
              IconButton.filledTonal(
                tooltip: '发送',
                onPressed: busy ? null : () => send(input.text),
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
            child: Text('全部推荐房源', style: TextStyle(fontSize: 20)),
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
