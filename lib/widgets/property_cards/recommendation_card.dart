import 'package:flutter/material.dart';
import '../../core/catalog.dart';
import '../../data/app_state.dart';
import '../glass.dart';
import 'property_card_fields.dart';
import 'property_card_components.dart';

class PropertyCard extends StatelessWidget {
  const PropertyCard({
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
      return Padding(
        padding: const EdgeInsets.only(bottom: 20),
        child: LockedListingSurface(property: p, state: state, onOpen: onOpen),
      );
    }
    return SmallPropertyCard(property: p, state: state, onOpen: onOpen);
  }
}

class PropertyCarousel extends StatefulWidget {
  const PropertyCarousel({
    super.key,
    required this.properties,
    required this.state,
    required this.onOpen,
  });
  final List<Property> properties;
  final AppState state;
  final ValueChanged<Property> onOpen;
  @override
  State<PropertyCarousel> createState() => _PropertyCarouselState();
}

class _PropertyCarouselState extends State<PropertyCarousel> {
  late final controller = PageController(viewportFraction: .91);
  int index = 0;
  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) => Column(
      children: [
        SizedBox(
          height:
              box.maxWidth * .91 / 1.8 +
              230 * MediaQuery.textScalerOf(context).scale(1).clamp(1, 1.8),
          child: PageView.builder(
            key: const Key('market-carousel'),
            controller: controller,
            padEnds: false,
            itemCount: widget.properties.length,
            onPageChanged: (v) => setState(() => index = v),
            itemBuilder: (_, i) => Padding(
              padding: const EdgeInsets.only(right: 12),
              child: SmallPropertyCard(
                property: widget.properties[i],
                state: widget.state,
                onOpen: () => widget.onOpen(widget.properties[i]),
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (var i = 0; i < widget.properties.length; i++)
              AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                margin: const EdgeInsets.symmetric(horizontal: 3),
                height: 5,
                width: index == i ? 17 : 5,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(6),
                  color: Theme.of(context).colorScheme.primary.withValues(
                    alpha: index == i ? .8 : .18,
                  ),
                ),
              ),
          ],
        ),
      ],
    ),
  );
}

class SmallPropertyCard extends StatelessWidget {
  const SmallPropertyCard({
    super.key,
    required this.property,
    required this.state,
    required this.onOpen,
    this.imageRatio = 1.8,
    this.compact = true,
  });
  final Property property;
  final AppState state;
  final VoidCallback onOpen;
  final double imageRatio;
  final bool compact;
  @override
  Widget build(BuildContext context) {
    final p = property;
    if (p.locked) {
      return LockedListingSurface(property: p, state: state, onOpen: onOpen);
    }
    return GlassPanel(
      radius: 12,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onOpen,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AspectRatio(
                aspectRatio: imageRatio,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    PropertyPhoto(path: p.image),
                    Positioned(
                      right: 3,
                      top: 3,
                      child: FavoriteButton(property: p, state: state),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(12),
                child: ListingCardBody(property: p, compact: compact),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
