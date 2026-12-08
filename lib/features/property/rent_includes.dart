import 'package:flutter/material.dart';
import '../../widgets/glass.dart';
import '../../core/app_language.dart';

const rentalUtilities = <String, IconData>{
  'Building Insurance': Icons.verified_user_outlined,
  'Building Maintenance': Icons.apartment_outlined,
  'Central Air Conditioning': Icons.ac_unit_outlined,
  'Common Elements': Icons.meeting_room_outlined,
  'Heat': Icons.thermostat_outlined,
  'Water': Icons.water_drop_outlined,
  'Grounds Maintenance': Icons.grass_outlined,
  'Exterior Maintenance': Icons.home_repair_service_outlined,
  'Interior Maintenance': Icons.handyman_outlined,
  'Hydro': Icons.bolt_outlined,
  'Parking': Icons.local_parking_outlined,
  'Snow Removal': Icons.severe_cold_outlined,
  'Water Heater': Icons.hot_tub_outlined,
  'High Speed Internet': Icons.wifi_outlined,
  'Private Garbage Removal': Icons.delete_outline,
  'Recreation Facility': Icons.fitness_center_outlined,
  'Cable TV': Icons.tv_outlined,
  'Caretaker': Icons.support_agent_outlined,
  'In-Suite Janitorial': Icons.cleaning_services_outlined,
  'Other': Icons.more_horiz,
  'Telephone': Icons.phone_outlined,
};

// Domain-only presentation: do not map AssociationFeeIncludes to RentIncludes.
// RentIncludes is declared separately in contract 1.2.
class RentIncludesSection extends StatelessWidget {
  const RentIncludesSection({super.key, required this.included});
  final List<String> included;
  @override
  Widget build(BuildContext context) {
    final selected = included
        .map((s) => s.trim())
        .where(
          (s) =>
              !{'', 'none', 'null', 'not provided'}.contains(s.toLowerCase()),
        )
        .toSet();
    if (selected.isEmpty) return const SizedBox.shrink();
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 24),
      child: GlassPanel(
        radius: 14,
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const LText(
              '出租包含',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 18),
            LayoutBuilder(
              builder: (context, box) {
                final columns =
                    selected.length > 1 &&
                        box.maxWidth >= 340 &&
                        MediaQuery.textScalerOf(context).scale(1) < 1.4
                    ? 2
                    : 1;
                final width = (box.maxWidth - (columns - 1) * 12) / columns;
                return Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    for (final label in selected)
                      Container(
                        width: width,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: colors.primary.withValues(alpha: .07),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              rentalUtilities[label] ??
                                  Icons.check_circle_outline,
                              size: 27,
                              color: colors.primary,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                tr(context, label),
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w500,
                                  height: 1.4,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
