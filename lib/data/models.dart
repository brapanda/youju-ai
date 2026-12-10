import 'guest_agent.dart';
import '../core/catalog.dart';

// UI domain objects. These are NOT wire DTOs; no unconfirmed API mapping.
class Query {
  const Query({
    this.text = '',
    this.kind = ListingKind.sale,
    this.category,
    this.status = 'Active',
    this.city,
    this.community,
    this.type,
    this.minPrice,
    this.maxPrice,
    this.beds = 0,
    this.bedroomCounts = const {},
    this.openHouse,
    this.baths = 0,
    this.parking = 0,
    this.sort = 'priceAsc',
    this.latitude,
    this.longitude,
    this.radiusKm = 5,
    this.ids,
    this.selection,
  });
  final String text, status, sort;
  final ListingKind kind;
  final String? category, city, community, type;
  final double? minPrice, maxPrice, latitude, longitude;
  final double radiusKm;
  final int beds, baths, parking;
  final Set<int> bedroomCounts;
  final String? openHouse;

  /// Original server selection, independent of preview and camera position.
  final Map<String, dynamic>? selection;
  final Set<String>? ids;
  Query copy({
    String? text,
    ListingKind? kind,
    String? category,
    double? latitude,
    double? longitude,
    Set<String>? ids,
  }) => Query(
    selection: text != null || kind != null || category != null || ids != null
        ? null
        : selection,
    text: text ?? this.text,
    kind: kind ?? this.kind,
    category: category ?? this.category,
    status: status,
    city: city,
    community: community,
    type: type,
    minPrice: minPrice,
    maxPrice: maxPrice,
    beds: beds,
    bedroomCounts: bedroomCounts,
    openHouse: openHouse,
    baths: baths,
    parking: parking,
    sort: sort,
    latitude: latitude ?? this.latitude,
    longitude: longitude ?? this.longitude,
    radiusKm: radiusKm,
    ids:
        ids ??
        (text != null || kind != null || category != null ? null : this.ids),
  );
}

class MarketModule {
  const MarketModule(
    this.type,
    this.layout,
    this.order,
    this.visible, {
    this.title = '',
    this.subtitle = '',
    this.category = 'featured',
    this.query,
    this.id,
    this.categoryIds = const [],
    this.titleText = const {},
    this.subtitleText = const {},
  });
  final String type, layout;
  final String title, subtitle, category;
  final Query? query;
  final String? id;
  final List<String> categoryIds;
  final Map<String, String?> titleText, subtitleText;
  final int order;
  final bool visible;
}

class AppConfig {
  const AppConfig({
    this.propertyThreshold = 20,
    this.schoolThreshold,
    this.modules = const [],
    this.marketCategories = const {},
    this.categoryText = const {},
  });
  final int propertyThreshold;
  final int? schoolThreshold;
  final List<MarketModule> modules;
  final Map<String, String> marketCategories;
  final Map<String, Map<String, String?>> categoryText;
}

class School {
  const School(
    this.id,
    this.name,
    this.rank,
    this.score,
    this.lat,
    this.lng,
    this.boundary,
  );
  final String id, name;
  final int rank;
  final double score, lat, lng;
  final List<(double, double)> boundary;
}

class NewsItem {
  const NewsItem(
    this.titleZh,
    this.titleEn,
    this.summaryZh,
    this.summaryEn,
    this.source,
  );
  final String titleZh, titleEn, summaryZh, summaryEn;
  final Uri? source;
}

class Conversation {
  const Conversation(
    this.id,
    this.messages, {
    this.guestMessages = const [],
    this.fixtureSnapshots = const [],
    this.fixtureTurns = const [],
  });
  final List<GuestAgentMessage> guestMessages;
  final List<Map<String, dynamic>> fixtureSnapshots;
  final List<int> fixtureTurns;
  final String id;
  final List<String> messages;
}

class ContractUnavailable implements Exception {
  const ContractUnavailable();
  @override
  String toString() => '未配置 API 地址，请设置 API_BASE_URL。';
}
