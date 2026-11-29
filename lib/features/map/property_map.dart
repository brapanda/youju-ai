import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import '../../core/catalog.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';
import '../../ui.dart';

// Clustering is a presentation concern, never a replacement for API spatial queries.
class MapPoint<T> {
  const MapPoint(this.id, this.lat, this.lng, this.value);
  final String id;
  final double lat, lng;
  final T value;
}

List<List<MapPoint<T>>> clusterPoints<T>(
  List<MapPoint<T>> points,
  double zoom,
) {
  final groups = <String, List<MapPoint<T>>>{};
  final scale = 256 * math.pow(2, zoom);
  for (final p in points) {
    final sinLat = math.sin(p.lat.clamp(-85, 85) * math.pi / 180);
    final x = (p.lng + 180) / 360 * scale;
    final y =
        (.5 - math.log((1 + sinLat) / (1 - sinLat)) / (4 * math.pi)) * scale;
    final key = '${(x / 72).floor()}:${(y / 72).floor()}';
    groups.putIfAbsent(key, () => []).add(p);
  }
  return groups.values.toList();
}

class PropertyMap extends StatefulWidget {
  const PropertyMap({
    super.key,
    required this.properties,
    required this.query,
    required this.config,
    required this.state,
    required this.schools,
    required this.onOpen,
    required this.onSchoolProperties,
  });
  final List<Property> properties;
  final Query query;
  final AppConfig config;
  final AppState state;
  final bool schools;
  final ValueChanged<Property> onOpen;
  final ValueChanged<School> onSchoolProperties;
  @override
  State<PropertyMap> createState() => _PropertyMapState();
}

class _PropertyMapState extends State<PropertyMap> {
  GoogleMapController? controller;
  List<School> schools = [];
  Set<Marker> markers = {};
  School? boundary;
  Property? selected;
  String? schoolError;
  bool schoolLoading = false;
  double zoom = 11;
  int generation = 0;
  static const enabled = bool.fromEnvironment('GOOGLE_MAPS_ENABLED');
  static const maxZoom = 21.0;
  bool get native =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);
  @override
  void initState() {
    super.initState();
    loadSchools();
    rebuildMarkers();
  }

  Future<void> loadSchools() async {
    setState(() {
      schoolLoading = true;
      schoolError = null;
    });
    try {
      final list = await widget.state.repository.schools();
      if (mounted) {
        setState(() {
          schools = list;
          schoolLoading = false;
        });
        rebuildMarkers();
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          schoolLoading = false;
          schoolError = e.toString();
        });
      }
    }
  }

  @override
  void didUpdateWidget(covariant PropertyMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.properties.any((p) => p.id == selected?.id)) {
      selected = null;
    }
    if (oldWidget.schools != widget.schools) {
      selected = null;
      boundary = null;
    }
    if (oldWidget.properties != widget.properties ||
        oldWidget.schools != widget.schools) {
      rebuildMarkers();
    }
  }

  @override
  void dispose() {
    generation++;
    controller?.dispose();
    super.dispose();
  }

  Future<BitmapDescriptor> icon(String text, {bool active = false}) async {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: active ? Colors.white : Colors.black,
          fontWeight: FontWeight.w700,
          fontSize: 14,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final width = painter.width + 28, height = 36.0;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)
      ..scale(2)
      ..drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(0, 0, width, height),
          const Radius.circular(18),
        ),
        Paint()..color = active ? const Color(0xFF10A37F) : Colors.white,
      );
    painter.paint(canvas, const Offset(14, 8));
    final picture = recorder.endRecording();
    final image = await picture.toImage(width.ceil() * 2, 72);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    picture.dispose();
    painter.dispose();
    return BitmapDescriptor.bytes(
      bytes!.buffer.asUint8List(),
      width: width,
      height: height,
    );
  }

  Future<void> rebuildMarkers() async {
    if (!enabled || !native) return;
    final request = ++generation;
    final next = <Marker>{};
    if (widget.schools) {
      for (final group in clusterPoints(
        schools.map((s) => MapPoint(s.id, s.lat, s.lng, s)).toList(),
        zoom,
      )) {
        final single = group.length == 1;
        next.add(
          Marker(
            markerId: MarkerId('school-${group.first.id}'),
            position: center(group),
            icon: await icon(
              single ? '#${group.first.value.rank}' : '${group.length} 所',
            ),
            onTap: () {
              if (single) {
                setState(() => boundary = group.first.value);
                schoolCards(group.map((e) => e.value).toList());
              } else if (group.length > widget.config.schoolThreshold &&
                  zoom < maxZoom) {
                zoomIn(center(group));
              } else {
                schoolCards(group.map((e) => e.value).toList());
              }
            },
          ),
        );
      }
    } else {
      for (final group in clusterPoints(
        widget.properties
            .map((p) => MapPoint(p.id, p.latitude, p.longitude, p))
            .toList(),
        zoom,
      )) {
        final p = group.first.value;
        next.add(
          Marker(
            markerId: MarkerId('property-${group.first.id}'),
            position: center(group),
            icon: await icon(
              group.length > 1
                  ? '${group.length} 套'
                  : p.locked
                  ? '登录查看'
                  : p.formattedPrice,
              active: group.length == 1 && selected?.id == p.id,
            ),
            onTap: () {
              if (group.length == 1) {
                setState(() {
                  selected = p;
                });
                rebuildMarkers();
              } else if (group.length > widget.config.propertyThreshold &&
                  zoom < maxZoom) {
                zoomIn(center(group));
              } else {
                propertyList(group.map((e) => e.value).toList());
              }
            },
          ),
        );
      }
    }
    if (mounted && request == generation) setState(() => markers = next);
  }

  LatLng center<T>(List<MapPoint<T>> group) => LatLng(
    group.fold<double>(0, (v, p) => v + p.lat) / group.length,
    group.fold<double>(0, (v, p) => v + p.lng) / group.length,
  );
  void zoomIn(LatLng position) {
    zoom = math.min(maxZoom, zoom + 2);
    controller?.animateCamera(CameraUpdate.newLatLngZoom(position, zoom));
  }

  void propertyList(List<Property> list) {
    final sorted = [...list]
      ..sort(
        (a, b) => a.locked
            ? 1
            : b.locked
            ? -1
            : a.price.compareTo(b.price),
      );
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: .5,
        minChildSize: .25,
        maxChildSize: .9,
        builder: (_, scroll) => ListView(
          controller: scroll,
          children: [
            ListTile(
              title: Text('${sorted.length} 套房源'),
              subtitle: const Text('向上拖动浏览 · 价格低到高'),
            ),
            ...sorted.map(
              (p) => ListTile(
                leading: const Icon(Icons.home_outlined),
                title: Text(p.locked ? '受限房源' : p.formattedPrice),
                subtitle: Text(p.locked ? '登录后查看' : p.address),
                trailing: FavoriteButton(property: p, state: widget.state),
                onTap: () {
                  Navigator.pop(context);
                  widget.onOpen(p);
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  void schoolCards(List<School> list) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (sheetContext) => DraggableScrollableSheet(
      expand: false,
      builder: (_, scroll) => ListView(
        controller: scroll,
        children: [
          const ListTile(title: Text('学校')),
          ...list.map(
            (s) => Padding(
              padding: const EdgeInsets.all(16),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(s.name, style: const TextStyle(fontSize: 20)),
                      Text('排名 #${s.rank} · 成绩 ${s.score}'),
                      Wrap(
                        spacing: 10,
                        children: [
                          TextButton(
                            onPressed: () {
                              setState(() => boundary = s);
                              Navigator.pop(sheetContext);
                              controller?.animateCamera(
                                CameraUpdate.newLatLngZoom(
                                  LatLng(s.lat, s.lng),
                                  14,
                                ),
                              );
                            },
                            child: const Text('显示边界'),
                          ),
                          TextButton(
                            onPressed: () {
                              Navigator.pop(sheetContext);
                              widget.onSchoolProperties(s);
                            },
                            child: const Text('学区房源'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
  @override
  Widget build(BuildContext context) => Stack(
    children: [
      if (enabled && native)
        Positioned.fill(
          child: GoogleMap(
            initialCameraPosition: CameraPosition(
              target: LatLng(
                widget.query.latitude ?? 43.6532,
                widget.query.longitude ?? -79.3832,
              ),
              zoom: zoom,
            ),
            minMaxZoomPreference: const MinMaxZoomPreference(3, maxZoom),
            markers: markers,
            polygons: boundary == null
                ? {}
                : {
                    Polygon(
                      polygonId: PolygonId(boundary!.id),
                      points: boundary!.boundary
                          .map((p) => LatLng(p.$1, p.$2))
                          .toList(),
                      fillColor: const Color(0x3310A37F),
                      strokeColor: const Color(0xFF10A37F),
                      strokeWidth: 2,
                    ),
                  },
            onMapCreated: (c) {
              controller = c;
            },
            onCameraMove: (p) {
              zoom = p.zoom;
            },
            onCameraIdle: rebuildMarkers,
            myLocationButtonEnabled: false,
            zoomControlsEnabled: false,
          ),
        )
      else
        Positioned.fill(
          child: ColoredBox(
            color: Theme.of(context).colorScheme.surfaceContainerLow,
            child: StateMessage(
              title: 'Google Maps 尚未启用',
              detail:
                  '请配置 Android/iOS Maps SDK Key，再启用 GOOGLE_MAPS_ENABLED。\n当前没有展示伪造的地图。',
            ),
          ),
        ),
      Positioned(
        top: 12,
        left: 12,
        right: 12,
        child: Wrap(
          spacing: 8,
          children: [
            ActionChip(
              label: Text(
                widget.schools ? '学校列表' : '房源列表 (${widget.properties.length})',
              ),
              onPressed: () => widget.schools
                  ? schoolCards(schools)
                  : propertyList(widget.properties),
            ),
            if (boundary != null)
              ActionChip(
                label: const Text('清除边界'),
                onPressed: () => setState(() => boundary = null),
              ),
          ],
        ),
      ),
      if (widget.schools && schoolLoading)
        const Center(child: CircularProgressIndicator()),
      if (widget.schools && schoolError != null)
        Positioned(
          bottom: 20,
          left: 16,
          right: 16,
          child: Material(
            child: StateMessage(
              title: '学校暂不可用',
              detail: schoolError!,
              retry: loadSchools,
            ),
          ),
        ),
      if (!widget.schools && selected != null)
        Positioned(
          bottom: 16,
          left: 16,
          right: 16,
          child: Card(
            child: ListTile(
              title: Text(selected!.locked ? '受限房源' : selected!.formattedPrice),
              subtitle: Text(selected!.locked ? '登录后查看' : selected!.address),
              trailing: FavoriteButton(
                property: selected!,
                state: widget.state,
              ),
              onTap: () => widget.onOpen(selected!),
            ),
          ),
        ),
    ],
  );
}
