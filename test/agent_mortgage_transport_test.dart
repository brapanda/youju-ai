import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:youju_ai/data/agent_mortgage_fixture.dart';
import 'package:youju_ai/data/agent_mortgage_transport.dart';
import 'package:youju_ai/data/app_state.dart';
import 'package:youju_ai/data/repository.dart';
import 'package:youju_ai/features/generative_ui/protocol.dart';
import 'package:youju_ai/features/generative_ui/renderer.dart';

Map<String, dynamic> snapshot({
  String run = 'r1',
  String status = 'running',
  int seq = 1,
  int version = 1,
  num amount = 913,
}) => {
  'clientConversationId': 'client-c',
  'conversationId': 'server-c',
  'runId': run,
  'message': {
    'id': 'm1',
    'role': 'assistant',
    'content': 'Server confirmed $amount CAD',
  },
  'uiMessage': {
    'version': '1.0',
    'id': 'm1',
    'role': 'assistant',
    'components': [
      {
        'id': 'loan',
        'type': 'mortgage_calculator',
        'state': 'ready',
        'props': {'principal': 120000, 'annualRate': 0, 'years': 10},
      },
      {
        'id': 'monthly',
        'type': 'metric_card',
        'state': 'ready',
        'props': {'label': 'Server amount', 'value': amount, 'format': 'money'},
      },
    ],
  },
  'lastSeq': seq,
  'messageVersion': version,
  'status': status,
  'error': null,
};

MortgageWireResponse jsonResponse(
  Map<String, dynamic> value, {
  int status = 200,
  String media = mortgageMedia,
}) => MortgageWireResponse(
  status,
  media,
  Stream.value(utf8.encode(jsonEncode(value))),
);

MortgageWireResponse events(String wire) => MortgageWireResponse(
  200,
  'text/event-stream',
  Stream.fromIterable(utf8.encode(wire).map((b) => [b])),
);

typedef Reply = FutureOr<MortgageWireResponse> Function(Call);

class Call {
  Call(this.method, this.path, this.accept, this.query, this.body);
  final String method, path, accept;
  final Map<String, String>? query;
  final Map<String, dynamic>? body;
}

class ScriptedWire implements MortgageWire {
  ScriptedWire(this.replies);
  final List<Reply> replies;
  final calls = <Call>[];
  @override
  Future<MortgageWireResponse> request(
    String method,
    String path,
    String accept, {
    Map<String, String>? query,
    Map<String, dynamic>? body,
  }) async {
    final call = Call(method, path, accept, query, body);
    calls.add(call);
    if (replies.isEmpty) throw StateError('Unexpected request');
    return replies.removeAt(0)(call);
  }

  @override
  void cancel() {}
  @override
  void dispose() {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'network renderer keeps the explicit action reachable above composer',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(800, 600);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      // AppState constructs SharedPreferencesAsync even though this renderer
      // test never restores or persists history. Match the real page tests'
      // empty platform store before constructing it.
      SharedPreferencesAsyncPlatform.instance =
          InMemorySharedPreferencesAsync.empty();
      final state = AppState(repository: DevelopmentRepository(), mock: true);
      addTearDown(state.dispose);
      final protocol = await UiProtocol.load();
      Map<String, dynamic>? submitted;
      var submissionCount = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                const SizedBox(height: 64),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.all(20),
                    children: [
                      ComponentRenderer(
                        component: snapshot()['uiMessage']['components'][0],
                        protocol: protocol,
                        registry: ComponentRegistry.standard(),
                        host: UiHost(
                          state: state,
                          properties: const {},
                          onOpen: (_) {},
                          onMap: (_) {},
                          onAsk: (_) {},
                          networkCalculator: true,
                          confirmedCalculatorResult: '913.00 CAD',
                          onCalculatorSubmit: (params) async {
                            submissionCount++;
                            submitted = params;
                          },
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(
                  height: 180,
                  child: Center(child: Text('Composer')),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final action = find.byKey(const Key('agent-fixture-recalculate'));
      expect(action.hitTestable(), findsOneWidget);
      final principal = find.byWidgetPredicate(
        (w) => w is EditableText && w.controller.text == '120000',
      );
      await tester.enterText(principal, '60000');
      await tester.pump();
      expect(submitted, isNull);
      expect(submissionCount, 0);
      expect(find.text('913.00 CAD'), findsOneWidget);
      expect(find.text('Draft (unsubmitted)'), findsOneWidget);
      expect(find.textContaining(r'Preview: CAD $500.00'), findsOneWidget);
      // Scroll the actual ancestor and allow layout to settle, as a reader
      // would. Reachability does not require a zero offset or scroll range.
      await Scrollable.ensureVisible(tester.element(action), alignment: 0.5);
      await tester.pumpAndSettle();
      expect(find.text('Composer').hitTestable(), findsOneWidget);
      expect(action.hitTestable(), findsOneWidget);
      expect(tester.widget<FilledButton>(action).enabled, isTrue);
      await tester.tap(action);
      await tester.pumpAndSettle();
      expect(submitted, {'principal': 60000, 'annualRate': 0, 'years': 10});
      expect(submissionCount, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'network action waits for confirmation without losing the edited draft',
    (tester) async {
      var confirmed = false;
      var submissions = 0;
      Map<String, dynamic>? submitted;
      late StateSetter update;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: StatefulBuilder(
                builder: (context, setState) {
                  update = setState;
                  return UiCalculator(
                    type: 'mortgage_calculator',
                    props: const {
                      'principal': 120000,
                      'annualRate': 0,
                      'years': 10,
                    },
                    network: true,
                    confirmedResult: '913.00 CAD',
                    onSubmit: confirmed
                        ? (params) async {
                            submissions++;
                            submitted = params;
                          }
                        : null,
                  );
                },
              ),
            ),
          ),
        ),
      );
      final action = find.byKey(const Key('agent-fixture-recalculate'));
      final principal = find.byWidgetPredicate(
        (w) => w is EditableText && w.controller.text == '120000',
      );
      await tester.enterText(principal, '72000');
      await tester.pumpAndSettle();
      await Scrollable.ensureVisible(tester.element(action), alignment: 0.5);
      await tester.pumpAndSettle();
      expect(action.hitTestable(), findsOneWidget);
      expect(tester.widget<FilledButton>(action).enabled, isFalse);
      await tester.tap(action);
      await tester.pump();
      expect(submissions, 0);
      update(() => confirmed = true);
      await tester.pumpAndSettle();
      expect(tester.widget<FilledButton>(action).enabled, isTrue);
      expect(find.text('913.00 CAD'), findsOneWidget);
      expect(find.textContaining(r'Preview: CAD $600.00'), findsOneWidget);
      expect(action.hitTestable(), findsOneWidget);
      await tester.tap(action);
      await tester.pumpAndSettle();
      expect(submissions, 1);
      expect(submitted, {'principal': 72000, 'annualRate': 0, 'years': 10});
      expect(find.text('913.00 CAD'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'network calculator renders the server amount and keeps conflicting draft',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1100, 1700);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      var props = <String, dynamic>{
        'principal': 120000,
        'annualRate': 0,
        'years': 10,
      };
      var amount = '913.00 CAD';
      late StateSetter update;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) {
                update = setState;
                return UiCalculator(
                  type: 'mortgage_calculator',
                  props: props,
                  network: true,
                  confirmedResult: amount,
                  onSubmit: (_) async {
                    update(() {
                      props = {
                        'principal': 72000,
                        'annualRate': 0,
                        'years': 10,
                      };
                      amount = '777.00 CAD';
                    });
                    throw FixtureConflict(snapshot(version: 10));
                  },
                );
              },
            ),
          ),
        ),
      );
      expect(find.text('913.00 CAD'), findsOneWidget);
      expect(find.text('1000.00 CAD'), findsNothing);
      final principal = find.byWidgetPredicate(
        (w) => w is EditableText && w.controller.text == '120000',
      );
      await tester.enterText(principal, '60000');
      await tester.pump();
      await tester.tap(find.byKey(const Key('agent-fixture-recalculate')));
      await tester.pumpAndSettle();
      expect(find.text('777.00 CAD'), findsOneWidget);
      expect(
        find.byWidgetPredicate(
          (w) => w is EditableText && w.controller.text == '60000',
        ),
        findsOneWidget,
      );
      expect(find.text('Draft (unsubmitted)'), findsOneWidget);
    },
  );

  test(
    'an authorized recovery cannot rewind sequence or message version',
    () async {
      final wire = ScriptedWire([
        (_) => jsonResponse(snapshot(seq: 3, version: 9)),
        (_) => events(
          'id: r1:4\ndata: {"seq":4,"messageId":"m1","op":"complete"}\n\n',
        ),
        (_) => jsonResponse(snapshot(status: 'completed', seq: 2, version: 8)),
      ]);
      final adapter = AgentMortgageTransport(wire: wire);
      addTearDown(adapter.dispose);
      await expectLater(
        adapter.submit('client-c', 'hello'),
        throwsA(isA<MortgageTransportError>()),
      );
      expect(wire.calls.where((c) => c.method == 'POST'), hasLength(1));
    },
  );

  test(
    'disposed subscription rejects late completion without another request',
    () async {
      final ready = Completer<void>();
      final late = Completer<MortgageWireResponse>();
      final wire = ScriptedWire([
        (_) => jsonResponse(snapshot()),
        (_) {
          ready.complete();
          return late.future;
        },
      ]);
      final adapter = AgentMortgageTransport(wire: wire);
      final published = <Map<String, dynamic>>[];
      adapter.onSnapshot = published.add;
      final pending = adapter.submit('client-c', 'hello');
      final rejected = expectLater(
        pending,
        throwsA(isA<MortgageTransportError>()),
      );
      await ready.future;
      adapter.dispose();
      late.complete(
        events(
          'id: r1:2\ndata: {"seq":2,"messageId":"m1","op":"complete"}\n\n',
        ),
      );
      await rejected;
      expect(published, hasLength(1));
      expect(published.single['status'], 'running');
      expect(wire.calls, hasLength(2));
    },
  );

  test('only explicit IPv4 HTTP loopback origins are accepted', () {
    expect(validateMortgageLoopback('http://127.0.0.1:12345/').port, 12345);
    for (final url in [
      'https://127.0.0.1:1',
      'http://localhost:1',
      'http://127.0.0.1',
      'http://127.0.0.1:0',
      'http://user@127.0.0.1:1',
      'http://127.0.0.1:1/private',
      'http://127.0.0.1:1?',
      'http://127.0.0.1:1#',
    ]) {
      expect(
        () => validateMortgageLoopback(url),
        throwsA(isA<MortgageTransportError>()),
      );
    }
  });

  for (final status in [301, 401, 403, 406, 415]) {
    test(
      'HTTP $status fails closed without submit or fixture fallback',
      () async {
        final wire = ScriptedWire([(_) => jsonResponse({}, status: status)]);
        final adapter = AgentMortgageTransport(wire: wire);
        addTearDown(adapter.dispose);
        final published = <Map<String, dynamic>>[];
        adapter.onSnapshot = published.add;
        await expectLater(
          adapter.submit('client-c', '  exact user text  '),
          throwsA(
            isA<MortgageTransportError>().having(
              (e) => e.status,
              'status',
              status,
            ),
          ),
        );
        expect(wire.calls, hasLength(1));
        expect(published, isEmpty);
        expect(wire.calls.single.body!['message'], '  exact user text  ');
        expect(wire.calls.single.body!['fixtureScenarioId'], 'mortgage-zero');
        expect(wire.calls.single.accept, mortgageMedia);
      },
    );
  }

  test(
    'legacy media is refused rather than interpreted as component results',
    () async {
      final wire = ScriptedWire([
        (_) => jsonResponse(snapshot(), media: 'application/json'),
      ]);
      final adapter = AgentMortgageTransport(wire: wire);
      addTearDown(adapter.dispose);
      await expectLater(
        adapter.submit('client-c', 'hello'),
        throwsA(isA<MortgageTransportError>()),
      );
      expect(wire.calls, hasLength(1));
    },
  );

  test('wire IDs are checked and UTF8 is decoded incrementally', () async {
    final event = {
      'seq': 2,
      'messageId': 'm1',
      'op': 'snapshot',
      'message': {
        'version': '1.0',
        'id': 'm1',
        'role': 'assistant',
        'components': [
          {
            'id': 'intro',
            'type': 'markdown',
            'state': 'ready',
            'props': {'text': '月供🍁'},
          },
        ],
      },
    };
    final data = 'id: r1:2\r\ndata: ${jsonEncode(event)}\r\n\r\n';
    expect(await decodeUiSse(events(data).bytes, runId: 'r1').toList(), [
      event,
    ]);
    await expectLater(
      decodeUiSse(events(data).bytes, runId: 'stale').toList(),
      throwsFormatException,
    );
    expect(
      await decodeUiSse(events('data: ${jsonEncode(event)}').bytes).toList(),
      isEmpty,
    );
  });

  for (final failure in ['gap', 'eof', 'expired', 'wrong-run']) {
    test(
      '$failure recovers same run snapshot and exclusive watermark without resubmit',
      () async {
        final wire = ScriptedWire([
          (_) => jsonResponse(snapshot()),
          (_) => failure == 'expired'
              ? jsonResponse({}, status: 410)
              : events(
                  failure == 'eof'
                      ? ': heartbeat\n\n'
                      : 'id: ${failure == 'wrong-run' ? 'other' : 'r1'}:3\ndata: {"seq":3,"messageId":"m1","op":"complete"}\n\n',
                ),
          (_) => jsonResponse(snapshot(seq: 3)),
          (_) => events(
            'id: r1:3\ndata: {"seq":3,"messageId":"m1","op":"complete"}\n\n'
            'id: r1:4\ndata: {"seq":4,"messageId":"m1","op":"complete"}\n\n',
          ),
          (_) => jsonResponse(
            snapshot(status: 'failed', seq: 4, version: 7, amount: 987),
          ),
        ]);
        final adapter = AgentMortgageTransport(wire: wire);
        addTearDown(adapter.dispose);
        final result = await adapter.submit('client-c', 'hello');
        expect(result['status'], 'failed');
        expect(result['messageVersion'], 7);
        expect(result['uiMessage']['components'][1]['props']['value'], 987);
        expect(wire.calls.where((c) => c.method == 'POST'), hasLength(1));
        expect(wire.calls[1].query, {'afterSeq': '1'});
        expect(wire.calls[3].query, {'afterSeq': '3'});
        expect(wire.calls[2].path, '/v1/agent/runs/r1');
        expect(wire.calls[4].path, '/v1/agent/runs/r1');
      },
    );
  }

  test(
    'disconnect and snapshot failure cannot produce a local success',
    () async {
      final wire = ScriptedWire([
        (_) => jsonResponse(snapshot()),
        (_) => events(''),
        (_) => jsonResponse({}, status: 401),
      ]);
      final adapter = AgentMortgageTransport(wire: wire);
      addTearDown(adapter.dispose);
      final published = <Map<String, dynamic>>[];
      adapter.onSnapshot = published.add;
      await expectLater(
        adapter.submit('client-c', 'hello'),
        throwsA(isA<MortgageTransportError>()),
      );
      expect(published.every((s) => s['status'] == 'running'), isTrue);
      expect(wire.calls.where((c) => c.method == 'POST'), hasLength(1));
    },
  );

  test(
    'POST transport retry retains request identity and exact payload',
    () async {
      final wire = ScriptedWire([
        (_) => throw const MortgageTransportError('unavailable'),
        (_) => jsonResponse(snapshot(status: 'completed', seq: 4, version: 2)),
      ]);
      final adapter = AgentMortgageTransport(wire: wire);
      addTearDown(adapter.dispose);
      await adapter.submit('client-c', '  original  ');
      expect(wire.calls[0].body, wire.calls[1].body);
      expect(wire.calls[0].body!['clientMessageId'], isNotEmpty);
    },
  );

  test(
    'late accepted run cannot replace a newer run even at same message version',
    () async {
      final late = Completer<MortgageWireResponse>();
      final wire = ScriptedWire([
        (_) => late.future,
        (_) => jsonResponse(
          snapshot(run: 'r2', status: 'completed', seq: 4, version: 2),
        ),
      ]);
      final adapter = AgentMortgageTransport(wire: wire);
      addTearDown(adapter.dispose);
      final published = <Map<String, dynamic>>[];
      adapter.onSnapshot = published.add;
      final first = adapter.submit('client-c', 'first');
      final rejected = expectLater(
        first,
        throwsA(isA<MortgageTransportError>()),
      );
      await Future<void>.delayed(Duration.zero);
      await adapter.submit('client-c', 'second');
      late.complete(jsonResponse(snapshot(run: 'r1', version: 2)));
      await rejected;
      expect(published.map((s) => s['runId']), ['r2']);
      expect(wire.calls, hasLength(2));
    },
  );

  test('interaction uses server component/version, keeps retry key and refreshes conflict', () async {
    final initial = snapshot(status: 'completed', seq: 4, version: 9);
    final latest = snapshot(
      run: 'r2',
      status: 'completed',
      seq: 4,
      version: 10,
      amount: 777,
    );
    final wire = ScriptedWire([
      (_) => jsonResponse(initial),
      (_) => throw const MortgageTransportError('unavailable'),
      (_) => jsonResponse({}, status: 409),
      (_) => jsonResponse({
        'items': [latest],
        'page': {'hasMore': false},
      }),
    ]);
    final adapter = AgentMortgageTransport(wire: wire);
    addTearDown(adapter.dispose);
    await adapter.submit('client-c', 'hello');
    final draft = {'principal': 72000, 'annualRate': 0, 'years': 10};
    await expectLater(
      adapter.recalculate(
        messageId: 'm1',
        clientInteractionId: 'interaction-1',
        expectedMessageVersion: 9,
        parameters: draft,
      ),
      throwsA(isA<FixtureConflict>()),
    );
    expect(wire.calls[1].body, wire.calls[2].body);
    expect(wire.calls[1].body, {
      'clientInteractionId': 'interaction-1',
      'componentId': 'loan',
      'expectedMessageVersion': 9,
      'operation': 'recalculateMortgage',
      'parameters': draft,
    });
    expect(draft['principal'], 72000);
    expect(wire.calls.last.path, '/v1/me/conversations/server-c/messages');
    expect(wire.calls.last.accept, mortgageMedia);
  });

  test(
    'remote lists and vendor history follow server cursors without preferences',
    () async {
      final wire = ScriptedWire([
        (_) => jsonResponse({
          'items': [
            {'id': 'server-c', 'title': 'hello'},
          ],
          'page': {'hasMore': true, 'nextCursor': 'opaque'},
        }, media: 'application/json'),
        (_) => jsonResponse({
          'items': [],
          'page': {'hasMore': false},
        }, media: 'application/json'),
        (_) => jsonResponse({
          'items': [
            {'id': 'u1', 'role': 'user', 'content': 'hello'},
            snapshot(status: 'completed', seq: 4, version: 2),
          ],
          'page': {'hasMore': false},
        }),
      ]);
      final adapter = AgentMortgageTransport(wire: wire);
      addTearDown(adapter.dispose);
      expect((await adapter.conversations()).single['id'], 'server-c');
      expect(wire.calls[1].query!['cursor'], 'opaque');
      expect((await adapter.messages('server-c')), hasLength(2));
      expect(wire.calls.first.accept, 'application/json');
      expect(wire.calls.last.accept, mortgageMedia);
    },
  );
}
