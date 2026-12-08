import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:youju_ai/data/app_state.dart';
import 'package:youju_ai/data/models.dart';
import 'package:youju_ai/data/repository.dart';
import 'package:youju_ai/features/market/market_page.dart';
import 'package:youju_ai/features/market/market_search_page.dart';
import 'package:youju_ai/features/property/property_detail.dart';
import 'package:youju_ai/widgets/glass.dart';
import 'listing_detail_acceptance_test.dart' as listing;
import 'property_detail_v11_test.dart' as details;

void main() {
  setUp(
    () => SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty(),
  );
  test(
    'status labels distinguish rent, sale and delisted; never use UUID as MLS',
    () {
      for (final (status, rent, label) in [
        ('Active', false, '在售'),
        ('Active', true, '在租'),
        ('Sold', false, '已售'),
        ('Sold', true, '已租'),
        ('Delisted', false, '退市'),
        ('Delisted', true, '退市'),
      ]) {
        final p = ApiRepository.decodeProperty({
          ...listing.record('opaque-id', 0, rent: rent),
          'status': status,
        });
        expect(p.statusLabel, label);
        expect(p.listingReference, isNull);
      }
      expect(
        ApiRepository.decodeProperty(details.detail()).listingReference,
        'TEST-M-001',
      );
      expect(
        ApiRepository.decodeProperty({
          ...details.detail(),
          'access': 'locked',
        }).listingReference,
        isNull,
      );
    },
  );

  testWidgets(
    'search posts a query, shows list cards and opens fresh API detail',
    (t) async {
      t.view.physicalSize = const Size(390, 844);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      Map? search;
      var detailCalls = 0;
      final repo = ApiRepository(
        ApiClient(
          baseUrl: 'https://unit.invalid',
          transport: MockClient((request) async {
            if (request.url.path == '/v1/listings/search') {
              search = jsonDecode(request.body) as Map;
              return http.Response(
                jsonEncode({
                  'items': [listing.record('search-item', 0)],
                  'page': {'limit': 20, 'hasMore': false, 'nextCursor': null},
                }),
                200,
              );
            }
            expect(request.url.path, '/v1/listings/search-item');
            detailCalls++;
            return http.Response(
              jsonEncode({...details.detail(), 'id': 'search-item'}),
              200,
            );
          }),
        ),
      );
      final state = AppState(repository: repo, mock: false);
      await t.pumpWidget(
        MaterialApp(
          home: MarketSearchPage(
            state: state,
            initial: const Query(category: 'Condo', status: 'Sold'),
            onMap: (_) {},
          ),
        ),
      );
      await t.enterText(
        find.byKey(const Key('market-search-input')),
        '  Acceptance  ',
      );
      await t.tap(find.byTooltip('搜索'));
      await t.pumpAndSettle();
      expect(search?['selection']['filters']['query'], 'Acceptance');
      expect(find.byType(PropertyTableRow), findsOneWidget);
      expect(find.text('有效挂牌'), findsNothing);
      await t.tap(find.byType(PropertyTableRow));
      await t.pumpAndSettle();
      expect(detailCalls, 1);
      expect(find.byType(PropertyDetailView), findsOneWidget);
      expect(find.text('TEST-M-001'), findsWidgets);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'section titles are inside panels and long remarks expand and collapse',
    (t) async {
      t.view.physicalSize = const Size(390, 844);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      final raw = details.detail();
      final remarks = List.filled(
        30,
        'Original property description with real source text.',
      ).join(' ');
      raw['ampProperty'] = <String, dynamic>{
        ...raw['ampProperty'] as Map,
        'PublicRemarks': remarks,
      };
      final property = ApiRepository.decodeProperty(raw);
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PropertyDetailView(
              property: property,
              state: AppState(
                repository: const ApiRepository(ApiClient()),
                mock: false,
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(
        find.ancestor(of: find.text('基本属性'), matching: find.byType(GlassPanel)),
        findsOneWidget,
      );
      expect(
        find.ancestor(of: find.text('位置'), matching: find.byType(GlassPanel)),
        findsOneWidget,
      );
      final description = find.widgetWithText(SelectableText, remarks);
      expect(t.widget<SelectableText>(description).maxLines, 6);
      await t.ensureVisible(find.byKey(const Key('remarks-expand')));
      await t.tap(find.byKey(const Key('remarks-expand')));
      await t.pumpAndSettle();
      expect(t.widget<SelectableText>(description).maxLines, isNull);
      await t.ensureVisible(find.byKey(const Key('remarks-expand')));
      await t.tap(find.byKey(const Key('remarks-expand')));
      await t.pumpAndSettle();
      expect(t.widget<SelectableText>(description).maxLines, 6);
      expect(t.takeException(), isNull);
    },
  );
}
