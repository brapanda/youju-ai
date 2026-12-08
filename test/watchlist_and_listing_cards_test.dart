import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:youju_ai/data/app_state.dart';
import 'package:youju_ai/data/repository.dart';
import 'package:youju_ai/features/property/detail_data.dart';
import 'package:youju_ai/ui.dart';
import 'package:youju_ai/core/app_language.dart';
import 'property_detail_v11_test.dart' as fixture;

void main() {
  setUp(
    () => SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty(),
  );
  test('watchlist names handle existing suffixes and case collisions', () {
    expect(uniqueWatchlistName(' Homes ', ['homes', 'Homes (1)']), 'Homes (2)');
  });
  test('parking keeps three distinct values and dates use calendar days', () {
    final raw = fixture.detail();
    raw['ampProperty'] = <String, dynamic>{
      ...raw['ampProperty'] as Map,
      'GarageParkingSpaces': '1',
      'ParkingSpaces': 2,
      'ParkingTotal': 3,
      'GarageType': 'Attached',
      'ListingContractDate': '2026-11-01',
      'CloseDate': '2026-11-20',
    };
    var p = ApiRepository.decodeProperty(raw);
    expect(DetailData(p).parkingMetric, '3 (1+2)');
    expect(DetailData(p).overview['停车位'], contains('Garage 1'));
    expect(DetailData(p).overview['停车位'], contains('Parking 2'));
    expect(DetailData(p).overview['停车位'], contains('Total 3'));
    expect(DetailData(p).overview.containsKey('总停车位'), isFalse);
    expect(listingDateCaption(p, DateTime(2026, 12, 6)), '19');
    (raw['ampProperty'] as Map)['CloseDate'] = '2026-12-01';
    expect(
      listingDateCaption(
        ApiRepository.decodeProperty(raw),
        DateTime(2026, 12, 6),
      ),
      '2026-12-01',
    );
    (raw['ampProperty'] as Map).addAll(<String, dynamic>{
      'GarageParkingSpaces': '0',
      'ParkingSpaces': 0,
      'ParkingTotal': 0,
    });
    expect(DetailData(ApiRepository.decodeProperty(raw)).parkingMetric, '0');
    (raw['ampProperty'] as Map).addAll(<String, dynamic>{
      'GarageParkingSpaces': null,
      'ParkingSpaces': null,
      'ParkingTotal': 0,
    });
    raw['garageSpaces'] = null;
    raw['parkingSpaces'] = null;
    expect(DetailData(ApiRepository.decodeProperty(raw)).parkingMetric, '0');
  });
  testWidgets('detail top actions and footer fit narrow English screens', (
    t,
  ) async {
    t.view.physicalSize = const Size(320, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final p = ApiRepository.decodeProperty(fixture.detail());
    await t.pumpWidget(
      LanguageScope(
        language: 'en',
        onChanged: (_) {},
        child: MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(1.35)),
            child: child!,
          ),
          home: PropertyPage(
            properties: [p],
            initial: 0,
            state: AppState(repository: DevelopmentRepository(), mock: true),
            onMap: () {},
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.byTooltip('Search Market'), findsOneWidget);
    expect(find.byTooltip('Share property'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
  testWidgets(
    'watchlist selection stages changes, resolves duplicate folders and persists multi-select',
    (t) async {
      final state = AppState(
        repository: const ApiRepository(ApiClient()),
        mock: false,
      );
      final p = ApiRepository.decodeProperty(fixture.detail());
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: FavoriteButton(property: p, state: state),
          ),
        ),
      );
      Future<void> createFolder() async {
        await t.tap(find.byKey(const Key('watchlist-create')));
        await t.pumpAndSettle();
        await t.enterText(find.byKey(const Key('watchlist-name')), 'Homes');
        await t.tap(find.widgetWithText(FilledButton, '创建'));
        await t.pumpAndSettle();
      }

      await t.tap(find.byTooltip('收藏房源'));
      await t.pumpAndSettle();
      await createFolder();
      expect(state.favorites, isEmpty);
      await t.tap(find.byKey(const Key('watchlist-save')));
      await t.pumpAndSettle();
      expect(state.favorites, contains(p.id));
      await t.tap(find.byTooltip('取消收藏'));
      await t.pumpAndSettle();
      await createFolder();
      expect(find.text('Homes (1)'), findsOneWidget);
      await t.tap(find.byType(CheckboxListTile).first);
      await t.tap(find.byKey(const Key('watchlist-save')));
      await t.pumpAndSettle();
      await state.flush();
      final restored = AppState(
        repository: const ApiRepository(ApiClient()),
        mock: false,
      );
      await restored.restore();
      expect(
        restored.watchlists.where((folder) => folder.ids.contains(p.id)).length,
        3,
      );
      await t.tap(find.byTooltip('取消收藏'));
      await t.pumpAndSettle();
      await t.tap(find.byType(CheckboxListTile).first);
      await t.tap(find.widgetWithText(OutlinedButton, '取消'));
      await t.pumpAndSettle();
      expect(state.watchlists.first.ids, contains(p.id));
      expect(t.takeException(), isNull);
    },
  );
}
