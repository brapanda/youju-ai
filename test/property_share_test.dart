import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:youju_ai/data/repository.dart';
import 'package:youju_ai/features/property/detail_data.dart';
import 'package:youju_ai/features/property/property_share.dart';
import 'property_detail_v11_test.dart' as fixture;

void main() {
  test('parking preserves components and zero, inclusions is last', () {
    final raw = fixture.detail();
    raw['ampProperty'] = Map<String, dynamic>.from(raw['ampProperty'] as Map);
    raw['garageSpaces'] = 1;
    (raw['ampProperty'] as Map).addAll(<String, dynamic>{
      'ParkingSpaces': 0,
      'ParkingTotal': 1,
      'Inclusions': 'Appliances',
    });
    final data = DetailData(ApiRepository.decodeProperty(raw));
    expect(data.parkingSummary, 'Garage 1 + Parking 0 (Total 1)');
    expect(data.overview['停车位'], contains('Total 1'));
    expect(data.overview.containsKey('总停车位'), isFalse);
    expect(data.groups['室内空间']!.keys.last, '包含物品');
    raw['garageSpaces'] = null;
    expect(
      DetailData(ApiRepository.decodeProperty(raw)).parkingSummary,
      'Parking 0 (Total 1)',
    );
    (raw['ampProperty'] as Map)['ParkingSpaces'] = null;
    raw['parkingSpaces'] = null;
    expect(
      DetailData(ApiRepository.decodeProperty(raw)).parkingSummary,
      'Total 1',
    );
  });

  test('share text contains public fields and suppresses locked data', () {
    final raw = fixture.detail();
    final text = propertyShareText(ApiRepository.decodeProperty(raw));
    expect(text, contains(r'Sold $380,000'));
    expect(text, contains('TEST-M-001'));
    expect(text, contains('Acceptance address, Markham, L6B 0R1'));
    expect(text, isNot(contains('http')));
    raw['access'] = 'locked';
    expect(propertyShareText(ApiRepository.decodeProperty(raw)), 'Youju AI');
  });

  testWidgets('share sheet copies and invokes native chooser with anchor', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    String? copied;
    Map<dynamic, dynamic>? shared;
    const channel = MethodChannel('dev.fluttercommunity.plus/share');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
        }
        return null;
      },
    );
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
      call,
    ) async {
      shared = call.arguments as Map;
      return 'dev.fluttercommunity.plus/share/dismissed';
    });
    addTearDown(() {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        null,
      );
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      );
    });
    final property = ApiRepository.decodeProperty(fixture.detail());
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showPropertyShareSheet(context, property),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('复制房源摘要'));
    await tester.pumpAndSettle();
    expect(copied, propertyShareText(property));
    await tester.tap(find.text('微信、短信及其他应用'));
    await tester.pumpAndSettle();
    expect(shared?['text'], copied);
    expect(shared?['originWidth'], greaterThan(0));
    expect(find.text('小程序分享暂未开通'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
