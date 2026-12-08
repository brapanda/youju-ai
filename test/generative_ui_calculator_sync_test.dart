import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:youju_ai/data/app_state.dart';
import 'package:youju_ai/data/repository.dart';
import 'package:youju_ai/features/generative_ui/protocol.dart';
import 'package:youju_ai/features/generative_ui/renderer.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late UiProtocol protocol;
  late UiHost host;
  late AppState appState;
  late ComponentRegistry registry;

  setUpAll(() async {
    protocol = await UiProtocol.load();
  });
  setUp(() {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    appState = AppState(repository: DevelopmentRepository(), mock: true);
    host = UiHost(
      state: appState,
      properties: const {},
      onOpen: (_) {},
      onMap: (_) {},
      onAsk: (_) {},
    );
    registry = ComponentRegistry.standard();
  });
  tearDown(() => appState.dispose());

  Future<void> render(
    WidgetTester tester,
    Map<String, dynamic> props, {
    String id = 'calculator-a',
    String type = 'mortgage_calculator',
  }) async {
    final component = <String, dynamic>{
      'id': id,
      'type': type,
      'state': 'ready',
      'props': props,
    };
    expect(protocol.validComponent(component), isTrue);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: ComponentRenderer(
            component: component,
            protocol: protocol,
            registry: registry,
            host: host,
          ),
        ),
      ),
    ));
    await tester.pump();
    expect(tester.takeException(), isNull);
  }

  Finder field(String name) => find.widgetWithText(TextFormField, name);

  String visibleText(WidgetTester tester, String name) => tester
      .widget<EditableText>(find.descendant(
        of: field(name),
        matching: find.byType(EditableText),
      ))
      .controller.text;

  const original = <String, dynamic>{
    'principal': 120000,
    'annualRate': 0,
    'years': 10,
  };

  testWidgets('Clean same-identity refresh updates visible controllers and result',
      (tester) async {
    await render(tester, original);
    final state = tester.state(find.byType(UiCalculator));
    expect(find.text(r'CAD $1,000.00'), findsOneWidget);
    await render(tester, {
      'principal': 350000,
      'annualRate': 4.75,
      'years': 25,
    });
    expect(tester.state(find.byType(UiCalculator)), same(state));
    expect(visibleText(tester, 'principal'), '350000');
    expect(visibleText(tester, 'annualRate'), '4.75');
    expect(visibleText(tester, 'years'), '25');
    expect(find.text(r'CAD $1,995.41'), findsOneWidget);
    expect(find.text('Draft (unsubmitted)'), findsNothing);
  });

  testWidgets('Dirty text survives confirmed updates, including invalid drafts',
      (tester) async {
    await render(tester, original);
    final state = tester.state(find.byType(UiCalculator));
    final drafts = ['999999', '', '-', '1.', 'invalid'];
    for (var i = 0; i < drafts.length; i++) {
      await tester.enterText(field('principal'), drafts[i]);
      await tester.pump();
      expect(find.text('Draft (unsubmitted)'), findsOneWidget);
      expect(find.text('Latest confirmed result'), findsOneWidget);
      if (i == 0) {
        // Typing never changes the confirmed result into a local preview.
        expect(find.text(r'CAD $1,000.00'), findsOneWidget);
      }
      // Recreating the registry must not change component identity either.
      registry = ComponentRegistry.standard();
      await render(tester, {
        'principal': 480000 + i * 24000,
        'annualRate': 0,
        'years': 20,
      });
      expect(tester.state(find.byType(UiCalculator)), same(state));
      expect(visibleText(tester, 'principal'), drafts[i]);
      expect(visibleText(tester, 'years'), '10');
      expect(visibleText(tester, 'annualRate'), '0');
      expect(find.text('CAD \$2,${i}00.00'), findsOneWidget);
      expect(find.text('Draft (unsubmitted)'), findsOneWidget);
    }
  });

  testWidgets('Rental inputs refresh while clean and preserve a later draft',
      (tester) async {
    await render(tester, {'price': 480000, 'monthlyRent': 2102},
        type: 'rental_yield_calculator');
    final state = tester.state(find.byType(UiCalculator));
    expect(find.text('5.26%'), findsOneWidget);
    await render(tester, {'price': 120000, 'monthlyRent': 523.5},
        type: 'rental_yield_calculator');
    expect(tester.state(find.byType(UiCalculator)), same(state));
    expect(visibleText(tester, 'price'), '120000');
    expect(visibleText(tester, 'monthlyRent'), '523.5');
    expect(find.text('5.24%'), findsOneWidget);
    await tester.enterText(field('monthlyRent'), '12.');
    await render(tester, {'price': 240000, 'monthlyRent': 1000},
        type: 'rental_yield_calculator');
    expect(visibleText(tester, 'monthlyRent'), '12.');
    expect(visibleText(tester, 'price'), '120000');
    expect(find.text('5.00%'), findsOneWidget);
    expect(find.text('Draft (unsubmitted)'), findsOneWidget);
  });

  testWidgets('A distinct component ID does not inherit edits', (tester) async {
    await render(tester, original);
    final state = tester.state(find.byType(UiCalculator));
    await tester.enterText(field('principal'), 'unfinished');
    await render(tester, original, id: 'calculator-b');
    expect(tester.state(find.byType(UiCalculator)), isNot(same(state)));
    expect(visibleText(tester, 'principal'), '120000');
    expect(find.text('Draft (unsubmitted)'), findsNothing);
    expect(find.text(r'CAD $1,000.00'), findsOneWidget);
    // Returning to the old ID creates fresh inputs, rather than reviving a draft.
    await render(tester, original);
    expect(visibleText(tester, 'principal'), '120000');
    expect(find.text('Draft (unsubmitted)'), findsNothing);
  });

  testWidgets('Changing calculator type at the same ID resets state',
      (tester) async {
    await render(tester, original);
    final state = tester.state(find.byType(UiCalculator));
    await tester.enterText(field('principal'), '-');
    await render(tester, {'price': 120000, 'monthlyRent': 523.5},
        type: 'rental_yield_calculator');
    expect(tester.state(find.byType(UiCalculator)), isNot(same(state)));
    expect(field('principal'), findsNothing);
    expect(visibleText(tester, 'price'), '120000');
    expect(visibleText(tester, 'monthlyRent'), '523.5');
    expect(find.text('5.24%'), findsOneWidget);
    expect(find.text('Draft (unsubmitted)'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    expect(tester.takeException(), isNull);
  });

  // Display cases copied from the supplied calculator-vectors.json. Keep these
  // expectations self-contained: the launcher imports only the Dart files.
  const vectors = <Map<String, dynamic>>[
    {
      'case': 'positive-rate',
      'operation': 'recalculateMortgage',
      'parameters': {'principal': 350000, 'annualRate': 4.75, 'years': 25},
      'display': '1995.41',
    },
    {
      'case': 'fractional-principal',
      'operation': 'recalculateMortgage',
      'parameters': {'principal': 123456.78, 'annualRate': 5.125, 'years': 17},
      'display': '907.83',
    },
    {
      'case': 'half-cent-tie',
      'operation': 'recalculateMortgage',
      'parameters': {'principal': 120.06, 'annualRate': 0, 'years': 1},
      'display': '10.01',
    },
    {
      'case': 'zero-principal',
      'operation': 'recalculateMortgage',
      'parameters': {'principal': 0, 'annualRate': 6, 'years': 5},
      'display': '0.00',
    },
    {
      'case': 'upper-bound',
      'operation': 'recalculateMortgage',
      'parameters': {'principal': 1000000000, 'annualRate': 100, 'years': 50},
      'display': '83333333.33',
    },
    {
      'case': 'gross-yield',
      'operation': 'recalculateRentalYield',
      'parameters': {'price': 480000, 'monthlyRent': 2102},
      'display': '5.26',
    },
    {
      'case': 'half-percent-point-cent-tie',
      'operation': 'recalculateRentalYield',
      'parameters': {'price': 120000, 'monthlyRent': 523.5},
      'display': '5.24',
    },
    {
      'case': 'zero-rent',
      'operation': 'recalculateRentalYield',
      'parameters': {'price': 120000, 'monthlyRent': 0},
      'display': '0.00',
    },
  ];
  for (final vector in vectors.where((v) => v.containsKey('display'))) {
    testWidgets('Real registry calculator vector: ${vector['case']}',
        (tester) async {
      final mortgage = vector['operation'] == 'recalculateMortgage';
      await render(tester, Map<String, dynamic>.from(vector['parameters'] as Map),
          type: mortgage ? 'mortgage_calculator' : 'rental_yield_calculator');
      final expected = mortgage
          ? 'CAD \$${vector['display']}'
          : '${vector['display']}%';
      expect(find.byWidgetPredicate((widget) => widget is Text &&
          widget.data?.replaceAll(',', '') == expected), findsOneWidget);
      expect(find.text('Draft (unsubmitted)'), findsNothing);
    });
  }

  test('Public mortgagePayment retains zero and positive rate behavior', () {
    expect(mortgagePayment(120000, 0, 10), 1000);
    expect(mortgagePayment(350000, 4.75, 25), closeTo(1995.41, .005));
  });
}
