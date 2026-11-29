import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:url_launcher/url_launcher.dart';
import 'core/catalog.dart';
import 'data/app_state.dart';
import 'data/models.dart';
import 'features/map/property_map.dart';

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

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Youju', style: TextStyle(fontWeight: FontWeight.w700)),
      actions: [
        PopupMenuButton<ThemeMode>(
          key: const Key('theme-toggle'),
          tooltip: '外观',
          icon: const Icon(Icons.contrast),
          initialValue: state.theme,
          onSelected: state.setTheme,
          itemBuilder: (_) => const [
            PopupMenuItem(value: ThemeMode.system, child: Text('跟随系统')),
            PopupMenuItem(value: ThemeMode.light, child: Text('浅色')),
            PopupMenuItem(value: ThemeMode.dark, child: Text('深色')),
          ],
        ),
      ],
    ),
    body: SafeArea(
      child: Column(
        children: [
          if (state.mock)
            const MaterialBanner(
              content: Text(
                'DEVELOPMENT MOCK · 合成样例，非真实房源',
                style: TextStyle(fontSize: 11),
              ),
              actions: [SizedBox.shrink()],
            ),
          if (state.storageError != null)
            Text(
              state.storageError!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          Expanded(
            child: switch (tab) {
              0 => AgentPage(
                state: state,
                onOpen: (p, list) => open(p, list),
                onMap: mapResults,
              ),
              1 => Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Row(
                      children: [
                        Expanded(child: Text(locationLabel)),
                        IconButton(
                          onPressed: filters,
                          tooltip: '筛选房源',
                          icon: const Icon(Icons.tune),
                        ),
                        FilterChip(
                          label: const Text('学校'),
                          selected: schoolMode,
                          onSelected: (v) => setState(() => schoolMode = v),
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
                      onSchoolProperties: (school) {
                        // Exact catchment matching needs the confirmed API; never substitute a radius.
                        notice(context, '学区房查询需已确认的学校边界 API。');
                      },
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
              2 => market(),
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
    bottomNavigationBar: NavigationBar(
      selectedIndex: tab,
      onDestinationSelected: (i) => setState(() => tab = i),
      destinations: const [
        NavigationDestination(
          icon: Icon(Icons.auto_awesome_outlined),
          label: 'Agent',
        ),
        NavigationDestination(icon: Icon(Icons.map_outlined), label: '地图'),
        NavigationDestination(
          icon: Icon(Icons.storefront_outlined),
          label: '市场',
        ),
        NavigationDestination(icon: Icon(Icons.article_outlined), label: '新闻'),
        NavigationDestination(
          icon: Icon(Icons.bookmarks_outlined),
          label: '工具/收藏',
        ),
      ],
    ),
  );
  Widget market() {
    final modules = config.modules.where((m) => m.visible).toList()
      ..sort((a, b) => a.order.compareTo(b.order));
    return RefreshIndicator(
      onRefresh: load,
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Text(
            '发现下一处，\n属于你的生活。',
            style: TextStyle(
              fontSize: 30,
              fontWeight: FontWeight.w600,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(child: Text(locationLabel)),
              TextButton.icon(
                onPressed: locating ? null : locate,
                icon: const Icon(Icons.my_location, size: 17),
                label: Text(locating ? '定位中' : '附近 5km'),
              ),
            ],
          ),
          TextFormField(
            key: ValueKey(query.text),
            initialValue: query.text,
            decoration: InputDecoration(
              hintText: '搜索地址、社区',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: IconButton(
                key: const Key('open-filters'),
                onPressed: filters,
                tooltip: '筛选',
                icon: const Icon(Icons.tune),
              ),
            ),
            onFieldSubmitted: (v) => update(query.copy(text: v)),
          ),
          const SizedBox(height: 16),
          SegmentedButton<ListingKind>(
            segments: const [
              ButtonSegment(value: ListingKind.sale, label: Text('出售')),
              ButtonSegment(value: ListingKind.rent, label: Text('出租')),
            ],
            selected: {query.kind},
            onSelectionChanged: (v) => update(query.copy(kind: v.first)),
          ),
          const SizedBox(height: 24),
          // Preset discovery is available before config/API load, always above results.
          if (config.modules.isEmpty || modules.any((m) => m.type == 'presets'))
            presets(),
          if (loading)
            const Padding(
              padding: EdgeInsets.all(40),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (error != null)
            StateMessage(title: '暂时无法加载市场', detail: error!, retry: load)
          else
            ...modules
                .where((m) => m.type != 'presets')
                .map(
                  (m) => switch (m.type) {
                    'properties' => Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Expanded(
                              child: Text(
                                '为你发现',
                                style: TextStyle(
                                  fontSize: 22,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            TextButton(
                              onPressed: () => mapResults(properties),
                              child: const Text('查看地图'),
                            ),
                          ],
                        ),
                        if (properties.isEmpty)
                          const StateMessage(
                            title: '暂无匹配房源',
                            detail: '调整筛选或尝试其他区域。',
                          ),
                        if (m.layout == 'horizontal')
                          SizedBox(
                            height: 350,
                            child: ListView(
                              scrollDirection: Axis.horizontal,
                              children: properties
                                  .map(
                                    (p) => SizedBox(
                                      width: 280,
                                      child: PropertyCard(
                                        property: p,
                                        state: state,
                                        onOpen: () => open(p),
                                      ),
                                    ),
                                  )
                                  .toList(),
                            ),
                          )
                        else
                          ...properties.map(
                            (p) => PropertyCard(
                              property: p,
                              state: state,
                              onOpen: () => open(p),
                            ),
                          ),
                      ],
                    ),
                    'agent' => Card(
                      child: ListTile(
                        contentPadding: const EdgeInsets.all(20),
                        leading: const Icon(Icons.auto_awesome),
                        title: const Text('不确定从哪里开始？'),
                        subtitle: const Text('把预算、通勤与生活偏好告诉 Agent'),
                        trailing: const Icon(Icons.arrow_forward),
                        onTap: () => setState(() => tab = 0),
                      ),
                    ),
                    'schools' => Card(
                      child: ListTile(
                        contentPadding: const EdgeInsets.all(20),
                        leading: const Icon(Icons.school_outlined),
                        title: const Text('从学校认识社区'),
                        subtitle: const Text('查看排名、成绩与学区边界'),
                        onTap: () => setState(() {
                          tab = 1;
                          schoolMode = true;
                        }),
                      ),
                    ),
                    _ => const SizedBox.shrink(),
                  },
                ),
        ],
      ),
    );
  }

  Widget presets() => Padding(
    padding: const EdgeInsets.only(bottom: 24),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('从一个想法开始', style: TextStyle(fontWeight: FontWeight.w600)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            ActionChip(
              label: const Text('Toronto 公寓'),
              onPressed: () => update(const Query(city: 'Toronto', type: '公寓')),
            ),
            ActionChip(
              label: const Text('百万以内'),
              onPressed: () =>
                  update(const Query(city: 'Toronto', maxPrice: 1000000)),
            ),
            ActionChip(
              label: const Text('三卧家庭住宅'),
              onPressed: () => update(const Query(city: 'Toronto', beds: 3)),
            ),
          ],
        ),
      ],
    ),
  );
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

class AgentPage extends StatefulWidget {
  const AgentPage({
    super.key,
    required this.state,
    required this.onOpen,
    required this.onMap,
  });
  final AppState state;
  final void Function(Property, List<Property>) onOpen;
  final ValueChanged<List<Property>> onMap;
  @override
  State<AgentPage> createState() => _AgentPageState();
}

class _AgentPageState extends State<AgentPage> {
  final scaffold = GlobalKey<ScaffoldState>();
  final input = TextEditingController();
  final scroll = ScrollController();
  String id = DateTime.now().microsecondsSinceEpoch.toString();
  List<String> messages = [];
  List<Property> results = [];
  bool busy = false;
  int generation = 0;
  String? error;
  @override
  void dispose() {
    input.dispose();
    scroll.dispose();
    super.dispose();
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
    if (mounted && scroll.hasClients) {
      scroll.animateTo(
        scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
      );
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    key: scaffold,
    drawerEdgeDragWidth: 32,
    drawer: Drawer(
      child: SafeArea(
        child: ListView(
          children: [
            const ListTile(title: Text('对话历史 · 保存在此设备')),
            ListTile(
              leading: const Icon(Icons.add),
              title: const Text('新对话'),
              onTap: () {
                setState(() {
                  generation++;
                  busy = false;
                  id = DateTime.now().microsecondsSinceEpoch.toString();
                  messages = [];
                  results = [];
                  error = null;
                });
                Navigator.pop(context);
              },
            ),
            ...widget.state.conversations.map(
              (c) => ListTile(
                title: Text(
                  c.messages.firstOrNull ?? '新对话',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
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
                  Navigator.pop(context);
                },
              ),
            ),
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('登录后同步需接入账号 API。当前没有登录或云同步。'),
            ),
          ],
        ),
      ),
    ),
    body: Column(
      children: [
        Row(
          children: [
            IconButton(
              tooltip: '对话历史',
              onPressed: () => scaffold.currentState!.openDrawer(),
              icon: const Icon(Icons.menu),
            ),
            const Text('Youju Agent'),
            const Spacer(),
            IconButton(
              tooltip: '新对话',
              onPressed: () {
                setState(() {
                  generation++;
                  busy = false;
                  id = DateTime.now().microsecondsSinceEpoch.toString();
                  messages = [];
                  results = [];
                  error = null;
                });
              },
              icon: const Icon(Icons.edit_square),
            ),
          ],
        ),
        Expanded(
          child: ListView(
            controller: scroll,
            padding: const EdgeInsets.all(20),
            children: [
              if (messages.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 44),
                  child: Text(
                    '想在哪里，\n开启下一段生活？',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 27, fontWeight: FontWeight.w600),
                  ),
                ),
              ...messages.map(
                (m) => Align(
                  alignment: Alignment.centerRight,
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Text(m),
                    ),
                  ),
                ),
              ),
              if (widget.state.mock && messages.isNotEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 16),
                  child: Text('开发样例回复 · 未执行 AI 推理；以下为固定 UI 样例，不代表问题的真实搜索结果。'),
                ),
              if (busy) const Center(child: CircularProgressIndicator()),
              if (error != null)
                StateMessage(title: 'Agent 暂不可用', detail: error!),
              ...results
                  .take(2)
                  .map(
                    (p) => PropertyCard(
                      property: p,
                      state: widget.state,
                      onOpen: () => widget.onOpen(p, results),
                    ),
                  ),
              if (results.isNotEmpty)
                Wrap(
                  spacing: 12,
                  children: [
                    OutlinedButton(
                      onPressed: () => showModalBottomSheet<void>(
                        context: context,
                        isScrollControlled: true,
                        useSafeArea: true,
                        builder: (_) => SizedBox(
                          height: MediaQuery.sizeOf(context).height * .8,
                          child: ListView(
                            padding: const EdgeInsets.all(20),
                            children: results
                                .map(
                                  (p) => PropertyCard(
                                    property: p,
                                    state: widget.state,
                                    onOpen: () {
                                      Navigator.pop(context);
                                      widget.onOpen(p, results);
                                    },
                                  ),
                                )
                                .toList(),
                          ),
                        ),
                      ),
                      child: Text('查看全部 (${results.length})'),
                    ),
                    TextButton(
                      onPressed: () => widget.onMap(results),
                      child: const Text('查看地图'),
                    ),
                  ],
                ),
            ],
          ),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              for (final q in ['Toronto 百万以内', '地铁附近两居室', '适合家庭的三卧'])
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ActionChip(
                    label: Text(q),
                    onPressed: busy ? null : () => send(q),
                  ),
                ),
            ],
          ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: TextField(
            controller: input,
            onSubmitted: send,
            decoration: InputDecoration(
              hintText: '描述你的理想居所',
              suffixIcon: IconButton(
                tooltip: '发送',
                onPressed: busy ? null : () => send(input.text),
                icon: const Icon(Icons.arrow_upward),
              ),
            ),
          ),
        ),
      ],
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
    padding: const EdgeInsets.all(20),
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
    padding: const EdgeInsets.all(20),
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
