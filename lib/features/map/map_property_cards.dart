import 'package:flutter/material.dart';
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
  });
  final List<Property> properties;
  final AppState state;
  final ValueChanged<Property> onOpen;
  @override
  Widget build(BuildContext context) => DraggableScrollableSheet(
    expand: false,
    initialChildSize: .5,
    minChildSize: .25,
    maxChildSize: .9,
    builder: (context, scroll) => ListView(
      controller: scroll,
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
      children: [
        ListTile(
          title: LText('${properties.length} 套房源'),
          subtitle: const LText('向上拖动浏览 · 价格低到高'),
        ),
        PropertyTable(properties: properties, state: state, onOpen: onOpen),
      ],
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
