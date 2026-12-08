import 'package:flutter/material.dart';
import '../../core/app_language.dart';
import '../../core/catalog.dart';
import '../../data/property_details.dart';

String? listingDateCaption(Property property, DateTime now) {
  final data = DetailData(property);
  final listed = DateTime.tryParse(data.get('ListingContractDate') ?? '');
  final closed = DateTime.tryParse(data.get('CloseDate') ?? '');
  final endpoint = data.closed
      ? closed
      : property.status == 'Active'
      ? now
      : null;
  if (listed == null || endpoint == null) {
    return data.closed
        ? data.get('CloseDate')
        : data.get('ListingContractDate');
  }
  final days = DateTime.utc(
    endpoint.year,
    endpoint.month,
    endpoint.day,
  ).difference(DateTime.utc(listed.year, listed.month, listed.day)).inDays;
  if (days >= 0 && days < 30) return '$days';
  return data.closed ? data.get('CloseDate') : data.get('ListingContractDate');
}

/// Display concatenation only: unknown components are omitted, never inferred.
String? listingParkingText(Property property) {
  final data = DetailData(property), total = DetailData(property).totalParking;
  final parts = [
    data.garageCount,
    data.outsideParkingCount,
  ].whereType<String>().toList();
  final components = parts.join('+');
  if (total != null) return components.isEmpty ? total : '$total($components)';
  return components.isEmpty ? null : components;
}

typedef PropertyFact = ({String label, IconData icon, String value});

List<String> propertyMetadataLabels(BuildContext context, Property property) =>
    [
      tr(context, property.statusLabel),
      tr(context, property.category),
      tr(context, providedText(context, property.typeText, property.type)),
    ].where((s) => s.isNotEmpty).toSet().toList();

String propertyMetadata(BuildContext context, Property property) =>
    propertyMetadataLabels(context, property).join(' · ');

List<PropertyFact> propertyFacts(Property p) {
  if (p.locked) return const [];
  String? value(String key, String? fallback) {
    final v = p.detailFacts.isEmpty ? fallback : p.detailFacts[key];
    if (v == null || v.isEmpty || v == '未提供' || v == '—') return null;
    return v.replaceFirst(RegExp(r'\.0$'), '');
  }

  final values = [
    (
      '卧室',
      Icons.bed_outlined,
      DetailData(p).bedrooms ?? value('卧室', '${p.beds}'),
    ),
    ('卫生间', Icons.bathtub_outlined, value('卫生间', '${p.baths}')),
    ('停车位', Icons.local_parking_outlined, listingParkingText(p)),
  ];
  return [
    for (final v in values)
      if (v.$3 != null) (label: v.$1, icon: v.$2, value: v.$3!),
  ];
}

/// Shared presentation values; no page may reinterpret wire fields.
class PropertyCardData {
  PropertyCardData(this.property) : detail = DetailData(property);
  final Property property;
  final DetailData detail;
  bool get closed => {'sold', 'leased'}.contains(property.status.toLowerCase());
  String? get primaryPrice =>
      closed ? detail.money('ClosePrice') : property.formattedPrice;
  String location({bool includeCommunity = true}) => [
    detail.city,
    detail.get('PostalCode'),
    if (includeCommunity) detail.community,
  ].whereType<String>().join(' · ');
  String get source => [
    detail.get('ListOfficeName'),
    property.listingReference,
  ].whereType<String>().join(' · ');
}
