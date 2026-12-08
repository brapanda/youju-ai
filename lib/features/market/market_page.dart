export '../../widgets/property_cards/property_cards.dart';
import '../../core/app_language.dart';
import 'package:flutter/material.dart';
import '../../core/catalog.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';
import '../../data/market_feed.dart';
import 'market_recommendations.dart';
import 'recommendation_list.dart';
import 'market_search_page.dart';
import '../../ui.dart';

class MarketPage extends StatefulWidget {
  const MarketPage({
    super.key,
    required this.state,
    required this.config,
    required this.properties,
    required this.query,
    required this.loading,
    required this.error,
    required this.locationLabel,
    required this.locating,
    required this.onLocate,
    required this.onQuery,
    required this.onFilter,
    required this.onOpen,
    required this.onMap,
    this.onMapQuery,
    required this.onRefresh,
    required this.onSaved,
    this.onLoadMore,
    this.loadingMore = false,
    this.paginationError,
  });
  final AppState state;
  final AppConfig config;
  final List<Property> properties;
  final Query query;
  final bool loading, locating;
  final String? error;
  final String locationLabel;
  final VoidCallback onLocate, onFilter, onSaved;
  final ValueChanged<Query> onQuery;
  final void Function(Property, List<Property>) onOpen;
  final ValueChanged<List<Property>> onMap;
  final ValueChanged<Query>? onMapQuery;
  final Future<void> Function() onRefresh;
  final Future<void> Function()? onLoadMore;
  final bool loadingMore;
  final String? paginationError;
  @override
  State<MarketPage> createState() => _MarketPageState();
}

class _MarketPageState extends State<MarketPage> {
  bool searching = false;
  bool searchByListingId = false;
  String? searchInput;
  int feedRevision = 0;
  double sectorDrag = 0;
  bool get commercial => widget.query.category == 'Commercial';

  void selectSector(bool value) {
    if (value == commercial) return;
    widget.onQuery(
      Query(
        kind: widget.query.kind,
        category: value ? 'Commercial' : 'Freehold',
        city: widget.query.city,
        latitude: widget.query.latitude,
        longitude: widget.query.longitude,
        radiusKm: widget.query.radiusKm,
      ),
    );
  }

  Future<void> refresh() async {
    await widget.onRefresh();
    if (mounted) setState(() => feedRevision++);
  }

  Widget sectorTitle(bool value, String label) {
    final selected = commercial == value;
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        key: Key(
          value ? 'market-sector-commercial' : 'market-sector-residential',
        ),
        borderRadius: BorderRadius.circular(8),
        onTap: () => selectSector(value),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: AnimatedDefaultTextStyle(
            key: Key('market-sector-style-$value'),
            duration: const Duration(milliseconds: 260),
            curve: Curves.easeOutCubic,
            style: Theme.of(context).textTheme.headlineMedium!.copyWith(
              fontSize: selected ? 29 : 18,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
              letterSpacing: -.5,
              color: selected
                  ? Theme.of(context).colorScheme.onSurface
                  : Theme.of(
                      context,
                    ).colorScheme.onSurfaceVariant.withValues(alpha: .65),
            ),
            child: LText(label, maxLines: 1),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => RefreshIndicator(
    onRefresh: refresh,
    child: GestureDetector(
      key: const Key('market-sector-swipe'),
      behavior: HitTestBehavior.translucent,
      onHorizontalDragStart: (_) => sectorDrag = 0,
      onHorizontalDragUpdate: (details) => sectorDrag += details.delta.dx,
      onHorizontalDragEnd: (details) {
        if (sectorDrag.abs() >= 50 ||
            details.velocity.pixelsPerSecond.dx.abs() >= 300) {
          selectSector(sectorDrag < 0);
        }
      },
      child: ListView(
        key: const PageStorageKey('market-scroll'),
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 128),
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final compact = constraints.maxWidth < 480;
              final titles = Row(
                key: const Key('market-sector-tabs'),
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                mainAxisSize: MainAxisSize.min,
                children: [
                  sectorTitle(false, '住宅'),
                  const SizedBox(width: 22),
                  sectorTitle(true, '商业'),
                ],
              );
              final actions = GlassPanel(
                radius: 26,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: tr(context, '搜索市场'),
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                          builder: (_) => MarketSearchPage(
                            state: widget.state,
                            initial: widget.query,
                            onMap: widget.onMap,
                            onMapQuery: widget.onMapQuery,
                          ),
                        ),
                      ),
                      icon: const Icon(Icons.search_rounded, size: 23),
                    ),
                    IconButton(
                      tooltip: tr(context, '查看收藏'),
                      onPressed: widget.onSaved,
                      icon: const Icon(Icons.bookmark_border_rounded, size: 22),
                    ),
                    AppearanceMenu(
                      mode: widget.state.theme,
                      onChanged: widget.state.setTheme,
                    ),
                    const LanguageMenu(),
                  ],
                ),
              );
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: titles,
                          ),
                        ),
                      ),
                      if (!compact) actions,
                    ],
                  ),
                  const SizedBox(height: 2),
                  LText(
                    '发现好房，也发现新的生活。',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  if (compact)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: actions,
                      ),
                    ),
                ],
              );
            },
          ),
          if (widget.state.mock || widget.state.testBackend)
            Padding(
              padding: EdgeInsets.only(top: 8),
              child: LText(
                widget.state.dataLabel,
                style: TextStyle(fontSize: 10),
              ),
            ),
          const SizedBox(height: 24),
          if (widget.error != null)
            StateMessage(
              title: '暂时无法加载市场',
              detail: widget.error!,
              retry: refresh,
            ),
          MarketRecommendations(
            key: ValueKey(feedRevision),
            state: widget.state,
            config: widget.config,
            commercial: commercial,
            onOpen: widget.onOpen,
            onMap: widget.onMap,
            onMapQuery: widget.onMapQuery,
          ),
          const SizedBox(height: 4),
          Row(
            key: const Key('nearby-heading-edge'),
            children: [
              const Expanded(
                child: LText(
                  '附近房源',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
                ),
              ),
              IconButton(
                key: const Key('open-filters'),
                onPressed: widget.onFilter,
                tooltip: tr(context, '筛选房源'),
                icon: const Icon(Icons.tune_rounded, size: 21),
              ),
            ],
          ),
          Row(
            children: [
              Expanded(
                child: LText(
                  widget.locationLabel,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
              TextButton.icon(
                onPressed: widget.locating ? null : widget.onLocate,
                icon: const Icon(Icons.near_me_outlined, size: 15),
                label: LText(
                  widget.locating ? '定位中' : '附近 5km',
                  style: const TextStyle(fontSize: 12),
                ),
              ),
            ],
          ),
          SingleChildScrollView(
            key: const Key('nearby-tabs-edge'),
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final f
                    in commercial ? commercialFilters : residentialFilters)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      key: Key('nearby-category-${f.id}'),
                      label: LText(f.label),
                      avatar: Icon(marketFilterIcon(f), size: 16),
                      selected:
                          widget.query.category == f.category &&
                          widget.query.kind == f.kind,
                      showCheckmark: false,
                      onSelected: (_) => widget.onQuery(
                        Query(
                          category: f.category,
                          kind: f.kind,
                          latitude: widget.query.latitude,
                          longitude: widget.query.longitude,
                          radiusKm: widget.query.radiusKm,
                          city: widget.query.city,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (widget.loading)
            const LinearProgressIndicator()
          else if (widget.error != null)
            StateMessage(
              title: '附近房源暂不可用',
              detail: widget.error!,
              retry: refresh,
            )
          else if (widget.properties.isEmpty)
            const StateMessage(title: '暂无匹配房源', detail: '调整筛选或尝试其他区域。')
          else
            PropertyTable(
              key: const Key('nearby-list-edge'),
              properties: widget.properties.take(4).toList(),
              state: widget.state,
              onOpen: (p) => widget.onOpen(p, widget.properties),
            ),
          if (!widget.loading &&
              (widget.properties.length > 4 || widget.onLoadMore != null))
            TextButton(
              key: const Key('nearby-more'),
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => RecommendationListPage(
                    state: widget.state,
                    onMap: widget.onMap,
                    onMapQuery: widget.onMapQuery,
                    definition: RecommendationDefinition(
                      'nearby',
                      '附近房源',
                      'horizontal',
                      [RecommendationSource('附近房源', query: widget.query)],
                    ),
                  ),
                ),
              ),
              child: const LText('查看全部'),
            ),
        ],
      ),
    ),
  );
}
