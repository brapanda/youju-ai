import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import '../core/catalog.dart';
import 'models.dart';

abstract interface class YoujuRepository {
  Future<AppConfig> config();
  Future<List<Property>> properties(Query query);
  Future<List<School>> schools();
  Future<List<NewsItem>> news();
  Future<List<Property>> ask(String question);
}

// Fail closed: no guessed URLs, DTOs, authentication or credit behavior.
class ApiClient {
  const ApiClient();
  Never unavailable() => throw const ContractUnavailable();
}

class ApiRepository implements YoujuRepository {
  const ApiRepository(this.client);
  final ApiClient client;
  @override
  Future<AppConfig> config() async => client.unavailable();
  @override
  Future<List<Property>> properties(Query query) async => client.unavailable();
  @override
  Future<List<School>> schools() async => client.unavailable();
  @override
  Future<List<NewsItem>> news() async => client.unavailable();
  @override
  Future<List<Property>> ask(String question) async => client.unavailable();
}

class DevelopmentRepository implements YoujuRepository {
  DevelopmentRepository() {
    if (kReleaseMode) {
      throw StateError('Mock data is forbidden in release builds');
    }
  }
  AppConfig? _configuration;
  @override
  Future<AppConfig> config() async => _configuration ??= await _loadConfig();
  Future<AppConfig> _loadConfig() async {
    final json =
        jsonDecode(
              await rootBundle.loadString('assets/config/development.json'),
            )
            as Map<String, dynamic>;
    return AppConfig(
      propertyThreshold: (json['propertyClusterThreshold'] as int).clamp(
        1,
        1000,
      ),
      schoolThreshold: (json['schoolClusterThreshold'] as int).clamp(1, 1000),
      modules: (json['marketCards'] as List)
          .map(
            (e) => MarketModule(
              e['type'] as String,
              e['layout'] as String,
              e['order'] as int,
              e['visible'] as bool,
              title: e['title'] as String? ?? '',
              subtitle: e['subtitle'] as String? ?? '',
              category: e['category'] as String? ?? 'featured',
              query: switch (e['developmentPreset']) {
                'condos' => const Query(ids: {'demo-3', 'demo-4'}),
                'family' => const Query(beds: 3),
                'rentals' => const Query(kind: ListingKind.rent),
                _ => const Query(),
              },
            ),
          )
          .toList(),
    );
  }

  static final catalog = [
    ...demoProperties,
    const Property(
      id: 'demo-locked',
      address: '',
      area: '',
      price: 0,
      beds: 0,
      baths: 0,
      sqft: 0,
      kind: ListingKind.sale,
      type: '',
      image: '',
      longitude: -79.39,
      latitude: 43.66,
      locked: true,
    ),
  ];
  @override
  Future<List<Property>> properties(Query q) async {
    final results = catalog.where((p) {
      if (q.ids != null) return q.ids!.contains(p.id);
      if (p.kind != q.kind) return false;
      if (q.latitude != null &&
          q.longitude != null &&
          Geolocator.distanceBetween(
                q.latitude!,
                q.longitude!,
                p.latitude,
                p.longitude,
              ) >
              q.radiusKm * 1000) {
        return false;
      }
      // Locked results contain no sensitive metadata for local matching.
      if (p.locked) {
        return q.text.isEmpty &&
            q.category == null &&
            q.city == null &&
            q.community == null &&
            q.type == null &&
            q.minPrice == null &&
            q.maxPrice == null &&
            q.beds == 0 &&
            q.baths == 0 &&
            q.parking == 0 &&
            q.status == 'Active';
      }
      return '${p.address} ${p.area}'.toLowerCase().contains(
            q.text.trim().toLowerCase(),
          ) &&
          (q.category == null || p.category == q.category) &&
          p.status == q.status &&
          (q.city == null || p.area.split(' · ').first == q.city) &&
          (q.community == null || p.area.split(' · ').last == q.community) &&
          (q.type == null || p.type == q.type) &&
          p.beds >= q.beds &&
          p.baths >= q.baths &&
          p.parking >= q.parking &&
          (q.minPrice == null || p.price >= q.minPrice!) &&
          (q.maxPrice == null || p.price <= q.maxPrice!);
    }).toList();
    results.sort(
      (a, b) => a.locked
          ? (b.locked ? 0 : 1)
          : b.locked
          ? -1
          : switch (q.sort) {
              'priceDesc' => b.price.compareTo(a.price),
              'bedsDesc' => b.beds.compareTo(a.beds),
              _ => a.price.compareTo(b.price),
            },
    );
    return results;
  }

  @override
  Future<List<Property>> ask(String question) => properties(const Query());
  @override
  Future<List<School>> schools() async => const [
    School('demo-school', '开发样例学校', 8, 8.7, 43.65, -79.38, [
      (43.64, -79.39),
      (43.67, -79.39),
      (43.67, -79.36),
      (43.64, -79.36),
    ]),
  ];
  @override
  Future<List<NewsItem>> news() async => const [
    NewsItem(
      '新闻卡片预览',
      'News card preview',
      '开发样例；未连接新闻 API，不构成市场资讯。',
      'Development sample. News API is not connected.',
      null,
    ),
  ];
}
