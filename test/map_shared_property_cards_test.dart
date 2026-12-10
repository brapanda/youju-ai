import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:youju_ai/core/catalog.dart';
import 'package:youju_ai/data/app_state.dart';
import 'package:youju_ai/data/models.dart';
import 'package:youju_ai/data/repository.dart';
import 'package:youju_ai/features/map/property_map.dart';
import 'package:youju_ai/features/map/map_property_cards.dart';
import 'package:youju_ai/widgets/property_cards/property_cards.dart';
import 'property_detail_v11_test.dart' as fixture;

void main() {
  setUp(
    () => SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty(),
  );
  testWidgets(
    'Map property results use shared compact cards and dismiss before detail callback',
    (t) async {
      final p = ApiRepository.decodeProperty(fixture.detail());
      final state = AppState(repository: DevelopmentRepository(), mock: true);
      addTearDown(state.dispose);
      String? opened;
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PropertyMap(
              properties: [p],
              query: const Query(),
              config: const AppConfig(),
              state: state,
              schools: false,
              onOpen: (property) => opened = property.id,
              onSchoolProperties: (_) {},
            ),
          ),
        ),
      );
      await t.tap(find.byType(ActionChip).first);
      await t.pumpAndSettle();
      expect(find.byType(MapPropertyResults), findsOneWidget);
      expect(find.byType(PropertyTableRow), findsOneWidget);
      final sheet = t.getRect(find.byType(MapResultSheet));
      final card = t.getRect(find.byType(PropertyTableRow));
      expect(sheet.bottom - card.bottom, lessThan(32));
      expect(find.text(r'$380,000'), findsOneWidget);
      expect(find.text('4+2'), findsOneWidget);
      expect(find.textContaining('TEST-M-001'), findsOneWidget);
      await t.tap(find.text('Acceptance address'));
      await t.pumpAndSettle();
      expect(opened, p.id);
      expect(find.byType(MapPropertyResults), findsNothing);
      expect(t.takeException(), isNull);
    },
  );
  testWidgets('Map selected card favorites use the shared watchlist flow', (
    t,
  ) async {
    final p = ApiRepository.decodeProperty(fixture.detail());
    final state = AppState(repository: DevelopmentRepository(), mock: true);
    addTearDown(state.dispose);
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MapSelectedPropertyCard(
            property: p,
            state: state,
            onOpen: () {},
          ),
        ),
      ),
    );
    expect(find.byType(PropertyTableRow), findsOneWidget);
    await t.tap(find.byType(FavoriteButton));
    await t.pumpAndSettle();
    await t.tap(find.byType(CheckboxListTile).first);
    await t.tap(find.byKey(const Key('watchlist-save')));
    await t.pumpAndSettle();
    expect(state.favorites, contains(p.id));
    expect(t.widget<Icon>(find.byIcon(Icons.favorite)).color, Colors.red);
    expect(t.takeException(), isNull);
    await state.flush();
  });
  testWidgets(
    'Map selected locked card never renders confidential values and retains onOpen',
    (t) async {
      const p = Property(
        id: 'locked',
        address: 'SECRET ADDRESS',
        area: 'SECRET AREA',
        price: 987654,
        beds: 9,
        baths: 8,
        sqft: 1000,
        kind: ListingKind.sale,
        type: 'SECRET TYPE',
        image: 'https://secret.invalid/image.jpg',
        latitude: 1,
        longitude: 1,
        locked: true,
        ampProperty: {'ClosePrice': 999, 'ListingId': 'SECRET MLS'},
      );
      final state = AppState(repository: DevelopmentRepository(), mock: true);
      addTearDown(state.dispose);
      var opened = false;
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MapSelectedPropertyCard(
              property: p,
              state: state,
              onOpen: () => opened = true,
            ),
          ),
        ),
      );
      expect(find.byType(LockedListingSurface), findsOneWidget);
      expect(find.textContaining('SECRET'), findsNothing);
      expect(find.byType(PropertyPhoto), findsNothing);
      await t.tap(find.byType(LoginLabel));
      await t.pumpAndSettle();
      expect(opened, isTrue);
      expect(t.takeException(), isNull);
    },
  );
  for (final scale in [1.0, 1.8]) {
    testWidgets(
      'Compact price-to-address gap stays 2px independent of favorite height scale=$scale',
      (t) async {
        final p = ApiRepository.decodeProperty(fixture.detail());
        final state = AppState(repository: DevelopmentRepository(), mock: true);
        addTearDown(state.dispose);
        await t.pumpWidget(
          MaterialApp(
            home: MediaQuery(
              data: MediaQueryData(textScaler: TextScaler.linear(scale)),
              child: Scaffold(
                body: SingleChildScrollView(
                  child: SizedBox(
                    width: 320,
                    child: PropertyTableRow(
                      property: p,
                      state: state,
                      onOpen: () {},
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        final price = t.getRect(find.byType(ListingPrice)),
            address = t.getRect(find.byType(AdaptiveListingAddress));
        expect(address.top - price.bottom, closeTo(2, .01));
        expect(
          t.getRect(find.byType(FavoriteButton)).overlaps(address),
          isFalse,
        );
        expect(t.takeException(), isNull);
      },
    );
  }
}
