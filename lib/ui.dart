import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:url_launcher/url_launcher.dart';
import 'core/catalog.dart';
import 'data/app_state.dart';
import 'data/models.dart';
import 'features/map/property_map.dart';
import 'features/market/market_page.dart';
import 'features/agent/agent_page.dart';
import 'widgets/glass.dart';
export 'features/agent/agent_page.dart';
export 'features/market/market_page.dart';
export 'widgets/glass.dart';

class AppShell extends StatefulWidget {
  const AppShell({super.key, required this.state});
  final AppState state;
  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int tab = 2, revision = 0;
  Query query = const Query(city: 'Toronto');
  List<Property> properties = [];
  AppConfig config = const AppConfig();
  bool loading = true, locating = false, schoolMode = false;
  String? error;
  String locationLabel = 'Toronto · 默认区域';
  AppState get state => widget.state;
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final request = ++revision;
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final settings = await state.repository.config();
      final results = await state.repository.properties(query);
      if (!mounted || request != revision) return;
      setState(() {
        config = settings;
        properties = results;
        loading = false;
      });
    } catch (e) {
      if (mounted && request == revision) {
        setState(() {
          error = e.toString();
          loading = false;
          properties = [];
        });
      }
    }
  }

  void update(Query value) {
    query = value;
    load();
  }

  Future<void> locate() async {
    setState(() => locating = true);
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        throw StateError('定位服务未开启');
      }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        throw StateError('定位权限未授权');
      }
      final p = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          timeLimit: Duration(seconds: 12),
        ),
      );
      if (!mounted) return;
      locationLabel = '附近 · 5 km';
      update(
        Query(kind: query.kind, latitude: p.latitude, longitude: p.longitude),
      );
    } catch (_) {
      if (!mounted) return;
      locationLabel = 'Toronto · 定位不可用';
      update(Query(kind: query.kind, city: 'Toronto'));
      notice(context, '未获取定位，已使用 Toronto。你可以手动筛选区域。');
    } finally {
      if (mounted) setState(() => locating = false);
    }
  }

  Future<void> filters() async {
    final result = await showModalBottomSheet<Query>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => FilterSheet(initial: query),
    );
    if (result != null) update(result);
  }

  void mapResults(List<Property> results) {
    setState(() {
      tab = 1;
      schoolMode = false;
      query = query.copy(ids: results.map((p) => p.id).toSet());
    });
    load();
  }

  void open(Property p, [List<Property>? collection]) {
    final items = collection ?? properties;
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => PropertyPage(
          properties: items,
          initial: items.indexWhere((e) => e.id == p.id),
          state: state,
          onMap: () {
            Navigator.pop(context);
            mapResults(items);
          },
        ),
      ),
    );
  }

  final navigationKey = GlobalKey();
  @override
  Widget build(BuildContext context) {
    final keyboard = MediaQuery.viewInsetsOf(context).bottom > 0;
    final navigation = GlassNavigationBar(
      key: navigationKey,
      selectedIndex: tab,
      embedded: tab == 0,
      onChanged: (i) {
        FocusScope.of(context).unfocus();
        setState(() => tab = i);
      },
    );
    return Atmosphere(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Scaffold(
            backgroundColor: Colors.transparent,
            extendBody: true,
            resizeToAvoidBottomInset: true,
            appBar: tab == 0 || tab == 2
                ? null
                : AppBar(
                    title: Text(switch (tab) {
                      1 => '地图',
                      3 => '新闻',
                      _ => '工具与收藏',
                    }),
                    actions: [
                      AppearanceMenu(
                        mode: state.theme,
                        onChanged: state.setTheme,
                      ),
                    ],
                  ),
            body: SafeArea(
              bottom: false,
              child: Column(
                children: [
                  if (state.mock && tab != 0 && tab != 2)
                    const DevelopmentLabel(),
                  if (state.storageError != null)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: Text(
                        state.storageError!,
                        style: TextStyle(
                          fontSize: 11,
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ),
                  Expanded(
                    child: switch (tab) {
                      0 => AgentPage(
                        keyboardVisible: keyboard,
                        state: state,
                        onOpen: (p, list) => open(p, list),
                        onMap: mapResults,
                        navigation: navigation,
                      ),
                      1 => Padding(
                        padding: const EdgeInsets.only(bottom: 100),
                        child: Column(
                          children: [
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      locationLabel,
                                      style: const TextStyle(fontSize: 12),
                                    ),
                                  ),
                                  IconButton(
                                    onPressed: filters,
                                    tooltip: '筛选房源',
                                    icon: const Icon(Icons.tune),
                                  ),
                                  FilterChip(
                                    label: const Text('学校'),
                                    selected: schoolMode,
                                    onSelected: (v) =>
                                        setState(() => schoolMode = v),
                                  ),
                                ],
                              ),
                            ),
                            Expanded(
                              child: PropertyMap(
                                properties: properties,
                                query: query,
                                config: config,
                                state: state,
                                schools: schoolMode,
                                onOpen: open,
                                onSchoolProperties: (_) =>
                                    notice(context, '学区房查询需已确认的学校边界 API。'),
                              ),
                            ),
                            if (loading) const LinearProgressIndicator(),
                            if (error != null)
                              Padding(
                                padding: const EdgeInsets.all(12),
                                child: Text(error!),
                              ),
                          ],
                        ),
                      ),
                      2 => MarketPage(
                        state: state,
                        config: config,
                        properties: properties,
                        query: query,
                        loading: loading,
                        error: error,
                        locationLabel: locationLabel,
                        locating: locating,
                        onLocate: locate,
                        onQuery: update,
                        onFilter: filters,
                        onOpen: (p, list) => open(p, list),
                        onMap: mapResults,
                        onRefresh: load,
                        onSaved: () => setState(() => tab = 4),
                      ),
                      3 => NewsPage(state: state),
                      _ => ToolsPage(
                        state: state,
                        onOpen: (p, list) => open(p, list),
                        onSchools: () => setState(() {
                          tab = 1;
                          schoolMode = true;
                        }),
                      ),
                    },
                  ),
                ],
              ),
            ),
            bottomNavigationBar: tab == 0 || keyboard ? null : navigation,
          ),
        ),
      ),
    );
  }
}

void notice(BuildContext context, String text) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

class StateMessage extends StatelessWidget {
  const StateMessage({
    super.key,
    required this.title,
    required this.detail,
    this.retry,
  });
  final String title, detail;
  final VoidCallback? retry;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 16),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.travel_explore, size: 32),
        const SizedBox(height: 12),
        Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
        const SizedBox(height: 8),
        Text(detail, textAlign: TextAlign.center),
        if (retry != null)
          TextButton(onPressed: retry, child: const Text('重试')),
      ],
    ),
  );
}

class PropertyPhoto extends StatelessWidget {
  const PropertyPhoto({super.key, required this.path});
  final String path;
  @override
  Widget build(BuildContext context) {
    Widget placeholder() => ColoredBox(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: const Center(child: Icon(Icons.home_outlined, size: 48)),
    );
    if (path.isEmpty) return placeholder();
    if (path.startsWith('assets/')) {
      return Image.asset(
        path,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => placeholder(),
      );
    }
    final uri = Uri.tryParse(path);
    if (uri == null || uri.scheme != 'https') return placeholder();
    return Image.network(
      path,
      fit: BoxFit.cover,
      errorBuilder: (_, _, _) => placeholder(),
      loadingBuilder: (_, image, progress) =>
          progress == null ? image : placeholder(),
    );
  }
}

class FavoriteButton extends StatelessWidget {
  const FavoriteButton({
    super.key,
    required this.property,
    required this.state,
  });
  final Property property;
  final AppState state;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: state,
    builder: (_, _) => IconButton.filledTonal(
      tooltip: state.favorites.contains(property.id) ? '取消收藏' : '收藏房源',
      onPressed: () => state.toggle(property),
      iconSize: 19,
      style: IconButton.styleFrom(
        backgroundColor: Theme.of(
          context,
        ).colorScheme.surface.withValues(alpha: .7),
      ),
      icon: Icon(
        state.favorites.contains(property.id)
            ? Icons.favorite
            : Icons.favorite_border,
      ),
    ),
  );
}

class PropertyCard extends StatelessWidget {
  const PropertyCard({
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
    return Card(
      margin: const EdgeInsets.only(bottom: 20),
      clipBehavior: Clip.antiAlias,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
      ),
      child: InkWell(
        onTap: onOpen,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Stack(
              children: [
                AspectRatio(
                  aspectRatio: 1.8,
                  child: p.locked
                      ? const LockedPanel()
                      : PropertyPhoto(path: p.image),
                ),
                Positioned(
                  right: 10,
                  top: 10,
                  child: FavoriteButton(property: p, state: state),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: p.locked
                  ? const Text('受限房源 · 登录后查看')
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          p.formattedPrice,
                          style: const TextStyle(
                            fontSize: 25,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(p.address, style: const TextStyle(fontSize: 16)),
                        const SizedBox(height: 4),
                        Text(p.area),
                        const SizedBox(height: 12),
                        Text('${p.beds} 卧 · ${p.baths} 卫 · ${p.parking} 车位'),
                        const SizedBox(height: 8),
                        Text(
                          '${p.status} · ${p.type}',
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.primary,
                          ),
                        ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class LockedPanel extends StatelessWidget {
  const LockedPanel({super.key});
  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      // Only generic geometry is blurred. Sensitive fields never enter the tree.
      ImageFiltered(
        imageFilter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
        child: ColoredBox(
          color: Theme.of(context).colorScheme.surfaceContainerHighest,
          child: const Center(child: Icon(Icons.home, size: 110)),
        ),
      ),
      const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [Icon(Icons.lock_outline), Text('登录以查看房源')],
        ),
      ),
    ],
  );
}

class PropertyPage extends StatefulWidget {
  const PropertyPage({
    super.key,
    required this.properties,
    required this.initial,
    required this.state,
    required this.onMap,
  });
  final List<Property> properties;
  final int initial;
  final AppState state;
  final VoidCallback onMap;
  @override
  State<PropertyPage> createState() => _PropertyPageState();
}

class _PropertyPageState extends State<PropertyPage> {
  late final controller = PageController(
    initialPage: widget.initial < 0 ? 0 : widget.initial,
  );
  List<Property> get properties => widget.properties;
  AppState get state => widget.state;
  VoidCallback get onMap => widget.onMap;
  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text('${properties.length} 套结果 · 左右滑动'),
      actions: [TextButton(onPressed: onMap, child: const Text('查看地图'))],
    ),
    body: PageView.builder(
      controller: controller,
      itemCount: properties.length,
      itemBuilder: (_, i) => ListView(
        padding: const EdgeInsets.all(20),
        children: [
          PropertyCard(property: properties[i], state: state, onOpen: () {}),
          if (properties[i].locked)
            FilledButton(
              onPressed: () => notice(context, '登录服务等待 API 契约确认；当前无法解锁。'),
              child: const Text('登录后查看'),
            )
          else
            const Text('房源详情\n\n真实描述、图库及更多属性需由 API 提供。当前样例仅用于界面评审。'),
        ],
      ),
    ),
  );
}

class FilterSheet extends StatefulWidget {
  const FilterSheet({super.key, required this.initial});
  final Query initial;
  @override
  State<FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<FilterSheet> {
  late ListingKind kind = widget.initial.kind;
  late String status = widget.initial.status, sort = widget.initial.sort;
  late String? category = widget.initial.category,
      city = widget.initial.city,
      community = widget.initial.community,
      type = widget.initial.type;
  late int beds = widget.initial.beds,
      baths = widget.initial.baths,
      parking = widget.initial.parking;
  late final minimum = TextEditingController(
    text: widget.initial.minPrice?.toStringAsFixed(0),
  );
  late final maximum = TextEditingController(
    text: widget.initial.maxPrice?.toStringAsFixed(0),
  );
  String? validation;
  @override
  void dispose() {
    minimum.dispose();
    maximum.dispose();
    super.dispose();
  }

  Widget choices(
    String label,
    List<String> values,
    String? selected,
    ValueChanged<String?> change, {
    bool all = true,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 20),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          children: [
            if (all)
              ChoiceChip(
                label: const Text('不限'),
                selected: selected == null,
                onSelected: (_) => setState(() => change(null)),
              ),
            ...values.map(
              (v) => ChoiceChip(
                label: Text(v),
                selected: selected == v,
                onSelected: (_) => setState(() => change(v)),
              ),
            ),
          ],
        ),
      ],
    ),
  );
  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
    child: SizedBox(
      height: MediaQuery.sizeOf(context).height * .88,
      child: Column(
        children: [
          ListTile(
            title: const Text('筛选房源'),
            trailing: TextButton(
              onPressed: () => Navigator.pop(context, const Query()),
              child: const Text('重置'),
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                if (widget.initial.latitude != null)
                  const Text('当前使用附近 5km；选择市政将改为区域搜索。'),
                choices(
                  '物业类别',
                  ['Freehold', 'Condo', 'Commercial'],
                  category,
                  (v) => category = v,
                ),
                choices(
                  '交易',
                  ['出售', '出租'],
                  kind == ListingKind.sale ? '出售' : '出租',
                  (v) => kind = v == '出售' ? ListingKind.sale : ListingKind.rent,
                  all: false,
                ),
                choices(
                  '状态',
                  ['Active', 'Sold', 'Delisted'],
                  status,
                  (v) => status = v!,
                  all: false,
                ),
                // Region choices are development-only until the API supplies taxonomy.
                TextFormField(
                  initialValue: city,
                  decoration: const InputDecoration(labelText: '一级市政'),
                  onChanged: (v) {
                    city = v.trim().isEmpty ? null : v.trim();
                    community = null;
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  key: ValueKey(city),
                  initialValue: community,
                  decoration: const InputDecoration(labelText: '二级社区'),
                  onChanged: (v) =>
                      community = v.trim().isEmpty ? null : v.trim(),
                ),
                const SizedBox(height: 20),
                choices(
                  '房屋类型',
                  ['独立屋', '半独立屋', '联排别墅', '公寓', '商业物业'],
                  type,
                  (v) => type = v,
                ),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: minimum,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          labelText: kind == ListingKind.rent ? '最低月租' : '最低价格',
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextField(
                        controller: maximum,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: '最高价格'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                choices(
                  '卧室至少',
                  ['0', '1', '2', '3', '4', '5'],
                  '$beds',
                  (v) => beds = int.parse(v!),
                  all: false,
                ),
                choices(
                  '卫生间至少',
                  ['0', '1', '2', '3', '4'],
                  '$baths',
                  (v) => baths = int.parse(v!),
                  all: false,
                ),
                choices(
                  '停车位至少',
                  ['0', '1', '2', '3'],
                  '$parking',
                  (v) => parking = int.parse(v!),
                  all: false,
                ),
                choices(
                  '排序',
                  ['价格低到高', '价格高到低', '卧室多到少'],
                  switch (sort) {
                    'priceDesc' => '价格高到低',
                    'bedsDesc' => '卧室多到少',
                    _ => '价格低到高',
                  },
                  (v) => sort = switch (v) {
                    '价格高到低' => 'priceDesc',
                    '卧室多到少' => 'bedsDesc',
                    _ => 'priceAsc',
                  },
                  all: false,
                ),
                if (validation != null)
                  Text(
                    validation!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: FilledButton(
              key: const Key('apply-filters'),
              onPressed: () {
                final min = double.tryParse(minimum.text),
                    max = double.tryParse(maximum.text);
                if ((minimum.text.isNotEmpty &&
                        (min == null || !min.isFinite || min < 0)) ||
                    (maximum.text.isNotEmpty &&
                        (max == null || !max.isFinite || max < 0)) ||
                    (min != null && max != null && min > max)) {
                  setState(() => validation = '请输入有效价格，最低价格不可超过最高价格。');
                  return;
                }
                Navigator.pop(
                  context,
                  Query(
                    text: widget.initial.text,
                    kind: kind,
                    category: category,
                    status: status,
                    city: city,
                    community: community,
                    type: type,
                    minPrice: min,
                    maxPrice: max,
                    beds: beds,
                    baths: baths,
                    parking: parking,
                    sort: sort,
                    latitude: city == null ? widget.initial.latitude : null,
                    longitude: city == null ? widget.initial.longitude : null,
                  ),
                );
              },
              child: const Text('应用筛选'),
            ),
          ),
        ],
      ),
    ),
  );
}

class NewsPage extends StatefulWidget {
  const NewsPage({super.key, required this.state});
  final AppState state;
  @override
  State<NewsPage> createState() => _NewsPageState();
}

class _NewsPageState extends State<NewsPage> {
  late Future<List<NewsItem>> future = widget.state.repository.news();
  bool english = false;
  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.fromLTRB(20, 20, 20, 128),
    children: [
      Row(
        children: [
          const Expanded(child: Text('新闻', style: TextStyle(fontSize: 28))),
          FilterChip(
            label: const Text('English'),
            selected: english,
            onSelected: (v) => setState(() => english = v),
          ),
        ],
      ),
      const SizedBox(height: 24),
      FutureBuilder<List<NewsItem>>(
        future: future,
        builder: (_, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            return StateMessage(
              title: '新闻暂不可用',
              detail: '${snap.error}',
              retry: () =>
                  setState(() => future = widget.state.repository.news()),
            );
          }
          if (snap.data!.isEmpty) {
            return const StateMessage(title: '暂无新闻', detail: '稍后再来看看。');
          }
          return Column(
            children: snap.data!
                .map(
                  (n) => Card(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            english ? n.titleEn : n.titleZh,
                            style: const TextStyle(fontSize: 20),
                          ),
                          const SizedBox(height: 12),
                          Text(english ? n.summaryEn : n.summaryZh),
                          TextButton.icon(
                            onPressed: n.source == null
                                ? null
                                : () async {
                                    final source = n.source!;
                                    if (source.scheme != 'https' ||
                                        !await launchUrl(
                                          source,
                                          mode: LaunchMode.externalApplication,
                                        )) {
                                      if (context.mounted) {
                                        notice(context, '无法打开原文链接');
                                      }
                                    }
                                  },
                            icon: const Icon(Icons.open_in_new),
                            label: const Text('阅读原文'),
                          ),
                        ],
                      ),
                    ),
                  ),
                )
                .toList(),
          );
        },
      ),
    ],
  );
}

class ToolsPage extends StatefulWidget {
  const ToolsPage({
    super.key,
    required this.state,
    required this.onOpen,
    required this.onSchools,
  });
  final AppState state;
  final void Function(Property, List<Property>) onOpen;
  final VoidCallback onSchools;
  @override
  State<ToolsPage> createState() => _ToolsPageState();
}

class _ToolsPageState extends State<ToolsPage> {
  late Future<List<Property>> saved;
  @override
  void initState() {
    super.initState();
    refresh();
    widget.state.addListener(refresh);
  }

  void refresh() {
    final ids = Set<String>.of(widget.state.favorites);
    saved = widget.state.repository.properties(Query(ids: ids));
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    widget.state.removeListener(refresh);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.fromLTRB(20, 20, 20, 128),
    children: [
      const Text('生活工具', style: TextStyle(fontSize: 28)),
      const SizedBox(height: 20),
      for (final item in [
        (Icons.calculate_outlined, '房贷计算'),
        (Icons.receipt_long_outlined, '土地转让税'),
        (Icons.layers_outlined, '社区边界'),
        (Icons.school_outlined, '学校排名'),
      ])
        ListTile(
          leading: Icon(item.$1),
          title: Text(item.$2),
          trailing: const Icon(Icons.chevron_right),
          onTap: item.$2 == '学校排名'
              ? widget.onSchools
              : () => showModalBottomSheet<void>(
                  context: context,
                  builder: (_) => StateMessage(
                    title: item.$2,
                    detail: '基础入口已就绪。计算规则、税率或边界数据需经确认的 API 提供，当前不可用。',
                  ),
                ),
        ),
      const Divider(height: 40),
      const Text('收藏', style: TextStyle(fontSize: 24)),
      const SizedBox(height: 8),
      const Text('游客收藏保存在此设备；账号同步等待 API 接入。'),
      const SizedBox(height: 20),
      FutureBuilder<List<Property>>(
        future: saved,
        builder: (_, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            return StateMessage(title: '收藏暂不可用', detail: '${snap.error}');
          }
          if (snap.data!.isEmpty) {
            return const StateMessage(
              title: '留住心动的家',
              detail: '点击房源卡片或详情页的爱心，保存到这里。',
            );
          }
          return Column(
            children: snap.data!
                .map(
                  (p) => PropertyCard(
                    property: p,
                    state: widget.state,
                    onOpen: () => widget.onOpen(p, snap.data!),
                  ),
                )
                .toList(),
          );
        },
      ),
    ],
  );
}
