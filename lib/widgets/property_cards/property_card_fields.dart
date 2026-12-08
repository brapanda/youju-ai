import 'package:flutter/material.dart';
import '../../core/app_language.dart';
import '../../core/catalog.dart';
import 'property_card_data.dart';

/// Each card field stays on one line; scale down rather than wrap or truncate.
class CardSingleLine extends StatelessWidget {
  const CardSingleLine(
    this.text, {
    super.key,
    this.style,
    this.alignment = Alignment.centerLeft,
  });
  final AlignmentGeometry alignment;
  final String text;
  final TextStyle? style;
  @override
  Widget build(BuildContext context) {
    final effective = DefaultTextStyle.of(context).style.merge(style);
    final height =
        MediaQuery.textScalerOf(context).scale(effective.fontSize ?? 14) *
        (effective.height ?? 1.3);
    return SizedBox(
      height: height,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: alignment,
        child: Text(text, maxLines: 1, softWrap: false, style: effective),
      ),
    );
  }
}

class ListingPrice extends StatelessWidget {
  const ListingPrice({
    super.key,
    required this.property,
    this.onImage = false,
    this.compact = false,
  });
  final Property property;
  final bool onImage, compact;
  @override
  Widget build(BuildContext context) {
    final data = PropertyCardData(property);
    final colors = Theme.of(context).colorScheme;
    final foreground = onImage ? Colors.white : colors.onSurface;
    final caption = listingDateCaption(property, DateTime.now());
    final price = data.primaryPrice;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          flex: 3,
          child: CardSingleLine(
            price ?? tr(context, '成交价未提供'),
            style: TextStyle(
              color: foreground,
              fontSize: compact ? 18 : 24,
              height: 1.2,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        if (caption != null)
          Expanded(
            flex: 2,
            child: Padding(
              padding: const EdgeInsets.only(left: 6, top: 2),
              child: CardSingleLine(
                key: const Key('listing-date-caption'),
                alignment: Alignment.centerRight,
                int.tryParse(caption) == null
                    ? caption
                    : '$caption ${tr(context, '天')}',
                style: TextStyle(
                  fontSize: compact ? 14 : 16,
                  fontWeight: FontWeight.w500,
                  height: 1.2,
                  color: foreground.withValues(alpha: .8),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class AdaptiveListingAddress extends StatelessWidget {
  const AdaptiveListingAddress({
    super.key,
    required this.address,
    this.color,
    this.size = 14,
  });
  final String address;
  final Color? color;
  final double size;
  @override
  Widget build(BuildContext context) => CardSingleLine(
    address,
    style: TextStyle(
      fontSize: size,
      color: color,
      fontWeight: FontWeight.w500,
      height: 1.3,
    ),
  );
}

/// Location and source are separate slots so facts cannot be reordered accidentally.
class ListingLocation extends StatelessWidget {
  const ListingLocation({
    super.key,
    required this.property,
    this.includeCommunity = true,
  });
  final bool includeCommunity;
  final Property property;
  @override
  Widget build(BuildContext context) {
    final data = PropertyCardData(property);
    final text = data.location(includeCommunity: includeCommunity);
    return text.isEmpty
        ? const SizedBox.shrink()
        : Padding(
            padding: const EdgeInsets.only(top: 4),
            child: CardSingleLine(
              text,
              style: TextStyle(
                fontSize: 12,
                height: 1.35,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          );
  }
}

class ListingSource extends StatelessWidget {
  const ListingSource({super.key, required this.property});
  final Property property;
  @override
  Widget build(BuildContext context) {
    final source = PropertyCardData(property).source;
    if (source.isEmpty) return const SizedBox.shrink();
    final style = TextStyle(
      fontSize: 11,
      height: 1.35,
      color: Theme.of(context).colorScheme.onSurfaceVariant,
    );
    return Padding(
      padding: const EdgeInsets.only(top: 5),
      child: CardSingleLine(source, style: style),
    );
  }
}

class PropertyListingReference extends StatelessWidget {
  const PropertyListingReference({
    super.key,
    required this.property,
    this.color,
  });
  final Property property;
  final Color? color;
  @override
  Widget build(BuildContext context) {
    final reference = property.listingReference;
    if (reference == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Text(
        reference,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: 11,
          height: 1.3,
          color: color ?? Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

class PropertyFactIcons extends StatelessWidget {
  const PropertyFactIcons({
    super.key,
    required this.property,
    this.compact = false,
    this.large = false,
    this.fit = true,
  });
  final Property property;
  final bool compact, large, fit;
  @override
  Widget build(BuildContext context) {
    final items = propertyFacts(property);
    final iconSize = large
        ? 20.0
        : compact
        ? 14.0
        : 17.0;
    final fontSize = large
        ? 16.0
        : compact
        ? 12.0
        : 13.0;
    final row = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < items.length; i++) ...[
          if (i > 0) SizedBox(width: compact ? 10 : 14),
          Semantics(
            label: '${tr(context, items[i].label)}: ${items[i].value}',
            child: Tooltip(
              message: tr(context, items[i].label),
              excludeFromSemantics: true,
              child: ExcludeSemantics(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: iconSize + 3,
                      height: iconSize + 3,
                      child: Icon(
                        items[i].icon,
                        size: iconSize,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      items[i].value,
                      maxLines: 1,
                      softWrap: false,
                      style: TextStyle(
                        fontSize: fontSize,
                        height: 1.15,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ],
    );
    if (!fit) return row;
    return SizedBox(
      height: MediaQuery.textScalerOf(context).scale(iconSize + 3),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: row,
      ),
    );
  }
}

/// Scale this whole line uniformly when labels + quantities exceed the width.
class MoreListingFacts extends StatelessWidget {
  const MoreListingFacts({super.key, required this.property});
  final Property property;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      const labelStyle = TextStyle(
        fontSize: 16,
        height: 1.2,
        fontWeight: FontWeight.w500,
      );
      const numberStyle = TextStyle(
        fontSize: 16,
        height: 1.15,
        fontWeight: FontWeight.w500,
      );
      double measure(String value, TextStyle style) {
        final p = TextPainter(
          text: TextSpan(
            text: value,
            style: DefaultTextStyle.of(context).style.merge(style),
          ),
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
        )..layout();
        final width = p.width;
        p.dispose();
        return width;
      }

      final facts = propertyFacts(property),
          label = propertyMetadata(context, property);
      final factWidth =
          facts.fold<double>(
            0,
            (w, f) => w + 23 + 4 + measure(f.value, numberStyle),
          ) +
          (facts.length - 1).clamp(0, 10) * 14;
      final natural =
          measure(label, labelStyle) + (facts.isEmpty ? 0 : 18 + factWidth);
      final width = natural > box.maxWidth ? natural : box.maxWidth;
      return SizedBox(
        key: const Key('more-status-facts-row'),
        height: MediaQuery.textScalerOf(context).scale(24),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: SizedBox(
            width: width,
            child: Row(
              children: [
                Text(label, maxLines: 1, softWrap: false, style: labelStyle),
                const Spacer(),
                if (facts.isNotEmpty) ...[
                  const SizedBox(width: 18),
                  PropertyFactIcons(
                    property: property,
                    large: true,
                    fit: false,
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    },
  );
}

class MoreListingBody extends StatelessWidget {
  const MoreListingBody({super.key, required this.property});
  final Property property;
  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      ListingPrice(property: property, onImage: true),
      const SizedBox(height: 3),
      AdaptiveListingAddress(
        address: property.address,
        size: 17,
        color: Colors.white,
      ),
      ListingLocation(
        key: const Key('more-location-line'),
        property: property,
        includeCommunity: true,
      ),
      const SizedBox(height: 4),
      MoreListingFacts(property: property),
      ListingSource(property: property),
    ],
  );
}

/// Homepage and more-page share only text order, not photo placement.
class ListingCardBody extends StatelessWidget {
  const ListingCardBody({
    super.key,
    required this.property,
    this.compact = true,
    this.onImage = false,
  });
  final Property property;
  final bool compact, onImage;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisSize: MainAxisSize.min,
    children: [
      ListingPrice(property: property, compact: compact, onImage: onImage),
      const SizedBox(height: 5),
      AdaptiveListingAddress(
        address: property.address,
        size: compact ? 14 : 16,
        color: onImage ? Colors.white : null,
      ),
      ListingLocation(property: property, includeCommunity: !compact),
      const SizedBox(height: 6),
      PropertyFactIcons(property: property, compact: compact),
      const SizedBox(height: 5),
      ListingMetadata(property: property),
      ListingSource(property: property),
    ],
  );
}

class ListingMetadata extends StatelessWidget {
  const ListingMetadata({super.key, required this.property});
  final Property property;
  @override
  Widget build(BuildContext context) => CardSingleLine(
    propertyMetadata(context, property),
    style: TextStyle(
      fontSize: 11,
      height: 1.35,
      color: Theme.of(context).colorScheme.onSurfaceVariant,
    ),
  );
}

class PropertyImageBadges extends StatelessWidget {
  const PropertyImageBadges({
    super.key,
    required this.property,
    this.showStatus = false,
  });
  final Property property;
  final bool showStatus;
  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 6,
    runSpacing: 6,
    children: [
      for (final label
          in (showStatus
              ? propertyMetadataLabels(context, property)
              : [tr(context, property.statusLabel)]))
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
          decoration: BoxDecoration(
            color: const Color(0xF0E6F4ED),
            borderRadius: BorderRadius.circular(6),
          ),
          child: LText(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 11,
              height: 1.15,
              fontWeight: FontWeight.w600,
              color: Color(0xFF17644D),
            ),
          ),
        ),
    ],
  );
}
