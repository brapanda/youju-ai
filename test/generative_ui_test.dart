import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:youju_ai/core/catalog.dart';
import 'package:youju_ai/data/app_state.dart';
import 'package:youju_ai/data/repository.dart';
import 'package:youju_ai/features/generative_ui/charts.dart';
import 'package:youju_ai/features/generative_ui/demo_page.dart';
import 'package:youju_ai/features/generative_ui/protocol.dart';
import 'package:youju_ai/features/generative_ui/renderer.dart';
import 'package:youju_ai/features/property/detail_data.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late UiProtocol protocol;
  setUpAll(() async {
    protocol = await UiProtocol.load();
  });
  test(
    'All 18 registered types validate, executable props and actions fail',
    () {
      final r = ComponentRegistry.standard();
      expect(r.types.length, 18);
      final components = protocol.components(demoUiMessage());
      for (final c in components.where(
        (c) => c['type'] != 'future_component',
      )) {
        expect(protocol.validComponent(c), isTrue, reason: '${c['type']}');
      }
      final c = {
        'id': 'bad',
        'type': 'markdown',
        'state': 'ready',
        'props': {'text': 'test', 'html': '<script>alert(1)</script>'},
      };
      expect(protocol.validComponent(c), isFalse);
      expect(
        protocol.validComponent({
          'id': 'a',
          'type': 'action_buttons',
          'state': 'ready',
          'props': {
            'actions': [
              {'label': 'Run', 'action': 'javascript', 'value': 'alert(1)'},
            ],
          },
        }),
        isFalse,
      );
    },
  );
  test(
    'UTF8 split SSE, ordered insertion, duplicate replay, gaps and history',
    () async {
      final m = demoUiMessage();
      m['components'] = [];
      final c = {
        'id': 'first',
        'type': 'markdown',
        'state': 'ready',
        'props': {'text': '中文🙂'},
      };
      final c2 = {...c, 'id': 'second'};
      final events = [
        {'seq': 1, 'messageId': m['id'], 'op': 'snapshot', 'message': m},
        {'seq': 2, 'messageId': m['id'], 'op': 'upsert', 'component': c},
        {
          'seq': 3,
          'messageId': m['id'],
          'op': 'upsert',
          'afterId': 'first',
          'component': c2,
        },
      ];
      final bytes = utf8.encode(
        events.map((e) => 'data: ${jsonEncode(e)}\r\n\r\n').join(),
      );
      final store = UiStreamStore(protocol);
      await for (final e in decodeUiSse(
        Stream.fromIterable(bytes.map((b) => [b])),
      )) {
        store.apply(e);
      }
      store.apply(events.last);
      expect(store.sequence, 3);
      expect(
        (store.messages[m['id']]!['components'] as List).map((c) => c['id']),
        ['first', 'second'],
      );
      expect(
        () => store.apply({'seq': 5, 'messageId': m['id'], 'op': 'complete'}),
        throwsFormatException,
      );
      final saved =
          jsonDecode(jsonEncode(store.messages[m['id']]))
              as Map<String, dynamic>;
      expect(protocol.components(saved).first['props']['text'], '中文🙂');
      expect(store.sequence, 3);
    },
  );
  test(
    'Unknown streamed components degrade safely and invalid events do not advance',
    () {
      final m = {
        'version': '1.0',
        'id': 'stream',
        'role': 'assistant',
        'components': <dynamic>[],
      };
      final store = UiStreamStore(protocol)
        ..apply({
          'seq': 1,
          'messageId': 'stream',
          'op': 'snapshot',
          'message': m,
        });
      store.apply({
        'seq': 2,
        'messageId': 'stream',
        'op': 'upsert',
        'component': {
          'id': 'future',
          'type': 'future',
          'state': 'ready',
          'props': {},
        },
      });
      expect((store.messages['stream']!['components'] as List).length, 1);
      expect(
        () => store.apply({
          'seq': 3,
          'messageId': 'stream',
          'op': 'upsert',
          'component': {
            'id': 'unsafe',
            'type': 'action_buttons',
            'state': 'ready',
            'props': {
              'actions': [
                {'label': 'Run', 'action': 'eval', 'value': 'code'},
              ],
            },
          },
        }),
        throwsFormatException,
      );
      expect(store.sequence, 2);
    },
  );
  test('Financial and formatting edge cases', () {
    expect(mortgagePayment(120000, 0, 10), 1000);
    expect(mortgagePayment(600000, 4.5, 25), closeTo(3334.995, 1));
    expect(formatUiValue(25, 'percent'), '25.0%');
    expect(formatUiValue(1234, 'money'), r'$1,234');
  });
  test('Actual parking fields form ONE overview cell; zero is retained', () {
    final p = ApiRepository.decodeProperty({
      'id': 'test',
      'access': 'public',
      'transaction': 'sale',
      'price': {'amount': '1', 'currency': 'CAD', 'period': null},
      'address': 'Test',
      'municipality': null,
      'community': null,
      'bedrooms': 0,
      'bathrooms': 0,
      'garageSpaces': 0,
      'parkingSpaces': 0,
      'status': 'Active',
      'propertyType': null,
      'category': 'Freehold',
      'photos': [],
      'location': null,
      'source': null,
      'parkingTotal': 0,
      'listingId': 'MLS0',
      'officeName': 'Office',
      'ampProperty': {
        'GarageParkingSpaces': '0',
        'GarageType': 'Built-In',
        'ParkingFeatures': ['Private'],
        'ParkingType1': ['Owned'],
        'ParkingTotal': 0,
      },
    });
    final d = DetailData(p);
    expect(p.listingReference, 'MLS0');
    expect(d.parkingMetric, '0');
    expect(d.overview.containsKey('总停车位'), isFalse);
    expect(d.overview['停车位'], contains('Private'));
    expect(d.overview['停车位'], contains('Garage 0'));
    expect(d.overview['停车位'], contains('Total 0'));
  });
  testWidgets('Each component renders at narrow width and in both themes', (
    tester,
  ) async {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    final state = AppState(repository: DevelopmentRepository(), mock: true);
    final host = UiHost(
      state: state,
      properties: {for (final p in demoProperties) p.id: p},
      onOpen: (_) {},
      onMap: (_) {},
      onAsk: (_) {},
    );
    tester.view.physicalSize = const Size(320, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(state.dispose);
    for (final brightness in [Brightness.light, Brightness.dark]) {
      for (final c in protocol.components(demoUiMessage())) {
        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData(brightness: brightness),
            home: Scaffold(
              body: SingleChildScrollView(
                child: ComponentRenderer(
                  component: c,
                  protocol: protocol,
                  registry: ComponentRegistry.standard(),
                  host: host,
                ),
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 400));
        expect(
          tester.takeException(),
          isNull,
          reason: '${c['type']} $brightness',
        );
      }
    }
  });
}
