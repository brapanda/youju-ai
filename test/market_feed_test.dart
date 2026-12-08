import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:youju_ai/core/catalog.dart';
import 'package:youju_ai/data/market_feed.dart';
import 'package:youju_ai/data/models.dart';
import 'package:youju_ai/data/repository.dart';

void main() {
  test('more advances a source cursor to the terminal page', () async {
    final cursors = <String?>[];
    final repo = ApiRepository(
      ApiClient(
        baseUrl: 'https://unit.invalid',
        transport: MockClient((request) async {
          final body = jsonDecode(request.body) as Map;
          final cursor = body['page']['cursor'] as String?;
          cursors.add(cursor);
          return http.Response(
            jsonEncode({
              'items': [
                {'id': cursor == null ? 'first' : 'second', 'access': 'locked'},
              ],
              'page': {
                'hasMore': cursor == null,
                'nextCursor': cursor == null ? 'next' : null,
              },
            }),
            200,
          );
        }),
      ),
    );
    final pager = RecommendationPager(
      repo,
      const RecommendationDefinition('test', 'test', 'horizontal', [
        RecommendationSource('住宅', query: Query(category: 'Freehold')),
      ]),
    );
    await pager.load();
    expect(pager.hasMore, true);
    await pager.load();
    expect(cursors, [null, 'next']);
    expect(pager.entries.map((e) => e.property.id), ['first', 'second']);
    expect(pager.hasMore, false);
    expect(pager.errors, isEmpty);
  });
  test(
    'all mixes four residential sources; rent and commercial remain separate',
    () {
      final all = marketRecommendations(false, 'all', const AppConfig());
      expect(
        all.first.sources
            .map((s) => '${s.query!.category}/${s.query!.kind.name}')
            .toSet(),
        {'Freehold/sale', 'Condo/sale', 'Freehold/rent', 'Condo/rent'},
      );
      expect(all.first.sources.every((s) => s.query!.sort == 'priceAsc'), true);
      expect(all.singleWhere((d) => d.id == 'schools').pending, true);
      expect(
        all.last.sources.every(
          (s) => s.query!.status == 'Sold' && s.query!.kind == ListingKind.sale,
        ),
        true,
      );
      final rent = marketRecommendations(
        false,
        'condo-rent',
        const AppConfig(),
      );
      expect(rent.first.sources.single.query!.category, 'Condo');
      expect(rent.any((d) => d.id == 'sold'), false);
      final business = marketRecommendations(true, 'all', const AppConfig());
      expect(business.length, 2);
      expect(business.first.sources.length, 2);
      expect(
        business
            .expand((d) => d.sources)
            .every((s) => s.query!.category == 'Commercial'),
        true,
      );
    },
  );

  test(
    'independent cursors, interleaving, partial errors and no data loss on loops',
    () async {
      var failCondo = false;
      final requests = <Map>[];
      final repo = ApiRepository(
        ApiClient(
          baseUrl: 'https://unit.invalid',
          transport: MockClient((request) async {
            final body = jsonDecode(request.body) as Map;
            requests.add(body);
            final filters = body['selection']['filters'] as Map;
            final id = '${filters['category']}-${filters['transaction']}';
            if (failCondo && id == 'Condo-sale') {
              return http.Response(
                jsonEncode({
                  'error': {'code': 'DATA_UNAVAILABLE', 'message': 'Pending'},
                }),
                503,
              );
            }
            return http.Response(
              jsonEncode({
                'items': [
                  {'id': '$id-1', 'access': 'locked'},
                  {'id': '$id-2', 'access': 'locked'},
                ],
                'page': {
                  'hasMore': true,
                  'nextCursor': '$id-cursor',
                  'limit': 20,
                },
              }),
              200,
            );
          }),
        ),
      );
      final definition = marketRecommendations(
        false,
        'all',
        const AppConfig(),
      ).first;
      final pager = RecommendationPager(repo, definition);
      await pager.load();
      expect(
        pager.entries.take(4).map((e) => e.label),
        residentialFilters.map((f) => f.label),
      );
      expect(pager.entries.length, 8);
      await pager.load();
      expect(pager.entries.length, 8);
      expect(pager.errors.length, 4);
      for (final body in requests.skip(4)) {
        final f = body['selection']['filters'];
        expect(
          body['page']['cursor'],
          '${f['category']}-${f['transaction']}-cursor',
        );
      }
      failCondo = true;
      await pager.load(reset: true);
      expect(pager.errors.length, 1);
      expect(pager.entries.length, 6);
      expect(
        pager.entries.any((e) => e.property.id.startsWith('Condo-sale')),
        false,
      );
    },
  );
}
