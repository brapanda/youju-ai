import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

/// The wire transcript stays readable by older clients and in saved history.
/// Only enhance complete tables and links to known public reference sources.
class AreaReport extends StatelessWidget {
  const AreaReport(this.content, {super.key});
  final String content;

  static const hosts = {
    'www.toronto.ca',
    'www.tdsb.on.ca',
    'www.tcdsb.org',
    'schoollocator.yrdsb.ca',
    'www.ontario.ca',
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final blocks = <Widget>[];
    for (final paragraph in content.split('\n\n')) {
      final lines = paragraph.split('\n');
      if (lines.length >= 3 &&
          lines.every((s) => s.startsWith('|') && s.endsWith('|'))) {
        final rows = lines
            .map(
              (s) => s
                  .substring(1, s.length - 1)
                  .split('|')
                  .map((cell) => cell.trim())
                  .toList(),
            )
            .toList();
        final header = rows.first;
        if (header.length >= 2 &&
            rows.every((r) => r.length == header.length) &&
            rows[1].every((s) => s == '---')) {
          final data = rows.skip(2).toList();
          blocks.add(
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                columnSpacing: 18,
                horizontalMargin: 8,
                headingRowHeight: 40,
                columns: [
                  for (final col in header) DataColumn(label: Text(col)),
                ],
                rows: [
                  for (final row in data)
                    DataRow(
                      cells: [for (final cell in row) DataCell(Text(cell))],
                    ),
                ],
              ),
            ),
          );
          if (header.last == '成交中位价 CAD' || header.last == 'Median close CAD') {
            final values = [
              for (final row in data)
                double.tryParse(row.last.replaceAll(',', '')),
            ];
            final max = values.whereType<double>().fold<double>(
              0,
              (a, b) => a > b ? a : b,
            );
            if (max > 0 && max.isFinite) {
              blocks.add(Text(header.last, style: theme.textTheme.labelLarge));
              for (var i = 0; i < data.length; i++) {
                final value = values[i];
                blocks.add(
                  Row(
                    children: [
                      Text(data[i].first, style: theme.textTheme.labelMedium),
                      const SizedBox(width: 10),
                      Expanded(
                        child: value == null
                            ? const Text('—')
                            : LinearProgressIndicator(
                                value: (value / max).clamp(0.0, 1.0),
                                semanticsLabel:
                                    '${data[i].first}: ${data[i].last} CAD',
                              ),
                      ),
                    ],
                  ),
                );
              }
            }
          }
          continue;
        }
      }
      for (final line in lines) {
        final start = line.indexOf('https://');
        final uri = start < 0 ? null : Uri.tryParse(line.substring(start));
        if (uri != null &&
            uri.scheme == 'https' &&
            hosts.contains(uri.host) &&
            uri.userInfo.isEmpty) {
          blocks.add(
            TextButton.icon(
              icon: const Icon(Icons.open_in_new, size: 16),
              label: Text(
                start == 0
                    ? uri.host
                    : line.substring(0, start).replaceAll(' · ', ''),
              ),
              onPressed: () =>
                  launchUrl(uri, mode: LaunchMode.externalApplication),
            ),
          );
        } else {
          blocks.add(
            Text(line, style: theme.textTheme.bodyLarge?.copyWith(height: 1.5)),
          );
        }
      }
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final block in blocks)
          Padding(padding: const EdgeInsets.only(bottom: 6), child: block),
      ],
    );
  }
}
