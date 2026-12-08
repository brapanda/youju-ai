import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:youju_ai/data/app_state.dart';
import 'package:youju_ai/data/repository.dart';
import 'package:youju_ai/features/property/detail_data.dart';
import 'package:youju_ai/ui.dart';

Map<String, dynamic> response(String name) =>
    jsonDecode(
          File(
            'docs/api-evidence/handoff3/$name-response.json',
          ).readAsStringSync(),
        )
        as Map<String, dynamic>;
void main() {
  setUp(
    () => SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty(),
  );
  test('1.5 real response fields survive all public search scenarios', () {
    const mappings = {
      'closePrice': 'ClosePrice',
      'closeDate': 'CloseDate',
      'listingDate': 'ListingContractDate',
      'city': 'City',
      'postalCode': 'PostalCode',
      'cityRegion': 'CityRegion',
      'bedroomsAboveGrade': 'BedroomsAboveGrade',
      'bedroomsBelowGrade': 'BedroomsBelowGrade',
    };
    for (final name in [
      'sale-active',
      'sale-sold',
      'rent-active',
      'rent-sold',
      'delisted',
    ]) {
      for (final raw in response(name)['items'] as List) {
        final p = ApiRepository.decodeProperty(
          Map<String, dynamic>.from(raw as Map),
        );
        if (p.locked) continue;
        for (final e in mappings.entries) {
          expect(
            p.ampProperty[e.value],
            raw[e.key],
            reason: '$name ${raw['id']} ${e.key}',
          );
        }
        expect(p.listingReference, raw['listingId']);
      }
    }
  });
  test(
    'Zero bedroom components retained, null not inferred, detail wins, locked stays empty',
    () {
      final raw = Map<String, dynamic>.from(
        (response('sale-sold')['items'] as List).first as Map,
      );
      raw['bedroomsAboveGrade'] = 4;
      raw['bedroomsBelowGrade'] = 0;
      expect(DetailData(ApiRepository.decodeProperty(raw)).bedrooms, '4+0');
      raw['ampProperty'] = {'BedroomsAboveGrade': 3, 'BedroomsBelowGrade': 2};
      expect(DetailData(ApiRepository.decodeProperty(raw)).bedrooms, '3+2');
      raw['access'] = 'locked';
      final locked = ApiRepository.decodeProperty(raw);
      expect(locked.ampProperty, isEmpty);
      expect(locked.address, isEmpty);
      expect(locked.photos, isEmpty);
    },
  );
  test('Three recorded detail parking cases keep 1 / 0 / null', () {
    final ids = [
      'fbb8edeb-213c-4f64-ac19-b865fb595e59',
      '1ed4ea70-3de9-4b0a-b44e-56ff76e1cb5b',
      '0ec14041-aa14-4dd1-b009-1a204438b60f',
    ];
    final expected = ['1', '0', null];
    for (var i = 0; i < ids.length; i++) {
      final raw =
          jsonDecode(
                File(
                  'docs/api-evidence/handoff3/${ids[i]}-detail.json',
                ).readAsStringSync(),
              )
              as Map<String, dynamic>;
      final data = DetailData(ApiRepository.decodeProperty(raw));
      expect(data.outsideParkingCount, expected[i]);
      expect(data.garageCount, isNull);
    }
  });
  for (final name in ['sale-sold', 'rent-sold']) {
    testWidgets(
      'Real 1.5 $name card displays closing price and location without a detail request',
      (t) async {
        final raw = Map<String, dynamic>.from(
          (response(name)['items'] as List).first as Map,
        );
        final p = ApiRepository.decodeProperty(raw);
        final state = AppState(repository: DevelopmentRepository(), mock: true);
        addTearDown(state.dispose);
        await t.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: SizedBox(
                  width: 350,
                  child: SmallPropertyCard(
                    property: p,
                    state: state,
                    onOpen: () {},
                  ),
                ),
              ),
            ),
          ),
        );
        expect(find.text(DetailData(p).money('ClosePrice')!), findsOneWidget);
        expect(find.textContaining(raw['city'] as String), findsOneWidget);
        expect(find.textContaining(raw['listingId'] as String), findsOneWidget);
        expect(find.textContaining('Closing price unavailable'), findsNothing);
        expect(t.takeException(), isNull);
      },
    );
  }
}
