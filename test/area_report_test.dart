import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:youju_ai/features/agent/area_report.dart';

void main() {
  testWidgets('market table and price bars use the same observed medians', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: AreaReport(
            '| 月份 | 有效/已售 | 成交中位价 CAD |\n'
            '| --- | --- | --- |\n| 2026-09 | 0/0 | — |\n'
            '| 2026-10 | 9/9 | 600,000 |\n| 2026-11 | 9/9 | 588,000 |\n\n'
            'TDSB · https://www.tdsb.on.ca/Find-your/School/By-Home-Address',
          ),
        ),
      ),
    );
    expect(find.byType(DataTable), findsOneWidget);
    final bars = tester.widgetList<LinearProgressIndicator>(
      find.byType(LinearProgressIndicator),
    );
    expect(bars.map((bar) => bar.value), [1, .98]);
    expect(find.widgetWithText(TextButton, 'TDSB'), findsOneWidget);
  });
}
