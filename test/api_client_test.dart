import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:yaml/yaml.dart';
import 'package:youju_ai/data/api_contract.g.dart';
import 'package:youju_ai/data/repository.dart';
import 'package:youju_ai/data/models.dart';

void main() {
  testWidgets('only Agent requests wait beyond the ordinary deadline', (
    t,
  ) async {
    final agentBody = Completer<http.Response>();
    final configBody = Completer<http.Response>();
    final client = ApiClient(
      baseUrl: 'https://unit.invalid',
      transport: MockClient(
        (r) => r.url.path.endsWith('/messages')
            ? agentBody.future
            : configBody.future,
      ),
    );
    final agent = client.call('sendAgentMessage', body: {});
    final configTimedOut = expectLater(
      client.call('getAppConfig'),
      throwsA(isA<ApiFailure>().having((e) => e.code, 'code', 'TIMEOUT')),
    );
    await t.pump();
    await t.pump(const Duration(seconds: 18));
    await configTimedOut;
    agentBody.complete(http.Response('{"answer":"ok"}', 200));
    expect(await agent, {'answer': 'ok'});
    configBody.complete(http.Response('{}', 200));
  });

  test('market page retains first batch when server repeats cursor', () async {
    final requests = <Map<String, dynamic>>[];
    final repository = ApiRepository(
      ApiClient(
        baseUrl: 'https://unit.invalid',
        transport: MockClient((request) async {
          requests.add(jsonDecode(request.body) as Map<String, dynamic>);
          return http.Response(
            jsonEncode({
              'items': [
                {'id': 'first', 'access': 'locked'},
              ],
              'page': {
                'hasMore': true,
                'nextCursor': 'same-cursor',
                'limit': 20,
              },
            }),
            200,
          );
        }),
      ),
    );
    final batch = await repository.searchPage(const Query(category: 'Condo'));
    expect(batch.items.single.id, 'first');
    await expectLater(
      repository.searchPage(
        const Query(category: 'Condo'),
        cursor: batch.nextCursor,
      ),
      throwsA(
        isA<ApiFailure>().having((e) => e.code, 'code', 'INVALID_PAGINATION'),
      ),
    );
    expect(batch.items.single.id, 'first');
    expect(requests.last['selection'], requests.first['selection']);
    expect(requests.last['selection']['filters']['category'], 'Condo');
    expect(requests.last['page'], {'limit': 20, 'cursor': 'same-cursor'});
  });
  test('generated protocol metadata matches the sole contract', () {
    final doc =
        loadYaml(File('contracts/openapi.yaml').readAsStringSync()) as Map;
    final expected = <String, dynamic>{};
    for (final path in (doc['paths'] as Map).entries) {
      for (final method in (path.value as Map).entries) {
        expected[method.value['operationId'] as String] = {
          'method': (method.key as String).toUpperCase(),
          'path': path.key,
        };
      }
    }
    expect(apiContract['operations'], expected);
    expect(
      apiContract['schemas'],
      jsonDecode(jsonEncode(doc['components']['schemas'])),
    );
  });

  test('401 preserves error and never downgrades or returns samples', () async {
    var calls = 0;
    final repository = ApiRepository(
      ApiClient(
        baseUrl: 'https://unit.invalid',
        transport: MockClient((request) async {
          calls++;
          return http.Response(
            jsonEncode({
              'error': {
                'code': 'AUTHENTICATION_REQUIRED',
                'message': 'Login required',
                'requestId': 'req-test',
              },
            }),
            401,
          );
        }),
      ),
    );
    await expectLater(
      repository.properties(const Query()),
      throwsA(
        isA<ApiFailure>()
            .having((e) => e.status, 'status', 401)
            .having((e) => e.requestId, 'requestId', 'req-test'),
      ),
    );
    expect(calls, 1);
  });

  test(
    'cursor pagination retains exact ID selection and rejects loops',
    () async {
      final bodies = <Map<String, dynamic>>[];
      final repository = ApiRepository(
        ApiClient(
          baseUrl: 'https://unit.invalid',
          transport: MockClient((request) async {
            bodies.add(jsonDecode(request.body) as Map<String, dynamic>);
            final second = bodies.length == 2;
            return http.Response(
              jsonEncode({
                'items': [
                  {'id': second ? 'b' : 'a', 'access': 'locked'},
                ],
                'page': {
                  'limit': 100,
                  'hasMore': !second,
                  'nextCursor': second ? null : 'opaque-next',
                },
              }),
              200,
            );
          }),
        ),
      );
      final result = await repository.properties(
        const Query(ids: {'a', 'b'}, city: 'ignored', beds: 5),
      );
      expect(result.map((p) => p.id), ['a', 'b']);
      expect(bodies[0]['selection'], {
        'kind': 'ids',
        'listingIds': ['a', 'b'],
      });
      expect(bodies[1]['selection'], bodies[0]['selection']);
      expect(bodies[1]['page']['cursor'], 'opaque-next');
      final loop = ApiClient(
        baseUrl: 'https://unit.invalid',
        transport: MockClient(
          (_) async => http.Response(
            jsonEncode({
              'items': [],
              'page': {'hasMore': true, 'nextCursor': 'same'},
            }),
            200,
          ),
        ),
      );
      await expectLater(
        loop.pages('listNews'),
        throwsA(
          isA<ApiFailure>().having((e) => e.code, 'code', 'INVALID_PAGINATION'),
        ),
      );
    },
  );

  test('locked fields never enter the UI domain even on a leaky response', () {
    final p = ApiRepository.decodeProperty({
      'id': 'locked',
      'access': 'locked',
      'address': 'SECRET',
      'photos': [
        {'url': 'https://secret.invalid'},
      ],
      'location': {'latitude': 43, 'longitude': -79},
    });
    expect(p.locked, true);
    expect(p.address, isEmpty);
    expect(p.image, isEmpty);
    expect(p.description, isEmpty);
    expect(p.hasLocation, false);
    expect(p.formattedPrice, '登录查看');
  });

  test('public null fields and currency/period are not invented', () {
    final doc =
        loadYaml(File('contracts/openapi.yaml').readAsStringSync()) as Map;
    final original =
        doc['paths']['/v1/listings/{listingId}']['get']['responses']['200']['content']['application/json']['examples']['公开合成示例']['value'];
    final data = jsonDecode(jsonEncode(original)) as Map<String, dynamic>;
    data['price'] = null;
    data['bedrooms'] = null;
    data['location'] = null;
    final p = ApiRepository.decodeProperty(data);
    expect(p.formattedPrice, '价格待提供');
    expect(p.facts, contains('— 卧'));
    expect(p.hasLocation, false);
    data['price'] = {'amount': '42.50', 'currency': 'USD', 'period': 'week'};
    expect(p.detailFacts['卧室'], '未提供');
    data['category'] = 'Commercial';
    data['bathrooms'] = null;
    final commercial = ApiRepository.decodeProperty(data);
    expect(commercial.facts, isNot(contains('卧')));
    expect(commercial.facts, isNot(contains('卫')));
    expect(commercial.detailFacts['卫生间'], '未提供');
    data['bedrooms'] = 0;
    data['bathrooms'] = 2.5;
    final known = ApiRepository.decodeProperty(data);
    expect(known.facts, contains('0 卧'));
    expect(known.facts, contains('2.5 卫'));
    expect(p.photos, isEmpty);
    expect(
      ApiRepository.decodeProperty(data).formattedPrice,
      'USD 42.50 / week',
    );
  });

  test('HTTP requires explicit debug test mode', () async {
    await expectLater(
      const ApiClient(
        baseUrl: 'http://unit.invalid',
        testBackend: false,
      ).call('getAppConfig'),
      throwsA(
        isA<ApiFailure>().having((e) => e.code, 'code', 'INVALID_BASE_URL'),
      ),
    );
  });

  test('live LAN search, redacted detail and config', () async {
    final repository = ApiRepository(const ApiClient());
    final config = await repository.config();
    expect(config.propertyThreshold, greaterThan(0));
    expect(config.schoolThreshold, isNull);
    final list = (await repository.searchPage(const Query())).items;
    expect(list, isNotEmpty);
    for (final p in list.take(2)) {
      final detail = await repository.detail(p.id);
      expect(detail.id, p.id);
      if (detail.locked) {
        expect(detail.hasLocation, false);
        expect(detail.image, isEmpty);
      }
    }
    final checks = await repository.probe().toList();
    expect(
      checks.where((c) => c.operation == 'getListingMap').single.status,
      200,
    );
    expect(checks.where((c) => c.operation == 'listNews').single.status, 503);
  }, skip: !const bool.fromEnvironment('RUN_API_TESTS'));
}
