import 'package:url_launcher/url_launcher.dart';
import '../../core/app_language.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import '../../core/catalog.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';
import '../../ui.dart';
import '../auth/login_page.dart';
import 'detail_data.dart';
import 'property_navigation.dart';
import 'rent_includes.dart';

String detailPriceLabel(String value) => value.replaceFirstMapped(
  RegExp(r'(\d+)(\.\d+)?'),
  (m) =>
      m[1]!.replaceAllMapped(
        RegExp(r'(\d)(?=(\d{3})+(?!\d))'),
        (digit) => '${digit[1]},',
      ) +
      (m[2] ?? ''),
);

class PropertyDetailView extends StatefulWidget {
  const PropertyDetailView({
    super.key,
    required this.property,
    required this.state,
    this.onMapQuery,
  });
  final Property property;
  final AppState state;
  final ValueChanged<Query>? onMapQuery;
  @override
  State<PropertyDetailView> createState() => _PropertyDetailViewState();
}

class _PropertyDetailViewState extends State<PropertyDetailView> {
  final locationKey = GlobalKey();
  String selected = '概览';
  bool feet = false;
  bool remarksExpanded = false;
  Future<void> copy(String text, String label) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: LText(label)));
    }
  }

  void scrollToLocation() {
    final target = locationKey.currentContext;
    if (target != null) {
      Scrollable.ensureVisible(
        target,
        duration: const Duration(milliseconds: 400),
        curve: Curves.easeOutCubic,
        alignment: .05,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.property;
    if (p.locked) {
      return ListView(
        padding: const EdgeInsets.all(20),
        children: [
          LockedListingSurface(
            property: p,
            state: widget.state,
            onOpen: () => Navigator.push(
              context,
              MaterialPageRoute<void>(builder: (_) => const LoginPage()),
            ),
          ),
        ],
      );
    }
    final data = DetailData(p);
    final colors = Theme.of(context).colorScheme;
    final type = providedText(context, p.typeText, p.type);
    final facts = <(String, String?, IconData)>[
      ('卧室', data.bedrooms, Icons.bed_outlined),
      (
        '卫生间',
        data.get('BathroomsTotalInteger') ?? data.knownFact('卫生间'),
        Icons.bathtub_outlined,
      ),
      ('停车位', data.parkingMetric, Icons.local_parking_outlined),
      ('厨房', data.get('KitchensAboveGrade'), Icons.countertops_outlined),
      ('管理费', data.money('AssociationFee'), Icons.payments_outlined),
      ('居住面积范围', data.get('LivingAreaRange'), Icons.square_foot_outlined),
      ('年度地税', data.tax, Icons.receipt_long_outlined),
      ('房源编号', data.listingId, Icons.tag),
      ('房屋类型', presentValue(type), Icons.home_work_outlined),
    ].where((f) => f.$2 != null).take(4).toList();
    final rooms = p.rooms
        .where(
          (room) => room.entries.any(
            (entry) =>
                !{'RoomKey', 'Order', 'RoomStatus'}.contains(entry.key) &&
                presentValue(entry.value) != null,
          ),
        )
        .toList();
    final tabs = <String>[
      if (data.overview.isNotEmpty) '概览',
      if (data.groups.isNotEmpty) '房屋属性',
      if (rooms.isNotEmpty) '房间',
    ];
    final active = tabs.contains(selected) ? selected : tabs.firstOrNull;
    final remarks =
        data.get('PublicRemarks') ??
        presentValue(providedText(context, p.descriptionText, p.description));
    final photos = p.photos.isNotEmpty
        ? p.photos
        : [if (p.image.isNotEmpty) p.image];
    return SingleChildScrollView(
      key: PageStorageKey('detail-${p.id}'),
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.state.mock || widget.state.testBackend)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: LText(
                widget.state.dataLabel,
                style: TextStyle(fontSize: 10, color: colors.onSurfaceVariant),
              ),
            ),
          if (data.virtualTours.isNotEmpty)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                icon: const Icon(Icons.video_library_outlined),
                label: const LText('虚拟看房'),
                onPressed: () => showModalBottomSheet<void>(
                  context: context,
                  builder: (ctx) => SafeArea(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (var i = 0; i < data.virtualTours.length; i++)
                          ListTile(
                            leading: const Icon(Icons.play_circle_outline),
                            title: Text('${tr(context, '虚拟看房')} ${i + 1}'),
                            onTap: () async {
                              Navigator.pop(ctx);
                              final ok = await launchUrl(
                                Uri.parse(data.virtualTours[i]),
                                mode: LaunchMode.externalApplication,
                              );
                              if (!ok && context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text(
                                      'Unable to open virtual tour',
                                    ),
                                  ),
                                );
                              }
                            },
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          _DetailGallery(key: ValueKey(p.id), photos: photos),
          const SizedBox(height: 22),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (data.closePrice != null) ...[
                      LText(
                        data.closedLabel,
                        style: TextStyle(
                          color: colors.primary,
                          fontWeight: FontWeight.w600,
                          fontSize: 18,
                        ),
                      ),
                      LText(
                        p.formattedPrice,
                        key: const Key('original-price'),
                        style: TextStyle(
                          decoration: TextDecoration.lineThrough,
                          color: colors.onSurfaceVariant,
                          fontSize: 18,
                        ),
                      ),
                    ],
                    LText(
                      data.closePrice ?? p.formattedPrice,
                      key: const Key('detail-price'),
                      style: const TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w600,
                        letterSpacing: -.4,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          InkWell(
            onTap: () => navigateToProperty(context, p),
            borderRadius: BorderRadius.circular(8),
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(text: p.address),
                  const TextSpan(text: ' '),
                  WidgetSpan(
                    alignment: PlaceholderAlignment.middle,
                    child: SizedBox(
                      width: 34,
                      height: 36,
                      child: IconButton(
                        tooltip: tr(context, '复制地址'),
                        padding: const EdgeInsets.all(6),
                        onPressed: () =>
                            copy(data.fullAddress ?? p.address, '地址已复制'),
                        icon: const Icon(Icons.copy_outlined, size: 16),
                      ),
                    ),
                  ),
                ],
              ),
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w500,
                height: 1.4,
              ),
            ),
          ),
          if (data.city != null ||
              data.get('PostalCode') != null ||
              data.community != null)
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              children: [
                if (data.city != null || data.get('PostalCode') != null)
                  Text(
                    [
                      data.city,
                      data.get('PostalCode'),
                    ].whereType<String>().join(' · '),
                    style: TextStyle(
                      fontSize: 14,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                if (data.community != null)
                  TextButton.icon(
                    onPressed: scrollToLocation,
                    icon: const Icon(Icons.location_on_outlined, size: 13),
                    label: Text(
                      data.community!,
                      style: const TextStyle(fontSize: 13),
                    ),
                    style: TextButton.styleFrom(
                      backgroundColor: colors.primary.withValues(alpha: .07),
                      minimumSize: const Size(0, 28),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                    ),
                  ),
              ],
            ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    _Tag(
                      text: p.kind == ListingKind.sale ? '出售' : '出租',
                      tint: colors.primary,
                    ),
                    _Tag(
                      text: p.status == 'Active'
                          ? (p.kind == ListingKind.sale ? '在售' : '在租')
                          : p.statusLabel,
                      tint: const Color(0xFF3576B8),
                    ),
                    if (presentValue(type) != null)
                      _Tag(text: type, tint: const Color(0xFF8061B0)),
                  ],
                ),
              ),
              if (data.listingId != null)
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 175),
                  child: TextButton.icon(
                    onPressed: () => copy(data.listingId!, '房源编号已复制'),
                    icon: const Icon(Icons.copy_outlined, size: 13),
                    label: Text(
                      data.listingId!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      minimumSize: const Size(0, 32),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                  ),
                ),
            ],
          ),
          if (facts.isNotEmpty) ...[
            const SizedBox(height: 16),
            GlassPanel(
              radius: 14,
              padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final (label, value, icon) in facts)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: Column(
                          children: [
                            Icon(icon, size: 22, color: colors.primary),
                            const SizedBox(height: 9),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: LText(
                                value!,
                                key: ValueKey('detail-fact-$label'),
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            const SizedBox(height: 4),
                            LText(
                              label,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 12,
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
          if (tabs.isNotEmpty) ...[
            const SizedBox(height: 16),
            DefaultTabController(
              length: tabs.length,
              child: TabBar(
                isScrollable: true,
                tabAlignment: TabAlignment.start,
                labelStyle: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                ),
                unselectedLabelStyle: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w400,
                ),
                onTap: (i) => setState(() => selected = tabs[i]),
                tabs: [for (final label in tabs) Tab(child: LText(label))],
              ),
            ),
            const SizedBox(height: 20),
            if (active == '概览')
              _InformationGroup(title: '基本属性', values: data.overview),
            if (active == '房屋属性') ...[
              for (final group in data.groups.entries)
                Padding(
                  padding: const EdgeInsets.only(bottom: 20),
                  child: _InformationGroup(
                    title: group.key,
                    values: group.value,
                  ),
                ),
            ],
            if (active == '房间')
              GlassPanel(
                radius: 14,
                padding: const EdgeInsets.all(16),
                child: _RoomsTable(
                  rooms: rooms,
                  feet: feet,
                  onUnit: (value) => setState(() => feet = value),
                ),
              ),
          ],
          if (p.kind == ListingKind.rent)
            RentIncludesSection(included: p.includedUtilities),
          if (remarks != null) ...[
            const SizedBox(height: 24),
            GlassPanel(
              radius: 14,
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Expanded(child: _SectionTitle('房源描述')),
                      Tooltip(
                        message: tr(context, '暂无翻译'),
                        child: const IconButton(
                          onPressed: null,
                          icon: Icon(Icons.translate_outlined),
                        ),
                      ),
                    ],
                  ),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      Chip(label: LText('原文')),
                      Tooltip(
                        message: tr(context, '暂无摘要'),
                        child: const TextButton(
                          onPressed: null,
                          child: LText('AI 摘要'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  LayoutBuilder(
                    builder: (context, box) {
                      final style = TextStyle(
                        fontSize: 15,
                        height: 1.75,
                        color: colors.onSurfaceVariant,
                      );
                      final painter = TextPainter(
                        text: TextSpan(text: remarks, style: style),
                        textDirection: Directionality.of(context),
                        textScaler: MediaQuery.textScalerOf(context),
                        maxLines: 6,
                      )..layout(maxWidth: box.maxWidth);
                      final overflows = painter.didExceedMaxLines;
                      painter.dispose();
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SelectableText(
                            remarks,
                            maxLines: remarksExpanded ? null : 6,
                            style: style,
                          ),
                          if (overflows)
                            Align(
                              alignment: Alignment.centerLeft,
                              child: TextButton.icon(
                                key: const Key('remarks-expand'),
                                onPressed: () => setState(
                                  () => remarksExpanded = !remarksExpanded,
                                ),
                                icon: Icon(
                                  remarksExpanded
                                      ? Icons.expand_less
                                      : Icons.expand_more,
                                ),
                                label: LText(remarksExpanded ? '收起描述' : '展开描述'),
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                ],
              ),
            ),
          ],
          if (data.location.isNotEmpty || p.hasLocation) ...[
            const SizedBox(height: 28),
            Container(
              key: locationKey,
              child: _InformationGroup(title: '位置', values: data.location),
            ),
            if (p.hasLocation) ...[
              const SizedBox(height: 16),
              _DetailLocationMap(property: p),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (widget.onMapQuery != null) ...[
                    OutlinedButton.icon(
                      onPressed: () => widget.onMapQuery!(
                        Query(
                          kind: ListingKind.sale,
                          status: 'Sold',
                          latitude: p.latitude,
                          longitude: p.longitude,
                        ),
                      ),
                      icon: const Icon(Icons.history, size: 17),
                      label: const LText('附近成交'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => widget.onMapQuery!(
                        Query(
                          kind: ListingKind.rent,
                          latitude: p.latitude,
                          longitude: p.longitude,
                        ),
                      ),
                      icon: const Icon(Icons.key_outlined, size: 17),
                      label: const LText('附近出租'),
                    ),
                    TextButton.icon(
                      onPressed: () => widget.onMapQuery!(
                        Query(
                          kind: p.kind,
                          status: p.status,
                          latitude: p.latitude,
                          longitude: p.longitude,
                        ),
                      ),
                      icon: const Icon(Icons.open_in_full, size: 17),
                      label: const LText('查看完整地图'),
                    ),
                  ],
                  TextButton.icon(
                    onPressed: () => navigateToProperty(context, p),
                    icon: const Icon(Icons.navigation_outlined, size: 17),
                    label: const LText('导航'),
                  ),
                ],
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class _InformationGroup extends StatelessWidget {
  const _InformationGroup({required this.title, required this.values});
  final String title;
  final Map<String, String> values;
  @override
  Widget build(BuildContext context) {
    if (values.isEmpty) return const SizedBox.shrink();
    return GlassPanel(
      radius: 14,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _SectionTitle(title),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, box) {
              final compact = box.maxWidth < 440;
              final width = (box.maxWidth - 20) / 2;
              final colors = Theme.of(context).colorScheme;
              String value(MapEntry<String, String> entry) {
                if (entry.key == '停车位') {
                  return entry.value
                      .replaceAll('Garage', tr(context, '车库'))
                      .replaceAll('Parking', tr(context, '停车位'))
                      .replaceAll('Total', tr(context, '总数'));
                }
                if ([
                  '包含物品',
                  '经纪公司',
                  '物业管理公司',
                  '楼宇名称',
                  '社区',
                  '城市',
                  '交叉路口',
                  '路线说明',
                ].contains(entry.key)) {
                  return entry.value;
                }
                return translatePropertyTerms(context, entry.value);
              }

              Widget label(String text) => LText(
                text,
                style: TextStyle(
                  fontSize: compact ? 14 : 13,
                  height: 1.45,
                  fontWeight: compact ? FontWeight.w500 : FontWeight.w400,
                  color: colors.onSurfaceVariant,
                ),
              );
              Widget content(MapEntry<String, String> entry) => SelectableText(
                value(entry),
                textAlign: compact ? TextAlign.end : TextAlign.start,
                style: const TextStyle(fontSize: 15, height: 1.5),
              );
              if (compact) {
                return Column(
                  children: [
                    for (final entry in values.entries)
                      Container(
                        key: ValueKey('detail-inline-${entry.key}'),
                        padding: const EdgeInsets.symmetric(vertical: 11),
                        decoration: BoxDecoration(
                          border: Border(
                            bottom: BorderSide(
                              width: .5,
                              color: entry.key == values.keys.last
                                  ? Colors.transparent
                                  : colors.outlineVariant.withValues(
                                      alpha: .45,
                                    ),
                            ),
                          ),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(flex: 4, child: label(entry.key)),
                            const SizedBox(width: 16),
                            Expanded(flex: 6, child: content(entry)),
                          ],
                        ),
                      ),
                  ],
                );
              }
              return Wrap(
                spacing: 20,
                runSpacing: 12,
                children: [
                  for (final entry in values.entries)
                    SizedBox(
                      width: entry.key == '包含物品' ? box.maxWidth : width,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 66),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            label(entry.key),
                            const SizedBox(height: 5),
                            content(entry),
                          ],
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _RoomsTable extends StatelessWidget {
  const _RoomsTable({
    required this.rooms,
    required this.feet,
    required this.onUnit,
  });
  final List<Map<String, dynamic>> rooms;
  final bool feet;
  final ValueChanged<bool> onUnit;

  String features(Map<String, dynamic> room) => [
    room['RoomFeatures'],
    room['RoomFeature1'],
    room['RoomFeature2'],
    room['RoomFeature3'],
  ].map(presentValue).whereType<String>().toSet().join(' · ');

  @override
  Widget build(BuildContext context) {
    final levels = <String, List<Map<String, dynamic>>>{};
    for (final room in rooms) {
      levels
          .putIfAbsent(presentValue(room['RoomLevel']) ?? '房间', () => [])
          .add(room);
    }
    final canConvert = rooms.any(roomHasConvertibleUnits);
    final showDimensions = rooms.any(
      (room) => roomDimensions(room, feet).isNotEmpty,
    );
    final showFeatures = rooms.any((room) => features(room).isNotEmpty);
    final colors = Theme.of(context).colorScheme;
    Widget cell(String text, {bool header = false, bool group = false}) =>
        Padding(
          padding: EdgeInsets.symmetric(
            horizontal: 12,
            vertical: group ? 7 : 11,
          ),
          child: Text(
            translatePropertyTerms(context, text),
            style: TextStyle(
              fontSize: header || group ? 13 : 14,
              height: 1.45,
              fontWeight: header || group ? FontWeight.w600 : FontWeight.w400,
              color: group
                  ? colors.primary
                  : header
                  ? colors.onSurfaceVariant
                  : colors.onSurface,
            ),
          ),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Expanded(child: _SectionTitle('房间')),
            SegmentedButton<bool>(
              key: const Key('room-unit-switch'),
              showSelectedIcon: false,
              emptySelectionAllowed: true,
              segments: const [
                ButtonSegment(value: false, label: Text('m')),
                ButtonSegment(value: true, label: Text('ft')),
              ],
              selected: {feet},
              onSelectionChanged: (value) {
                if (!canConvert) {
                  ScaffoldMessenger.of(
                    context,
                  ).showSnackBar(SnackBar(content: LText('该房源未提供尺寸单位，暂不能换算')));
                  return;
                }
                if (value.isNotEmpty) onUnit(value.single);
              },
            ),
          ],
        ),
        if (!canConvert)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: LText(
              '未提供原始单位，尺寸按原值展示',
              style: TextStyle(fontSize: 11, color: colors.onSurfaceVariant),
            ),
          )
        else if (rooms.any((room) => !roomHasConvertibleUnits(room)))
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: LText(
              '未标注单位的房间尺寸保留原值',
              style: TextStyle(fontSize: 11, color: colors.onSurfaceVariant),
            ),
          ),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, box) {
            final width = box.maxWidth < 520 && showFeatures
                ? 520.0
                : box.maxWidth;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (width > box.maxWidth)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: LText(
                      '左右滑动查看完整表格',
                      style: TextStyle(
                        fontSize: 10,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: SizedBox(
                      width: width,
                      child: Table(
                        key: const Key('rooms-unified-table'),
                        defaultVerticalAlignment:
                            TableCellVerticalAlignment.middle,
                        columnWidths: {
                          0: const FlexColumnWidth(1.25),
                          if (showDimensions) 1: const FlexColumnWidth(1.1),
                          if (showFeatures)
                            (showDimensions ? 2 : 1): const FlexColumnWidth(
                              2.3,
                            ),
                        },
                        children: [
                          TableRow(
                            decoration: BoxDecoration(
                              border: Border(
                                bottom: BorderSide(
                                  color: colors.outlineVariant.withValues(
                                    alpha: .5,
                                  ),
                                ),
                              ),
                            ),
                            children: [
                              cell(tr(context, '房间'), header: true),
                              if (showDimensions)
                                cell(tr(context, '尺寸'), header: true),
                              if (showFeatures)
                                cell(tr(context, '特色'), header: true),
                            ],
                          ),
                          for (final level in levels.entries) ...[
                            TableRow(
                              decoration: BoxDecoration(
                                color: colors.primary.withValues(alpha: .06),
                              ),
                              children: [
                                cell(level.key, group: true),
                                if (showDimensions) const SizedBox.shrink(),
                                if (showFeatures) const SizedBox.shrink(),
                              ],
                            ),
                            for (final room in level.value)
                              TableRow(
                                decoration: BoxDecoration(
                                  border: Border(
                                    bottom: BorderSide(
                                      color: colors.outlineVariant.withValues(
                                        alpha: .2,
                                      ),
                                      width: .5,
                                    ),
                                  ),
                                ),
                                children: [
                                  cell(
                                    presentValue(room['RoomType']) ??
                                        presentValue(room['RoomDescription']) ??
                                        '',
                                  ),
                                  if (showDimensions)
                                    cell(roomDimensions(room, feet)),
                                  if (showFeatures) cell(features(room)),
                                ],
                              ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _DetailLocationMap extends StatelessWidget {
  const _DetailLocationMap({required this.property});
  final Property property;
  @override
  Widget build(BuildContext context) {
    final native =
        !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS);
    final enabled = const bool.fromEnvironment('GOOGLE_MAPS_ENABLED');
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: SizedBox(
        height: 210,
        child: native && enabled
            ? GoogleMap(
                initialCameraPosition: CameraPosition(
                  target: LatLng(property.latitude, property.longitude),
                  zoom: 14,
                ),
                markers: {
                  Marker(
                    markerId: MarkerId(property.id),
                    position: LatLng(property.latitude, property.longitude),
                  ),
                },
                polygons: property.communityBoundary.length < 3
                    ? {}
                    : {
                        Polygon(
                          polygonId: const PolygonId('community'),
                          points: property.communityBoundary
                              .map((p) => LatLng(p.$1, p.$2))
                              .toList(),
                          strokeColor: Theme.of(context).colorScheme.primary,
                          strokeWidth: 2,
                          fillColor: Theme.of(
                            context,
                          ).colorScheme.primary.withValues(alpha: .12),
                        ),
                      },
                zoomControlsEnabled: false,
                scrollGesturesEnabled: false,
                zoomGesturesEnabled: false,
                rotateGesturesEnabled: false,
                tiltGesturesEnabled: false,
                mapToolbarEnabled: false,
                myLocationButtonEnabled: false,
              )
            : ColoredBox(
                color: Theme.of(context).colorScheme.surfaceContainerLow,
                child: const Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.map_outlined, size: 30),
                      SizedBox(height: 8),
                      LText('地图预览暂不可用'),
                    ],
                  ),
                ),
              ),
      ),
    );
  }
}

class _DetailGallery extends StatefulWidget {
  const _DetailGallery({super.key, required this.photos});
  final List<String> photos;
  @override
  State<_DetailGallery> createState() => _DetailGalleryState();
}

class _DetailGalleryState extends State<_DetailGallery> {
  int index = 0;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => SizedBox(
      key: const Key('detail-gallery'),
      height: (constraints.maxWidth * .67).clamp(200, 300),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: widget.photos.isEmpty
            ? ColoredBox(
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                child: const Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.home_outlined, size: 44),
                      SizedBox(height: 12),
                      LText('暂无房源图片', style: TextStyle(fontSize: 13)),
                    ],
                  ),
                ),
              )
            : Stack(
                fit: StackFit.expand,
                children: [
                  PageView.builder(
                    itemCount: widget.photos.length,
                    onPageChanged: (i) => setState(() => index = i),
                    itemBuilder: (_, i) => GestureDetector(
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                          builder: (_) => _PhotoList(photos: widget.photos),
                        ),
                      ),
                      child: PropertyPhoto(path: widget.photos[i]),
                    ),
                  ),
                  Positioned(
                    right: 12,
                    bottom: 12,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: const Color(0x99000000),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        child: LText(
                          '${index + 1} / ${widget.photos.length}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
      ),
    ),
  );
}

class _PhotoList extends StatelessWidget {
  const _PhotoList({required this.photos});
  final List<String> photos;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text('Photos · ${photos.length}')),
    body: ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: photos.length,
      separatorBuilder: (_, _) => const SizedBox(height: 12),
      itemBuilder: (context, i) => GestureDetector(
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute<void>(
            builder: (_) => _PhotoViewer(photos: photos, initial: i),
          ),
        ),
        child: AspectRatio(
          aspectRatio: 1.5,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: PropertyPhoto(path: photos[i]),
          ),
        ),
      ),
    ),
  );
}

class _PhotoViewer extends StatefulWidget {
  const _PhotoViewer({required this.photos, required this.initial});
  final List<String> photos;
  final int initial;
  @override
  State<_PhotoViewer> createState() => _PhotoViewerState();
}

class _PhotoViewerState extends State<_PhotoViewer> {
  late final controller = PageController(initialPage: widget.initial);
  late int index = widget.initial;
  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.black,
    appBar: AppBar(
      backgroundColor: Colors.black,
      foregroundColor: Colors.white,
      title: LText('${index + 1} / ${widget.photos.length}'),
    ),
    body: PageView.builder(
      controller: controller,
      itemCount: widget.photos.length,
      onPageChanged: (i) => setState(() => index = i),
      itemBuilder: (_, i) => InteractiveViewer(
        minScale: 1,
        maxScale: 4,
        child: Center(
          child: AspectRatio(
            aspectRatio: 1.4,
            child: PropertyPhoto(path: widget.photos[i], fit: BoxFit.contain),
          ),
        ),
      ),
    ),
  );
}

class _Tag extends StatelessWidget {
  const _Tag({required this.text, required this.tint});
  final String text;
  final Color tint;
  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final foreground = dark ? Color.lerp(tint, Colors.white, .4)! : tint;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: tint.withValues(alpha: dark ? .22 : .1),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        child: LText(text, style: TextStyle(fontSize: 11, color: foreground)),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => LText(
    text,
    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
  );
}
