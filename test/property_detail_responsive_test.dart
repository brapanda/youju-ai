import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:youju_ai/core/app_language.dart';
import 'package:youju_ai/data/app_state.dart';
import 'package:youju_ai/data/repository.dart';
import 'package:youju_ai/features/property/detail_data.dart';
import 'package:youju_ai/features/property/property_detail.dart';
import 'package:youju_ai/widgets/glass.dart';
import 'property_detail_v11_test.dart' as fixture;

Map<String, dynamic> withLand() {
  final raw = fixture.detail();
  raw['ampProperty'] = <String, dynamic>{
    ...raw['ampProperty'] as Map,
    'LotWidth': 0,
    'LotDepth': 100.5,
    'LotShape': ['Irregular'],
    'LotSizeUnits': ['Feet'],
    'LotSizeArea': null,
    'GarageParkingSpaces': '0',
    'LinkYN': false,
    'RentIncludes': ['Heat', 'Water'],
  };
  return raw;
}

void main() {
  setUp(
    () => SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty(),
  );
  test(
    'contract 1.2 keeps real land, garage zero and false; hides missing land',
    () {
      final p = ApiRepository.decodeProperty(withLand());
      final d = DetailData(p);
      expect(d.groups['土地资料']?['土地宽度'], '0');
      expect(d.groups['土地资料']?['土地进深'], '100.5');
      expect(d.groups['土地资料']?.containsKey('土地面积'), isFalse);
      expect(d.groups['建筑资料']?['连接建筑'], 'No');
      expect(d.get('GarageParkingSpaces'), '0');
      expect(p.includedUtilities, ['Heat', 'Water']);
      expect(
        DetailData(
          ApiRepository.decodeProperty(fixture.detail()),
        ).groups.containsKey('土地资料'),
        isFalse,
      );
      expect(translateLabel('Forced Air', 'zh-Hans'), '强制送风');
      expect(translateLabel('Hardwood Floor', 'zh-Hant'), '硬木地板');
      expect(translateLabel('土地进深', 'en'), 'Lot depth');
    },
  );
  for (final (width, language, scale) in [
    (320.0, 'zh-Hans', 1.0),
    (390.0, 'zh-Hant', 1.35),
    (760.0, 'en', 1.2),
  ]) {
    testWidgets('details fit $width / $language at text scale $scale', (
      t,
    ) async {
      t.view.physicalSize = Size(width, 1000);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      final p = ApiRepository.decodeProperty(withLand());
      await t.pumpWidget(
        LanguageScope(
          language: language,
          onChanged: (_) {},
          child: MaterialApp(
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(scale)),
              child: child!,
            ),
            home: Scaffold(
              body: PropertyDetailView(
                property: p,
                state: AppState(
                  repository: const ApiRepository(ApiClient()),
                  mock: false,
                ),
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      if (width < 500) {
        final row = find.byKey(const ValueKey('detail-inline-房源编号'));
        expect(row, findsOneWidget);
        final label = find
            .descendant(of: row, matching: find.byType(Text))
            .first;
        final value = find.descendant(
          of: row,
          matching: find.byType(SelectableText),
        );
        expect(t.getTopLeft(label).dx, lessThan(t.getTopLeft(value).dx));
      }
      final propertyTab = find.widgetWithText(
        Tab,
        translateLabel('房屋属性', language),
      );
      await t.ensureVisible(propertyTab);
      await t.tap(propertyTab);
      await t.pumpAndSettle();
      expect(find.text(translateLabel('土地资料', language)), findsOneWidget);
      final roomsTab = find.widgetWithText(Tab, translateLabel('房间', language));
      await t.ensureVisible(roomsTab);
      await t.tap(roomsTab);
      await t.pumpAndSettle();
      expect(
        find.ancestor(
          of: find.byKey(const Key('rooms-unified-table')),
          matching: find.byType(GlassPanel),
        ),
        findsOneWidget,
      );
      expect(
        find.ancestor(
          of: find.text('Original public remarks.'),
          matching: find.byType(GlassPanel),
        ),
        findsOneWidget,
      );
      expect(t.takeException(), isNull);
    });
  }
}
