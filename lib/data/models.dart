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
    this.baths = 0,
    this.parking = 0,
    this.sort = 'priceAsc',
    this.latitude,
    this.longitude,
    this.radiusKm = 5,
    this.ids,
  });
  final String text, status, sort;
  final ListingKind kind;
  final String? category, city, community, type;
  final double? minPrice, maxPrice, latitude, longitude;
  final double radiusKm;
  final int beds, baths, parking;
  final Set<String>? ids;
  Query copy({
    String? text,
    ListingKind? kind,
    double? latitude,
    double? longitude,
    Set<String>? ids,
  }) => Query(
    text: text ?? this.text,
    kind: kind ?? this.kind,
    category: category,
    status: status,
    city: city,
    community: community,
    type: type,
    minPrice: minPrice,
    maxPrice: maxPrice,
    beds: beds,
    baths: baths,
    parking: parking,
    sort: sort,
    latitude: latitude ?? this.latitude,
    longitude: longitude ?? this.longitude,
    radiusKm: radiusKm,
    ids: ids ?? (text != null || kind != null ? null : this.ids),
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
  });
  final String type, layout;
  final String title, subtitle, category;
  final Query? query;
  final int order;
  final bool visible;
}

class AppConfig {
  const AppConfig({
    this.propertyThreshold = 20,
    this.schoolThreshold = 10,
    this.modules = const [],
  });
  final int propertyThreshold, schoolThreshold;
  final List<MarketModule> modules;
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
  const Conversation(this.id, this.messages);
  final String id;
  final List<String> messages;
}

class ContractUnavailable implements Exception {
  const ContractUnavailable();
  @override
  String toString() => 'API 契约尚未确认，真实服务未接入。';
}
