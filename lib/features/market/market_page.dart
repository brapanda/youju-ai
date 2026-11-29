import 'package:flutter/material.dart';
import '../../core/catalog.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';
import '../../ui.dart';

class MarketCollection {
  const MarketCollection(this.module, this.properties);
  final MarketModule module;
  final List<Property> properties;
}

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
    required this.onRefresh,
    required this.onSaved,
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
  final Future<void> Function() onRefresh;
  @override
  State<MarketPage> createState() => _MarketPageState();
}

class _MarketPageState extends State<MarketPage> {
  late Future<List<MarketCollection>> collections;
  String category = 'all';
  bool searching = false;
  @override
  void initState() {
    super.initState();
    collections = load();
  }

  Future<List<MarketCollection>> load() async {
    // Domain queries supplied by the repository, not inferred HTTP payloads.
    final modules =
        widget.config.modules
            .where((m) => m.visible && m.type == 'properties')
            .toList()
          ..sort((a, b) => a.order.compareTo(b.order));
    return Future.wait(
      modules.map(
        (m) async => MarketCollection(
          m,
          await widget.state.repository.properties(m.query ?? const Query()),
        ),
      ),
    );
  }

  @override
  void didUpdateWidget(covariant MarketPage old) {
    super.didUpdateWidget(old);
    if (old.config != widget.config) collections = load();
  }

  Future<void> refresh() async {
    await widget.onRefresh();
    if (!mounted) return;
    setState(() => collections = load());
    await collections;
  }

  @override
  Widget build(BuildContext context) => RefreshIndicator(
    onRefresh: refresh,
    child: ListView(
      key: const PageStorageKey('market-scroll'),
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 128),
      children: [
        Row(
          children: [
            const Expanded(
              child: Text(
                '市场',
                style: TextStyle(
                  fontSize: 25,
                  fontWeight: FontWeight.w600,
                  letterSpacing: -.5,
                ),
              ),
            ),
            GlassPanel(
              radius: 26,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: '搜索市场',
                    onPressed: () => setState(() => searching = !searching),
                    icon: const Icon(Icons.search_rounded, size: 23),
                  ),
                  IconButton(
                    tooltip: '查看收藏',
                    onPressed: widget.onSaved,
                    icon: const Icon(Icons.bookmark_border_rounded, size: 22),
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
        const SizedBox(height: 4),
        Text('发现好房，也发现新的生活。', style: Theme.of(context).textTheme.bodySmall),
        if (widget.state.mock)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text(
              'DEVELOPMENT MOCK · 合成样例，非真实房源',
              style: TextStyle(fontSize: 10),
            ),
          ),
        AnimatedSize(
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOutCubic,
          child: searching
              ? Padding(
                  padding: const EdgeInsets.only(top: 16),
                  child: TextFormField(
                    initialValue: widget.query.text,
                    autofocus: true,
                    decoration: InputDecoration(
                      hintText: '搜索地址、社区',
                      prefixIcon: const Icon(Icons.search),
                      suffixIcon: IconButton(
                        tooltip: '筛选',
                        onPressed: widget.onFilter,
                        icon: const Icon(Icons.tune),
                      ),
                    ),
                    onFieldSubmitted: (v) =>
                        widget.onQuery(widget.query.copy(text: v)),
                  ),
                )
              : const SizedBox.shrink(),
        ),
        const SizedBox(height: 24),
        if (widget.loading && widget.config.modules.isEmpty)
          const Padding(
            padding: EdgeInsets.all(40),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (widget.error != null && widget.config.modules.isEmpty)
          StateMessage(title: '暂时无法加载市场', detail: widget.error!, retry: refresh)
        else
          FutureBuilder<List<MarketCollection>>(
            future: collections,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return StateMessage(
                  title: '推荐暂时无法加载',
                  detail: '${snapshot.error}',
                  retry: () => setState(() => collections = load()),
                );
              }
              if (!snapshot.hasData) {
                return const Padding(
                  padding: EdgeInsets.all(40),
                  child: Center(child: CircularProgressIndicator()),
                );
              }
              final all = snapshot.data!;
              final featured = all.where((c) => c.module.layout == 'carousel');
              final remaining = all.where(
                (c) =>
                    c.module.layout != 'carousel' &&
                    (category == 'all' || c.module.category == category),
              );
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ...featured.map(
                    (c) => Column(
                      children: [
                        section(
                          c.module.title,
                          c.module.subtitle,
                          () => widget.onMap(c.properties),
                        ),
                        if (c.properties.isEmpty)
                          const StateMessage(title: '暂无精选房源', detail: '稍后再来看看。')
                        else
                          PropertyCarousel(
                            properties: c.properties,
                            state: widget.state,
                            onOpen: (p) => widget.onOpen(p, c.properties),
                          ),
                        const SizedBox(height: 24),
                      ],
                    ),
                  ),
                  const Text(
                    '按分类浏览',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 12),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final item in [
                          ('all', '热门', Icons.local_fire_department_outlined),
                          ('condo', '城市公寓', Icons.apartment_outlined),
                          ('family', '家庭住宅', Icons.cottage_outlined),
                          ('rent', '品质出租', Icons.key_outlined),
                        ])
                          Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: ChoiceChip(
                              key: Key('market-category-${item.$1}'),
                              label: Text(item.$2),
                              avatar: Icon(item.$3, size: 17),
                              selected: category == item.$1,
                              showCheckmark: false,
                              onSelected: (_) =>
                                  setState(() => category = item.$1),
                              labelStyle: TextStyle(
                                fontSize: 12,
                                color: category == item.$1
                                    ? Theme.of(context).colorScheme.primary
                                    : null,
                              ),
                              side: BorderSide(
                                color: Theme.of(context)
                                    .colorScheme
                                    .outlineVariant
                                    .withValues(alpha: .6),
                              ),
                              backgroundColor: Theme.of(
                                context,
                              ).colorScheme.surface.withValues(alpha: .35),
                              selectedColor: Theme.of(
                                context,
                              ).colorScheme.primary.withValues(alpha: .13),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 6,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  if (remaining.isEmpty)
                    const StateMessage(title: '这个分类暂无推荐', detail: '试试其他分类。'),
                  ...remaining.map(
                    (c) => Padding(
                      padding: const EdgeInsets.only(bottom: 24),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          section(
                            c.module.title,
                            c.module.subtitle,
                            () => widget.onMap(c.properties),
                          ),
                          if (c.properties.isEmpty)
                            const StateMessage(
                              title: '暂无推荐房源',
                              detail: '稍后再来看看。',
                            )
                          else
                            switch (c.module.layout) {
                              'table' => PropertyTable(
                                properties: c.properties,
                                state: widget.state,
                                onOpen: (p) => widget.onOpen(p, c.properties),
                              ),
                              'masonry' => Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  for (var column = 0; column < 2; column++)
                                    Expanded(
                                      child: Padding(
                                        padding: EdgeInsets.only(
                                          left: column == 0 ? 0 : 6,
                                          right: column == 0 ? 6 : 0,
                                        ),
                                        child: Column(
                                          children: [
                                            for (
                                              var i = column;
                                              i < c.properties.length;
                                              i += 2
                                            )
                                              Padding(
                                                padding: const EdgeInsets.only(
                                                  bottom: 12,
                                                ),
                                                child: SmallPropertyCard(
                                                  property: c.properties[i],
                                                  state: widget.state,
                                                  imageRatio: i.isEven
                                                      ? 1.28
                                                      : .98,
                                                  onOpen: () => widget.onOpen(
                                                    c.properties[i],
                                                    c.properties,
                                                  ),
                                                ),
                                              ),
                                          ],
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                              _ => SizedBox(
                                height: 238,
                                child: ListView.separated(
                                  scrollDirection: Axis.horizontal,
                                  itemCount: c.properties.length,
                                  separatorBuilder: (_, _) =>
                                      const SizedBox(width: 12),
                                  itemBuilder: (_, i) => SizedBox(
                                    width: 210,
                                    child: SmallPropertyCard(
                                      property: c.properties[i],
                                      state: widget.state,
                                      onOpen: () => widget.onOpen(
                                        c.properties[i],
                                        c.properties,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            },
                        ],
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        const SizedBox(height: 4),
        Row(
          children: [
            const Expanded(
              child: Text(
                '附近房源',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
              ),
            ),
            IconButton(
              key: const Key('open-filters'),
              onPressed: widget.onFilter,
              tooltip: '筛选房源',
              icon: const Icon(Icons.tune_rounded, size: 21),
            ),
          ],
        ),
        Row(
          children: [
            Expanded(
              child: Text(
                widget.locationLabel,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
            TextButton.icon(
              onPressed: widget.locating ? null : widget.onLocate,
              icon: const Icon(Icons.near_me_outlined, size: 15),
              label: Text(
                widget.locating ? '定位中' : '附近 5km',
                style: const TextStyle(fontSize: 12),
              ),
            ),
          ],
        ),
        Row(
          children: [
            for (final kind in ListingKind.values)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: Text(kind == ListingKind.sale ? '出售' : '出租'),
                  selected: widget.query.kind == kind,
                  showCheckmark: false,
                  onSelected: (_) =>
                      widget.onQuery(widget.query.copy(kind: kind)),
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),
        if (widget.loading)
          const LinearProgressIndicator()
        else if (widget.error != null)
          StateMessage(title: '附近房源暂不可用', detail: widget.error!, retry: refresh)
        else if (widget.properties.isEmpty)
          const StateMessage(title: '暂无匹配房源', detail: '调整筛选或尝试其他区域。')
        else
          PropertyTable(
            properties: widget.properties,
            state: widget.state,
            onOpen: (p) => widget.onOpen(p, widget.properties),
          ),
      ],
    ),
  );
  Widget section(String title, String subtitle, VoidCallback onMore) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title.isEmpty ? '房源精选' : title,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (subtitle.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 3),
                  child: Text(
                    subtitle,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
            ],
          ),
        ),
        IconButton(
          tooltip: '查看地图',
          onPressed: onMore,
          icon: const Icon(Icons.arrow_forward_rounded, size: 20),
        ),
      ],
    ),
  );
}

class PropertyCarousel extends StatefulWidget {
  const PropertyCarousel({
    super.key,
    required this.properties,
    required this.state,
    required this.onOpen,
  });
  final List<Property> properties;
  final AppState state;
  final ValueChanged<Property> onOpen;
  @override
  State<PropertyCarousel> createState() => _PropertyCarouselState();
}

class _PropertyCarouselState extends State<PropertyCarousel> {
  late final controller = PageController(viewportFraction: .91);
  int index = 0;
  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      SizedBox(
        height: 232,
        child: PageView.builder(
          key: const Key('market-carousel'),
          controller: controller,
          padEnds: false,
          itemCount: widget.properties.length,
          onPageChanged: (v) => setState(() => index = v),
          itemBuilder: (_, i) {
            final p = widget.properties[i];
            return Padding(
              padding: const EdgeInsets.only(right: 12),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(24),
                child: Material(
                  color: const Color(0xFF202829),
                  child: InkWell(
                    onTap: () => widget.onOpen(p),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        if (p.locked)
                          const LockedPanel()
                        else
                          PropertyPhoto(path: p.image),
                        if (!p.locked)
                          const DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                stops: [.25, 1],
                                colors: [Colors.transparent, Color(0xF20D1718)],
                              ),
                            ),
                          ),
                        Positioned(
                          top: 12,
                          left: 12,
                          child: GlassPanel(
                            radius: 15,
                            tint: const Color(0x6B182326),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            child: Text(
                              p.locked ? '受限房源' : p.tag,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 10,
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          top: 8,
                          right: 8,
                          child: FavoriteButton(
                            property: p,
                            state: widget.state,
                          ),
                        ),
                        Positioned(
                          bottom: 18,
                          left: 18,
                          right: 18,
                          child: p.locked
                              ? const Text(
                                  '登录以查看房源',
                                  style: TextStyle(color: Colors.white),
                                )
                              : Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      p.formattedPrice,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 24,
                                        fontWeight: FontWeight.w600,
                                        letterSpacing: -.6,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      p.address,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 14,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      '${p.area} · ${p.beds} 卧 ${p.baths} 卫 ${p.parking} 车位',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: Color(0xFFCCD4D2),
                                        fontSize: 11,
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
          },
        ),
      ),
      const SizedBox(height: 12),
      Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: List.generate(
          widget.properties.length,
          (i) => AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            margin: const EdgeInsets.symmetric(horizontal: 3),
            height: 5,
            width: index == i ? 17 : 5,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(6),
              color: Theme.of(
                context,
              ).colorScheme.onSurface.withValues(alpha: index == i ? .8 : .18),
            ),
          ),
        ),
      ),
    ],
  );
}

class SmallPropertyCard extends StatelessWidget {
  const SmallPropertyCard({
    super.key,
    required this.property,
    required this.state,
    required this.onOpen,
    this.imageRatio = 1.8,
  });
  final Property property;
  final AppState state;
  final VoidCallback onOpen;
  final double imageRatio;
  @override
  Widget build(BuildContext context) {
    final p = property;
    return GlassPanel(
      radius: 20,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onOpen,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Stack(
                children: [
                  AspectRatio(
                    aspectRatio: imageRatio,
                    child: p.locked
                        ? const LockedPanel()
                        : PropertyPhoto(path: p.image),
                  ),
                  Positioned(
                    right: 4,
                    top: 4,
                    child: FavoriteButton(property: p, state: state),
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                child: p.locked
                    ? const Text('登录后查看', style: TextStyle(fontSize: 13))
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            p.formattedPrice,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            p.address,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${p.beds} 卧 · ${p.baths} 卫 · ${p.parking} 车位',
                            style: Theme.of(
                              context,
                            ).textTheme.bodySmall?.copyWith(fontSize: 10),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${p.area} · ${p.status} · ${p.type}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(
                              context,
                            ).textTheme.bodySmall?.copyWith(fontSize: 10),
                          ),
                        ],
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class PropertyTable extends StatelessWidget {
  const PropertyTable({
    super.key,
    required this.properties,
    required this.state,
    required this.onOpen,
  });
  final List<Property> properties;
  final AppState state;
  final ValueChanged<Property> onOpen;
  @override
  Widget build(BuildContext context) => GlassPanel(
    radius: 24,
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
    child: Column(
      children: [
        for (var i = 0; i < properties.length; i++) ...[
          if (i > 0) const Divider(height: 1, indent: 76, endIndent: 8),
          PropertyTableRow(
            property: properties[i],
            state: state,
            onOpen: () => onOpen(properties[i]),
          ),
        ],
      ],
    ),
  );
}

class PropertyTableRow extends StatelessWidget {
  const PropertyTableRow({
    super.key,
    required this.property,
    required this.state,
    required this.onOpen,
  });
  final Property property;
  final AppState state;
  final VoidCallback onOpen;
  @override
  Widget build(BuildContext context) {
    final p = property;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(15),
                child: SizedBox(
                  width: 62,
                  height: 68,
                  child: p.locked
                      ? const LockedPanel()
                      : PropertyPhoto(path: p.image),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: p.locked
                    ? const Text('受限房源 · 登录查看', style: TextStyle(fontSize: 13))
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            p.formattedPrice,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            p.address,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            '${p.area} · ${p.beds}卧 ${p.baths}卫 ${p.parking}车位',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(
                              context,
                            ).textTheme.bodySmall?.copyWith(fontSize: 10),
                          ),
                          Text(
                            '${p.status} · ${p.type}',
                            style: Theme.of(
                              context,
                            ).textTheme.bodySmall?.copyWith(fontSize: 10),
                          ),
                        ],
                      ),
              ),
              FavoriteButton(property: p, state: state),
            ],
          ),
        ),
      ),
    );
  }
}
