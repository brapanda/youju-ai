import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:youju_ai/core/app_language.dart';
import 'package:youju_ai/core/catalog.dart';
import 'package:youju_ai/data/app_state.dart';
import 'package:youju_ai/data/models.dart';
import 'package:youju_ai/data/repository.dart';
import 'package:youju_ai/features/property/detail_data.dart';
import 'package:youju_ai/features/property/rent_includes.dart';
import 'package:youju_ai/features/property/property_detail.dart';
import 'package:youju_ai/features/property/property_navigation.dart';
import 'listing_detail_acceptance_test.dart' as fixture;

Map<String, dynamic> detail({String status = 'Sold'}) => {
  ...fixture.record('detail-test', 0),
  'status': status,
  'location': {'latitude': 43.65, 'longitude': -79.38},
  'ampProperty': {
    'ListingId': 'TEST-M-001',
    'ClosePrice': 380000,
    'CloseDate': '2026-11-02',
    'City': 'Markham',
    'CityRegion': 'Cornell',
    'PostalCode': 'L6B 0R1',
    'BedroomsAboveGrade': 4,
    'BedroomsBelowGrade': 2,
    'BathroomsTotalInteger': 3,
    'AssociationFee': 0, 'TaxAnnualAmount': 2080, 'TaxYear': 2024,
    'ListingContractDate': '2026-10-30',
    'PublicRemarks': 'Original public remarks.',
    'Basement': ['Finished'], 'HeatTypeMulti': ['Forced Air'],
    'PrivateUndeclaredField':
        99, // deliberately undeclared: must not enter the model
  },
  'rooms': [
    {
      'RoomKey': 'room1',
      'RoomType': 'Living Room',
      'RoomLevel': 'Main',
      'RoomLength': 3,
      'RoomWidth': 4,
      'RoomLengthWidthUnits': 'Meters',
      'RoomFeature1': 'Large Window',
    },
  ],
};

void main() {
  setUp(
    () => SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty(),
  );
  test(
    'new detail uses declared fields only and preserves zero, components and currency',
    () {
      final p = ApiRepository.decodeProperty(detail());
      final d = DetailData(p);
      expect(d.bedrooms, '4+2');
      expect(d.closePrice, r'$380,000');
      expect(d.overview['成交价'], r'$380,000');
      expect(d.overview['成交日期'], '2026-11-02');
      expect(d.tax, r'$2,080/2024');
      expect(d.money('AssociationFee'), r'$0');
      expect(d.amp.containsKey('PrivateUndeclaredField'), isFalse);
      expect(d.city, 'Markham');
      expect(d.community, 'Cornell');
      expect(d.fullAddress, 'Acceptance address, Markham, L6B 0R1');
      // A coordinate-bearing listing must still send its city in the navigation destination.
      expect(propertyNavigationDestination(p), d.fullAddress);
      expect(
        DetailData(
          ApiRepository.decodeProperty({...detail(), 'status': 'Active'}),
        ).closePrice,
        isNull,
      );
      final locked = ApiRepository.decodeProperty({
        ...detail(),
        'access': 'locked',
      });
      expect(locked.ampProperty, isEmpty);
      expect(locked.rooms, isEmpty);
    },
  );
  test(
    'room conversion only converts known explicit units and unknowns stay raw',
    () {
      expect(
        roomDimensions({
          'RoomLength': 3,
          'RoomWidth': 4,
          'RoomLengthWidthUnits': 'Meters',
        }, false),
        '3.00 × 4.00 m',
      );
      expect(
        roomDimensions({
          'RoomLength': 3,
          'RoomWidth': 4,
          'RoomLengthWidthUnits': 'Meters',
        }, true),
        '9.84 × 13.12 ft',
      );
      expect(
        roomDimensions({
          'RoomLength': 3,
          'RoomWidth': 4,
          'RoomDimensions': 'source dimensions',
        }, true),
        'source dimensions',
      );
      for (final value in [null, '', 'null', 'Not Provided', <String>[]]) {
        expect(presentValue(value), isNull);
      }
      expect(presentValue(0), '0');
      expect(presentValue(false), 'No');
      expect(presentValue(['A,B', 'C']), 'A,B · C');
    },
  );
  testWidgets(
    'compact header, copy, original/close price, room units and structured nearby query',
    (t) async {
      t.view.physicalSize = const Size(390, 844);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      String? clipboard;
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            clipboard = (call.arguments as Map)['text'] as String;
          }
          return null;
        },
      );
      addTearDown(
        () => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      Query? query;
      final p = ApiRepository.decodeProperty(detail());
      final state = AppState(
        repository: const ApiRepository(ApiClient()),
        mock: false,
      );
      await t.pumpWidget(
        LanguageScope(
          language: 'zh-Hans',
          onChanged: (_) {},
          child: MaterialApp(
            home: Scaffold(
              body: PropertyDetailView(
                property: p,
                state: state,
                onMapQuery: (q) => query = q,
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(find.text('4+2'), findsOneWidget);
      expect(find.text('未提供'), findsNothing);
      expect(find.byKey(const ValueKey('detail-fact-车库')), findsNothing);
      expect(find.byKey(const ValueKey('detail-fact-停车位')), findsOneWidget);
      expect(
        t
            .widget<LText>(find.byKey(const Key('original-price')))
            .style
            ?.decoration,
        TextDecoration.lineThrough,
      );
      expect(find.text(r'$380,000'), findsNWidgets(2));
      await t.ensureVisible(find.text('TEST-M-001').first);
      await t.tap(find.widgetWithText(TextButton, 'TEST-M-001'));
      await t.pumpAndSettle();
      expect(clipboard, 'TEST-M-001');
      await t.ensureVisible(find.byTooltip('复制地址'));
      await t.tap(find.byTooltip('复制地址'));
      await t.pumpAndSettle();
      expect(clipboard, 'Acceptance address, Markham, L6B 0R1');
      await t.ensureVisible(find.widgetWithText(TextButton, 'Cornell'));
      await t.tap(find.widgetWithText(TextButton, 'Cornell'));
      await t.pumpAndSettle();
      expect(t.getTopLeft(find.text('位置')).dy, lessThan(844));
      await t.ensureVisible(find.widgetWithText(Tab, '房间'));
      await t.tap(find.widgetWithText(Tab, '房间'));
      await t.pumpAndSettle();
      expect(find.text('3.00 × 4.00 m'), findsOneWidget);
      await t.ensureVisible(find.text('ft'));
      await t.tap(find.text('ft'));
      await t.pumpAndSettle();
      expect(find.text('9.84 × 13.12 ft'), findsOneWidget);
      await t.ensureVisible(find.text('附近成交'));
      await t.tap(find.text('附近成交'));
      await t.pumpAndSettle();
      expect(query?.kind, ListingKind.sale);
      expect(query?.status, 'Sold');
      expect(query?.latitude, 43.65);
      expect(query?.longitude, -79.38);
      expect(query?.ids, isNull);
      await t.ensureVisible(find.text('附近出租'));
      await t.tap(find.text('附近出租'));
      await t.pumpAndSettle();
      expect(query?.kind, ListingKind.rent);
      expect(query?.status, 'Active');
      expect(t.takeException(), isNull);
    },
  );
  testWidgets(
    'rent includes hides None-only and highlights actual included values',
    (t) async {
      await t.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: RentIncludesSection(included: ['None'])),
        ),
      );
      expect(find.text('出租包含'), findsNothing);
      await t.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: RentIncludesSection(included: ['None', 'Heat', 'Water']),
          ),
        ),
      );
      expect(find.text('出租包含'), findsOneWidget);
      expect(find.text('None'), findsNothing);
      expect(find.byIcon(Icons.thermostat_outlined), findsOneWidget);
      expect(find.byIcon(Icons.water_drop_outlined), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );
  test(
    'explicit centimetre and inch fields permit conversion without generic units',
    () {
      expect(
        roomHasConvertibleUnits({'RoomLengthCm': 300, 'RoomWidthCm': 400}),
        isTrue,
      );
      expect(
        roomDimensions({'RoomLengthCm': 300, 'RoomWidthCm': 400}, true),
        '9.84 × 13.12 ft',
      );
      expect(
        roomDimensions({'RoomLengthIn': 120, 'RoomWidthIn': 96}, true),
        '10.00 × 8.00 ft',
      );
      expect(
        roomHasConvertibleUnits({'RoomLengthCm': 300, 'RoomWidth': 4}),
        isFalse,
      );
    },
  );
  testWidgets(
    'one room table header across floors and unknown units give tap feedback',
    (t) async {
      t.view.physicalSize = const Size(390, 844);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      final raw = detail();
      raw['rooms'] = [
        {
          'RoomKey': 'ground',
          'RoomLevel': 'Ground',
          'RoomType': 'Family Room',
          'RoomLength': 6.4,
          'RoomWidth': 2.6,
          'RoomFeature1': 'Bay Window',
        },
        {
          'RoomKey': 'second',
          'RoomLevel': 'Second',
          'RoomType': 'Living Room',
          'RoomLength': 6.5,
          'RoomWidth': 3.7,
          'RoomFeature1': 'Open Concept',
        },
      ];
      final state = AppState(
        repository: const ApiRepository(ApiClient()),
        mock: false,
      );
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PropertyDetailView(
              property: ApiRepository.decodeProperty(raw),
              state: state,
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      await t.ensureVisible(find.widgetWithText(Tab, '房间'));
      await t.tap(find.widgetWithText(Tab, '房间'));
      await t.pumpAndSettle();
      expect(find.byKey(const Key('rooms-unified-table')), findsOneWidget);
      expect(find.text('尺寸'), findsOneWidget);
      expect(find.text('特色'), findsOneWidget);
      expect(find.text('地面层'), findsOneWidget);
      expect(find.text('二层'), findsOneWidget);
      final toggle = t.widget<SegmentedButton<bool>>(
        find.byKey(const Key('room-unit-switch')),
      );
      expect(toggle.onSelectionChanged, isNotNull);
      expect(toggle.selected, {false});
      await t.ensureVisible(find.text('ft'));
      await t.tap(find.text('ft'));
      await t.pumpAndSettle();
      expect(find.text('该房源未提供尺寸单位，暂不能换算'), findsOneWidget);
      expect(find.text('6.4 × 2.6'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );
}
