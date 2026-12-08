import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/catalog.dart';
import '../../core/app_language.dart';
import 'detail_data.dart';

String? propertyNavigationDestination(Property property) {
  if (property.locked) return null;
  // Use the same city-qualified address as copying, even when coordinates exist.
  final address = presentValue(DetailData(property).fullAddress);
  return address ??
      (property.hasLocation
          ? '${property.latitude},${property.longitude}'
          : null);
}

Future<void> navigateToProperty(BuildContext context, Property property) async {
  final destination = propertyNavigationDestination(property);
  if (destination == null || destination.isEmpty) return;
  final choices = <(String, Uri)>[];
  if (!kIsWeb) {
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      final apple = Uri(
        scheme: 'maps',
        host: '',
        queryParameters: {'daddr': destination, 'dirflg': 'd'},
      );
      if (await canLaunchUrl(apple)) choices.add(('Apple Maps', apple));
      final google = Uri(
        scheme: 'comgooglemaps',
        host: '',
        queryParameters: {'daddr': destination, 'directionsmode': 'driving'},
      );
      if (await canLaunchUrl(google)) choices.add(('Google Maps', google));
    } else if (defaultTargetPlatform == TargetPlatform.android) {
      final google = Uri.parse(
        'google.navigation:q=${Uri.encodeComponent(destination)}',
      );
      if (await canLaunchUrl(google)) choices.add(('Google Maps', google));
      if (choices.isEmpty) {
        final geo = Uri.parse('geo:0,0?q=${Uri.encodeComponent(destination)}');
        if (await canLaunchUrl(geo)) choices.add(('系统地图', geo));
      }
    }
  }
  if (choices.isEmpty) {
    choices.add((
      'Google Maps',
      Uri.https('www.google.com', '/maps/dir/', {
        'api': '1',
        'destination': destination,
        'travelmode': 'driving',
      }),
    ));
  }
  if (!context.mounted) return;
  final selected = choices.length == 1
      ? choices.first.$2
      : await showModalBottomSheet<Uri>(
          context: context,
          useSafeArea: true,
          builder: (sheet) => Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.all(20),
                child: LText(
                  '选择导航软件',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              for (final (label, uri) in choices)
                ListTile(
                  leading: const Icon(Icons.navigation_outlined),
                  title: Text(label),
                  trailing: const Icon(Icons.open_in_new, size: 18),
                  onTap: () => Navigator.pop(sheet, uri),
                ),
            ],
          ),
        );
  if (selected == null) return;
  final success = await launchUrl(
    selected,
    mode: LaunchMode.externalApplication,
  );
  if (!success && context.mounted) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: LText('无法打开导航软件')));
  }
}
