import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:http/io_client.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:youju_ai/core/app_language.dart';
import 'package:youju_ai/data/app_state.dart';
import 'package:youju_ai/data/repository.dart';
import 'package:youju_ai/ui.dart';

// Live IDs are acceptance inputs only, never product defaults or mock fallbacks.
const live = bool.fromEnvironment('RUN_API_TESTS');

class AcceptanceNetwork extends HttpOverrides {}

const ids = [
  'fbb8edeb-213c-4f64-ac19-b865fb595e59',
  '1ed4ea70-3de9-4b0a-b44e-56ff76e1cb5b',
  '0ec14041-aa14-4dd1-b009-1a204438b60f',
];

Map<String, dynamic> record(String id, int? parking, {bool rent = false}) => {
  'id': id,
  'access': 'public',
  'transaction': rent ? 'rent' : 'sale',
  'price': {'amount': '399000.00', 'currency': 'CAD', 'period': null},
  'address': 'Acceptance address',
  'municipality': null,
  'community': null,
  'bedrooms': null,
  'bathrooms': null,
  'garageSpaces': null,
  'parkingSpaces': parking,
  'status': rent ? 'Active' : 'Sold',
  'propertyType': {
    'id': 'type',
    'label': {'zh': null, 'en': 'Condo'},
  },
  'category': rent ? 'Commercial' : 'Condo',
  'photos': [],
  'location': null,
  'source': {
    'provider': 'Acceptance fixture',
    'asOf': null,
    'referenceUrl': null,
  },
  'description': null,
};

void main() {
  setUp(
    () => SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty(),
  );
  for (var i = 0; i < 3; i++) {
    final parking = [1, 0, null][i];
    testWidgets(
      'summary null cannot overwrite detail parking $parking${live ? " live" : ""}',
      (t) async {
        t.view.physicalSize = const Size(600, 1500);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.resetPhysicalSize);
        addTearDown(t.view.resetDevicePixelRatio);
        var detailRequests = 0;
        final id = live ? ids[i] : 'acceptance-$i';
        var response = record(id, parking, rent: i == 2);
        if (live) {
          response = (await t.runAsync(() async {
            final transport = IOClient(
              AcceptanceNetwork().createHttpClient(null),
            );
            try {
              return await ApiClient(
                transport: transport,
              ).call('getListing', path: {'listingId': id});
            } finally {
              transport.close();
            }
          }))!;
          expect(response['parkingSpaces'], parking);
          expect(response['garageSpaces'], isNull);
        }
        // Replay the fetched response through the page's GET path; widget tests
        // otherwise replace network/image requests with HTTP 400 responses.
        final repository = ApiRepository(
          ApiClient(
            baseUrl: 'https://unit.invalid',
            transport: MockClient((request) async {
              expect(request.method, 'GET');
              expect(request.url.path, '/v1/listings/$id');
              detailRequests++;
              return http.Response(jsonEncode(response), 200);
            }),
          ),
        );
        final state = AppState(mock: false, repository: repository);
        final summary = ApiRepository.decodeProperty(
          record(id, null, rent: i == 2),
        );
        expect(propertyFacts(summary).where((f) => f.label == '停车位'), isEmpty);
        final page = LanguageScope(
          language: 'zh-Hans',
          onChanged: (_) {},
          child: MaterialApp(
            home: PropertyPage(
              properties: [summary],
              initial: 0,
              state: state,
              onMap: () {},
            ),
          ),
        );
        await t.pumpWidget(page);

        await t.pumpAndSettle();
        final value = find.byKey(const ValueKey('detail-fact-停车位'));
        if (parking == null) {
          expect(value, findsNothing);
        } else {
          expect(value, findsOneWidget);
          expect(t.widget<LText>(value).data, parking.toString());
        }
        expect(find.byKey(const ValueKey('detail-fact-车库')), findsNothing);
        expect(find.text('未提供'), findsNothing);
        state.notifyListeners();
        await t.pumpAndSettle();
        if (parking != null) {
          expect(t.widget<LText>(value).data, parking.toString());
        }
        expect(detailRequests, 1);
        expect(find.textContaining('/ 月'), findsNothing);
        expect(t.takeException(), isNull);
      },
    );
  }
}
