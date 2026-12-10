import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../core/app_language.dart';
import '../../data/map_viewport.dart';
import '../../data/models.dart';
import 'listing_marker.dart';

const maxListingZoom = 21.0;

double? clusterZoomTarget(ListingMapItem item, int threshold, double zoom) =>
    item.isCluster && item.count > threshold && zoom < maxListingZoom
    ? math.min(maxListingZoom, zoom + 2)
    : null;

// A tile-free inspection surface for the isolated API build. The projection
// drives both the request bounds and the positions of returned server markers.
class CoordinateViewport extends StatefulWidget {
  const CoordinateViewport({
    super.key,
    required this.query,
    required this.items,
    required this.threshold,
    this.selectedId,
    required this.onViewport,
    required this.onSelect,
    required this.results,
  });
  final Query query;
  final List<ListingMapItem> items;
  final int threshold;
  final String? selectedId;
  final ValueChanged<MapViewport> onViewport;
  final void Function(ListingMapItem item, {bool zoomOnly}) onSelect;
  final Widget results;

  @override
  State<CoordinateViewport> createState() => _CoordinateViewportState();
}

class _CoordinateViewportState extends State<CoordinateViewport> {
  double zoom = 10;
  late Offset center;
  (Size, Offset, double, Query)? reported;
  double get world => 256 * math.pow(2, zoom).toDouble();

  static Offset project(double lat, double lng) {
    final sin = math.sin(lat.clamp(-85.05112878, 85.05112878) * math.pi / 180);
    return Offset(
      (lng + 180) / 360,
      .5 - math.log((1 + sin) / (1 - sin)) / (4 * math.pi),
    );
  }

  static double latitude(double y) =>
      math.atan(math.exp((.5 - y.clamp(0, 1)) * 2 * math.pi)) * 360 / math.pi -
      90;
  static double longitude(double x) => (x % 1) * 360 - 180;

  Offset initialCenter(Query query) {
    final filters = query.selection?['filters'];
    final near = filters is Map ? filters['near'] : null;
    if (near is Map && near['latitude'] is num && near['longitude'] is num) {
      return project(near['latitude'].toDouble(), near['longitude'].toDouble());
    }
    return project(query.latitude ?? 43.6532, query.longitude ?? -79.3832);
  }

  @override
  void initState() {
    super.initState();
    center = initialCenter(widget.query);
  }

  @override
  void didUpdateWidget(CoordinateViewport oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (initialCenter(oldWidget.query) != initialCenter(widget.query)) {
      center = initialCenter(widget.query);
      zoom = 10;
    }
  }

  Widget marker(ListingMapItem item, Size view) {
    final p = item.listing;
    final art = p == null
        ? ListingMarkerArt.cluster(
            item.count,
            item.clusterStatus,
            selected: item.id == widget.selectedId,
          )
        : ListingMarkerArt.property(p, selected: p.id == widget.selectedId);
    final pos = project(item.latitude, item.longitude);
    final x = view.width / 2 + ((pos.dx - center.dx + .5) % 1 - .5) * world;
    final y = view.height / 2 + (pos.dy - center.dy) * world;
    final hit = Size(
      math.max(44, art.size.width),
      math.max(44, art.size.height),
    );
    final next = clusterZoomTarget(item, widget.threshold, zoom);
    final label = p == null
        ? '${tr(context, next == null ? '展开聚合房源' : '放大')} ${item.count}'
        : '${p.address} · ${art.type} ${art.label}';
    return Positioned(
      left: x - hit.width / 2,
      top:
          y -
          art.size.height * art.anchor.dy -
          (hit.height - art.size.height) / 2,
      child: Semantics(
        button: true,
        selected: art.selected,
        label: label,
        child: InkWell(
          key: ValueKey('map-marker-${item.id}'),
          borderRadius: BorderRadius.circular(16),
          onTap: () {
            widget.onSelect(item, zoomOnly: next != null);
            if (next != null) {
              setState(() {
                center = pos;
                zoom = next;
              });
            }
          },
          child: SizedBox.fromSize(
            size: hit,
            child: Center(
              child: CustomPaint(size: art.size, painter: art),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Row(
            children: [
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: widget.results,
                ),
              ),
              IconButton(
                tooltip: tr(context, '缩小'),
                onPressed: zoom > 4 ? () => setState(() => zoom--) : null,
                icon: const Icon(Icons.remove),
              ),
              IconButton(
                tooltip: tr(context, '放大'),
                onPressed: zoom < maxListingZoom
                    ? () => setState(() => zoom++)
                    : null,
                icon: const Icon(Icons.add),
              ),
              IconButton(
                tooltip: tr(context, '回到初始范围'),
                onPressed: () => setState(() {
                  center = initialCenter(widget.query);
                  zoom = 10;
                }),
                icon: const Icon(Icons.center_focus_strong_outlined),
              ),
            ],
          ),
        ),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final size = constraints.biggest;
              if (size.isEmpty) return const SizedBox.shrink();
              final view = (size, center, zoom, widget.query);
              if (view != reported) {
                reported = view;
                final halfW = size.width / (2 * world),
                    halfH = size.height / (2 * world);
                final bounds = MapViewport(
                  latitude(center.dy + halfH),
                  longitude(center.dx - halfW),
                  latitude(center.dy - halfH),
                  longitude(center.dx + halfW),
                  zoom,
                );
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted && reported == view) widget.onViewport(bounds);
                });
              }
              return GestureDetector(
                key: const Key('coordinate-viewport'),
                behavior: HitTestBehavior.opaque,
                onPanUpdate: (event) => setState(() {
                  final next = center - event.delta / world;
                  center = Offset(next.dx % 1, next.dy.clamp(0.0, 1.0));
                }),
                child: ColoredBox(
                  color: colors.surfaceContainerLow,
                  child: Stack(
                    clipBehavior: Clip.hardEdge,
                    children: [
                      Positioned.fill(
                        child: CustomPaint(
                          painter: _CoordinateGrid(
                            center,
                            world,
                            colors.outlineVariant,
                          ),
                        ),
                      ),
                      for (final item in widget.items) marker(item, size),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          child: Text(
            '${tr(context, '坐标视图 · 无底图')}  ·  ${latitude(center.dy).toStringAsFixed(3)}, '
            '${longitude(center.dx).toStringAsFixed(3)}',
            style: Theme.of(context).textTheme.labelSmall,
          ),
        ),
      ],
    );
  }
}

class _CoordinateGrid extends CustomPainter {
  const _CoordinateGrid(this.center, this.world, this.color);
  final Offset center;
  final double world;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    // Subdivide the projected world; keep the grid anchored while dragging.
    final paint = Paint()..color = color;
    final origin = size.center(Offset.zero) - center * world;
    const step = 64.0;
    for (double x = origin.dx % step; x < size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (double y = origin.dy % step; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(_CoordinateGrid old) =>
      old.center != center || old.world != world || old.color != color;
}
