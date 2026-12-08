import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

String formatUiValue(num value, String? format) => switch (format) {
  'money' =>
    '\$${value.toStringAsFixed(0).replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+(?!\d))'), (m) => '${m[1]},')}',
  'percent' => '${value.toStringAsFixed(1)}%',
  'area' => '${value.toStringAsFixed(1)} m²',
  'date' => DateTime.fromMillisecondsSinceEpoch(
    value.toInt(),
    isUtc: true,
  ).toIso8601String().substring(0, 10),
  _ => value.toStringAsFixed(value == value.roundToDouble() ? 0 : 2),
};

class UiChart extends StatelessWidget {
  const UiChart({super.key, required this.type, required this.props});
  final String type;
  final Map<String, dynamic> props;
  @override
  Widget build(BuildContext context) {
    final series = (props['series'] as List).cast<Map>();
    if (series.isEmpty || series.every((s) => (s['points'] as List).isEmpty)) {
      return const Text('No chart data');
    }
    Color color(int i) => series[i]['color'] is String
        ? Color(
            int.parse(
              'FF${(series[i]['color'] as String).substring(1)}',
              radix: 16,
            ),
          )
        : Colors.primaries[(i * 3 + 3) % Colors.primaries.length];
    final format = props['format'] as String?;
    Widget chart() {
      if (type == 'pie_chart') {
        final values = [
          for (final s in series)
            (s['points'] as List).fold<double>(
              0,
              (a, p) =>
                  a + (p['y'] as num).toDouble().clamp(0, double.infinity),
            ),
        ];
        if (values.every((v) => v == 0)) {
          return const Center(child: Text('No positive values'));
        }
        return PieChart(
          PieChartData(
            sections: [
              for (var i = 0; i < series.length; i++)
                PieChartSectionData(
                  value: values[i],
                  color: color(i),
                  radius: 75,
                  title: formatUiValue(values[i], format),
                  titleStyle: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                  ),
                ),
            ],
            pieTouchData: PieTouchData(
              touchCallback: (event, response) {
                if (event is FlTapUpEvent && response?.touchedSection != null) {
                  final i = response!.touchedSection!.touchedSectionIndex;
                  if (i >= 0 && i < series.length) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          '${series[i]['name']}: ${formatUiValue(values[i], format)}',
                        ),
                      ),
                    );
                  }
                }
              },
            ),
          ),
        );
      }
      if (type == 'bar_chart') {
        final xs = <num>{
          for (final s in series)
            for (final p in s['points']) p['x'] as num,
        }.toList()..sort();
        return BarChart(
          BarChartData(
            barGroups: [
              for (var x = 0; x < xs.length; x++)
                BarChartGroupData(
                  x: x,
                  barRods: [
                    for (var i = 0; i < series.length; i++)
                      for (final p in series[i]['points'])
                        if (p['x'] == xs[x])
                          BarChartRodData(
                            toY: (p['y'] as num).toDouble(),
                            color: color(i),
                            width: 10,
                          ),
                  ],
                ),
            ],
            titlesData: const FlTitlesData(
              topTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
              rightTitles: AxisTitles(
                sideTitles: SideTitles(showTitles: false),
              ),
            ),
            barTouchData: BarTouchData(
              enabled: true,
              touchTooltipData: BarTouchTooltipData(
                getTooltipItem: (g, gi, r, ri) => BarTooltipItem(
                  '${xs[gi]} · ${formatUiValue(r.toY, format)}',
                  const TextStyle(color: Colors.white),
                ),
              ),
            ),
          ),
        );
      }
      if (type == 'scatter_chart') {
        return ScatterChart(
          ScatterChartData(
            scatterSpots: [
              for (var i = 0; i < series.length; i++)
                for (final p in series[i]['points'])
                  ScatterSpot(
                    (p['x'] as num).toDouble(),
                    (p['y'] as num).toDouble(),
                    dotPainter: FlDotCirclePainter(radius: 5, color: color(i)),
                  ),
            ],
            titlesData: const FlTitlesData(
              topTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
              rightTitles: AxisTitles(
                sideTitles: SideTitles(showTitles: false),
              ),
            ),
            scatterTouchData: ScatterTouchData(
              enabled: true,
              touchTooltipData: ScatterTouchTooltipData(
                getTooltipItems: (spot) => ScatterTooltipItem(
                  '${spot.x} · ${formatUiValue(spot.y, format)}',
                  textStyle: const TextStyle(color: Colors.white),
                ),
              ),
            ),
          ),
        );
      }
      if (type == 'heatmap') {
        return SingleChildScrollView(
          child: Wrap(
            spacing: 5,
            runSpacing: 5,
            children: [
              for (var i = 0; i < series.length; i++)
                for (final p in series[i]['points'])
                  Tooltip(
                    message:
                        '${series[i]['name']} · ${p['x']}: ${formatUiValue(p['y'] as num, format)}',
                    child: InkWell(
                      onTap: () => ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            '${series[i]['name']} · ${p['x']}: ${formatUiValue(p['y'] as num, format)}',
                          ),
                        ),
                      ),
                      child: Container(
                        width: 65,
                        height: 50,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: color(i).withValues(
                            alpha: ((p['y'] as num).abs() / 100)
                                .clamp(.15, 1)
                                .toDouble(),
                          ),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(formatUiValue(p['y'] as num, format)),
                      ),
                    ),
                  ),
            ],
          ),
        );
      }
      return LineChart(
        LineChartData(
          lineBarsData: [
            for (var i = 0; i < series.length; i++)
              LineChartBarData(
                spots: [
                  for (final p in series[i]['points'])
                    FlSpot(
                      (p['x'] as num).toDouble(),
                      (p['y'] as num).toDouble(),
                    ),
                ]..sort((a, b) => a.x.compareTo(b.x)),
                color: color(i),
                barWidth: 2,
                isCurved: false,
                belowBarData: BarAreaData(
                  show: type == 'area_chart',
                  color: color(i).withValues(alpha: .15),
                ),
              ),
          ],
          titlesData: const FlTitlesData(
            topTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
            rightTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
          ),
          lineTouchData: LineTouchData(
            enabled: true,
            touchTooltipData: LineTouchTooltipData(
              getTooltipItems: (spots) => [
                for (final s in spots)
                  LineTooltipItem(
                    '${series[s.barIndex]['name']}\n${formatUiValue(s.y, format)}',
                    TextStyle(color: color(s.barIndex)),
                  ),
              ],
            ),
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                props['title'] as String,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            IconButton(
              tooltip: 'Fullscreen',
              icon: const Icon(Icons.open_in_full, size: 18),
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => Scaffold(
                    appBar: AppBar(title: Text(props['title'] as String)),
                    body: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Center(
                        child: SizedBox(height: 400, child: chart()),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        SizedBox(
          height: 240,
          child: Padding(
            padding: const EdgeInsets.only(top: 16, right: 16),
            child: chart(),
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 14,
          runSpacing: 8,
          children: [
            for (var i = 0; i < series.length; i++)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.circle, size: 9, color: color(i)),
                  const SizedBox(width: 5),
                  Text(
                    series[i]['name'] as String,
                    style: const TextStyle(fontSize: 12),
                  ),
                ],
              ),
          ],
        ),
      ],
    );
  }
}
