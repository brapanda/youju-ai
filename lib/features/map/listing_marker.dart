import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import '../../core/catalog.dart';
import '../../core/theme.dart';
import '../../widgets/property_cards/property_card_data.dart';

// Round to three significant digits after choosing the unit; carry 1000K into Mil.
String shortMarkerPrice(String? price) {
  if (price == null) return '—';
  final match = RegExp(
    r'^(\$|[A-Z]{3}\s+)?([\d,]+(?:\.\d+)?)(?:\s*/.*)?$',
  ).firstMatch(price);
  if (match == null) return '—';
  final amount = double.tryParse(match[2]!.replaceAll(',', ''));
  if (amount == null || !amount.isFinite) return '—';
  final prefix = match[1] ?? '';
  if (amount < 1000) return '$prefix${match[2]}';
  var unit = amount >= 1000000 ? 1000000 : 1000;
  final value = amount / unit;
  final digits = value < 10
      ? 2
      : value < 100
      ? 1
      : 0;
  final scale = math.pow(10, digits).toInt();
  var rounded = (amount / (unit / scale)).round() / scale;
  if (unit == 1000 && rounded == 1000) {
    unit = 1000000;
    rounded = 1;
  }
  final label = rounded.toStringAsFixed(digits);
  final trimmed = digits == 0
      ? label
      : label.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '');
  return '$prefix$trimmed${unit == 1000 ? 'K' : 'Mil'}';
}

String markerType(Property p) {
  final type = '${p.typeText['en'] ?? ''} ${p.type}'.toLowerCase();
  if (RegExp('town|row house|联排|聯排|镇屋|鎮屋').hasMatch(type)) return 'T';
  if (RegExp('semi|半独立|半獨立').hasMatch(type)) return 'S';
  if (RegExp('detached|独立|獨立').hasMatch(type)) return 'D';
  if (RegExp('duplex|双拼|雙拼').hasMatch(type)) return 'Du';
  if (RegExp('triplex').hasMatch(type)) return 'Tr';
  if (RegExp('condo|公寓').hasMatch(type) || p.category == 'Condo') return 'C';
  if (type.contains('apartment')) return 'A';
  if (type.contains('vacant land')) return 'L';
  return '';
}

/// Both the coordinate view and Google Maps draw this same artwork in logical pixels.
class ListingMarkerArt extends CustomPainter {
  ListingMarkerArt.property(Property p, {this.selected = false})
    : count = 0,
      status = p.status,
      type = markerType(p),
      label = shortMarkerPrice(PropertyCardData(p).primaryPrice);
  ListingMarkerArt.cluster(this.count, this.status, {this.selected = false})
    : type = '',
      label = '$count';
  final String label, type;
  final String? status;
  final int count;
  final bool selected;
  bool get clustered => count > 0;
  Color get statusColor => switch (status) {
    'Active' => const Color(0xFF79C4AD),
    'Sold' || 'Leased' => const Color(0xFFF5C1BF),
    'Delisted' => const Color(0xFFCDD1D6),
    _ => const Color(0xFFD3D9E8),
  };
  Color get fill => selected ? Colors.white : statusColor;
  Color get ink => selected ? statusColor : Colors.white;
  // A fine dark keyline keeps white lettering legible on pastel map pins.
  TextPainter _text({Paint? outline}) => TextPainter(
    textDirection: TextDirection.ltr,
    text: TextSpan(
      style: TextStyle(
        fontFamily: appFont,
        fontFamilyFallback: appFontFallback,
        fontSize: 13,
        fontWeight: FontWeight.w800,
        color: outline == null ? ink : null,
        foreground: outline,
      ),
      children: [
        if (type.isNotEmpty)
          TextSpan(text: '$type  ', style: const TextStyle(fontSize: 11)),
        TextSpan(text: label),
      ],
    ),
  )..layout();
  late final Size size = _measure();
  Size _measure() {
    if (clustered) return Size.square(34 + 4 * math.log(count));
    final t = _text();
    final width = t.width.ceilToDouble() + 22;
    t.dispose();
    return Size(width, 38);
  }

  Offset get anchor => clustered ? const Offset(.5, .5) : const Offset(.5, 1);

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(3);
    var shape = Path();
    if (clustered) {
      shape.addOval(rect);
    } else {
      final body = Rect.fromLTRB(
        rect.left,
        rect.top,
        rect.right,
        rect.bottom - 5,
      );
      shape.addRRect(RRect.fromRectAndRadius(body, const Radius.circular(11)));
      final tip = Path()
        ..moveTo(body.center.dx - 5, body.bottom - 1)
        ..lineTo(body.center.dx, rect.bottom)
        ..lineTo(body.center.dx + 5, body.bottom - 1)
        ..close();
      shape = Path.combine(PathOperation.union, shape, tip);
    }
    canvas.drawShadow(shape, Colors.black54, 2, false);
    canvas.drawPath(shape, Paint()..color = fill);
    canvas.drawPath(
      shape,
      Paint()
        ..color = ink
        ..style = PaintingStyle.stroke
        ..strokeWidth = selected ? 3 : 2,
    );
    final t = _text();
    final offset = Offset(
      (size.width - t.width) / 2,
      (size.height - t.height - (clustered ? 0 : 5)) / 2,
    );
    final outline = _text(
      outline: Paint()
        ..color = const Color(0xFF475652)
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = 2,
    );
    // The dark keyline belongs to white lettering; selected markers invert
    // their text and ring to the status color on a white body.
    if (!selected) outline.paint(canvas, offset);
    outline.dispose();
    t.paint(canvas, offset);
    t.dispose();
  }

  Future<BitmapDescriptor> bitmap() async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)..scale(2);
    paint(canvas, size);
    final picture = recorder.endRecording();
    final image = await picture.toImage(
      (size.width * 2).ceil(),
      (size.height * 2).ceil(),
    );
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    picture.dispose();
    return BitmapDescriptor.bytes(
      bytes!.buffer.asUint8List(),
      width: size.width,
      height: size.height,
    );
  }

  @override
  bool shouldRepaint(ListingMarkerArt old) =>
      old.label != label ||
      old.type != type ||
      old.status != status ||
      old.selected != selected ||
      old.count != count;
}
