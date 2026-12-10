import 'package:flutter/material.dart';
import 'dart:math' as math;
import 'dart:ui' show PointerDeviceKind;
import 'package:flutter/physics.dart';
import '../../core/app_language.dart';
import '../../core/catalog.dart';
import '../../data/app_state.dart';
import '../../widgets/property_cards/property_cards.dart';

/// Map context owns selection/navigation only. Field/rendering rules are shared.
class MapPropertyResults extends StatelessWidget {
  const MapPropertyResults({
    super.key,
    required this.properties,
    required this.state,
    required this.onOpen,
    required this.onDismiss,
    this.total,
    this.footer = const [],
  });
  final List<Property> properties;
  final AppState state;
  final ValueChanged<Property> onOpen;
  final VoidCallback onDismiss;
  final int? total;
  final List<Widget> footer;
  @override
  Widget build(BuildContext context) => MapResultSheet(
    onDismiss: onDismiss,
    title: '${total ?? properties.length} 套房源',
    itemCount: properties.length,
    itemBuilder: (_, i) => Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: PropertyTableRow(
        property: properties[i],
        state: state,
        onOpen: () => onOpen(properties[i]),
      ),
    ),
    footer: footer,
  );
}

class MapResultSheet extends StatefulWidget {
  const MapResultSheet({
    super.key,
    required this.title,
    required this.itemCount,
    required this.itemBuilder,
    required this.onDismiss,
    this.footer = const [],
  });
  final String title;
  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;
  final VoidCallback onDismiss;
  final List<Widget> footer;
  @override
  State<MapResultSheet> createState() => _MapResultSheetState();
}

class _MapResultSheetState extends State<MapResultSheet>
    with SingleTickerProviderStateMixin {
  // -1 is offscreen, 0 is the natural height of two cards, 1 is fully open.
  late final motion = AnimationController.unbounded(vsync: this, value: -1);
  final header = GlobalKey();
  final firstRows = GlobalKey();
  double? compactHeight;
  bool measureScheduled = false;
  double? settlingTo;
  double dragStart = 0;
  final scroll = ScrollController();
  static final spring = SpringDescription.withDampingRatio(
    mass: 1,
    stiffness: 350,
    ratio: 1,
  );
  double? lastHoldOffset;
  @override
  void initState() {
    super.initState();
    measureCompact();
    settle(0);
  }

  void measureCompact() {
    if (measureScheduled) return;
    measureScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      measureScheduled = false;
      if (!mounted) return;
      final heading = header.currentContext?.size;
      final rows = firstRows.currentContext?.size;
      if (heading == null || rows == null) return;
      final height = heading.height + rows.height;
      if (height != compactHeight) setState(() => compactHeight = height);
    });
  }

  void settle(double target, [double velocity = 0]) {
    settlingTo = target;
    if (target <= 0 && scroll.hasClients) scroll.jumpTo(0);
    // Critical damping plus bounded, target-directed velocity prevents a second
    // movement after reaching either stop, including fast releases near the top.
    final distance = target - motion.value;
    final speedLimit =
        distance.abs() * math.sqrt(spring.stiffness / spring.mass);
    motion
        .animateWith(
          SpringSimulation(
            spring,
            motion.value,
            target,
            distance.sign * (velocity * distance.sign).clamp(0.0, speedLimit),
            snapToEnd: true,
          ),
        )
        .whenCompleteOrCancel(() {
          if (!mounted || motion.value != target) return;
          if (target == -1) widget.onDismiss();
        });
  }

  void startDrag() {
    motion.stop();
    settlingTo = null;
    dragStart = motion.value;
  }

  void dragBy(double delta, double maxHeight) {
    final compact = (compactHeight ?? maxHeight * .65).clamp(
      1.0,
      maxHeight * .76,
    );
    final travel = math.max(1.0, maxHeight - compact);
    final current = motion.value < 0
        ? motion.value * compact
        : motion.value * travel;
    // Add resistance below the two-card stop, where the surface is being dismissed.
    final next = current - delta * (current <= 0 && delta > 0 ? .65 : 1);
    motion.value = (next / (next < 0 ? compact : travel)).clamp(-1.0, 1.0);
  }

  void release(double speed, double maxHeight) {
    final compact = (compactHeight ?? maxHeight * .65).clamp(
      1.0,
      maxHeight * .76,
    );
    final distance = motion.value < 0 ? compact : maxHeight - compact;
    final velocity = (-speed / math.max(1, distance)).clamp(-5.0, 5.0);
    final below = -motion.value * compact;
    final close = below > 36 || (below > 8 && speed > 420 && dragStart < .5);
    final target = close
        ? -1.0
        : motion.value + velocity * .15 > .48
        ? 1.0
        : 0.0;
    settle(target, velocity);
  }

  @override
  void dispose() {
    motion.dispose();
    scroll.dispose();
    super.dispose();
  }

  Widget buildHeader(BuildContext context, double max, bool expanded) =>
      SizeChangedLayoutNotifier(
        key: header,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Semantics(
              button: true,
              label: tr(context, expanded ? '收起列表' : '展开列表'),
              onDismiss: () => settle(-1),
              child: GestureDetector(
                key: const Key('map-sheet-handle'),
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  startDrag();
                  settle(expanded ? 0 : 1);
                },
                onVerticalDragStart: (_) => startDrag(),
                onVerticalDragUpdate: (d) => dragBy(d.delta.dy, max),
                onVerticalDragEnd: (d) => release(d.primaryVelocity ?? 0, max),
                onVerticalDragCancel: () => release(0, max),
                child: SizedBox(
                  width: double.infinity,
                  height: 44,
                  child: Center(
                    child: Container(
                      width: 42,
                      height: 5,
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: LText(widget.title),
            ),
          ],
        ),
      );

  Widget buildList(BuildContext context) => Flexible(
    child: ScrollConfiguration(
      behavior: ScrollConfiguration.of(context).copyWith(
        dragDevices: {
          ...ScrollConfiguration.of(context).dragDevices,
          PointerDeviceKind.mouse,
        },
      ),
      child: CustomScrollView(
        controller: scroll,
        shrinkWrap: compactHeight == null,
        slivers: [
          SliverToBoxAdapter(
            child: SizeChangedLayoutNotifier(
              key: firstRows,
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  12,
                  0,
                  12,
                  widget.itemCount <= 2 ? 12 : 0,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (int i = 0; i < math.min(2, widget.itemCount); i++)
                      widget.itemBuilder(context, i),
                    if (widget.itemCount <= 2) ...widget.footer,
                  ],
                ),
              ),
            ),
          ),
          if (compactHeight != null && widget.itemCount > 2)
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              sliver: SliverList.builder(
                itemCount: widget.itemCount - 2 + widget.footer.length,
                itemBuilder: (context, i) {
                  final row = i + 2;
                  return row < widget.itemCount
                      ? widget.itemBuilder(context, row)
                      : widget.footer[row - widget.itemCount];
                },
              ),
            ),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) => AnimatedBuilder(
      animation: motion,
      child: buildList(context),
      builder: (context, list) {
        final max = bounds.maxHeight;
        final compact = (compactHeight ?? max * .65).clamp(0.0, max * .76);
        final progress = motion.value.clamp(0.0, 1.0);
        final expanded = settlingTo == null ? progress > .5 : settlingTo == 1;

        return ClipRect(
          child: Align(
            alignment: Alignment.bottomCenter,
            child: FractionalTranslation(
              translation: Offset(0, (-motion.value).clamp(0.0, 1.0)),
              child: Material(
                elevation: 8,
                color: Theme.of(context).colorScheme.surface,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(22),
                ),
                clipBehavior: Clip.antiAlias,
                child: ConstrainedBox(
                  constraints: compactHeight != null
                      ? BoxConstraints.tightFor(
                          height: compact + (max - compact) * progress,
                        )
                      : BoxConstraints(maxHeight: max * .76),
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    excludeFromSemantics: true,
                    onLongPressStart: (_) {
                      lastHoldOffset = 0;
                      startDrag();
                    },
                    onLongPressMoveUpdate: (d) {
                      final offset = d.offsetFromOrigin.dy;
                      dragBy(offset - (lastHoldOffset ?? 0), max);
                      lastHoldOffset = offset;
                    },
                    onLongPressEnd: (d) {
                      lastHoldOffset = null;
                      release(d.velocity.pixelsPerSecond.dy, max);
                    },
                    onLongPressCancel: () {
                      // Losing to ordinary list scrolling must not move the panel.
                      if (lastHoldOffset != null) release(0, max);
                      lastHoldOffset = null;
                    },
                    child: NotificationListener<SizeChangedLayoutNotification>(
                      onNotification: (_) {
                        measureCompact();
                        return false;
                      },
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [buildHeader(context, max, expanded), list!],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    ),
  );
}

class MapSelectedPropertyCard extends StatelessWidget {
  const MapSelectedPropertyCard({
    super.key,
    required this.property,
    required this.state,
    required this.onOpen,
  });
  final Property property;
  final AppState state;
  final VoidCallback onOpen;
  @override
  Widget build(BuildContext context) =>
      PropertyTableRow(property: property, state: state, onOpen: onOpen);
}
