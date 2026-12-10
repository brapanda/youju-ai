import '../../core/app_language.dart';

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../../core/catalog.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../../data/map_viewport.dart';
import 'map_viewport_controller.dart';
import '../../ui.dart' show StateMessage;
import 'map_property_cards.dart';
import 'coordinate_viewport.dart';
import 'listing_marker.dart';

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
  PropertyMapState createState() => PropertyMapState();
}

class PropertyMapState extends State<PropertyMap> {
  GoogleMapController? controller;
  List<School> schools = [];
  Set<Marker> markers = {};
  School? boundary;
  Property? selected;
  String? activeMarkerId;
  String? schoolError;
  bool schoolLoading = false;
  double zoom = 11;
  int generation = 0;
  int cameraGeneration = 0;
  MapViewportController? viewport;
  final panel = OverlayPortalController();
  List<Property>? localPanel;
  ListingMapItem? panelCluster;

  void showPanel({List<Property>? local, ListingMapItem? cluster}) {
    setState(() {
      localPanel = local;
      panelCluster = cluster;
    });
    panel.show();
  }

  void closePanel() {
    if (!mounted || !panel.isShowing) return;
    panel.hide();
    setState(() {
      localPanel = null;
      panelCluster = null;
    });
  }

  void openFromPanel(Property p) {
    closePanel();
    widget.onOpen(p);
  }

  List<Property> get publicPoints =>
      viewport!.items.map((i) => i.listing).whereType<Property>().toList();
  static const enabled = bool.fromEnvironment('GOOGLE_MAPS_ENABLED');
  static const maxZoom = maxListingZoom;
  bool get native =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);
  bool get coordinateMode =>
      !widget.schools &&
      viewport != null &&
      widget.state.testBackend &&
      !(enabled && native);

  void selectItem(ListingMapItem item, {bool zoomOnly = false}) {
    setState(() {
      activeMarkerId = item.id;
    });
    if (zoomOnly) {
      closePanel();
      selected = null;
      rebuildMarkers();
    } else if (item.isCluster) {
      viewport!.expand(item.id);
      showPanel(cluster: item);
    } else {
      closePanel();
      viewport!.select(item.id);
    }
  }

  @override
  void initState() {
    super.initState();
    final repository = widget.state.repository;
    if (repository is ApiRepository) {
      viewport = MapViewportController(repository)
        ..addListener(viewportChanged);
    }
    if (widget.schools) loadSchools();
    rebuildMarkers();
  }

  void viewportChanged() {
    if (!mounted) return;
    setState(() {
      selected = viewport!.selected;
      if (viewport!.items.isEmpty) activeMarkerId = null;
    });
    rebuildMarkers();
  }

  /// Camera adapters supply geometry only; selection always comes from the widget.
  void updateViewport(MapViewport bounds) {
    if (!mounted || widget.schools) return;
    viewport?.update(widget.query, bounds);
  }

  Future<void> readViewport() async {
    if (viewport == null || widget.schools || controller == null) {
      rebuildMarkers();
      return;
    }
    final request = ++cameraGeneration;
    final c = controller!;
    try {
      final bounds = await c.getVisibleRegion();
      final currentZoom = await c.getZoomLevel();
      if (!mounted || request != cameraGeneration || widget.schools) return;
      updateViewport(
        MapViewport(
          bounds.southwest.latitude,
          bounds.southwest.longitude,
          bounds.northeast.latitude,
          bounds.northeast.longitude,
          currentZoom,
        ),
      );
    } catch (e) {
      if (mounted && request == cameraGeneration) {
        viewport!.fail(e);
      }
    }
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
    if (oldWidget.query != widget.query ||
        oldWidget.schools != widget.schools) {
      activeMarkerId = null;
      if (panel.isShowing) {
        WidgetsBinding.instance.addPostFrameCallback((_) => closePanel());
      }
      cameraGeneration++;
      viewport?.setQuery(widget.query);
      readViewport();
    }
    if (viewport == null &&
        !widget.properties.any((p) => p.id == selected?.id)) {
      selected = null;
    }
    if (oldWidget.schools != widget.schools) {
      selected = null;
      boundary = null;
      if (widget.schools) loadSchools();
    }
    if (oldWidget.properties != widget.properties ||
        oldWidget.schools != widget.schools) {
      rebuildMarkers();
    }
  }

  @override
  void dispose() {
    generation++;
    cameraGeneration++;
    viewport?.removeListener(viewportChanged);
    viewport?.dispose();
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
              } else if (widget.config.schoolThreshold != null &&
                  group.length > widget.config.schoolThreshold! &&
                  zoom < maxZoom) {
                zoomIn(center(group));
              } else {
                schoolCards(group.map((e) => e.value).toList());
              }
            },
          ),
        );
      }
    } else if (viewport != null) {
      for (final item in viewport!.items) {
        final p = item.listing;
        final art = p == null
            ? ListingMarkerArt.cluster(
                item.count,
                item.clusterStatus,
                selected: activeMarkerId == item.id,
              )
            : ListingMarkerArt.property(p, selected: activeMarkerId == item.id);
        next.add(
          Marker(
            markerId: MarkerId(
              '${item.isCluster ? 'cluster' : 'property'}-${item.id}',
            ),
            position: LatLng(item.latitude, item.longitude),
            icon: await art.bitmap(),
            anchor: art.anchor,
            consumeTapEvents: true,
            onTap: () {
              final target = clusterZoomTarget(
                item,
                widget.config.propertyThreshold,
                zoom,
              );
              selectItem(item, zoomOnly: target != null);
              if (target != null) {
                controller?.animateCamera(
                  CameraUpdate.newLatLngZoom(
                    LatLng(item.latitude, item.longitude),
                    target,
                  ),
                );
              }
            },
          ),
        );
      }
    } else {
      for (final group in clusterPoints(
        widget.properties
            .where((p) => !p.locked && p.hasLocation)
            .map((p) => MapPoint(p.id, p.latitude, p.longitude, p))
            .toList(),
        zoom,
      )) {
        final p = group.first.value;
        final id = group.length == 1
            ? p.id
            : 'group:${group.map((m) => m.id).join(',')}';
        final art = group.length == 1
            ? ListingMarkerArt.property(p, selected: activeMarkerId == id)
            : ListingMarkerArt.cluster(
                group.length,
                group.every((m) => m.value.status == p.status)
                    ? p.status
                    : null,
                selected: activeMarkerId == id,
              );
        next.add(
          Marker(
            markerId: MarkerId('property-$id'),
            position: center(group),
            icon: await art.bitmap(),
            anchor: art.anchor,
            consumeTapEvents: true,
            onTap: () {
              setState(() {
                activeMarkerId = id;
                selected = group.length == 1 ? p : null;
              });
              rebuildMarkers();
              if (group.length == 1) {
                closePanel();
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
    final sorted = [...list];
    if (viewport == null) {
      sorted.sort(
        (a, b) => a.locked
            ? 1
            : b.locked
            ? -1
            : a.price.compareTo(b.price),
      );
    }
    showPanel(local: viewport == null ? sorted : null);
  }

  Widget clusterList(ListingMapItem item) {
    final model = viewport!;
    return MapPropertyResults(
      key: ValueKey(item.id),
      properties: model.members,
      total: model.clusterId == item.id ? item.count : null,
      state: widget.state,
      onOpen: openFromPanel,
      onDismiss: closePanel,
      footer: [
        if (model.clusterLoading || model.loading)
          const LinearProgressIndicator(),
        if (model.error != null)
          StateMessage(
            title: '地图房源刷新失败',
            detail: model.error.toString(),
            retry: model.refresh,
          ),
        if (model.clusterError != null)
          StateMessage(
            title: '聚合房源加载失败',
            detail: model.clusterError.toString(),
            retry: model.loadMore,
          ),
        if (!model.clusterLoading &&
            !model.loading &&
            model.error == null &&
            model.clusterError == null &&
            model.members.isEmpty)
          LText(model.clusterId == null ? '范围已改变，请重新选择聚合房源。' : '此范围暂无公开房源'),
        if (model.hasMore &&
            !model.clusterLoading &&
            model.clusterError == null)
          TextButton(onPressed: model.loadMore, child: const LText('加载更多房源')),
      ],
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
          const ListTile(title: LText('学校')),
          ...list.map(
            (s) => Padding(
              padding: const EdgeInsets.all(16),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      LText(s.name, style: const TextStyle(fontSize: 20)),
                      LText('排名 #${s.rank} · 成绩 ${s.score}'),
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
                            child: const LText('显示边界'),
                          ),
                          TextButton(
                            onPressed: () {
                              Navigator.pop(sheetContext);
                              widget.onSchoolProperties(s);
                            },
                            child: const LText('学区房源'),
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
  Widget resultButton() {
    final items = viewport?.items ?? const <ListingMapItem>[];
    final count = viewport == null
        ? widget.properties.length
        : items.fold<int>(
            0,
            (total, item) => total + (item.isCluster ? item.count : 1),
          );
    return ActionChip(
      label: LText(widget.schools ? '学校列表' : '房源列表 ($count)'),
      onPressed: () {
        if (widget.schools) {
          schoolCards(schools);
          return;
        }
        if (!items.any((item) => item.isCluster)) {
          propertyList(viewport == null ? widget.properties : publicPoints);
          return;
        }
        showPanel();
      },
    );
  }

  Widget panelContents() {
    final cluster = panelCluster;
    if (cluster != null && viewport?.clusterId == cluster.id) {
      return clusterList(cluster);
    }
    final items = viewport?.items ?? const <ListingMapItem>[];
    if (items.every((i) => !i.isCluster)) {
      return MapPropertyResults(
        properties: viewport == null
            ? localPanel ?? widget.properties
            : publicPoints,
        state: widget.state,
        onOpen: openFromPanel,
        onDismiss: closePanel,
        footer: [
          if (viewport?.loading == true) const LinearProgressIndicator(),
        ],
      );
    }
    final count = items.fold<int>(0, (n, i) => n + (i.isCluster ? i.count : 1));
    return MapResultSheet(
      onDismiss: closePanel,
      title: '房源列表 ($count)',
      itemCount: items.length,
      itemBuilder: (_, index) {
        final item = items[index];
        return ListTile(
          leading: Icon(
            item.isCluster ? Icons.layers_outlined : Icons.home_outlined,
          ),
          title: item.isCluster
              ? LText('${item.count} 套房源')
              : Text(item.listing!.address),
          subtitle: item.isCluster
              ? const LText('展开聚合房源')
              : Text(item.listing!.formattedPrice),
          trailing: const Icon(Icons.chevron_right),
          onTap: () {
            if (item.isCluster) {
              selectItem(item);
            } else {
              openFromPanel(item.listing!);
            }
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !panel.isShowing,
    onPopInvokedWithResult: (popped, _) {
      if (!popped) closePanel();
    },
    child: OverlayPortal.overlayChildLayoutBuilder(
      controller: panel,
      overlayChildBuilder: (context, info) {
        final rect = MatrixUtils.transformRect(
          info.childPaintTransform,
          Offset.zero & info.childSize,
        );
        final scaffold = Scaffold.of(context);
        final box = scaffold.context.findRenderObject() as RenderBox;
        final overlay =
            Overlay.of(context).context.findRenderObject() as RenderBox;
        final top = box
            .localToGlobal(
              Offset(0, scaffold.appBarMaxHeight ?? 0),
              ancestor: overlay,
            )
            .dy;
        return Stack(
          children: [
            Positioned.fromRect(
              rect: Rect.fromLTRB(
                rect.left,
                math.min(top, rect.top),
                rect.right,
                rect.bottom,
              ),
              child: panelContents(),
            ),
          ],
        );
      },
      child: Stack(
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
                  readViewport();
                },
                onCameraMoveStarted: () {
                  cameraGeneration++;
                  viewport?.invalidate();
                },
                onCameraMove: (p) {
                  zoom = p.zoom;
                },
                onCameraIdle: readViewport,
                myLocationButtonEnabled: false,
                zoomControlsEnabled: false,
              ),
            )
          else if (coordinateMode)
            Positioned.fill(
              child: CoordinateViewport(
                query: widget.query,
                items: viewport!.items,
                threshold: widget.config.propertyThreshold,
                selectedId: activeMarkerId,
                onViewport: updateViewport,
                onSelect: selectItem,
                results: resultButton(),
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
          if (!coordinateMode)
            Positioned(
              top: 12,
              left: 12,
              right: 12,
              child: Wrap(
                spacing: 8,
                children: [
                  resultButton(),
                  if (boundary != null)
                    ActionChip(
                      label: const LText('清除边界'),
                      onPressed: () => setState(() => boundary = null),
                    ),
                ],
              ),
            ),
          if (widget.schools && schoolLoading)
            const Center(child: CircularProgressIndicator()),
          if (!widget.schools &&
              (coordinateMode || enabled && native) &&
              viewport != null) ...[
            if (viewport!.loading)
              const Center(child: CircularProgressIndicator()),
            if (viewport!.error != null)
              Center(
                child: StateMessage(
                  title: '地图房源加载失败',
                  detail: viewport!.error.toString(),
                  retry: coordinateMode ? viewport!.refresh : readViewport,
                ),
              ),
            if (!viewport!.loading &&
                viewport!.error == null &&
                viewport!.items.isEmpty)
              const IgnorePointer(child: Center(child: LText('此范围暂无公开房源'))),
          ],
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
              child: MapSelectedPropertyCard(
                property: selected!,
                state: widget.state,
                onOpen: () => widget.onOpen(selected!),
              ),
            ),
        ],
      ),
    ),
  );
}
