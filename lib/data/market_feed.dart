import '../core/catalog.dart';
import 'models.dart';
import 'repository.dart';

class MarketFilter {
  const MarketFilter(this.id, this.label, this.category, this.kind);
  final String id, label, category;
  final ListingKind kind;
  Query query({String status = 'Active'}) =>
      Query(category: category, kind: kind, status: status);
}

const residentialFilters = [
  MarketFilter('house-sale', '住宅', 'Freehold', ListingKind.sale),
  MarketFilter('condo-sale', '公寓', 'Condo', ListingKind.sale),
  MarketFilter('house-rent', '住宅出租', 'Freehold', ListingKind.rent),
  MarketFilter('condo-rent', '公寓出租', 'Condo', ListingKind.rent),
];
const commercialFilters = [
  MarketFilter('commercial-sale', '商业出售', 'Commercial', ListingKind.sale),
  MarketFilter('commercial-rent', '商业出租', 'Commercial', ListingKind.rent),
];

class RecommendationSource {
  const RecommendationSource(
    this.label, {
    this.query,
    this.moduleId,
    this.scope,
  });
  final String label;
  final Query? query;
  final String? moduleId;
  final List<MarketFilter>? scope;
  bool accepts(Property p) {
    if (scope != null) {
      return !p.locked &&
          scope!.any((f) => f.category == p.category && f.kind == p.kind);
    }
    final q = query;
    // An opaque server selection has already been applied, including rent,
    // sold and exact IDs. The local Query defaults are not extra filters.
    if (q == null || q.selection != null || q.ids != null || p.locked) {
      return true;
    }
    return (q.category == null || q.category == p.category) &&
        q.kind == p.kind &&
        q.status == p.status;
  }
}

class RecommendationDefinition {
  const RecommendationDefinition(
    this.id,
    this.title,
    this.layout,
    this.sources, {
    this.note = '',
    this.pending = false,
  });
  final String id, title, layout, note;
  final bool pending;
  final List<RecommendationSource> sources;
}

List<RecommendationDefinition> marketRecommendations(
  bool commercial,
  String selected,
  AppConfig config,
) {
  final filters = (commercial ? commercialFilters : residentialFilters)
      .where((f) => selected == 'all' || f.id == selected)
      .toList();
  if (config.modules.isNotEmpty) {
    return config.modules
        .where((m) => m.visible && m.type == 'properties')
        .map(
          (m) => RecommendationDefinition(m.id ?? m.title, m.title, m.layout, [
            RecommendationSource(
              m.title,
              moduleId: m.id,
              query: m.query,
              scope: filters,
            ),
          ], note: m.subtitle),
        )
        .toList();
  }
  final sale = filters.where((f) => f.kind == ListingKind.sale);
  return [
    RecommendationDefinition('active', '上市推荐', 'horizontal', [
      for (final f in filters) RecommendationSource(f.label, query: f.query()),
    ], note: '当前按价格升序；最新上市排序待后端接入'),
    if (!commercial)
      const RecommendationDefinition(
        'schools',
        '学区房源',
        'masonry',
        [],
        pending: true,
        note: '学校排名、学区边界与推荐规则待后端确认',
      ),
    if (sale.isNotEmpty)
      RecommendationDefinition('sold', '已售推荐', 'table', [
        for (final f in sale)
          RecommendationSource(f.label, query: f.query(status: 'Sold')),
      ], note: '当前按价格升序；最近成交排序待后端接入'),
  ];
}

class FeedEntry {
  const FeedEntry(this.property, this.label);
  final Property property;
  final String label;
}

// Each source keeps its own cursor. Interleaving is explicit, not a fabricated
// global price/date ranking. Failures retain rows from all successful sources.
class RecommendationPager {
  RecommendationPager(this.repository, this.definition);
  final YoujuRepository repository;
  final RecommendationDefinition definition;
  final List<FeedEntry> entries = [];
  final Map<int, String> errors = {};
  final Map<int, String?> _cursors = {};
  final Map<int, Set<String>> _seen = {};
  final Set<int> _finished = {};
  bool busy = false;
  bool get hasMore => _finished.length < definition.sources.length;

  Future<void> load({bool reset = false}) async {
    if (busy || definition.pending) return;
    busy = true;
    if (reset) {
      entries.clear();
      errors.clear();
      _cursors.clear();
      _seen.clear();
      _finished.clear();
    }
    try {
      final batches = await Future.wait(
        List.generate(definition.sources.length, (i) async {
          if (_finished.contains(i)) return <FeedEntry>[];
          final source = definition.sources[i];
          try {
            final repo = repository;
            final cursor = _cursors[i];
            final batch = repo is ApiRepository
                ? source.moduleId != null
                      ? await repo.modulePage(source.moduleId!, cursor: cursor)
                      : await repo.searchPage(
                          source.query ?? const Query(),
                          cursor: cursor,
                        )
                : ListingBatch(
                    await repo.properties(source.query ?? const Query()),
                    null,
                    false,
                  );
            if (batch.hasMore &&
                (batch.nextCursor == null ||
                    !(_seen[i] ??= {}).add(batch.nextCursor!))) {
              throw const ApiFailure(
                0,
                'INVALID_PAGINATION',
                '服务器重复返回分页游标，已保留已加载房源，请稍后重试。',
              );
            }
            _cursors[i] = batch.nextCursor;
            if (!batch.hasMore) _finished.add(i);
            errors.remove(i);
            return batch.items
                .where(source.accepts)
                .map((p) => FeedEntry(p, source.label))
                .toList();
          } catch (e) {
            errors[i] = e.toString();
            return <FeedEntry>[];
          }
        }),
      );
      final ids = entries.map((e) => e.property.id).toSet();
      var index = 0;
      while (batches.any((b) => b.length > index)) {
        for (final batch in batches) {
          if (batch.length > index && ids.add(batch[index].property.id)) {
            entries.add(batch[index]);
          }
        }
        index++;
      }
    } finally {
      busy = false;
    }
  }
}
