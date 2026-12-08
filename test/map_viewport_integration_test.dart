import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:youju_ai/data/app_state.dart';
import 'package:youju_ai/data/map_viewport.dart';
import 'package:youju_ai/data/models.dart';
import 'package:youju_ai/data/repository.dart';
import 'package:youju_ai/features/map/map_viewport_controller.dart';
import 'package:youju_ai/features/map/map_property_cards.dart';

// Wire shapes from build/map-viewport-002/map-wire-examples.json.
// Keep responses self-contained when the launcher imports this test.
const bounds = MapViewport(43.41, -79.82, 43.99, -79.01, 12.75);
Map<String, dynamic> listing(String id) => {
  'access': 'public',
  'transaction': 'sale',
  'price': {'amount': '650000.00', 'currency': 'CAD', 'period': null},
  'municipality': {'id': 'municipality-example', 'name': 'Example city'},
  'community': null,
  'bedrooms': 2,
  'bathrooms': 2,
  'garageSpaces': null,
  'parkingSpaces': null,
  'status': 'Active',
  'propertyType': null,
  'category': 'Condo',
  'location': {'latitude': 43.65, 'longitude': -79.38},
  'source': {'provider': null, 'asOf': null},
  'id': id,
  'address': 'Public $id',
  'photos': [],
  'listingId': 'MLS-$id',
  'bedroomsAboveGrade': 2,
  'bedroomsBelowGrade': 1,
};
Map<String, dynamic> point(String id) => {
  'kind': 'listing',
  'position': {'latitude': 43.65, 'longitude': -79.38},
  'listing': listing(id),
};
Map<String, dynamic> cluster(String id) => {
  'kind': 'cluster',
  'id': id,
  'domain': 'listing',
  'count': 35,
  'position': {'latitude': 43.65, 'longitude': -79.38},
  'bounds': bounds.toJson()['bounds'],
  'expansionZoom': null,
};
http.Response page(List<dynamic> rows, {String? next}) => http.Response(
  jsonEncode({
    'items': rows,
    'page': {'limit': 20, 'hasMore': next != null, 'nextCursor': next},
  }),
  200,
  headers: {'content-type': 'application/json'},
);
ApiRepository repository(
  Future<http.Response> Function(http.Request) handler,
) => ApiRepository(
  ApiClient(baseUrl: 'https://unit.invalid', transport: MockClient(handler)),
);

// Advance the real production debounce, then flush the mock HTTP stream/futures.
// A zero-time pump does not reliably fire a Timer, even for Duration.zero.
Future<void> advanceViewport(WidgetTester t) async {
  await t.pump(const Duration(milliseconds: 251));
  await t.pump();
}

void main() {
  testWidgets(
    'viewport selection preserves exact IDs, WGS84 bounds/zoom and discards stale response',
    (t) async {
      final requests = <http.Request>[];
      final old = Completer<http.Response>();
      final model = MapViewportController(
        repository((r) async {
          requests.add(r);
          if (requests.length == 1) return old.future;
          return page([point('new')]);
        }),
      );
      addTearDown(model.dispose);
      model.update(const Query(ids: {'agent-b', 'agent-a'}), bounds);
      await advanceViewport(t);
      expect(model.loading, isTrue);
      expect(model.error, isNull);
      expect(requests, hasLength(1));
      final body = jsonDecode(requests.single.body) as Map;
      expect(requests.single.method, 'POST');
      expect(requests.single.url.path, '/v1/map/listings');
      expect(requests.single.headers['content-type'], 'application/json');
      expect(requests.single.headers['accept'], 'application/json');
      expect(body['page'], {'limit': 100});
      expect(body['selection'], {
        'kind': 'ids',
        'listingIds': ['agent-b', 'agent-a'],
      });
      expect(body['bounds'], bounds.toJson()['bounds']);
      expect(body['zoom'], 12.75);
      model.update(
        const Query(ids: {'new'}),
        const MapViewport(43, -80, 44, -79, 15),
      );
      await advanceViewport(t);
      expect(requests, hasLength(2));
      expect(model.error, isNull);
      expect(model.loading, isFalse);
      expect(model.items.map((i) => i.id), ['new']);
      final latest = jsonDecode(requests.last.body) as Map;
      expect(latest['selection'], {
        'kind': 'ids',
        'listingIds': ['new'],
      });
      expect(
        latest['bounds'],
        const MapViewport(43, -80, 44, -79, 15).toJson()['bounds'],
      );
      expect(latest['zoom'], 15);
      old.complete(page([point('stale')]));
      await advanceViewport(t);
      expect(model.error, isNull);
      expect(model.loading, isFalse);
      expect(model.items.single.id, 'new');
      model.update(const Query(ids: {}), bounds);
      await advanceViewport(t);
      expect(model.items, isEmpty);
      expect(
        requests,
        hasLength(2),
      ); // Empty exact selection never becomes filters.
    },
  );

  testWidgets(
    'viewport selection debounces updates, reports failures and cancels disposal',
    (t) async {
      var calls = 0;
      Map<String, dynamic>? sent;
      final model = MapViewportController(
        repository((r) async {
          calls++;
          sent = jsonDecode(r.body) as Map<String, dynamic>;
          if (calls > 1) return page([point('retry')]);
          return http.Response(
            '{"error":{"code":"UNAVAILABLE","message":"retry"}}',
            503,
          );
        }),
      );
      model.update(const Query(), bounds);
      model.update(const Query(beds: 3), bounds);
      await t.pump(const Duration(milliseconds: 249));
      expect(calls, 0);
      await t.pump(const Duration(milliseconds: 1));
      await t.pump();
      expect(calls, 1);
      expect(sent!['selection']['kind'], 'filters');
      expect(sent!['selection']['filters']['minBedrooms'], 3);
      expect(model.loading, isFalse);
      expect(model.error, isA<ApiFailure>());
      expect(model.items, isEmpty);
      model.refresh();
      await advanceViewport(t);
      expect(calls, 2);
      expect(model.error, isNull);
      expect(model.items.map((i) => i.id), ['retry']);
      model.refresh();
      model.dispose();
      await advanceViewport(t);
      expect(calls, 2);
    },
  );

  testWidgets(
    'cluster pagination expands server ID, preserves pages and refreshes viewport on 409',
    (t) async {
      final requests = <http.Request>[];
      var maps = 0, pages = 0;
      final model = MapViewportController(
        repository((r) async {
          requests.add(r);
          if (r.method == 'POST') {
            maps++;
            return page([
              cluster(maps == 1 ? 'server-cluster' : 'fresh-cluster'),
            ]);
          }
          pages++;
          if (pages == 1) {
            return page([listing('b'), listing('a')], next: 'page-two');
          }
          if (pages == 2) return page([listing('c')], next: 'expired');
          return http.Response(
            '{"error":{"code":"CLUSTER_EXPIRED","message":"expired"}}',
            409,
          );
        }),
      );
      addTearDown(model.dispose);
      model.update(const Query(ids: {'b', 'a', 'c'}), bounds);
      await advanceViewport(t);
      expect(model.error, isNull);
      expect(model.loading, isFalse);
      expect(model.items.single.count, 35);
      await model.expand('server-cluster');
      expect(model.members.map((p) => p.id), ['b', 'a']);
      expect(
        requests.last.url.path,
        '/v1/map/clusters/server-cluster/listings',
      );
      expect(requests.last.url.queryParameters, {'limit': '20'});
      await model.loadMore();
      expect(requests.last.url.queryParameters['cursor'], 'page-two');
      expect(model.members.map((p) => p.id), ['b', 'a', 'c']);
      await model.loadMore();
      await advanceViewport(t);
      expect(maps, 2);
      expect(model.items.single.id, 'fresh-cluster');
      expect(model.members, isEmpty);
      expect(model.clusterId, isNull);
      expect(model.hasMore, isFalse);
      await model.loadMore();
      expect(pages, 3);
      expect(jsonDecode(requests.last.body)['zoom'], bounds.zoom);
    },
  );

  testWidgets(
    'cluster pagination discards an old page after viewport selection changes',
    (t) async {
      final pending = Completer<http.Response>();
      final requests = <http.Request>[];
      final model = MapViewportController(
        repository((r) async {
          requests.add(r);
          if (r.method == 'GET') return pending.future;
          return page([cluster('server-cluster')]);
        }),
      );
      addTearDown(model.dispose);
      model.update(const Query(ids: {'old'}), bounds);
      await advanceViewport(t);
      final expansion = model.expand('server-cluster');
      await advanceViewport(t);
      expect(model.clusterLoading, isTrue);
      model.update(const Query(ids: {}), bounds);
      pending.complete(page([listing('old')], next: 'stale-cursor'));
      await expansion;
      await advanceViewport(t);
      expect(model.members, isEmpty);
      expect(model.clusterId, isNull);
      expect(model.hasMore, isFalse);
      expect(model.clusterLoading, isFalse);
      expect(model.error, isNull);
      await model.loadMore();
      expect(requests, hasLength(2));
    },
  );

  testWidgets(
    'map listing selection uses public marker identity and shared card callback',
    (t) async {
      SharedPreferencesAsyncPlatform.instance =
          InMemorySharedPreferencesAsync.empty();
      final requests = <http.Request>[];
      final repo = repository((r) async {
        requests.add(r);
        return page([
          point('first'),
          point('correct'),
          {
            ...point('locked'),
            'listing': {
              ...listing('locked'),
              'access': 'locked',
              'address': 'SECRET',
            },
          },
          {
            ...point('no-position'),
            'listing': {...listing('no-position'), 'location': null},
          },
        ]);
      });
      final state = AppState(repository: repo, mock: false);
      final model = MapViewportController(repo);
      addTearDown(model.dispose);
      addTearDown(state.dispose);
      model.update(const Query(), bounds);
      await advanceViewport(t);
      expect(requests, hasLength(1));
      expect(requests.single.url.path, '/v1/map/listings');
      expect(model.error, isNull);
      expect(model.loading, isFalse);
      expect(model.items.map((p) => p.id), ['first', 'correct']);
      model.select('locked');
      expect(model.selected, isNull);
      model.select('no-position');
      expect(model.selected, isNull);
      model.select(
        'correct',
      ); // Same identity path as PropertyMap's marker onTap.
      final selected = model.selected!;
      expect(selected.id, 'correct');
      expect(selected.address, 'Public correct');
      expect(selected.price, 650000);
      // Shared public cards retain the decimal precision supplied by the API.
      expect(selected.formattedPrice, r'$650,000.00');
      String? opened;
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MapSelectedPropertyCard(
              property: model.selected!,
              state: state,
              onOpen: () => opened = model.selected!.id,
            ),
          ),
        ),
      );
      expect(find.textContaining('SECRET'), findsNothing);
      expect(find.textContaining('MLS-correct'), findsOneWidget);
      expect(find.text('2+1'), findsOneWidget);
      expect(find.text(r'$650,000.00'), findsOneWidget);
      final card = t.widget<MapSelectedPropertyCard>(
        find.byType(MapSelectedPropertyCard),
      );
      expect(card.property, same(selected));
      await t.tap(find.textContaining('Public correct').first);
      expect(opened, 'correct');
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'map listing selection rejects private geometry and selects the returned public identity',
    (t) async {
      final requests = <http.Request>[];
      final model = MapViewportController(
        repository((r) async {
          requests.add(r);
          final rows = [
            listing('second'),
            {...listing('locked'), 'access': 'locked', 'address': 'SECRET'},
            {...listing('no-position'), 'location': null},
            {
              ...listing('invalid-position'),
              'location': {'latitude': 91, 'longitude': -79.38},
            },
            {
              ...listing('partial-position'),
              'location': {'latitude': 43.65},
            },
            listing('first'),
          ];
          if (r.method == 'GET') return page(rows);
          return page([
            for (final row in rows)
              {...point(row['id'] as String), 'listing': row},
            {
              ...point('invalid-marker'),
              'position': {'latitude': 91, 'longitude': -79.38},
            },
            {
              ...point('partial-marker'),
              'position': {'longitude': -79.38},
            },
            cluster('public-cluster')..remove('expansionZoom'),
          ]);
        }),
      );
      addTearDown(model.dispose);
      model.update(const Query(), bounds);
      await advanceViewport(t);
      expect(model.error, isNull);
      expect(model.items.map((i) => i.id), [
        'second',
        'first',
        'public-cluster',
      ]);
      model.select('first');
      expect(model.selected, same(model.items[1].listing));
      expect(model.selected!.address, 'Public first');
      for (final id in [
        'locked',
        'no-position',
        'invalid-position',
        'partial-position',
        'invalid-marker',
        'partial-marker',
        'unknown',
      ]) {
        model.select(id);
        expect(model.selected, isNull);
      }
      await model.expand('public-cluster');
      expect(model.members.map((p) => p.id), ['second', 'first']);
      model.select('second');
      // Viewport and cluster pages deserialize the same public ID separately.
      expect(model.selected!.id, model.members.first.id);
      expect(model.selected!.address, model.members.first.address);
      expect(
        model.selected!.formattedPrice,
        model.members.first.formattedPrice,
      );
      expect(requests.last.method, 'GET');
      expect(model.members.any((p) => p.address.contains('SECRET')), isFalse);
      model.update(const Query(ids: {}), bounds);
      expect(model.selected, isNull);
      expect(model.members, isEmpty);
      await advanceViewport(t);
      expect(model.items, isEmpty);
      expect(requests, hasLength(2));
    },
  );
}
