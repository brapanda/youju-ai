import 'widgets/property_cards/property_cards.dart';
export 'widgets/property_cards/property_cards.dart';
import 'core/app_language.dart';

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:url_launcher/url_launcher.dart';

import 'core/catalog.dart';
import 'data/app_state.dart';
import 'data/models.dart';
import 'data/repository.dart';
import 'features/tools/api_test_page.dart';
import 'features/auth/login_page.dart';
import 'features/property/property_detail.dart';
import 'features/property/property_share.dart';
import 'features/market/market_search_page.dart';
import 'features/map/property_map.dart';
import 'features/market/market_page.dart' show MarketPage;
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
  Query query = const Query(city: 'Toronto', category: 'Freehold');
  List<Property> properties = [];
  AppConfig config = const AppConfig();
  bool loading = true, locating = false, schoolMode = false;
  String? error;
  String? nextCursor, paginationError;
  bool hasMore = false, loadingMore = false;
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
      paginationError = null;
      hasMore = false;
      loadingMore = false;
    });
    try {
      final settings = await state.repository.config();
      final repo = state.repository;
      final batch = repo is ApiRepository ? await repo.searchPage(query) : null;
      final results = batch?.items ?? await repo.properties(query);
      if (!mounted || request != revision) return;
      setState(() {
        config = settings;
        properties = results;
        nextCursor = batch?.nextCursor;
        hasMore = batch?.hasMore ?? false;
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

  Future<void> loadMore() async {
    if (loading ||
        loadingMore ||
        !hasMore ||
        state.repository is! ApiRepository) {
      return;
    }
    final request = revision;
    final cursor = nextCursor;
    setState(() {
      loadingMore = true;
      paginationError = null;
    });
    try {
      final batch = await (state.repository as ApiRepository).searchPage(
        query,
        cursor: cursor,
      );
      if (!mounted || request != revision) return;
      final ids = properties.map((p) => p.id).toSet();
      final added = batch.items.where((p) => !ids.contains(p.id)).toList();
      if (added.isEmpty && batch.hasMore) {
        throw const ApiFailure(0, 'INVALID_PAGINATION', '服务器重复返回已加载房源，请稍后重试。');
      }
      setState(() {
        properties = [...properties, ...added];
        nextCursor = batch.nextCursor;
        hasMore = batch.hasMore;
      });
    } catch (e) {
      if (mounted && request == revision) {
        setState(() => paginationError = e.toString());
      }
    } finally {
      if (mounted && request == revision) setState(() => loadingMore = false);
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
        Query(
          kind: query.kind,
          category: query.category,
          latitude: p.latitude,
          longitude: p.longitude,
        ),
      );
    } catch (_) {
      if (!mounted) return;
      locationLabel = 'Toronto · 定位不可用';
      update(
        Query(kind: query.kind, category: query.category, city: 'Toronto'),
      );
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
      builder: (_) => FilterSheet(
        initial: query,
        repository: state.mock ? null : state.repository as ApiRepository,
      ),
    );
    if (result != null) update(result);
  }

  void searchMap(Query next) {
    Navigator.of(context).popUntil((route) => route.isFirst);
    setState(() {
      tab = 1;
      schoolMode = false;
      query = next;
    });
    load();
  }

  void agentMap(Query selection) {
    // Preview cards are intentionally not the source of the full map selection.
    setState(() {
      revision++;
      tab = 1;
      schoolMode = false;
      query = selection;
      properties = [];
      nextCursor = null;
      hasMore = loading = loadingMore = false;
      error = paginationError = null;
    });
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
    if (p.locked) {
      Navigator.push(
        context,
        MaterialPageRoute<void>(builder: (_) => const LoginPage()),
      );
      return;
    }
    final source = collection ?? properties;
    final items = source.any((item) => item.id == p.id) ? source : [p];
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => PropertyPage(
          properties: items,
          initial: items.indexWhere((e) => e.id == p.id),
          state: state,
          onMapQuery: searchMap,
          onMap: () {
            Navigator.pop(context);
            mapResults(items);
          },
        ),
      ),
    );
  }

  final navigationKey = GlobalKey();
  bool agentVisited = false;
  @override
  Widget build(BuildContext context) {
    final keyboard = MediaQuery.viewInsetsOf(context).bottom > 0;
    final navigation = GlassNavigationBar(
      key: navigationKey,
      selectedIndex: tab,
      embedded: tab == 0,
      onChanged: (i) {
        FocusScope.of(context).unfocus();
        setState(() {
          tab = i;
          if (i == 0) agentVisited = true;
        });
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
                    title: LText(switch (tab) {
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
                  if (state.testBackend && tab != 2)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 4,
                      ),
                      child: LText(
                        state.dataLabel,
                        style: const TextStyle(fontSize: 10),
                      ),
                    ),
                  if (state.mock && tab != 0 && tab != 2)
                    const DevelopmentLabel(),
                  if (state.storageError != null)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: LText(
                        state.storageError!,
                        style: TextStyle(
                          fontSize: 11,
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ),
                  Expanded(
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        if (tab == 0 ||
                            (agentVisited && !state.mortgageFixtureEnabled))
                          Offstage(
                            offstage: tab != 0,
                            child: ExcludeFocus(
                              excluding: tab != 0,
                              child: TickerMode(
                                enabled: tab == 0,
                                child: AgentPage(
                                  keyboardVisible: tab == 0 && keyboard,
                                  state: state,
                                  onOpen: (p, list) => open(p, list),
                                  onMap: mapResults,
                                  onMapQuery: agentMap,
                                  navigation: tab == 0
                                      ? navigation
                                      : const SizedBox.shrink(),
                                ),
                              ),
                            ),
                          ),
                        if (tab != 0)
                          switch (tab) {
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
                                          child: LText(
                                            locationLabel,
                                            style: const TextStyle(
                                              fontSize: 12,
                                            ),
                                          ),
                                        ),
                                        IconButton(
                                          onPressed: filters,
                                          tooltip: tr(context, '筛选房源'),
                                          icon: const Icon(Icons.tune),
                                        ),
                                        FilterChip(
                                          label: const LText('学校'),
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
                                      onSchoolProperties: (_) => notice(
                                        context,
                                        '学区房查询需已确认的学校边界 API。',
                                      ),
                                    ),
                                  ),
                                  if (loading) const LinearProgressIndicator(),
                                  if (error != null)
                                    Padding(
                                      padding: const EdgeInsets.all(12),
                                      child: LText(error!),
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
                              onMapQuery: searchMap,
                              onRefresh: load,
                              onLoadMore: hasMore ? loadMore : null,
                              loadingMore: loadingMore,
                              paginationError: paginationError,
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
                      ],
                    ),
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
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: LText(text)));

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
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Icon(Icons.travel_explore, size: 32),
        const SizedBox(height: 12),
        LText(
          title,
          textAlign: TextAlign.center,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 8),
        LText(detail, textAlign: TextAlign.center),
        if (retry != null)
          TextButton(onPressed: retry, child: const LText('重试')),
      ],
    ),
  );
}

class PropertyPage extends StatefulWidget {
  const PropertyPage({
    super.key,
    required this.properties,
    required this.initial,
    required this.state,
    required this.onMap,
    this.onMapQuery,
  });
  final List<Property> properties;
  final int initial;
  final AppState state;
  final VoidCallback onMap;
  final ValueChanged<Query>? onMapQuery;
  @override
  State<PropertyPage> createState() => _PropertyPageState();
}

class _PropertyPageState extends State<PropertyPage> {
  final Map<String, Future<Property>> details = {};
  List<Property> get properties => widget.properties;
  AppState get state => widget.state;
  late int current = properties.isEmpty
      ? 0
      : widget.initial.clamp(0, properties.length - 1);
  late final controller = PageController(initialPage: current);
  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  void show(int index) => controller.animateToPage(
    index,
    duration: const Duration(milliseconds: 260),
    curve: Curves.easeOutCubic,
  );
  void login() => Navigator.push(
    context,
    MaterialPageRoute<void>(builder: (_) => const LoginPage()),
  );
  Future<void> share() async {
    try {
      final property =
          await (details[properties[current].id] ??
              Future.value(properties[current]));
      if (mounted) await showPropertyShareSheet(context, property);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: LText('详情加载失败')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (properties.isEmpty) {
      return const Scaffold(
        body: Center(
          child: StateMessage(title: '没有可查看的房源', detail: '请返回市场重新搜索。'),
        ),
      );
    }
    return Atmosphere(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: Scaffold(
            backgroundColor: Colors.transparent,
            appBar: AppBar(
              backgroundColor: Colors.transparent,
              titleSpacing: 0,
              title: const LText(
                '房源详情',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w500),
              ),
              actions: [
                IconButton(
                  tooltip: tr(context, '搜索市场'),
                  icon: const Icon(Icons.search),
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) => MarketSearchPage(
                        state: state,
                        initial: Query(kind: properties[current].kind),
                        onMap: (_) => widget.onMap(),
                        onMapQuery: widget.onMapQuery,
                      ),
                    ),
                  ),
                ),
                FavoriteButton(property: properties[current], state: state),
                IconButton(
                  key: const Key('share-property'),
                  tooltip: tr(context, '分享房源'),
                  onPressed: properties[current].locked ? null : share,
                  icon: const Icon(Icons.ios_share_outlined),
                ),
                const SizedBox(width: 8),
              ],
            ),
            body: SafeArea(
              bottom: false,
              child: PageView.builder(
                controller: controller,
                itemCount: properties.length,
                onPageChanged: (i) => setState(() => current = i),
                itemBuilder: (_, i) {
                  final p = properties[i];
                  if (p.locked || state.repository is! ApiRepository) {
                    return PropertyDetailView(
                      property: p,
                      state: state,
                      onMapQuery: widget.onMapQuery,
                    );
                  }
                  return FutureBuilder<Property>(
                    future: details.putIfAbsent(
                      p.id,
                      () => (state.repository as ApiRepository).detail(p.id),
                    ),
                    builder: (_, snapshot) {
                      if (snapshot.hasError) {
                        return Center(
                          child: StateMessage(
                            title: '详情加载失败',
                            detail: '${snapshot.error}',
                            retry: () => setState(() => details.remove(p.id)),
                          ),
                        );
                      }
                      if (!snapshot.hasData) {
                        return const Center(child: CircularProgressIndicator());
                      }
                      return PropertyDetailView(
                        property: snapshot.data!,
                        onMapQuery: widget.onMapQuery,
                        state: state,
                      );
                    },
                  );
                },
              ),
            ),
            bottomNavigationBar: SafeArea(
              top: false,
              minimum: const EdgeInsets.fromLTRB(20, 8, 20, 12),
              child: GlassPanel(
                radius: 20,
                padding: const EdgeInsets.fromLTRB(16, 10, 10, 10),
                child: Row(
                  children: [
                    IconButton(
                      tooltip: tr(context, '上一套'),
                      constraints: const BoxConstraints.tightFor(
                        width: 32,
                        height: 32,
                      ),
                      padding: const EdgeInsets.all(4),
                      style: IconButton.styleFrom(
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      onPressed: current > 0 ? () => show(current - 1) : null,
                      icon: const Icon(Icons.chevron_left),
                    ),
                    LText(
                      '${current + 1} / ${properties.length}',
                      style: const TextStyle(fontSize: 11),
                    ),
                    IconButton(
                      tooltip: tr(context, '下一套'),
                      constraints: const BoxConstraints.tightFor(
                        width: 32,
                        height: 32,
                      ),
                      padding: const EdgeInsets.all(4),
                      style: IconButton.styleFrom(
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      onPressed: current + 1 < properties.length
                          ? () => show(current + 1)
                          : null,
                      icon: const Icon(Icons.chevron_right),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: properties[current].locked
                            ? login
                            : widget.onMap,
                        icon: Icon(
                          properties[current].locked
                              ? Icons.lock_outline_rounded
                              : Icons.map_outlined,
                          size: 18,
                        ),
                        label: LText(
                          properties[current].locked ? '登录查看' : '查看地图',
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class FilterSheet extends StatefulWidget {
  const FilterSheet({super.key, required this.initial, this.repository});
  final Query initial;
  final ApiRepository? repository;
  @override
  State<FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<FilterSheet> {
  Map<String, dynamic>? apiOptions;
  String? optionsError;
  @override
  void initState() {
    super.initState();
    if (widget.repository != null) loadOptions();
  }

  Future<void> loadOptions() async {
    try {
      final value = await widget.repository!.options();
      if (mounted) {
        setState(() {
          apiOptions = value;
          optionsError = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => optionsError = '$e');
    }
  }

  late ListingKind kind = widget.initial.kind;
  late String status = widget.initial.status, sort = widget.initial.sort;
  late String? category = widget.initial.category,
      city = widget.initial.city,
      community = widget.initial.community,
      type = widget.initial.type;
  late int baths = widget.initial.baths, parking = widget.initial.parking;
  late final bedrooms = <int>{
    ...widget.initial.bedroomCounts,
    if (widget.initial.bedroomCounts.isEmpty && widget.initial.beds > 0)
      for (var n = widget.initial.beds.clamp(0, 5); n <= 5; n++) n,
  };
  bool bedroomsEdited = false;
  late String? openHouse = widget.initial.openHouse;
  static const houseWindows = {
    '不筛选': null,
    '今天': 'today',
    '明天': 'tomorrow',
    '七天内': 'next7Days',
    '所有': 'anyUpcoming',
  };
  late double? minimum = widget.initial.minPrice,
      maximum = widget.initial.maxPrice;

  Widget priceControl() {
    final step = kind == ListingKind.sale ? 25000.0 : 100.0;
    final defaultCap = kind == ListingKind.sale ? 5000000.0 : 20000.0;
    // The final stop means no upper bound. Keep externally supplied prices representable.
    final original = kind == widget.initial.kind
        ? widget.initial
        : const Query();
    final cap = [
      defaultCap,
      if (original.maxPrice != null) original.maxPrice! + step,
      if (original.minPrice != null) original.minPrice! + step,
    ].reduce((a, b) => a > b ? a : b);
    String price(double? amount) => amount == null
        ? tr(context, '不限')
        : '\$${MaterialLocalizations.of(context).formatDecimal(amount.round())}';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LText(
          kind == ListingKind.sale ? '售价范围（CAD）' : '租金范围（CAD）',
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        Text('${price(minimum)} — ${price(maximum)}'),
        RangeSlider(
          min: 0,
          max: cap,
          divisions: (cap / step).ceil().clamp(1, 1000),
          values: RangeValues(minimum ?? 0, maximum ?? cap),
          labels: RangeLabels(price(minimum), price(maximum)),
          onChanged: (values) => setState(() {
            minimum = values.start == 0 ? null : values.start.roundToDouble();
            maximum = values.end == cap ? null : values.end.roundToDouble();
          }),
        ),
      ],
    );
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
        LText(label, style: const TextStyle(fontWeight: FontWeight.w600)),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          children: [
            if (all)
              ChoiceChip(
                label: const LText('不限'),
                selected: selected == null,
                onSelected: (_) => setState(() => change(null)),
              ),
            ...values.map(
              (v) => ChoiceChip(
                label: LText(v),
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
            title: const LText('筛选房源'),
            trailing: TextButton(
              onPressed: () => Navigator.pop(
                context,
                Query(category: widget.initial.category),
              ),
              child: const LText('重置'),
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                if (widget.initial.latitude != null)
                  const LText('当前使用附近 5km；选择市政将改为区域搜索。'),
                choices(
                  '物业类别',
                  ['Freehold', 'Condo', 'Commercial'],
                  category,
                  (v) => category = v,
                  all: false,
                ),
                choices(
                  '交易',
                  ['出售', '出租'],
                  kind == ListingKind.sale ? '出售' : '出租',
                  (v) {
                    final next = v == '出售'
                        ? ListingKind.sale
                        : ListingKind.rent;
                    if (kind != next) {
                      kind = next;
                      minimum = maximum = null;
                    }
                  },
                  all: false,
                ),
                choices(
                  '状态',
                  ['Active', 'Sold', 'Delisted'],
                  status,
                  (v) => status = v!,
                  all: false,
                ),
                if (widget.repository != null) ...[
                  if (optionsError != null)
                    StateMessage(
                      title: '筛选字典读取失败',
                      detail: optionsError!,
                      retry: loadOptions,
                    ),
                  if (apiOptions == null && optionsError == null)
                    const LinearProgressIndicator(),
                  const LText('停车位按房源总车位数筛选。'),
                  DropdownButtonFormField<String>(
                    initialValue: type,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: tr(context, '房屋类型（API 字典）'),
                    ),
                    items: [
                      const DropdownMenuItem<String>(
                        value: null,
                        child: LText('不限'),
                      ),
                      for (final item
                          in (apiOptions?['propertyTypes'] as List? ?? []))
                        DropdownMenuItem(
                          value: item['id'] as String,
                          child: LText(
                            providedText(
                              context,
                              Map<String, String?>.from(item['label'] as Map),
                              ApiRepository.localized(item['label']),
                            ),
                          ),
                        ),
                    ],
                    onChanged: (v) => setState(() => type = v),
                  ),
                  const SizedBox(height: 20),
                ],
                if (widget.repository == null) ...[
                  TextFormField(
                    initialValue: city,
                    decoration: InputDecoration(labelText: tr(context, '一级市政')),
                    onChanged: (v) {
                      city = v.trim().isEmpty ? null : v.trim();
                      community = null;
                    },
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    key: ValueKey(city),
                    initialValue: community,
                    decoration: InputDecoration(labelText: tr(context, '二级社区')),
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
                ],
                priceControl(),
                const SizedBox(height: 20),
                const LText(
                  '卧室（多选）',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                Wrap(
                  spacing: 8,
                  children: [
                    FilterChip(
                      label: const LText('所有'),
                      selected: bedrooms.isEmpty,
                      onSelected: (_) => setState(() {
                        bedroomsEdited = true;
                        bedrooms.clear();
                      }),
                    ),
                    for (var n = 0; n <= 5; n++)
                      FilterChip(
                        label: Text(n == 5 ? '5+' : '$n'),
                        selected: bedrooms.contains(n),
                        onSelected: (on) => setState(() {
                          bedroomsEdited = true;
                          if (on) {
                            bedrooms.add(n);
                          } else {
                            bedrooms.remove(n);
                          }
                        }),
                      ),
                  ],
                ),
                const SizedBox(height: 20),
                choices(
                  '卫生间至少',
                  ['所有', '1+', '2+', '3+', '4+', '5+'],
                  baths == 0 ? '所有' : '$baths+',
                  (v) => baths = v == '所有' ? 0 : int.parse(v![0]),
                  all: false,
                ),
                choices(
                  '停车位至少',
                  ['所有', '1+', '2+', '3+', '4+', '5+'],
                  parking == 0 ? '所有' : '$parking+',
                  (v) => parking = v == '所有' ? 0 : int.parse(v![0]),
                  all: false,
                ),
                choices(
                  'Open House',
                  houseWindows.keys.toList(),
                  houseWindows.entries
                      .firstWhere((e) => e.value == openHouse)
                      .key,
                  (v) => openHouse = houseWindows[v],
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
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: FilledButton(
              key: const Key('apply-filters'),
              onPressed: () {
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
                    minPrice: minimum,
                    maxPrice: maximum,
                    beds: bedroomsEdited ? 0 : widget.initial.beds,
                    bedroomCounts: bedroomsEdited
                        ? Set.of(bedrooms)
                        : widget.initial.bedroomCounts,
                    openHouse: openHouse,
                    baths: baths,
                    parking: parking,
                    sort: sort,
                    latitude: city == null ? widget.initial.latitude : null,
                    longitude: city == null ? widget.initial.longitude : null,
                  ),
                );
              },
              child: const LText('应用筛选'),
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
  bool? selectedEnglish;
  bool get english => selectedEnglish ?? widget.state.language == 'en';
  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.fromLTRB(20, 20, 20, 128),
    children: [
      Row(
        children: [
          const Expanded(child: LText('新闻', style: TextStyle(fontSize: 28))),
          FilterChip(
            label: const LText('English'),
            selected: english,
            onSelected: (v) => setState(() => selectedEnglish = v),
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
                          LText(
                            english ? n.titleEn : n.titleZh,
                            style: const TextStyle(fontSize: 20),
                          ),
                          const SizedBox(height: 12),
                          LText(english ? n.summaryEn : n.summaryZh),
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
                            label: const LText('阅读原文'),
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
      const LText('生活工具', style: TextStyle(fontSize: 28)),
      ListTile(
        leading: const Icon(Icons.language_rounded),
        title: const LText('语言'),
        subtitle: Text(languageName(widget.state.language)),
        trailing: const LanguageMenu(),
      ),
      if (widget.state.repository is ApiRepository)
        ListTile(
          leading: const Icon(Icons.network_check),
          title: const LText('API 联调测试'),
          subtitle: LText(widget.state.dataLabel),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute<void>(
              builder: (_) => ApiTestPage(
                repository: widget.state.repository as ApiRepository,
              ),
            ),
          ),
        ),
      const SizedBox(height: 20),
      for (final item in [
        (Icons.calculate_outlined, '房贷计算'),
        (Icons.receipt_long_outlined, '土地转让税'),
        (Icons.layers_outlined, '社区边界'),
        (Icons.school_outlined, '学校排名'),
      ])
        ListTile(
          leading: Icon(item.$1),
          title: LText(item.$2),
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
      const LText('收藏', style: TextStyle(fontSize: 24)),
      const SizedBox(height: 8),
      const LText('游客收藏保存在此设备；账号同步等待 API 接入。'),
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
          return PropertyTable(
            properties: snap.data!,
            state: widget.state,
            onOpen: (p) => widget.onOpen(p, snap.data!),
          );
        },
      ),
    ],
  );
}
