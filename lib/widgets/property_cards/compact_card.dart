import 'package:flutter/material.dart';
import '../../core/catalog.dart';
import '../../data/app_state.dart';
import '../glass.dart';
import 'property_card_fields.dart';
import 'property_card_components.dart';

class PropertyTable extends StatelessWidget {
  const PropertyTable({
    super.key,
    required this.properties,
    required this.state,
    required this.onOpen,
  });
  final List<Property> properties;
  final AppState state;
  final ValueChanged<Property> onOpen;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < properties.length; i++) ...[
          if (i > 0) const SizedBox(height: 10),
          PropertyTableRow(
            property: properties[i],
            state: state,
            onOpen: () => onOpen(properties[i]),
          ),
        ],
      ],
    ),
  );
}

class PropertyTableRow extends StatelessWidget {
  const PropertyTableRow({
    super.key,
    required this.property,
    required this.state,
    required this.onOpen,
  });
  final Property property;
  final AppState state;
  final VoidCallback onOpen;
  @override
  Widget build(BuildContext context) {
    final p = property;
    if (p.locked) {
      return LockedListingSurface(
        property: p,
        state: state,
        onOpen: onOpen,
        compact: true,
      );
    }
    return LayoutBuilder(
      builder: (context, box) {
        final imageWidth = (box.maxWidth * .28).clamp(90.0, 150.0);
        return GlassPanel(
          radius: 12,
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: onOpen,
              child: Stack(
                children: [
                  Padding(
                    padding: EdgeInsets.only(left: imageWidth),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    ListingPrice(property: p, compact: true),
                                    const SizedBox(height: 2),
                                    AdaptiveListingAddress(address: p.address),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              SizedBox(
                                width: 32,
                                height: 32,
                                child: FavoriteButton(
                                  property: p,
                                  state: state,
                                ),
                              ),
                            ],
                          ),
                          ListingLocation(property: p),
                          const SizedBox(height: 6),
                          PropertyFactIcons(property: p, compact: true),
                          const SizedBox(height: 5),
                          ListingMetadata(property: p),
                          ListingSource(property: p),
                        ],
                      ),
                    ),
                  ),
                  Positioned(
                    left: 0,
                    top: 0,
                    bottom: 0,
                    width: imageWidth,
                    child: PropertyPhoto(path: p.image),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
