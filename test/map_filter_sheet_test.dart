import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:youju_ai/data/models.dart';
import 'package:youju_ai/data/repository.dart';
import 'package:youju_ai/ui.dart';

void main() {
  testWidgets(
    'map filters retain independent handles, bedroom union and upcoming event window',
    (t) async {
      t.view.physicalSize = const Size(900, 1800);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      Query result = const Query();
      await t.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (ctx) => Scaffold(
              body: TextButton(
                child: const Text('Open'),
                onPressed: () async {
                  final next = await showModalBottomSheet<Query>(
                    context: ctx,
                    isScrollControlled: true,
                    builder: (_) => FilterSheet(initial: result),
                  );
                  if (next != null) result = next;
                },
              ),
            ),
          ),
        ),
      );
      Future<void> tap(Finder finder) async {
        await t.ensureVisible(finder);
        await t.tap(finder);
        await t.pumpAndSettle();
      }

      await tap(find.text('Open'));
      final range = find.byType(RangeSlider);
      await t.ensureVisible(range);
      final rect = t.getRect(range);
      await t.tapAt(Offset(rect.left + rect.width * .2, rect.center.dy));
      await t.pumpAndSettle();
      await t.tapAt(Offset(rect.left + rect.width * .8, rect.center.dy));
      await t.pumpAndSettle();
      await tap(find.widgetWithText(FilterChip, '2'));
      await tap(find.widgetWithText(FilterChip, '5+'));
      await tap(find.widgetWithText(ChoiceChip, '2+').first);
      await tap(find.widgetWithText(ChoiceChip, '5+').last);
      await tap(find.widgetWithText(ChoiceChip, '明天'));
      await tap(find.byKey(const Key('apply-filters')));
      final repo = ApiRepository(const ApiClient());
      final filters = (await repo.selection(result))['filters'] as Map;
      expect(filters['bedroomCounts'], [2, 5]);
      expect(filters['minBathrooms'], 2);
      expect(filters['minParkingSpaces'], 5);
      expect(filters['openHouse'], 'tomorrow');
      expect(filters['currency'], 'CAD');
      expect(result.minPrice, greaterThan(0));
      expect(result.maxPrice, greaterThan(result.minPrice!));
      await tap(find.text('Open'));
      expect(
        t.widget<FilterChip>(find.widgetWithText(FilterChip, '5+')).selected,
        true,
      );
      await tap(find.widgetWithText(FilterChip, '所有'));
      await tap(find.widgetWithText(ChoiceChip, '不筛选'));
      await tap(find.byKey(const Key('apply-filters')));
      final cleared = (await repo.selection(result))['filters'] as Map;
      expect(cleared.containsKey('bedroomCounts'), false);
      expect(cleared.containsKey('openHouse'), false);
    },
  );
}
