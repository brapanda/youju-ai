import 'guest_agent.dart';

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';

import '../core/catalog.dart';
import 'agent_mortgage_fixture.dart';
import 'models.dart';
import 'map_viewport.dart';
import 'api_client.dart';
import 'api_contract.g.dart';
export 'api_client.dart';

abstract interface class YoujuRepository {
  Future<AppConfig> config();
  Future<List<Property>> properties(Query query);
  Future<List<School>> schools();
  Future<List<NewsItem>> news();
  Future<List<Property>> ask(String question);
}

class ListingBatch {
  const ListingBatch(this.items, this.nextCursor, this.hasMore);
  final List<Property> items;
  final String? nextCursor;
  final bool hasMore;
}

class ApiRepository implements YoujuRepository {
  const ApiRepository(this.client);
  final ApiClient client;

  Future<GuestAgentReply<Property>> guestTurn({
    required String conversationId,
    required GuestAgentMessage question,
    required List<GuestAgentMessage> context,
  }) => sendGuestAgentTurn<Property>(
    conversationId: conversationId,
    question: question,
    context: context,
    post: (body) => client.call('sendAgentMessage', body: body),
    decodeListing: decodeProperty,
  );

  Future<List<ListingMapItem>> mapListings(
    Query query,
    MapViewport viewport,
  ) async {
    // An exact empty Agent selection cannot be represented as a filter search.
    if (query.selection == null && query.ids != null && query.ids!.isEmpty) {
      return [];
    }
    final criteria = await selection(query);
    final filters = criteria['filters'];
    final statuses = filters is Map ? filters['statuses'] : null;
    final rows = await client.pages(
      'getListingMap',
      body: {'selection': criteria, ...viewport.toJson()},
    );
    final result = <ListingMapItem>[];
    for (final row in rows) {
      final position = row['position'];
      if (!_mapCoordinate(position)) continue;
      final lat = (position['latitude'] as num).toDouble();
      final lng = (position['longitude'] as num).toDouble();
      if (!lat.isFinite || !lng.isFinite || lat.abs() > 90 || lng.abs() > 180) {
        continue;
      }
      if (row['kind'] == 'cluster' && row['domain'] == 'listing') {
        result.add(
          ListingMapItem(
            id: row['id'] as String,
            latitude: lat,
            longitude: lng,
            count: row['count'] as int,
            clusterStatus: row.containsKey('listingStatus')
                ? row['listingStatus'] as String?
                : statuses is List && statuses.length == 1
                ? statuses.single as String?
                : null,
          ),
        );
      } else if (row['kind'] == 'listing') {
        final data = Map<String, dynamic>.from(row['listing'] as Map);
        if (!_publicMapData(data)) continue;
        final p = decodeProperty(data);
        if (_publicMapListing(p)) {
          result.add(
            ListingMapItem(id: p.id, latitude: lat, longitude: lng, listing: p),
          );
        }
      }
    }
    return result;
  }

  Future<ListingBatch> clusterListings(String id, {String? cursor}) async {
    final batch = _listingBatch(
      await client.call(
        'getClusterListings',
        path: {'clusterId': id},
        query: {'limit': '20', 'cursor': ?cursor},
      ),
      cursor,
      publicMapOnly: true,
    );
    return ListingBatch(
      batch.items.where(_publicMapListing).toList(),
      batch.nextCursor,
      batch.hasMore,
    );
  }

  static bool _publicMapListing(Property p) =>
      !p.locked &&
      p.hasLocation &&
      p.latitude.isFinite &&
      p.longitude.isFinite &&
      p.latitude.abs() <= 90 &&
      p.longitude.abs() <= 180;

  // Check wire geometry before decodeProperty's general-purpose nullable fields
  // are mapped to UI values. Missing coordinates must never become map points.
  static bool _mapCoordinate(dynamic value) {
    if (value is! Map) return false;
    final lat = value['latitude'], lng = value['longitude'];
    return lat is num &&
        lng is num &&
        lat.isFinite &&
        lng.isFinite &&
        lat.abs() <= 90 &&
        lng.abs() <= 180;
  }

  static bool _publicMapData(Map<String, dynamic> data) =>
      data['access'] != 'locked' && _mapCoordinate(data['location']);

  Future<ListingBatch> searchPage(Query query, {String? cursor}) async {
    final data = await client.call(
      'searchListings',
      body: {
        'selection': await selection(query),
        'page': {'limit': 20, 'cursor': ?cursor},
      },
    );
    return _listingBatch(data, cursor);
  }

  Future<List<Property>> restoreAgentPreview(GuestAgentMessage message) async {
    final ids = message.previewIds;
    if (ids != null && ids.isEmpty) return [];
    final selection = ids == null
        ? message.savedSelection
        : {'kind': 'ids', 'listingIds': ids};
    if (selection == null) return [];
    final query = Query(selection: selection);
    final found = <String, Property>{};
    final cursors = <String>{};
    String? cursor;
    do {
      final page = await searchPage(query, cursor: cursor);
      for (final p in page.items) {
        if (ids != null || !p.locked) found[p.id] = p;
      }
      if (!page.hasMore || (ids == null && found.length >= 3)) break;
      cursor = page.nextCursor!;
      if (!cursors.add(cursor)) {
        throw const ApiFailure(0, 'INVALID_PAGINATION', '房源预览分页游标重复。');
      }
    } while (true);
    return ids == null
        ? found.values.take(3).toList()
        : [
            for (final id in ids)
              if (found.containsKey(id)) found[id]!,
          ];
  }

  Future<ListingBatch> modulePage(String id, {String? cursor}) async =>
      _listingBatch(
        await client.call(
          'getMarketModuleListings',
          path: {'moduleId': id},
          query: {'limit': '20', 'cursor': ?cursor},
        ),
        cursor,
      );

  ListingBatch _listingBatch(
    Map<String, dynamic> data,
    String? cursor, {
    bool publicMapOnly = false,
  }) {
    final page = data['page'] as Map;
    final next = page['nextCursor'] as String?;
    final more = page['hasMore'] == true;
    if (more && (next == null || next.isEmpty || next == cursor)) {
      throw const ApiFailure(
        0,
        'INVALID_PAGINATION',
        '服务器重复返回分页游标，已保留已加载房源，请稍后重试。',
      );
    }
    return ListingBatch(
      (data['items'] as List)
          .cast<Map<String, dynamic>>()
          .where((row) => !publicMapOnly || _publicMapData(row))
          .map(decodeProperty)
          .toList(),
      next,
      more,
    );
  }

  @override
  Future<AppConfig> config() async {
    final data = await client.call('getAppConfig');
    final modules = await client.pages('listMarketModules');
    final categories = await client.pages('listMarketCategories');
    return AppConfig(
      propertyThreshold: data['propertyClusterThreshold'] as int,
      schoolThreshold: data['schoolClusterThreshold'] as int?,
      marketCategories: {
        for (final c in categories) c['id'] as String: localized(c['title']),
      },
      categoryText: {
        for (final c in categories)
          c['id'] as String: Map<String, String?>.from(c['title'] as Map),
      },
      modules: modules
          .where(
            (m) => m['visible'] == true && m['type'] == 'listingCollection',
          )
          .map(
            (m) => MarketModule(
              'properties',
              m['layout'] as String,
              m['order'] as int,
              true,
              id: m['id'] as String,
              categoryIds: List<String>.from(m['categoryIds'] as List),
              title: localized(m['title']),
              subtitle: localized(m['subtitle']),
              titleText: Map<String, String?>.from(m['title'] as Map),
              subtitleText: m['subtitle'] is Map
                  ? Map<String, String?>.from(m['subtitle'] as Map)
                  : {},
            ),
          )
          .toList(),
    );
  }

  @override
  Future<List<Property>> properties(Query query) async => (await client.pages(
    'searchListings',
    body: {'selection': await selection(query)},
  )).map(decodeProperty).toList();

  Future<List<Property>> moduleProperties(String id) async =>
      (await client.pages(
        'getMarketModuleListings',
        path: {'moduleId': id},
      )).map(decodeProperty).toList();

  Future<Property> detail(String id) async =>
      decodeProperty(await client.call('getListing', path: {'listingId': id}));

  Future<Map<String, dynamic>> options() => client.call('getListingOptions');

  Stream<({String operation, int status, String detail})> probe() async* {
    final search = {
      'selection': {
        'kind': 'filters',
        'filters': {'transaction': 'sale'},
      },
      'page': {'limit': 20},
    };
    final viewport = {
      'bounds': {
        'southWest': {'latitude': 43.4, 'longitude': -79.8},
        'northEast': {'latitude': 44.0, 'longitude': -79.0},
      },
      'zoom': 11,
    };
    List<Map<String, dynamic>> found = [];
    for (final operation in [
      'getAppConfig',
      'getListingOptions',
      'listRegions',
      'listMarketCategories',
      'listMarketModules',
      'searchListings',
      'getListingMap',
      'searchSchools',
      'listNews',
      'listFavorites',
      'getCredits',
    ]) {
      try {
        final data = await client.call(
          operation,
          body: switch (operation) {
            'searchListings' => search,
            'getListingMap' => {'selection': search['selection'], ...viewport},
            'searchSchools' => viewport,
            _ => null,
          },
        );
        if (operation == 'searchListings') {
          found = (data['items'] as List).cast<Map<String, dynamic>>();
        }
        yield (
          operation: operation,
          status: 200,
          detail: data['items'] is List
              ? '${(data['items'] as List).length} 条；hasMore=${data['page']?['hasMore']}'
              : '响应成功',
        );
      } on ApiFailure catch (e) {
        yield (
          operation: operation,
          status: e.status,
          detail: '${e.code} · ${e.message}',
        );
      } catch (_) {
        yield (operation: operation, status: 0, detail: '响应结构不符合契约，需后端核对。');
      }
    }
    for (final item in found) {
      try {
        final data = await client.call(
          'getListing',
          path: {'listingId': item['id'] as String},
        );
        final locked = data['access'] == 'locked';
        final safe = !locked || (data.length == 2 && data.containsKey('id'));
        yield (
          operation: 'getListing · ${locked ? '锁定' : '公开'}',
          status: safe ? 200 : 0,
          detail: safe
              ? (locked ? '只返回 id/access，未泄露敏感字段' : '详情读取成功')
              : '锁定响应包含额外字段，已拒绝展示',
        );
      } on ApiFailure catch (e) {
        yield (
          operation: 'getListing',
          status: e.status,
          detail: '${e.code} · ${e.message}',
        );
      }
    }
  }

  Future<Map<String, dynamic>> selection(Query q) async {
    if (q.selection != null) return q.selection!;
    if (q.ids != null) return {'kind': 'ids', 'listingIds': q.ids!.toList()};
    final filters = <String, dynamic>{
      'transaction': q.kind.name,
      'statuses': [q.status],
      'sort': q.sort == 'bedsDesc' ? 'bedroomsDesc' : q.sort,
      if (q.text.isNotEmpty) 'query': q.text,
      if (q.category != null) 'category': q.category,
      if (q.type != null) 'propertyTypeIds': [q.type],
      if (q.minPrice != null) 'minPrice': q.minPrice!.toStringAsFixed(2),
      if (q.maxPrice != null) 'maxPrice': q.maxPrice!.toStringAsFixed(2),
      if (q.minPrice != null || q.maxPrice != null) 'currency': 'CAD',
      if (q.bedroomCounts.isNotEmpty)
        'bedroomCounts': (q.bedroomCounts.toList()..sort()),
      if (q.openHouse != null) 'openHouse': q.openHouse,
      if (q.beds > 0) 'minBedrooms': q.beds,
      if (q.baths > 0) 'minBathrooms': q.baths,
      if (q.parking > 0) 'minParkingSpaces': q.parking,
      if (q.latitude != null && q.longitude != null) ...{
        'near': {'latitude': q.latitude, 'longitude': q.longitude},
        'radiusKm': q.radiusKm,
      },
    };
    // The UI's initial Toronto is the contract's default, never a made-up ID.
    if (q.latitude == null && q.city != null && q.city != 'Toronto') {
      final regions = await client.pages('listRegions');
      final found = regions
          .where((r) => r['id'] == q.city || r['name'] == q.city)
          .firstOrNull;
      if (found == null) {
        throw const ApiFailure(
          0,
          'REGION_UNAVAILABLE',
          '区域字典暂未提供该市政，请使用默认 Toronto。',
        );
      }
      filters['municipalityId'] = found['id'];
    }
    if (q.community != null) {
      throw const ApiFailure(0, 'REGION_UNAVAILABLE', '社区字典尚未提供，不能把名称当作规范 ID。');
    }
    return {'kind': 'filters', 'filters': filters};
  }

  @override
  Future<List<School>> schools() async {
    await client.call(
      'searchSchools',
      body: {
        'bounds': {
          'southWest': {'latitude': 43.4, 'longitude': -79.8},
          'northEast': {'latitude': 44.0, 'longitude': -79.0},
        },
        'zoom': 11,
      },
    );
    throw const ApiFailure(0, 'NOT_CONFIRMED', '学校排名、成绩及边界尚未接入，不能生成学校卡片。');
  }

  @override
  Future<List<NewsItem>> news() async => (await client.pages('listNews'))
      .map(
        (n) => NewsItem(
          (n['title'] as Map)['zh'] as String? ?? '',
          (n['title'] as Map)['en'] as String? ?? '',
          (n['summary'] as Map)['zh'] as String? ?? '',
          (n['summary'] as Map)['en'] as String? ?? '',
          Uri.tryParse(n['sourceUrl'] as String),
        ),
      )
      .toList();
  @override
  Future<List<Property>> ask(String question) async => throw const ApiFailure(
    0,
    'NOT_CONFIRMED',
    'Agent 对话服务尚未验证可用；当前可在市场测试结构化搜索。',
  );

  static String localized(dynamic value) =>
      value is Map ? (value['zh'] ?? value['en'] ?? '') as String : '';

  static Property decodeProperty(Map<String, dynamic> data) {
    final id = data['id'] as String;
    if (data['access'] == 'locked') {
      // Fail closed even if the server accidentally includes extra fields.
      return Property(
        id: id,
        address: '',
        area: '',
        price: 0,
        beds: 0,
        baths: 0,
        sqft: 0,
        kind: ListingKind.sale,
        type: '',
        image: '',
        longitude: 0,
        latitude: 0,
        locked: true,
        hasLocation: false,
        apiPrice: '登录查看',
        apiFacts: '',
      );
    }
    if (data['access'] != 'public') {
      throw const ApiFailure(0, 'INVALID_RESPONSE', '未知房源访问状态。');
    }
    final fields =
        ((apiContract['schemas'] as Map)['PublicListing'] as Map)['required']
            as List;
    if (fields.any((f) => !data.containsKey(f))) {
      throw const ApiFailure(0, 'INVALID_RESPONSE', '房源缺少契约必需字段。');
    }
    final price = data['price'] as Map?;
    final location = data['location'] as Map?;
    final photos = data['photos'] as List;
    final kind = ListingKind.values.byName(data['transaction'] as String);
    // Confirmed 1.5 public card fields share presentation slots with detail AMP
    // fields. Each response is decoded independently; detail values win here.
    const cardFields = {
      'listingId': 'ListingId',
      'garage': 'GarageType',
      'parkingTotal': 'ParkingTotal',
      'officeName': 'ListOfficeName',
      'closePrice': 'ClosePrice',
      'closeDate': 'CloseDate',
      'listingDate': 'ListingContractDate',
      'city': 'City',
      'postalCode': 'PostalCode',
      'cityRegion': 'CityRegion',
      'bedroomsAboveGrade': 'BedroomsAboveGrade',
      'bedroomsBelowGrade': 'BedroomsBelowGrade',
    };
    final amp = <String, dynamic>{
      for (final field in cardFields.entries)
        if (data[field.key] != null) field.value: data[field.key],
      ..._detailFields(data['ampProperty'], 'AmpPropertyDetail'),
    };
    String fact(String key, String unit) => '${data[key] ?? '—'} $unit';
    final priceLabel = price == null
        ? '价格待提供'
        : '${price['currency']} ${price['amount']}${price['period'] == null ? '' : ' / ${price['period']}'}';
    return Property(
      id: id,
      address: data['address'] as String? ?? '地址待提供',
      area: [
        data['city'] ?? data['municipality']?['name'],
        data['cityRegion'] ?? data['community']?['name'],
      ].whereType<String>().where((s) => s.trim().isNotEmpty).join(' · '),
      price: price == null
          ? 0
          : (num.tryParse(price['amount'] as String) ?? 0).round(),
      beds: (data['bedrooms'] as num?)?.toInt() ?? 0,
      baths: (data['bathrooms'] as num?)?.toInt() ?? 0,
      parking: data['parkingSpaces'] as int? ?? 0,
      sqft: 0,
      kind: kind,
      type: localized(data['propertyType']?['label']),
      image: photos.isEmpty ? '' : (photos.first as Map)['url'] as String,
      longitude: (location?['longitude'] as num?)?.toDouble() ?? 0,
      latitude: (location?['latitude'] as num?)?.toDouble() ?? 0,
      hasLocation: location != null,
      status: data['status'] as String? ?? '状态待提供',
      category: data['category'] as String? ?? '',
      tag: 'API 房源',
      apiPrice: priceLabel,
      apiFacts: [
        if (data['category'] != 'Commercial' || data['bedrooms'] != null)
          fact('bedrooms', '卧'),
        if (data['category'] != 'Commercial' || data['bathrooms'] != null)
          fact('bathrooms', '卫'),
        fact('garageSpaces', '车库'),
        fact('parkingSpaces', '停车'),
      ].join(' · '),
      description: localized(data['description']),
      ampProperty: amp,
      includedUtilities: switch (amp['RentIncludes']) {
        List values => values.whereType<String>().toList(),
        String value => [value],
        _ => const [],
      },
      rooms: data['rooms'] is List
          ? (data['rooms'] as List)
                .map((r) => _detailFields(r, 'AmpRoomDetail'))
                .toList()
          : const [],
      photos: photos.map((p) => (p as Map)['url'] as String).toList(),
      detailFacts: {
        '卧室': '${data['bedrooms'] ?? '未提供'}',
        '卫生间': '${data['bathrooms'] ?? '未提供'}',
        '车库': '${data['garageSpaces'] ?? '未提供'}',
        '停车位': '${data['parkingSpaces'] ?? '未提供'}',
      },
      sourceName: data['source']?['provider'] as String?,
      descriptionText: data['description'] is Map
          ? Map<String, String?>.from(data['description'] as Map)
          : {},
      typeText: data['propertyType']?['label'] is Map
          ? Map<String, String?>.from(data['propertyType']['label'] as Map)
          : {},
      metadata: {
        'municipality': data['municipality']?['name'] as String? ?? '',
        'community': data['community']?['name'] as String? ?? '',
        'asOf': data['source']?['asOf'] as String? ?? '',
        'sourceUrl': data['source']?['referenceUrl'] as String? ?? '',
        'amount': data['price']?['amount'] as String? ?? '',
        'currency': data['price']?['currency'] as String? ?? '',
        'period': data['price']?['period'] as String? ?? '',
      },
    );
  }

  static Map<String, dynamic> _detailFields(dynamic raw, String schema) {
    if (raw is! Map) return const {};
    final properties = (apiContract['schemas'][schema]['properties'] as Map);
    return Map.unmodifiable({
      for (final entry in raw.entries)
        if (properties.containsKey(entry.key)) entry.key as String: entry.value,
    });
  }
}

class DevelopmentRepository implements YoujuRepository {
  final mortgageFixture = AgentMortgageFixture();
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
      // The development catalog has no verified event schedule.
      if (q.openHouse != null) return false;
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
            q.bedroomCounts.isEmpty &&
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
          (q.bedroomCounts.isEmpty ||
              q.bedroomCounts.contains(p.beds.clamp(0, 5))) &&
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
