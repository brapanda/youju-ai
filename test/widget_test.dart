import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:youju_ai/main.dart';
import 'package:youju_ai/ui.dart';
import 'package:youju_ai/data/app_state.dart';
import 'package:youju_ai/data/repository.dart';
import 'package:youju_ai/core/catalog.dart';

Future<AppState> mount(
  WidgetTester t, {
  bool mock = true,
  Size size = const Size(390, 844),
}) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  final state = AppState(
    mock: mock,
    repository: mock
        ? DevelopmentRepository()
        : const ApiRepository(ApiClient()),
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
  setUp(
    () => SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty(),
  );
  testWidgets(
    'launch opens market; real mode fails closed without synthetic listings',
    (t) async {
      await mount(t, mock: false);
      expect(
        t.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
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
          of: find.byType(NavigationBar),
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
      t.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
      2,
    );
    await state.flush();
    final restored = AppState(repository: DevelopmentRepository(), mock: true);
    await restored.restore();
    expect(restored.theme, ThemeMode.dark);
  });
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
      expect(find.byType(LockedPanel), findsOneWidget);
      await t.tap(find.byTooltip('收藏房源'));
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
          of: find.byType(NavigationBar),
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
}
