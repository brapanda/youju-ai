import 'package:flutter/material.dart';
import '../../core/catalog.dart';
import '../../data/app_state.dart';
import '../glass.dart';
import 'property_card_fields.dart';
import 'property_card_components.dart';

class LargePropertyCard extends StatelessWidget {
  const LargePropertyCard({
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
    if (property.locked) {
      return LockedListingSurface(
        property: property,
        state: state,
        onOpen: onOpen,
      );
    }
    return GlassPanel(
      radius: 12,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onOpen,
          child: LayoutBuilder(
            builder: (context, box) {
              // The complete more-page card is 4:3, not only its photograph.
              final height = box.maxWidth * 3 / 4, overlayHeight = height * .5;
              return SizedBox(
                key: const Key('more-card-frame'),
                height: height,
                child: Stack(
                  children: [
                    Positioned.fill(child: PropertyPhoto(path: property.image)),
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      height: overlayHeight,
                      child: const DecoratedBox(
                        key: Key('more-card-gradient'),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            stops: [0, .3, 1],
                            colors: [
                              Colors.transparent,
                              Color(0xB3000000),
                              Color(0xF5000000),
                            ],
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      left: 12,
                      right: 12,
                      bottom: 10,
                      height: (overlayHeight - 18).clamp(1, double.infinity),
                      child: Theme(
                        data: Theme.of(context).copyWith(
                          colorScheme: Theme.of(context).colorScheme.copyWith(
                            onSurface: Colors.white,
                            onSurfaceVariant: Colors.white70,
                          ),
                        ),
                        child: DefaultTextStyle.merge(
                          style: const TextStyle(color: Colors.white),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.bottomLeft,
                            child: SizedBox(
                              width: box.maxWidth - 24,
                              child: MoreListingBody(
                                key: const Key('more-card-overlay'),
                                property: property,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      top: 6,
                      right: 6,
                      child: FavoriteButton(property: property, state: state),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
