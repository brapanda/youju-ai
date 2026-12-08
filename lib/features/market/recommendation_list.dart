import 'package:flutter/material.dart';
import '../../core/app_language.dart';
import '../../data/app_state.dart';
import '../../data/market_feed.dart';
import '../../data/models.dart';
import '../../core/catalog.dart';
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
import '../auth/login_page.dart';

class RecommendationListPage extends StatefulWidget {
  const RecommendationListPage({
    super.key,
    required this.state,
    required this.definition,
    required this.onMap,
    this.onMapQuery,
    this.embedded = false,
    this.emptyTitle = '暂无推荐房源',
  });
  final AppState state;
  final RecommendationDefinition definition;
  final ValueChanged<List<Property>> onMap;
  final ValueChanged<Query>? onMapQuery;
  final bool embedded;
  final String emptyTitle;
  @override
  State<RecommendationListPage> createState() => _RecommendationListPageState();
}

class _RecommendationListPageState extends State<RecommendationListPage> {
  late final pager = RecommendationPager(
    widget.state.repository,
    widget.definition,
  );
  bool loading = true;
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load({bool reset = false}) async {
    if (pager.busy) return;
    setState(() => loading = true);
    await pager.load(reset: reset);
    if (mounted) setState(() => loading = false);
  }

  void open(Property p) {
    if (p.locked) {
      Navigator.push(
        context,
        MaterialPageRoute<void>(builder: (_) => const LoginPage()),
      );
      return;
    }
    final items = pager.entries.map((e) => e.property).toList();
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => PropertyPage(
          properties: items,
          initial: items.indexWhere((e) => e.id == p.id),
          state: widget.state,
          onMapQuery: widget.onMapQuery,
          onMap: () {
            Navigator.pop(context);
            Navigator.pop(context);
            widget.onMap(items);
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Atmosphere(
    child: Scaffold(
      backgroundColor: Colors.transparent,
      appBar: widget.embedded
          ? null
          : AppBar(title: LText(widget.definition.title)),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: RefreshIndicator(
            onRefresh: () => load(reset: true),
            child: NotificationListener<ScrollNotification>(
              onNotification: (n) {
                if (n.metrics.axis == Axis.vertical &&
                    n.metrics.extentAfter < 240 &&
                    !loading &&
                    pager.hasMore &&
                    pager.errors.isEmpty) {
                  load();
                }
                return false;
              },
              child: ListView(
                key: const Key('recommendation-results'),
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
                children: [
                  if (widget.state.mock || widget.state.testBackend)
                    LText(
                      widget.state.dataLabel,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  if (widget.definition.note.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: LText(widget.definition.note),
                    ),
                  if (widget.definition.sources.length > 1)
                    const Padding(
                      padding: EdgeInsets.only(bottom: 16),
                      child: LText('分类交错展示，不代表跨类别的时间或价格排名'),
                    ),
                  if (widget.definition.pending)
                    StateMessage(
                      title: '推荐待接入',
                      detail: widget.definition.note,
                    ),
                  for (final entry in pager.entries)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 14),
                      child: widget.embedded
                          ? PropertyTableRow(
                              property: entry.property,
                              state: widget.state,
                              onOpen: () => open(entry.property),
                            )
                          : LargePropertyCard(
                              property: entry.property,
                              state: widget.state,
                              onOpen: () => open(entry.property),
                            ),
                    ),
                  if (loading)
                    const Padding(
                      padding: EdgeInsets.all(24),
                      child: Center(child: CircularProgressIndicator()),
                    ),
                  for (final error in pager.errors.entries)
                    StateMessage(
                      title: pager.definition.sources[error.key].label,
                      detail: error.value,
                      retry: () => load(),
                    ),
                  if (!loading &&
                      pager.entries.isEmpty &&
                      pager.errors.isEmpty &&
                      !widget.definition.pending)
                    StateMessage(
                      title: widget.emptyTitle,
                      detail: '请尝试其他关键词或调整筛选。',
                    ),
                  if (!loading && pager.hasMore && !widget.definition.pending)
                    OutlinedButton(
                      key: const Key('recommendation-load-more'),
                      onPressed: () => load(),
                      child: const LText('加载更多房源'),
                    ),
                  if (!loading && !pager.hasMore && pager.entries.isNotEmpty)
                    const Center(child: LText('已显示全部房源')),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class MarketCardStylesPage extends StatelessWidget {
  const MarketCardStylesPage({super.key});
  Widget photo() => Container(
    height: 104,
    decoration: BoxDecoration(
      color: const Color(0xFFDDE7E1),
      borderRadius: BorderRadius.circular(16),
    ),
    child: const Center(child: Icon(Icons.image_outlined, size: 34)),
  );
  Widget sample(BuildContext context) => GlassPanel(
    radius: 18,
    padding: const EdgeInsets.all(12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        photo(),
        const SizedBox(height: 10),
        const LText('价格 / 地址'),
        const LText('物业分类 · 基本信息'),
      ],
    ),
  );
  @override
  Widget build(BuildContext context) => Atmosphere(
    child: Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(title: const LText('卡片样式参考')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              const LText('以下仅为布局示意，不是房源数据'),
              const SizedBox(height: 24),
              const LText('大图横滑卡 · 适合最新上市'),
              const SizedBox(height: 12),
              sample(context),
              const SizedBox(height: 28),
              const LText('双列图片卡 · 适合学区专题'),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(child: sample(context)),
                  const SizedBox(width: 12),
                  Expanded(child: sample(context)),
                ],
              ),
              const SizedBox(height: 28),
              const LText('紧凑信息卡 · 适合最近成交'),
              const SizedBox(height: 12),
              GlassPanel(
                radius: 18,
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    SizedBox(width: 72, height: 72, child: photo()),
                    const SizedBox(width: 16),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [LText('价格 / 地址'), LText('物业分类 · 基本信息')],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
