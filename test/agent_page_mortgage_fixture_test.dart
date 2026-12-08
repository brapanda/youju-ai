import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import 'package:youju_ai/data/agent_mortgage_fixture.dart';
import 'package:youju_ai/data/app_state.dart';
import 'package:youju_ai/data/repository.dart';
import 'package:youju_ai/features/agent/agent_page.dart';
import 'package:youju_ai/features/generative_ui/protocol.dart';
import 'package:youju_ai/features/generative_ui/renderer.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const enabled = bool.fromEnvironment('YOUJU_AGENT_MORTGAGE_FIXTURE');
  setUp(() {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
  });
  test(
    'run version identity retry conflict and independent conversations',
    () async {
      final adapter = DevelopmentRepository().mortgageFixture;
      final first = await adapter.submit('one', 'arbitrary input');
      final second = await adapter.submit('two', 'arbitrary input');
      final id = first['message']['id'] as String;
      expect(second['message']['id'], isNot(id));
      expect(first['lastSeq'], 4);
      expect(first['messageVersion'], 2);
      final parameters = <String, dynamic>{
        'principal': 72000,
        'annualRate': 0,
        'years': 10,
      };
      Future<Map<String, dynamic>> send(
        String key,
        int version,
        Map<String, dynamic> values,
      ) => adapter.recalculate(
        messageId: id,
        clientInteractionId: key,
        expectedMessageVersion: version,
        parameters: values,
      );
      final pending = send('i1', 2, parameters);
      expect(
        () => send('other', 2, parameters),
        throwsA(isA<FixtureConflict>()),
      );
      final retry = send('i1', 2, parameters);
      final revised = await pending;
      expect(await retry, revised);
      expect(revised['message']['id'], id);
      expect(revised['runId'], isNot(first['runId']));
      expect(revised['messageVersion'], 3);
      expect(revised['lastSeq'], 4);
      final components = revised['uiMessage']['components'] as List;
      expect(components.map((c) => c['id']), ['loan', 'monthly']);
      expect(components[0]['props']['principal'], 72000);
      expect(components[1]['props']['value'], 600);
      expect(await send('i1', 2, parameters), revised);
      expect(
        () => send('i1', 2, {...parameters, 'principal': 60000}),
        throwsA(isA<FixtureConflict>()),
      );
      expect(
        () => send('stale', 2, parameters),
        throwsA(isA<FixtureConflict>()),
      );
      expect(
        () => send('invalid', 3, {...parameters, 'years': 0}),
        throwsFormatException,
      );
      expect(adapter.snapshot(second['message']['id'])['messageVersion'], 2);
      revised['uiMessage']['components'].clear();
      expect(adapter.snapshot(id)['uiMessage']['components'], hasLength(2));
      final reopened = DevelopmentRepository().mortgageFixture;
      reopened.restore(adapter.snapshot(id));
      final next = await reopened.recalculate(
        messageId: id,
        clientInteractionId: 'cold',
        expectedMessageVersion: 3,
        parameters: {...parameters, 'principal': 60000},
      );
      expect(next['messageVersion'], 4);
      expect(next['uiMessage']['components'][1]['props']['value'], 500);
    },
  );
  test(
    'run reducer rejects gaps and post-complete writes but ignores duplicates',
    () async {
      final store = UiStreamStore(await UiProtocol.load());
      final first = <String, dynamic>{
        'seq': 1,
        'messageId': 'm',
        'op': 'snapshot',
        'message': {
          'version': '1.0',
          'id': 'm',
          'role': 'assistant',
          'components': [],
        },
      };
      store.apply(first);
      store.apply(first);
      expect(store.sequence, 1);
      expect(
        () => store.apply({'seq': 3, 'messageId': 'm', 'op': 'complete'}),
        throwsFormatException,
      );
      store.apply({'seq': 2, 'messageId': 'm', 'op': 'complete'});
      store.apply(first);
      expect(store.completed, isTrue);
      expect(
        () => store.apply({
          'seq': 3,
          'messageId': 'm',
          'op': 'remove',
          'componentId': 'loan',
        }),
        throwsFormatException,
      );
      expect(store.sequence, 2);
    },
  );
  test(
    'confirmed subject storage is separate from legacy and ordinary storage',
    () async {
      final prefs = SharedPreferencesAsync();
      const legacy = '[{"id":"old","messages":["legacy text"]}]';
      await prefs.setString('youju.dev.history', legacy);
      final state = AppState(repository: DevelopmentRepository(), mock: true);
      addTearDown(state.dispose);
      final snapshot = await (state.repository as DevelopmentRepository)
          .mortgageFixture
          .submit('c', 'q');
      await state.restore();
      expect(state.mortgageFixtureEnabled, enabled);
      if (enabled) {
        expect(state.conversations, isEmpty);
        state.saveConversation('c', ['q'], fixtureSnapshots: [snapshot]);
        await state.flush();
        expect(await prefs.getString('youju.dev.history'), legacy);
        final reopened = AppState(
          repository: DevelopmentRepository(),
          mock: true,
        );
        addTearDown(reopened.dispose);
        await reopened.restore();
        expect(reopened.conversations.single.fixtureSnapshots.single, snapshot);
        final ordinary = AppState(
          repository: DevelopmentRepository(),
          mock: false,
        );
        addTearDown(ordinary.dispose);
        expect(ordinary.mortgageFixtureEnabled, isFalse);
        await ordinary.restore();
        expect(ordinary.conversations, isEmpty);
        ordinary.saveConversation('normal', ['ordinary']);
        await ordinary.flush();
        expect(
          await prefs.getString(mortgageFixtureHistoryKey),
          contains(snapshot['runId']),
        );
      } else {
        expect(state.conversations.single.messages, ['legacy text']);
        expect(state.conversations.single.fixtureSnapshots, isEmpty);
      }
    },
  );
  testWidgets(
    'real page confirms actual edits and drops a superseded completion',
    (tester) async {
      if (!enabled) return;
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1100, 1700);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final state = AppState(repository: DevelopmentRepository(), mock: true);
      addTearDown(state.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AgentPage(
              state: state,
              onOpen: (_, _) {},
              onMap: (_) {},
              navigation: const SizedBox.shrink(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('agent-input')),
        'any mortgage question',
      );
      await tester.tap(find.byIcon(Icons.arrow_upward_rounded));
      await tester.pumpAndSettle();
      final original = state.conversations.single.fixtureSnapshots.single;
      final id = original['message']['id'];
      final principal = find.descendant(
        of: find.byType(UiCalculator),
        matching: find.byWidgetPredicate(
          (w) => w is EditableText && w.controller.text == '120000',
        ),
      );
      await tester.enterText(principal, '72000');
      await tester.pumpAndSettle();
      expect(state.conversations.single.fixtureSnapshots.single, original);
      await tester.tap(find.byKey(const Key('agent-fixture-recalculate')));
      await tester.pumpAndSettle();
      final confirmed = state.conversations.single.fixtureSnapshots.single;
      expect(confirmed['message']['id'], id);
      expect(confirmed['uiMessage']['components'][1]['props']['value'], 600);
      expect(
        tester
            .widgetList<ComponentRenderer>(find.byType(ComponentRenderer))
            .map((r) => r.component['id']),
        ['loan', 'monthly'],
      );
      final dynamic page = tester.state(find.byType(AgentPage));
      final Future<void> pending = page.send('pending');
      page.newConversation();
      await pending;
      await tester.pumpAndSettle();
      expect(find.byType(ComponentRenderer), findsNothing);
      expect(state.conversations.single.fixtureSnapshots, hasLength(1));
      await state.flush();
    },
  );
  testWidgets(
    'calculator keeps edits made after explicit submit and adopts confirmed values separately',
    (tester) async {
      final accepted = Completer<void>();
      Map<String, dynamic>? submitted;
      final props = <String, dynamic>{
        'principal': 120000,
        'annualRate': 0,
        'years': 10,
      };
      Future<void> mount(Map<String, dynamic> confirmed) => tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: UiCalculator(
              key: const ValueKey('calculator'),
              type: 'mortgage_calculator',
              props: confirmed,
              onSubmit: (values) {
                submitted = Map.of(values);
                return accepted.future;
              },
            ),
          ),
        ),
      );
      await mount(props);
      Finder principal(String value) => find.byWidgetPredicate(
        (w) => w is EditableText && w.controller.text == value,
      );
      await tester.enterText(principal('120000'), '60000');
      await tester.pump();
      expect(submitted, isNull);
      await tester.tap(find.byKey(const Key('agent-fixture-recalculate')));
      await tester.pump();
      expect(submitted!['principal'], 60000);
      await tester.enterText(principal('60000'), '72000');
      await tester.pump();
      await mount({...props, 'principal': 60000});
      accepted.complete();
      await tester.pumpAndSettle();
      expect(principal('72000'), findsOneWidget);
      expect(find.text('CAD \$500.00'), findsOneWidget);
      expect(find.text('Draft (unsubmitted)'), findsOneWidget);
      await tester.tap(find.text('Use confirmed parameters'));
      await tester.pumpAndSettle();
      expect(principal('60000'), findsOneWidget);
      expect(find.text('Draft (unsubmitted)'), findsNothing);
    },
  );
  for (final principal in [60000, 72000]) {
    testWidgets('real drawer cold restores only confirmed $principal', (
      tester,
    ) async {
      if (!enabled) return;
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1100, 1700);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      Future<void> mount(AppState state) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: AgentPage(
                state: state,
                onOpen: (_, _) {},
                onMap: (_) {},
                navigation: const SizedBox.shrink(),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      Finder field(num current) => find.descendant(
        of: find.byType(UiCalculator),
        matching: find.byWidgetPredicate(
          (w) =>
              w is EditableText && num.tryParse(w.controller.text) == current,
        ),
      );
      final original = AppState(
        repository: DevelopmentRepository(),
        mock: true,
      );
      addTearDown(original.dispose);
      await mount(original);
      await tester.enterText(
        find.byKey(const Key('agent-input')),
        'cold question',
      );
      await tester.tap(find.byIcon(Icons.arrow_upward_rounded));
      await tester.pumpAndSettle();
      await tester.enterText(field(120000), '$principal');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('agent-fixture-recalculate')));
      await tester.pumpAndSettle();
      final saved = fixtureCopy(
        original.conversations.single.fixtureSnapshots.single,
      );
      await tester.enterText(field(principal), '84000');
      await tester.pumpAndSettle();
      await original.flush();
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      final cold = AppState(repository: DevelopmentRepository(), mock: true);
      addTearDown(cold.dispose);
      await cold.restore();
      expect(cold.conversations.single.fixtureSnapshots.single, saved);
      await mount(cold);
      expect(find.byType(ComponentRenderer), findsNothing);
      await tester.tap(find.byIcon(Icons.menu_rounded));
      await tester.pumpAndSettle();
      await tester.tap(
        find.ancestor(
          of: find.text('cold question'),
          matching: find.byType(ListTile),
        ),
      );
      await tester.pumpAndSettle();
      expect(field(principal), findsOneWidget);
      final renderers = tester
          .widgetList<ComponentRenderer>(find.byType(ComponentRenderer))
          .toList();
      expect(renderers[0].component['props']['principal'], principal);
      expect(renderers[1].component['props']['value'], principal ~/ 120);
      expect(
        find.byKey(
          ValueKey<String>('agent-fixture-assistant:${saved['message']['id']}'),
        ),
        findsOneWidget,
      );
      expect(cold.conversations.single.fixtureSnapshots.single, saved);
    });
  }
}
