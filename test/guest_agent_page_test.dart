import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:youju_ai/data/app_state.dart';
import 'package:youju_ai/data/map_viewport.dart';
import 'package:youju_ai/data/repository.dart';
import 'package:youju_ai/features/agent/agent_page.dart';
import 'package:youju_ai/features/agent/guest_agent_message.dart';
import 'package:youju_ai/features/map/property_map.dart';
import 'package:youju_ai/widgets/property_cards/property_cards.dart';

const filteredSelection = <String, dynamic>{
  'kind': 'filters',
  'filters': {'transaction': 'sale', 'category': 'Condo', 'minBedrooms': 2},
};
Map<String, dynamic> publicListing(String id) => {
  'id': id,
  'access': 'public',
  'transaction': 'sale',
  'price': {'amount': '650000.00', 'currency': 'CAD', 'period': null},
  'address': 'Public $id',
  'municipality': {'id': 'city', 'name': 'Example'},
  'community': null,
  'bedrooms': 2,
  'bathrooms': 2,
  'garageSpaces': null,
  'parkingSpaces': null,
  'status': 'Active',
  'propertyType': null,
  'category': 'Condo',
  'photos': [],
  'location': {'latitude': 43.65, 'longitude': -79.38},
  'source': {'provider': null, 'asOf': null},
};
http.Response jsonResponse(Object data, [int status = 200]) => http.Response(
  jsonEncode(data),
  status,
  headers: {'content-type': 'application/json'},
);
Map<String, dynamic> reply(
  Map<String, dynamic> request, {
  String id = 'server-answer',
  Object? selection = filteredSelection,
  List<Map<String, dynamic>> preview = const [],
}) => {
  'clientConversationId': request['clientConversationId'],
  'message': {
    'id': id,
    'role': 'assistant',
    'content': 'Server $id',
    'createdAt': null,
  },
  'selection': selection,
  'preview': selection == null
      ? null
      : {
          'items': preview,
          'page': {'hasMore': false, 'nextCursor': null, 'limit': 20},
        },
};
AppState apiState(Future<http.Response> Function(http.Request) handler) =>
    AppState(
      repository: ApiRepository(
        ApiClient(
          baseUrl: 'https://unit.invalid',
          testBackend: false,
          transport: MockClient(handler),
        ),
      ),
      mock: false,
    );
Future<void> mount(WidgetTester t, AppState state) async {
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = const Size(1100, 1700);
  await t.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: AgentPage(
          key: ValueKey(state),
          state: state,
          onOpen: (_, _) {},
          onMap: (_) {},
          navigation: const SizedBox.shrink(),
        ),
      ),
    ),
  );
  await t.pumpAndSettle();
}

Future<void> compose(WidgetTester t, String text) async {
  await t.enterText(find.byKey(const Key('agent-input')), text);
  await t.pump();
  await t.tap(find.byIcon(Icons.arrow_upward_rounded));
  await t.pump();
}

Future<void> openHistory(WidgetTester t, String title) async {
  await t.tap(find.byIcon(Icons.menu_rounded));
  await t.pump();
  await t.pump(const Duration(milliseconds: 400));
  final row = find.ancestor(
    of: find.text(title),
    matching: find.byType(ListTile),
  );
  expect(row, findsOneWidget);
  await t.tap(row);
  await t.pumpAndSettle();
}

// A debounced viewport read includes asynchronous selection and HTTP decoding.
// Wait for that lifecycle explicitly, independently of animation scheduling.
Future<void> settleViewport(
  WidgetTester t,
  PropertyMapState map,
  List<Map<String, dynamic>> requests,
  int count,
) async {
  await t.pump(const Duration(milliseconds: 251));
  for (var frame = 0; frame < 20 && map.viewport!.loading; frame++) {
    await t.pump(const Duration(milliseconds: 20));
  }
  expect(map.viewport!.error, isNull);
  expect(map.viewport!.loading, isFalse);
  expect(requests, hasLength(count));
}

Future<void> onDesktop(Future<void> Function() body) async {
  final previous = debugDefaultTargetPlatformOverride;
  debugDefaultTargetPlatformOverride = TargetPlatform.windows;
  try {
    await body();
  } finally {
    // Flutter checks this before package:test's addTearDown callbacks run.
    debugDefaultTargetPlatformOverride = previous;
  }
}

void main() {
  setUp(
    () => SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty(),
  );

  testWidgets('view all pages the original selection even with no preview', (
    t,
  ) async {
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final requests = <Map<String, dynamic>>[];
    final paths = <String>[];
    final selection = {
      'kind': 'filters',
      'filters': {
        'transaction': 'rent',
        'statuses': ['Sold'],
      },
    };
    final state = apiState((request) async {
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      paths.add(request.url.path);
      if (request.url.path == '/v1/agent/messages') {
        return jsonResponse(reply(body, selection: selection));
      }
      requests.add(body);
      final first = requests.length == 1;
      return jsonResponse({
        'items': [
          {
            ...publicListing(first ? 'one' : 'two'),
            'transaction': 'rent',
            'status': 'Sold',
          },
        ],
        'page': {'hasMore': first, 'nextCursor': first ? 'page-two' : null},
      });
    });
    addTearDown(state.dispose);
    await mount(t, state);
    await compose(t, 'Find rentals');
    await t.pumpAndSettle();
    await t.tap(find.text('查看全部'));
    await t.pumpAndSettle();
    expect(find.text('搜索结果'), findsOneWidget);
    expect(
      t.widget<LargePropertyCard>(find.byType(LargePropertyCard)).property.id,
      'one',
    );
    final more = find.byKey(const Key('recommendation-load-more'));
    await t.ensureVisible(more);
    await t.tap(more);
    await t.pumpAndSettle();
    expect(
      t
          .widgetList<LargePropertyCard>(find.byType(LargePropertyCard))
          .map((c) => c.property.id),
      ['one', 'two'],
    );
    expect(paths, [
      '/v1/agent/messages',
      '/v1/listings/search',
      '/v1/listings/search',
    ]);
    expect(requests.map((body) => body['selection']), [selection, selection]);
    expect(requests.last['page']['cursor'], 'page-two');
    await t.pageBack();
    await t.pumpAndSettle();
    expect(find.text('Server server-answer'), findsOneWidget);
    expect(find.text('查看地图'), findsOneWidget);
    await state.flush();
  });

  testWidgets(
    'guest agent role history',
    (t) => onDesktop(() async {
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      await SharedPreferencesAsync().setString(
        'youju.history',
        '[{"id":"legacy","messages":["old string history"]}]',
      );
      final bodies = <Map<String, dynamic>>[];
      final paths = <String>[];
      final restored = <Object?>[];
      Future<http.Response> handler(http.Request request) async {
        paths.add(request.url.path);
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        if (request.url.path == '/v1/listings/search') {
          restored.add(body['selection']);
          return jsonResponse({
            'items': [publicListing('two'), publicListing('one')],
            'page': {'hasMore': false, 'nextCursor': null},
          });
        }
        bodies.add(body);
        return jsonResponse(
          reply(
            body,
            id: 'answer-${bodies.length}',
            preview: [publicListing('one'), publicListing('two')],
          ),
        );
      }

      final state = apiState(handler);
      addTearDown(state.dispose);
      await state.restore();
      expect(state.storageError, isNull);
      expect(state.conversations.single.messages, ['old string history']);
      await mount(t, state);
      final send = find.widgetWithIcon(IconButton, Icons.arrow_upward_rounded);
      expect(t.widget<IconButton>(send).onPressed, isNull);
      await openHistory(t, 'old string history');
      expect(
        t
            .widgetList<GuestAgentBubble>(find.byType(GuestAgentBubble))
            .single
            .message
            .role,
        'user',
      );
      await compose(t, 'first question');
      await t.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('agent-guest-assistant:answer-1')),
        findsOneWidget,
      );
      expect(bodies.single['context'], hasLength(1));
      expect(
        (bodies.single['context'] as List).single['content'],
        'old string history',
      );
      await state.flush();
      await t.pumpWidget(const SizedBox.shrink());
      final cold = apiState(handler);
      addTearDown(cold.dispose);
      await cold.restore();
      expect(cold.conversations.single.guestMessages.map((m) => m.role), [
        'user',
        'user',
        'assistant',
      ]);
      await mount(t, cold);
      await openHistory(t, 'old string history');
      expect(
        find.byKey(const ValueKey('agent-guest-assistant:answer-1')),
        findsOneWidget,
      );
      expect(
        cold.conversations.single.guestMessages.last.savedSelection,
        filteredSelection,
      );
      expect(find.text('查看全部'), findsOneWidget);
      expect(find.text('当前筛选暂无房源预览'), findsNothing);
      expect(
        t
            .widget<PropertyTable>(find.byType(PropertyTable))
            .properties
            .map((p) => p.id),
        ['one', 'two'],
      );
      expect(restored.single, {
        'kind': 'ids',
        'listingIds': ['one', 'two'],
      });
      await compose(t, 'follow up');
      await t.pumpAndSettle();
      final context = bodies.last['context'] as List;
      expect(
        context.any(
          (m) => m.containsKey('savedSelection') || m.containsKey('previewIds'),
        ),
        isFalse,
      );
      expect(context.map((m) => m['role']), ['user', 'user', 'assistant']);
      expect(context.map((m) => m['id']).toSet(), hasLength(3));
      expect(bodies.last['clientConversationId'], 'legacy');
      expect(paths, [
        '/v1/agent/messages',
        '/v1/listings/search',
        '/v1/agent/messages',
      ]);
      expect(
        context.any((m) => m['id'] == bodies.last['clientMessageId']),
        isFalse,
      );
      expect(cold.conversations.single.fixtureSnapshots, isEmpty);
      await cold.flush();

      // Older JSON guest histories stored wire messages directly in `messages`.
      final prefs = SharedPreferencesAsync();
      final saved =
          jsonDecode((await prefs.getString('youju.history'))!) as List;
      final row = saved.single as Map<String, dynamic>;
      row['messages'] = row.remove('guestMessages');
      for (final m in row['messages']) {
        (m as Map).remove('previewIds');
      }
      await prefs.setString('youju.history', jsonEncode(saved));
      final previousJson = apiState(handler);
      addTearDown(previousJson.dispose);
      await previousJson.restore();
      expect(previousJson.storageError, isNull);
      expect(
        previousJson.conversations.single.guestMessages.last.role,
        'assistant',
      );
      await mount(t, previousJson);
      await openHistory(t, 'old string history');
      expect(restored.last, filteredSelection);
      expect(
        find.byKey(const ValueKey('agent-guest-assistant:answer-2')),
        findsOneWidget,
      );

      // An ordinary non-API repository still uses ask(); fixture flags retain their path.
      final development = AppState(
        repository: DevelopmentRepository(),
        mock: true,
      );
      addTearDown(development.dispose);
      await t.runAsync(() => development.repository.config());
      if (development.mortgageHttpEnabled) return;
      await mount(t, development);
      await compose(t, 'development question');
      await t.pumpAndSettle();
      expect(find.byType(GuestAgentBubble), findsNothing);
      if (development.mortgageFixtureEnabled) {
        expect(development.conversations.single.fixtureSnapshots, isNotEmpty);
      } else {
        expect(find.byType(PropertyTable), findsOneWidget);
      }
      await development.flush();
      final untouched = await SharedPreferencesAsync().getString(
        'youju.history',
      );
      expect(untouched, contains('answer-2'));
    }),
  );

  testWidgets(
    'guest agent full selection',
    (t) => onDesktop(() async {
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      for (final selection in <Map<String, dynamic>?>[
        filteredSelection,
        {
          'kind': 'ids',
          'listingIds': ['outside-preview'],
        },
        {'kind': 'ids', 'listingIds': <String>[]},
        null,
      ]) {
        final maps = <Map<String, dynamic>>[];
        final mapPaths = <String>[];
        final state = apiState((request) async {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          if (request.url.path == '/v1/agent/messages') {
            return jsonResponse(reply(body, selection: selection));
          }
          // This handler runs inside pump's guarded asynchronous scope.
          // Record wire evidence here; assert it after the pump has completed.
          mapPaths.add(request.url.path);
          maps.add(body);
          return jsonResponse({
            'items':
                maps.length.isOdd ||
                    (selection?['kind'] == 'ids' &&
                        (selection!['listingIds'] as List).isEmpty)
                ? []
                : [
                    {
                      'kind': 'listing',
                      'position': {'latitude': 43.65, 'longitude': -79.38},
                      'listing': publicListing('outside-preview'),
                    },
                  ],
            'page': {'hasMore': false, 'nextCursor': null},
          });
        });
        addTearDown(state.dispose);
        await mount(t, state);
        await compose(t, 'full selection');
        await t.pumpAndSettle();
        expect(
          find.text('当前筛选暂无房源预览'),
          selection == null ? findsNothing : findsOneWidget,
        );
        if (selection == null) {
          expect(find.text('查看地图'), findsNothing);
          expect(find.text('查看全部'), findsNothing);
        } else {
          expect(find.text('查看全部'), findsOneWidget);
          await t.tap(find.text('查看地图'));
          await t.pumpAndSettle();
          final map = t.state<PropertyMapState>(find.byType(PropertyMap));
          map.updateViewport(const MapViewport(43.4, -80, 44, -79, 11));
          await settleViewport(t, map, maps, 1);
          expect(maps.single['selection'], selection);
          map.updateViewport(const MapViewport(43.5, -79.9, 44, -79, 12));
          await settleViewport(t, map, maps, 2);
          expect(maps.last['selection'], selection);
          if (selection['kind'] == 'ids' &&
              (selection['listingIds'] as List).isEmpty) {
            expect(map.viewport!.items, isEmpty);
          } else {
            expect(map.viewport!.items.single.id, 'outside-preview');
          }
          map.viewport!.refresh();
          await settleViewport(t, map, maps, 3);
          expect(maps.last['selection'], selection);
          expect(map.viewport!.items, isEmpty);
          expect(mapPaths, List.filled(3, '/v1/map/listings'));
        }
        await state.flush();
        await t.pumpWidget(const SizedBox.shrink());
        await t.pumpAndSettle();
      }
      // Preview uses shared public/locked cards, with private fields stripped.
      final state = apiState(
        (request) async => jsonResponse(
          reply(
            jsonDecode(request.body) as Map<String, dynamic>,
            preview: [
              publicListing('preview-only'),
              {
                'id': 'locked',
                'access': 'locked',
                'address': 'PRIVATE',
                'location': {'latitude': 1, 'longitude': 1},
              },
            ],
          ),
        ),
      );
      addTearDown(state.dispose);
      await mount(t, state);
      await compose(t, 'cards');
      await t.pumpAndSettle();
      expect(find.byType(PropertyTableRow), findsNWidgets(2));
      expect(find.text('Public preview-only'), findsOneWidget);
      expect(find.text('PRIVATE'), findsNothing);
      final card = t
          .widgetList<PropertyTableRow>(find.byType(PropertyTableRow))
          .last
          .property;
      expect(card.hasLocation, isFalse);
      expect(card.address, isEmpty);
      await state.flush();
    }),
  );

  testWidgets(
    'guest agent failure and stale reply',
    (t) => onDesktop(() async {
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      final pending = Completer<http.Response>();
      final bodies = <Map<String, dynamic>>[];
      final state = apiState((request) async {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        bodies.add(body);
        if (bodies.length == 1) {
          return jsonResponse({
            'error': {'code': 'TIMEOUT', 'message': 'Please retry explicitly'},
          }, 503);
        }
        if (bodies.length == 3) return pending.future;
        return jsonResponse(reply(body));
      });
      addTearDown(state.dispose);
      await mount(t, state);
      await compose(t, 'retry question');
      await t.pumpAndSettle();
      expect(find.textContaining('Please retry explicitly'), findsOneWidget);
      expect(bodies, hasLength(1));
      await t.pump(const Duration(seconds: 15));
      expect(bodies, hasLength(1));
      await t.tap(find.text('\u91cd\u8bd5'));
      await t.pumpAndSettle();
      expect(bodies.last['clientMessageId'], bodies.first['clientMessageId']);
      expect(bodies.last['context'], isEmpty);
      expect(
        find.byKey(const ValueKey('agent-guest-assistant:server-answer')),
        findsOneWidget,
      );
      await compose(t, 'pending question');
      expect(
        t.widget<TextField>(find.byKey(const Key('agent-input'))).enabled,
        isFalse,
      );
      expect(
        t
            .widget<IconButton>(
              find.widgetWithIcon(IconButton, Icons.arrow_upward_rounded),
            )
            .onPressed,
        isNull,
      );
      // Start a new conversation through the page while the response is pending.
      await t.tap(find.byIcon(Icons.edit_outlined).last);
      await t.pump(const Duration(milliseconds: 400));
      pending.complete(jsonResponse(reply(bodies.last, id: 'stale-answer')));
      await t.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('agent-guest-assistant:stale-answer')),
        findsNothing,
      );
      expect(
        state.conversations.single.guestMessages.where(
          (m) => m.id == 'stale-answer',
        ),
        isEmpty,
      );
      await state.flush();
      // Disposal also prevents a completion from updating local history.
      final leaving = Completer<http.Response>();
      Map<String, dynamic>? leavingBody;
      final other = apiState((request) {
        leavingBody = jsonDecode(request.body) as Map<String, dynamic>;
        return leaving.future;
      });
      addTearDown(other.dispose);
      await mount(t, other);
      await compose(t, 'leave now');
      await t.pumpWidget(const SizedBox.shrink());
      leaving.complete(jsonResponse(reply(leavingBody!, id: 'after-dispose')));
      await t.pumpAndSettle();
      expect(other.conversations.single.guestMessages.map((m) => m.role), [
        'user',
      ]);
      expect(t.takeException(), isNull);
      await other.flush();
    }),
  );
}
