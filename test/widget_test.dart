import 'package:flutter/material.dart';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:youju_ai/main.dart';
import 'package:youju_ai/ui.dart';
import 'package:youju_ai/data/app_state.dart';
import 'package:youju_ai/data/repository.dart';
import 'package:youju_ai/core/catalog.dart';
import 'package:youju_ai/data/models.dart';
import 'package:youju_ai/features/auth/login_page.dart';
import 'package:youju_ai/features/property/property_detail.dart';
import 'package:youju_ai/core/app_language.dart';
import 'package:youju_ai/features/market/recommendation_list.dart';

Future<AppState> mount(
  WidgetTester t, {
  bool mock = true,
  Size size = const Size(390, 844),
  YoujuRepository? repository,
}) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  final state = AppState(
    mock: mock,
    repository:
        repository ??
        (mock ? DevelopmentRepository() : const ApiRepository(ApiClient())),
  );
  if (mock) {
    await t.runAsync(() => state.repository.config());
  }
  await t.pumpWidget(YoujuApp(state: state));
  await t.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 300)),
  );
  await t.pump(const Duration(milliseconds: 300));
  await t.pumpAndSettle();
  return state;
}

void main() {
  testWidgets(
    'market search opens a dedicated result page without a mode selector',
    (t) async {
      await mount(t);
      await t.tap(find.byTooltip('搜索市场'));
      await t.pumpAndSettle();
      final input = find.byKey(const Key('market-search-input'));
      expect(input, findsOneWidget);
      await t.enterText(input, 'Toronto');
      await t.tap(find.byTooltip('搜索'));
      await t.pumpAndSettle();
      expect(find.byKey(const Key('recommendation-results')), findsOneWidget);
      expect(find.text('ListingId 搜索待后端支持'), findsNothing);
      expect(find.byType(SegmentedButton<bool>), findsNothing);
      expect(t.takeException(), isNull);
    },
  );
  testWidgets(
    'known zero facts remain, null facts disappear and icon centers align',
    (t) async {
      final p = Property(
        id: 'facts',
        address: 'Example',
        area: 'Toronto · Downtown',
        price: 1,
        beds: 0,
        baths: 0,
        sqft: 0,
        kind: ListingKind.sale,
        type: 'Condo',
        image: '',
        longitude: 0,
        latitude: 0,
        detailFacts: const {'卧室': '0', '卫生间': '2.5', '车库': '—', '停车位': '0'},
      );
      expect(propertyFacts(p).map((f) => '${f.label}:${f.value}'), [
        '卧室:0',
        '卫生间:2.5',
        '停车位:0',
      ]);
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(width: 350, child: PropertyFactIcons(property: p)),
          ),
        ),
      );
      expect(find.byIcon(Icons.garage_outlined), findsNothing);
      expect(find.text('0'), findsNWidgets(2));
      expect(
        t.getCenter(find.byIcon(Icons.bed_outlined)).dy,
        t.getCenter(find.byIcon(Icons.local_parking_outlined)).dy,
      );
      expect(
        t.getCenter(find.byIcon(Icons.bed_outlined)).dy,
        t.getCenter(find.byIcon(Icons.bathtub_outlined)).dy,
      );
      expect(t.takeException(), isNull);
    },
  );
  testWidgets(
    'large gradient card fits fractional baths and fact grid on narrow screens',
    (t) async {
      t.view.physicalSize = const Size(320, 720);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      final state = AppState(mock: true, repository: DevelopmentRepository());
      final p = Property(
        id: 'grid',
        address: 'A long property address',
        area: 'Toronto · Downtown',
        price: 500000,
        beds: 3,
        baths: 2,
        sqft: 0,
        kind: ListingKind.sale,
        type: 'Condo Apartment',
        image: '',
        longitude: 0,
        latitude: 0,
        detailFacts: const {'卧室': '3', '卫生间': '2.5', '车库': '0', '停车位': '1'},
      );
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: LargePropertyCard(
                  property: p,
                  state: state,
                  onOpen: () {},
                ),
              ),
            ),
          ),
        ),
      );
      expect(find.text('2.5'), findsOneWidget);
      expect(find.text('0+1'), findsOneWidget);
      expect(find.byType(PropertyImageBadges), findsNothing);
      expect(t.takeException(), isNull);
    },
  );
  testWidgets(
    'recommendation arrow opens larger list, pull refreshes, nearby stays at four',
    (t) async {
      final repo = _FeedRepository();
      await mount(t, repository: repo);
      await t.tap(find.byKey(const Key('recommendation-more-active')));
      await t.pumpAndSettle();
      expect(find.byType(RecommendationListPage), findsOneWidget);
      expect(find.byKey(const Key('recommendation-results')), findsOneWidget);
      final card = find
          .descendant(
            of: find.byType(RecommendationListPage),
            matching: find.byType(LargePropertyCard),
          )
          .first;
      expect(t.getSize(card).width, greaterThan(300));
      final calls = repo.calls;
      await t.fling(
        find.byKey(const Key('recommendation-results')),
        const Offset(0, 500),
        1000,
      );
      await t.pumpAndSettle();
      expect(repo.calls, greaterThan(calls));
      await t.tap(find.byType(BackButton).first);
      await t.pumpAndSettle();
      await t.scrollUntilVisible(
        find.byKey(const Key('nearby-list-edge')),
        350,
        scrollable: find
            .descendant(
              of: find.byKey(const PageStorageKey('market-scroll')),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('nearby-list-edge')),
          matching: find.byType(PropertyTableRow),
        ),
        findsNWidgets(4),
      );
      expect(
        find.byKey(const Key('nearby-category-house-rent')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('nearby-category-condo-rent')),
        findsOneWidget,
      );
      expect(t.takeException(), isNull);
    },
  );
  testWidgets(
    'market sectors query only matching categories and keep buy/rent',
    (t) async {
      final filters = <Map<String, dynamic>>[];
      final repository = ApiRepository(
        ApiClient(
          baseUrl: 'https://unit.invalid',
          transport: MockClient((request) async {
            if (request.method == 'POST') {
              final body = jsonDecode(request.body) as Map;
              filters.add(
                Map<String, dynamic>.from(body['selection']['filters'] as Map),
              );
            }
            return http.Response(
              jsonEncode(
                request.url.path == '/v1/app-config'
                    ? {
                        'propertyClusterThreshold': 20,
                        'schoolClusterThreshold': null,
                      }
                    : {
                        'items': [],
                        'page': {'hasMore': false, 'nextCursor': null},
                      },
              ),
              200,
            );
          }),
        ),
      );
      await mount(t, mock: false, repository: repository);
      expect(filters, isNotEmpty);
      expect(
        filters.every((f) => ['Freehold', 'Condo'].contains(f['category'])),
        true,
      );
      expect(
        filters.any(
          (f) => f['category'] == 'Condo' && f['transaction'] == 'rent',
        ),
        true,
      );
      filters.clear();
      double titleSize(String label) => DefaultTextStyle.of(
        t.element(
          find.descendant(
            of: find.byKey(const Key('market-sector-tabs')),
            matching: find.text(label),
          ),
        ),
      ).style.fontSize!;
      expect(titleSize('住宅'), 29);
      expect(titleSize('商业'), 18);
      await t.tap(
        find.descendant(
          of: find.byKey(const Key('market-sector-tabs')),
          matching: find.text('商业'),
        ),
      );
      await t.pump();
      await t.pump(const Duration(milliseconds: 100));
      expect(titleSize('商业'), greaterThan(18));
      expect(titleSize('商业'), lessThan(29));
      await t.pumpAndSettle();
      expect(titleSize('商业'), 29);
      expect(titleSize('住宅'), 18);
      expect(filters, isNotEmpty);
      expect(filters.every((f) => f['category'] == 'Commercial'), true);
      expect(filters.map((f) => f['transaction']).toSet(), {'sale', 'rent'});
      expect(
        find.byKey(const Key('market-category-commercial-sale')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('market-category-commercial-rent')),
        findsOneWidget,
      );
      expect(find.text('学区房源'), findsNothing);
      expect(find.text('公寓出售'), findsNothing);
      filters.clear();
      await t.drag(
        find.byKey(const Key('market-sector-commercial')),
        const Offset(150, 0),
      );
      await t.pumpAndSettle();
      expect(titleSize('住宅'), 29);
      expect(
        filters.every((f) => ['Freehold', 'Condo'].contains(f['category'])),
        true,
      );
      filters.clear();
      await t.drag(
        find.byKey(const Key('market-sector-residential')),
        const Offset(-150, 0),
      );
      await t.pumpAndSettle();
      expect(titleSize('商业'), 29);
      expect(filters, isNotEmpty);
      expect(filters.every((f) => f['category'] == 'Commercial'), true);
      expect(t.takeException(), isNull);
    },
  );
  test('detail price grouping preserves precision, currency and period', () {
    expect(
      detailPriceLabel('CAD 1234567.123456 / week'),
      'CAD 1,234,567.123456 / week',
    );
    expect(detailPriceLabel(r'$799,000'), r'$799,000');
    expect(detailPriceLabel('价格待提供'), '价格待提供');
  });
  setUp(
    () => SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty(),
  );
  testWidgets(
    'launch opens market; real mode fails closed without synthetic listings',
    (t) async {
      await mount(t, mock: false);
      expect(
        t
            .widget<GlassNavigationBar>(find.byType(GlassNavigationBar))
            .selectedIndex,
        2,
      );
      expect(find.text('暂时无法加载市场'), findsOneWidget);
      expect(find.byType(PropertyCard), findsNothing);
      expect(find.textContaining('DEVELOPMENT MOCK'), findsNothing);
    },
  );
  testWidgets('five tabs fit small mobile viewport', (t) async {
    await mount(t, size: const Size(320, 640));
    for (final label in ['Agent', '地图', '市场', '新闻', '工具/收藏']) {
      await t.tap(
        find.descendant(
          of: find.byType(GlassNavigationBar),
          matching: find.text(label),
        ),
      );
      await t.pumpAndSettle();
      expect(t.takeException(), isNull, reason: label);
    }
  });
  testWidgets('theme persists and keeps market selected', (t) async {
    final state = await mount(t);
    await t.tap(find.byTooltip('外观'));
    await t.pumpAndSettle();
    await t.tap(find.text('深色'));
    await t.pumpAndSettle();
    expect(state.theme, ThemeMode.dark);
    expect(
      t
          .widget<GlassNavigationBar>(find.byType(GlassNavigationBar))
          .selectedIndex,
      2,
    );
    await state.flush();
    final restored = AppState(repository: DevelopmentRepository(), mock: true);
    await restored.restore();
    expect(restored.theme, ThemeMode.dark);
  });
  testWidgets(
    'language menu switches English and Traditional and persists selection',
    (t) async {
      final state = await mount(t, repository: _LockedOnlyRepository());
      await t.tap(find.byKey(const Key('language-menu')));
      await t.pumpAndSettle();
      await t.tap(find.text('English'));
      await t.pumpAndSettle();
      expect(state.language, 'en');
      expect(find.text('Browse'), findsOneWidget);
      expect(find.text('Market'), findsWidgets);
      await t.tap(find.byKey(const Key('nav-4')));
      await t.pumpAndSettle();
      expect(find.text('Language'), findsOneWidget);
      await t.tap(find.byKey(const Key('language-menu')));
      await t.pumpAndSettle();
      await t.tap(find.text('繁體中文'));
      await t.pumpAndSettle();
      expect(find.text('語言'), findsOneWidget);
      expect(find.text('學校排名'), findsOneWidget);
      expect(t.takeException(), isNull);
      await state.flush();
      final restored = AppState(
        repository: DevelopmentRepository(),
        mock: true,
      );
      await restored.restore();
      expect(restored.language, 'zh-Hant');
    },
  );
  testWidgets(
    'detail sections expose grouped fields and provided English description',
    (t) async {
      t.view.physicalSize = const Size(760, 1100);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      final state = AppState(mock: true, repository: DevelopmentRepository());
      final p = ApiRepository.decodeProperty({
        'id': 'detail-i18n-test',
        'access': 'public',
        'transaction': 'sale',
        'price': {'amount': '750000.00', 'currency': 'CAD', 'period': null},
        'address': 'Test address',
        'municipality': {'id': 'm', 'name': 'Toronto'},
        'community': null,
        'bedrooms': 3.0,
        'bathrooms': 2.5,
        'garageSpaces': null,
        'parkingSpaces': 1,
        'status': 'Active',
        'category': 'Freehold',
        'propertyType': {
          'id': 'pt',
          'label': {'zh': '独立屋', 'en': 'Detached'},
        },
        'photos': [],
        'location': {'latitude': 43.65, 'longitude': -79.38},
        'source': {
          'provider': 'Test fixtures',
          'asOf': '2026-11-30T22:00:00-05:00',
          'referenceUrl': null,
        },
        'description': {'zh': '中文描述', 'en': 'English description from API'},
      });
      await t.pumpWidget(
        LanguageScope(
          language: 'en',
          onChanged: (_) {},
          child: MaterialApp(
            home: PropertyPage(
              properties: [p],
              initial: 0,
              state: state,
              onMap: () {},
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(find.text('English description from API'), findsOneWidget);
      await t.ensureVisible(find.text('Property', skipOffstage: false).first);
      await t.tap(find.widgetWithText(Tab, 'Property'));
      await t.pumpAndSettle();
      expect(find.text('Property information'), findsOneWidget);
      expect(
        t.getTopLeft(find.text('Property category')).dy,
        closeTo(t.getTopLeft(find.text('Property type').last).dy, 1),
      );
      expect(find.widgetWithText(Tab, 'Listing'), findsNothing);
      expect(find.widgetWithText(Tab, 'Location & source'), findsNothing);
      expect(find.text('Location'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );
  testWidgets(
    'locked market row opens login directly and favorites stay compact',
    (t) async {
      final state = await mount(t, repository: _LockedOnlyRepository());
      expect(find.text('登录以查看房源'), findsNothing);
      final label = find.byType(LoginLabel).first;
      await t.ensureVisible(label);
      await t.tap(label);
      await t.pumpAndSettle();
      expect(find.byType(LoginPage), findsOneWidget);
      expect(find.byType(PropertyPage), findsNothing);
      await t.tap(find.text('继续浏览'));
      await t.pumpAndSettle();
      state.toggle(DevelopmentRepository.catalog.last);
      await state.flush();
      await t.tap(find.byKey(const Key('nav-4')));
      await t.pumpAndSettle();
      expect(find.byType(PropertyCard), findsNothing);
      expect(find.byType(PropertyTableRow), findsOneWidget);
      expect(t.getSize(find.byType(PropertyTableRow)).height, lessThan(125));
    },
  );
  testWidgets('empty state fills available width and centers its title', (
    t,
  ) async {
    await t.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Padding(
            padding: EdgeInsets.symmetric(horizontal: 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [StateMessage(title: '暂无已发布的推荐模块', detail: '等待后台配置')],
            ),
          ),
        ),
      ),
    );
    expect(
      t.getCenter(find.text('暂无已发布的推荐模块')).dx,
      closeTo(t.view.physicalSize.width / t.view.devicePixelRatio / 2, 1),
    );
  });
  testWidgets(
    'detail gallery stays bounded; map footer and result navigation work',
    (t) async {
      t.view.physicalSize = const Size(390, 844);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      final state = AppState(mock: true, repository: DevelopmentRepository());
      var mapClicks = 0;
      await t.pumpWidget(
        MaterialApp(
          home: PropertyPage(
            properties: [
              demoProperties.first,
              DevelopmentRepository.catalog.last,
            ],
            initial: 0,
            state: state,
            onMap: () => mapClicks++,
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(
        t.getSize(find.byKey(const Key('detail-gallery'))).height,
        lessThanOrEqualTo(300),
      );
      expect(find.byKey(const Key('detail-price')), findsOneWidget);
      expect(find.text('1 / 2'), findsOneWidget);
      await t.tap(find.widgetWithText(FilledButton, '查看地图'));
      expect(mapClicks, 1);
      await t.tap(find.byTooltip('下一套'));
      await t.pumpAndSettle();
      expect(find.text('2 / 2'), findsOneWidget);
      expect(find.byKey(const Key('detail-price')), findsNothing);
      expect(find.byType(LockedListingSurface), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );
  for (final width in [390.0, 600.0]) {
    testWidgets('nearby title, tabs and list share outer edges at $width', (
      t,
    ) async {
      await mount(
        t,
        repository: _LockedOnlyRepository(),
        size: Size(width, 1000),
      );
      await t.scrollUntilVisible(
        find.byKey(const Key('nearby-list-edge')),
        350,
        scrollable: find
            .descendant(
              of: find.byKey(const PageStorageKey('market-scroll')),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      final heading = t.getRect(find.byKey(const Key('nearby-heading-edge')));
      final tabs = t.getRect(find.byKey(const Key('nearby-tabs-edge')));
      final list = t.getRect(find.byKey(const Key('nearby-list-edge')));
      expect(list.left, closeTo(heading.left, .1));
      expect(list.right, closeTo(heading.right, .1));
      expect(tabs.left, closeTo(list.left, .1));
      expect(tabs.right, closeTo(list.right, .1));
      final imageFrame = t.getRect(
        find.descendant(
          of: find.byKey(const Key('nearby-list-edge')),
          matching: find.byKey(const ValueKey('locked-image-demo-locked')),
        ),
      );
      expect(list.bottom - imageFrame.bottom, greaterThanOrEqualTo(28));
      expect(
        list.left,
        closeTo((width - (width > 560 ? 560 : width)) / 2 + 20, .1),
      );
    });
  }
  testWidgets(
    'locked listing never renders confidential fields even if supplied',
    (t) async {
      final state = AppState(mock: true, repository: DevelopmentRepository());
      const secret = Property(
        id: 'restricted',
        address: 'SECRET ADDRESS',
        area: 'SECRET AREA',
        price: 999999,
        beds: 9,
        baths: 9,
        sqft: 9999,
        kind: ListingKind.sale,
        type: 'SECRET TYPE',
        image: 'https://secret.example/photo',
        longitude: 0,
        latitude: 0,
        locked: true,
      );
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PropertyCard(property: secret, state: state, onOpen: () {}),
          ),
        ),
      );
      expect(find.textContaining('SECRET'), findsNothing);
      expect(find.byType(Image), findsNothing);
      expect(find.byType(LockedListingSurface), findsOneWidget);
      await t.tap(find.byTooltip('收藏房源'));
      await t.pumpAndSettle();
      await t.tap(find.byType(CheckboxListTile).first);
      await t.tap(find.byKey(const Key('watchlist-save')));
      await t.pumpAndSettle();
      await state.flush();
      final restored = AppState(
        mock: true,
        repository: DevelopmentRepository(),
      );
      await restored.restore();
      expect(restored.favorites, contains('restricted'));
    },
  );
  testWidgets(
    'Agent drawer restores local prompts without pretending API reply',
    (t) async {
      final state = await mount(t);
      await t.tap(
        find.descendant(
          of: find.byType(GlassNavigationBar),
          matching: find.text('Agent'),
        ),
      );
      await t.pumpAndSettle();
      await t.tap(find.text('Toronto 百万以内'));
      await t.pumpAndSettle();
      expect(find.textContaining('未执行 AI 推理'), findsOneWidget);
      await state.flush();
      final restored = AppState(
        mock: true,
        repository: DevelopmentRepository(),
      );
      await restored.restore();
      expect(restored.conversations.single.messages, ['Toronto 百万以内']);
      await t.tap(find.byTooltip('对话历史'));
      await t.pumpAndSettle();
      expect(find.text('对话历史 · 保存在此设备'), findsOneWidget);
    },
  );
  testWidgets(
    'curated modules show on launch without choosing a search preset',
    (t) async {
      await mount(t);
      expect(find.byType(PropertyCarousel), findsOneWidget);
      expect(find.text('为你推荐'), findsOneWidget);
      expect(find.text(r'$649,000'), findsWidgets);
      expect(
        find.byKey(const Key('market-category-condo-sale')),
        findsOneWidget,
      );
      expect(find.text('城市公寓'), findsWidgets);
      expect(find.byType(SmallPropertyCard), findsWidgets);
    },
  );
  testWidgets('navigation selection animates between destinations', (t) async {
    await mount(t);
    final before = t
        .getTopLeft(find.byKey(const Key('navigation-selection')))
        .dx;
    await t.tap(find.byKey(const Key('nav-1')));
    await t.pump();
    await t.pump(const Duration(milliseconds: 100));
    final during = t
        .getTopLeft(find.byKey(const Key('navigation-selection')))
        .dx;
    await t.pumpAndSettle();
    final after = t
        .getTopLeft(find.byKey(const Key('navigation-selection')))
        .dx;
    expect(before, greaterThan(during));
    expect(during, greaterThan(after));
  });
  testWidgets(
    'Agent history pushes the full foreground and supports edge swipe',
    (t) async {
      await mount(t);
      await t.tap(find.byKey(const Key('nav-0')));
      await t.pumpAndSettle();
      final panel = find.byKey(const Key('agent-moving-surface'));
      expect(t.getTopLeft(panel).dx, 0);
      await t.tap(find.byTooltip('对话历史'));
      await t.pumpAndSettle();
      expect(t.getTopLeft(panel).dx, greaterThan(250));
      expect(find.byType(Drawer), findsNothing);
      await t.tapAt(Offset(t.getTopLeft(panel).dx + 20, 100));
      await t.pumpAndSettle();
      expect(t.getTopLeft(panel).dx, 0);
      await t.dragFrom(const Offset(2, 250), const Offset(280, 0));
      await t.pumpAndSettle();
      expect(t.getTopLeft(panel).dx, greaterThan(250));
    },
  );
  testWidgets(
    'Agent input expands and stays above keyboard without duplicate inset',
    (t) async {
      await mount(t, size: const Size(320, 640));
      await t.tap(find.byKey(const Key('nav-0')));
      await t.pumpAndSettle();
      final composer = find.byKey(const Key('agent-composer'));
      final idle = t.getSize(composer).height;
      expect(idle, greaterThan(85));
      await t.tap(find.byKey(const Key('agent-input')));
      t.view.viewInsets = const FakeViewPadding(bottom: 280);
      addTearDown(t.view.resetViewInsets);
      await t.pumpAndSettle();
      expect(t.getSize(composer).height, greaterThan(idle));
      expect(t.getBottomLeft(composer).dy, lessThanOrEqualTo(360));
      expect(find.byType(GlassNavigationBar), findsNothing);
      expect(t.takeException(), isNull);
    },
  );
}

class _LockedOnlyRepository extends DevelopmentRepository {
  @override
  Future<AppConfig> config() async => const AppConfig();
  @override
  Future<List<Property>> properties(Query q) async => [
    DevelopmentRepository.catalog.last,
  ];
}

class _FeedRepository extends DevelopmentRepository {
  int calls = 0;
  @override
  Future<AppConfig> config() async => const AppConfig();
  @override
  Future<List<Property>> properties(Query q) async {
    calls++;
    return List.generate(
      6,
      (i) => Property(
        id: '${q.category}-${q.kind}-${q.status}-$i',
        address: 'Test address $i',
        area: 'Test',
        price: 100000 + i,
        beds: 2,
        baths: 1,
        sqft: 0,
        kind: q.kind,
        type: 'Test',
        image: '',
        longitude: 0,
        latitude: 0,
        category: q.category ?? 'Freehold',
        status: q.status,
      ),
    );
  }
}
