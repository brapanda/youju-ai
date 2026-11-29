import 'package:flutter_test/flutter_test.dart';
import 'package:youju_ai/data/models.dart';
import 'package:youju_ai/data/repository.dart';
import 'package:youju_ai/features/map/property_map.dart';

void main() {
  test('default repository cannot return local samples', () async {
    const repository = ApiRepository(ApiClient());
    await expectLater(
      repository.properties(const Query()),
      throwsA(isA<ContractUnavailable>()),
    );
  });
  test('compound filtering, ordering, ids and zero results', () async {
    final repository = DevelopmentRepository();
    final list = await repository.properties(
      const Query(
        city: 'Toronto',
        category: 'Condo',
        maxPrice: 700000,
        beds: 1,
      ),
    );
    expect(list.map((e) => e.id), ['demo-3']);
    expect(
      await repository.properties(const Query(text: 'unmatched')),
      isEmpty,
    );
    expect(
      (await repository.properties(
        const Query(ids: {'demo-1', 'demo-3'}),
      )).map((p) => p.id),
      ['demo-3', 'demo-1'],
    );
  });
  test('nearby search applies 5km radius', () async {
    final list = await DevelopmentRepository().properties(
      const Query(latitude: 43.65, longitude: -79.38),
    );
    expect(list.any((p) => p.id == 'demo-1'), isFalse);
    expect(list.any((p) => p.id == 'demo-3'), isTrue);
  });
  test(
    'exact IDs preserve mixed sale and rent selections across map navigation',
    () async {
      final result = await DevelopmentRepository().properties(
        const Query(city: 'Toronto', ids: {'demo-1', 'demo-4'}),
      );
      expect(result.map((p) => p.id), unorderedEquals(['demo-1', 'demo-4']));
      expect(const Query(ids: {'demo-1'}).copy(text: 'Toronto').ids, isNull);
    },
  );
  test(
    'clusters split with zoom; coincident points remain available at max zoom',
    () {
      const points = [
        MapPoint('a', 43.65, -79.38, 'a'),
        MapPoint('b', 43.651, -79.381, 'b'),
      ];
      expect(clusterPoints(points, 3), hasLength(1));
      expect(clusterPoints(points, 21), hasLength(2));
      expect(
        clusterPoints([points.first, points.first], 21).single,
        hasLength(2),
      );
    },
  );
}
