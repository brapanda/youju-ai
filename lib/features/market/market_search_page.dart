import 'package:flutter/material.dart';
import '../../core/app_language.dart';
import '../../core/catalog.dart';
import '../../data/app_state.dart';
import '../../data/market_feed.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../../ui.dart';
import 'recommendation_list.dart';

class MarketSearchPage extends StatefulWidget {
  const MarketSearchPage({
    super.key,
    required this.state,
    required this.initial,
    required this.onMap,
    this.onMapQuery,
  });
  final AppState state;
  final Query initial;
  final ValueChanged<List<Property>> onMap;
  final ValueChanged<Query>? onMapQuery;
  @override
  State<MarketSearchPage> createState() => _MarketSearchPageState();
}

class _MarketSearchPageState extends State<MarketSearchPage> {
  late final input = TextEditingController(text: widget.initial.text);
  late Query query = widget.initial;
  String term = '';
  int revision = 0;
  void submit() {
    FocusScope.of(context).unfocus();
    setState(() {
      term = input.text.trim();
      query = query.copy(text: term);
      revision++;
    });
  }

  Future<void> filters() async {
    final repo = widget.state.repository;
    final next = await showModalBottomSheet<Query>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => FilterSheet(
        initial: query,
        repository: repo is ApiRepository ? repo : null,
      ),
    );
    if (next != null && mounted) {
      setState(() => query = next);
      submit();
    }
  }

  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: TextField(
        key: const Key('market-search-input'),
        controller: input,
        autofocus: true,
        textInputAction: TextInputAction.search,
        decoration: InputDecoration(
          hintText: tr(context, '搜索地址、社区'),
          border: InputBorder.none,
        ),
        onSubmitted: (_) => submit(),
      ),
      actions: [
        IconButton(
          tooltip: tr(context, '搜索'),
          onPressed: submit,
          icon: const Icon(Icons.search),
        ),
        IconButton(
          tooltip: tr(context, '筛选'),
          onPressed: filters,
          icon: const Icon(Icons.tune),
        ),
      ],
    ),
    body: term.isEmpty
        ? const Center(
            child: StateMessage(title: '搜索房源', detail: '输入关键词后搜索，结果会显示在这里。'),
          )
        : RecommendationListPage(
            key: ValueKey(revision),
            embedded: true,
            emptyTitle: '没有匹配的房源',
            state: widget.state,
            onMap: widget.onMap,
            onMapQuery: widget.onMapQuery,
            definition: RecommendationDefinition(
              'search',
              '搜索结果',
              'horizontal',
              [RecommendationSource('搜索结果', query: query)],
            ),
          ),
  );
}
