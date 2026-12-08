import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../core/catalog.dart';
import '../../data/map_viewport.dart';
import '../../data/models.dart';
import '../../data/repository.dart';

/// Owns the same viewport lifecycle on every platform; only camera reads use SDKs.
class MapViewportController extends ChangeNotifier {
  MapViewportController(
    this.repository, {
    this.debounce = const Duration(milliseconds: 250),
  });
  final ApiRepository repository;
  final Duration debounce;
  Timer? _timer;
  int _generation = 0, _clusterGeneration = 0;
  bool _disposed = false;
  Query? _query;
  MapViewport? _viewport;
  List<ListingMapItem> items = [];
  List<Property> members = [];
  Property? selected;
  String? clusterId, _cursor;
  bool loading = false, clusterLoading = false, hasMore = false;
  Object? error, clusterError;
  final Set<String> _seen = {};

  void setQuery(Query query) {
    if (_disposed) return;
    _query = query;
    invalidate();
  }

  void update(Query query, MapViewport viewport) {
    if (_disposed) return;
    _query = query;
    _viewport = viewport;
    invalidate();
    loading = true;
    notifyListeners();
    final generation = _generation;
    _timer = Timer(debounce, () => _fetch(generation, query, viewport));
  }

  void invalidate() {
    _timer?.cancel();
    _generation++;
    _clusterGeneration++;
    items = [];
    members = [];
    selected = null;
    clusterId = null;
    _cursor = null;
    hasMore = loading = clusterLoading = false;
    error = clusterError = null;
    _seen.clear();
    if (!_disposed) notifyListeners();
  }

  void fail(Object failure) {
    if (_disposed) return;
    invalidate();
    error = failure;
    notifyListeners();
  }

  Future<void> _fetch(int generation, Query query, MapViewport viewport) async {
    try {
      final next = await repository.mapListings(query, viewport);
      if (_disposed || generation != _generation) return;
      items = next;
    } catch (e) {
      if (_disposed || generation != _generation) return;
      error = e;
    }
    loading = false;
    notifyListeners();
  }

  void refresh() {
    if (_query != null && _viewport != null) update(_query!, _viewport!);
  }

  void select(String id) {
    if (_disposed) return;
    selected = [
      ...items.map((i) => i.listing).whereType<Property>(),
      ...members,
    ].where((p) => p.id == id && !p.locked && p.hasLocation).firstOrNull;
    notifyListeners();
  }

  Future<void> expand(String id) async {
    if (_disposed) return;
    if (!items.any((i) => i.isCluster && i.id == id)) return;
    _clusterGeneration++;
    clusterId = id;
    selected = null;
    members = [];
    _cursor = null;
    _seen.clear();
    hasMore = true;
    clusterLoading = false;
    await loadMore();
  }

  Future<void> loadMore() async {
    if (_disposed || clusterLoading || !hasMore || clusterId == null) return;
    final generation = _generation, clusterGeneration = _clusterGeneration;
    clusterLoading = true;
    clusterError = null;
    notifyListeners();
    try {
      final page = await repository.clusterListings(
        clusterId!,
        cursor: _cursor,
      );
      if (_disposed ||
          generation != _generation ||
          clusterGeneration != _clusterGeneration) {
        return;
      }
      if (page.hasMore && !_seen.add(page.nextCursor!)) {
        throw const ApiFailure(
          0,
          'INVALID_PAGINATION',
          'Repeated cluster cursor',
        );
      }
      members = [...members, ...page.items];
      _cursor = page.nextCursor;
      hasMore = page.hasMore;
    } catch (e) {
      if (_disposed ||
          generation != _generation ||
          clusterGeneration != _clusterGeneration) {
        return;
      }
      if (e is ApiFailure && e.status == 409) {
        refresh();
        return;
      }
      clusterError = e;
    }
    clusterLoading = false;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    _generation++;
    _clusterGeneration++;
    super.dispose();
  }
}
