import 'package:flutter/material.dart';
import '../../core/app_language.dart';
import '../../core/catalog.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';
import '../../data/market_feed.dart';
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
import 'recommendation_list.dart';

IconData marketFilterIcon(MarketFilter filter) =>
    switch ((filter.category, filter.kind)) {
      ('Commercial', ListingKind.sale) => Icons.storefront_outlined,
      ('Commercial', _) => Icons.business_center_outlined,
      ('Condo', ListingKind.sale) => Icons.apartment_outlined,
      ('Condo', _) => Icons.vpn_key_outlined,
      (_, ListingKind.sale) => Icons.cottage_outlined,
      _ => Icons.key_outlined,
    };

class MarketRecommendations extends StatefulWidget {
  const MarketRecommendations({
    super.key,
    required this.state,
    required this.config,
    required this.commercial,
    required this.onOpen,
    required this.onMap,
    this.onMapQuery,
  });
  final AppState state;
  final AppConfig config;
  final bool commercial;
  final void Function(Property, List<Property>) onOpen;
  final ValueChanged<List<Property>> onMap;
  final ValueChanged<Query>? onMapQuery;
  @override
  State<MarketRecommendations> createState() => _MarketRecommendationsState();
}

class _MarketRecommendationsState extends State<MarketRecommendations> {
  String selected = 'all';
  late List<RecommendationPager> pagers;
  bool loading = true;
  int revision = 0;
  final categoryScroll = ScrollController();
  @override
  void dispose() {
    categoryScroll.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    reload();
  }

  @override
  void didUpdateWidget(MarketRecommendations old) {
    super.didUpdateWidget(old);
    if (old.commercial != widget.commercial || old.config != widget.config) {
      if (old.commercial != widget.commercial) selected = 'all';
      reload();
    }
  }

  Future<void> reload() async {
    final request = ++revision;
    pagers = marketRecommendations(
      widget.commercial,
      selected,
      widget.config,
    ).map((d) => RecommendationPager(widget.state.repository, d)).toList();
    setState(() => loading = true);
    await Future.wait(pagers.map((p) => p.load()));
    if (mounted && revision == request) setState(() => loading = false);
  }

  void more(RecommendationDefinition definition) => Navigator.push(
    context,
    MaterialPageRoute<void>(
      builder: (_) => RecommendationListPage(
        state: widget.state,
        definition: definition,
        onMap: widget.onMap,
        onMapQuery: widget.onMapQuery,
      ),
    ),
  );
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        children: [
          const LText(
            '按分类浏览',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
          ),
          TextButton(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute<void>(
                builder: (_) => const MarketCardStylesPage(),
              ),
            ),
            child: const LText('卡片样式参考'),
          ),
        ],
      ),
      const SizedBox(height: 8),
      SingleChildScrollView(
        controller: categoryScroll,
        padding: const EdgeInsets.only(bottom: 7),
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(
                key: const Key('market-category-all'),
                label: const LText('全部'),
                avatar: const Icon(Icons.grid_view_outlined, size: 16),
                selected: selected == 'all',
                showCheckmark: false,
                onSelected: (_) {
                  selected = 'all';
                  reload();
                },
              ),
            ),
            for (final f
                in widget.commercial ? commercialFilters : residentialFilters)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  key: Key('market-category-${f.id}'),
                  label: LText(f.label),
                  avatar: Icon(marketFilterIcon(f), size: 16),
                  selected: selected == f.id,
                  showCheckmark: false,
                  onSelected: (_) {
                    selected = f.id;
                    reload();
                  },
                ),
              ),
          ],
        ),
      ),
      const SizedBox(height: 20),
      if (loading)
        const Padding(
          padding: EdgeInsets.all(28),
          child: Center(child: CircularProgressIndicator()),
        )
      else
        for (final pager in pagers)
          Padding(
            key: Key('recommendation-${pager.definition.id}'),
            padding: const EdgeInsets.only(bottom: 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: LText(
                        pager.definition.title,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    IconButton(
                      key: Key('recommendation-more-${pager.definition.id}'),
                      tooltip: tr(context, '查看全部'),
                      onPressed: () => more(pager.definition),
                      icon: const Icon(Icons.arrow_forward_rounded, size: 20),
                    ),
                  ],
                ),
                if (pager.definition.note.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: LText(
                      pager.definition.note,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                if (pager.definition.pending)
                  GlassPanel(
                    radius: 12,
                    padding: const EdgeInsets.all(18),
                    child: Row(
                      children: [
                        const Icon(Icons.school_outlined, size: 30),
                        const SizedBox(width: 16),
                        const Expanded(child: LText('学区推荐待接入 · 不生成排名或演示房源')),
                      ],
                    ),
                  )
                else if (pager.entries.isEmpty && pager.errors.isEmpty)
                  const StateMessage(title: '暂无推荐房源', detail: '稍后再来看看。')
                else if (pager.entries.isNotEmpty)
                  preview(pager),
                for (final error in pager.errors.entries)
                  StateMessage(
                    title: pager.definition.sources[error.key].label,
                    detail: error.value,
                    retry: reload,
                  ),
              ],
            ),
          ),
    ],
  );
  Widget preview(RecommendationPager pager) {
    final entries = pager.entries.take(4).toList();
    final items = pager.entries.map((e) => e.property).toList();
    if (pager.definition.layout == 'table') {
      return PropertyTable(
        properties: entries.map((e) => e.property).toList(),
        state: widget.state,
        onOpen: (p) => widget.onOpen(p, items),
      );
    }
    if (pager.definition.layout == 'carousel') {
      return PropertyCarousel(
        properties: entries.map((e) => e.property).toList(),
        state: widget.state,
        onOpen: (p) => widget.onOpen(p, items),
      );
    }
    if (pager.definition.layout == 'masonry') {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var col = 0; col < 2; col++)
            Expanded(
              child: Padding(
                padding: EdgeInsets.only(
                  left: col == 0 ? 0 : 6,
                  right: col == 0 ? 6 : 0,
                ),
                child: Column(
                  children: [
                    for (var i = col; i < entries.length; i += 2)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: SmallPropertyCard(
                          property: entries[i].property,
                          state: widget.state,
                          imageRatio: 1.3,
                          onOpen: () =>
                              widget.onOpen(entries[i].property, items),
                        ),
                      ),
                  ],
                ),
              ),
            ),
        ],
      );
    }
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < entries.length; i++)
            Padding(
              padding: EdgeInsets.only(right: i == entries.length - 1 ? 0 : 10),
              child: SizedBox(
                width: 230,
                child: SmallPropertyCard(
                  property: entries[i].property,
                  state: widget.state,
                  imageRatio: 1.35,
                  onOpen: () => widget.onOpen(entries[i].property, items),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
