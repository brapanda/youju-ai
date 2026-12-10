import '../core/catalog.dart';

class MapViewport {
  const MapViewport(this.south, this.west, this.north, this.east, this.zoom);
  final double south, west, north, east, zoom;
  Map<String, dynamic> toJson() => {
    'bounds': {
      'southWest': {'latitude': south, 'longitude': west},
      'northEast': {'latitude': north, 'longitude': east},
    },
    'zoom': zoom,
  };
}

class ListingMapItem {
  const ListingMapItem({
    required this.id,
    required this.latitude,
    required this.longitude,
    this.listing,
    this.count = 0,
    this.clusterStatus,
  });
  final String id;
  final double latitude, longitude;
  final Property? listing;
  final int count;
  final String? clusterStatus;
  bool get isCluster => listing == null;
}
