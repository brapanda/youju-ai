import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';

import '../../core/catalog.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';
import '../../widgets/property_cards/property_cards.dart';

import '../map/property_map.dart';
import 'charts.dart';
import 'calculator_math.dart';
import 'protocol.dart';

typedef UiComponentBuilder = Widget Function(
  BuildContext,
  Map<String, dynamic>,
  UiHost,
);

class UiHost {
  const UiHost({
    required this.state,
    required this.properties,
    required this.onOpen,
    required this.onMap,
    required this.onAsk,
    this.config = const AppConfig(),
    this.onCalculatorSubmit,
    this.calculatorMetric = false,
    this.confirmedCalculatorResult,
    this.networkCalculator = false,
  });
  final AppState state;
  final Map<String, Property> properties;
  final ValueChanged<Property> onOpen;
  final ValueChanged<List<Property>> onMap;
  final ValueChanged<String> onAsk;
  final AppConfig config;
  final Future<void> Function(Map<String, dynamic>)? onCalculatorSubmit;
  final bool calculatorMetric;
  final String? confirmedCalculatorResult;
  final bool networkCalculator;
  List<Property> resolve(Map<String, dynamic> props) => [
    for (final id in props['ids'] as List)
      if (properties[id] != null) properties[id]!,
  ];
  void action(Map a) {
    switch (a['action']) {
      case 'ask':
        onAsk(a['value'] as String);
      case 'detail':
        if (properties[a['value']] case final Property p) onOpen(p);
      case 'map':
        if (properties[a['value']] case final Property p) onMap([p]);
    }
  }
}

/// Registration is explicit in application code. Remote payloads cannot register code.
class ComponentRegistry {
  final Map<String, UiComponentBuilder> _builders = {};
  void register(String type, UiComponentBuilder builder) {
    if (_builders.containsKey(type)) throw StateError('Duplicate component');
    _builders[type] = builder;
  }

  UiComponentBuilder? operator [](String type) => _builders[type];
  Set<String> get types => _builders.keys.toSet();
  static ComponentRegistry standard() {
    final r = ComponentRegistry();
    r.register(
      'markdown',
      (c, p, h) => MarkdownBody(
        data: p['text'] as String,
        selectable: true,
        sizedImageBuilder: (_) => const Text('[Remote image omitted]'),
        onTapLink: (_, _, _) {},
      ),
    );
    for (final t in [
      'line_chart',
      'bar_chart',
      'pie_chart',
      'scatter_chart',
      'area_chart',
      'heatmap',
    ]) {
      r.register(t, (c, p, h) => UiChart(type: t, props: p));
    }
    r.register(
      'metric_card',
      (c, p, h) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(p['label'] as String),
          Text(
            h.calculatorMetric
                ? 'CAD \$${(p['value'] as num).toStringAsFixed(2)}'
                : formatUiValue(p['value'] as num, p['format'] as String?),
            style: Theme.of(c).textTheme.headlineMedium,
          ),
        ],
      ),
    );
    r.register('data_table', (c, p, h) => UiDataTable(props: p));
    for (final t in ['property_card', 'property_list']) {
      r.register(t, (c, p, h) {
        final list = h.resolve(p);
        return list.isEmpty
            ? const Text('Property unavailable')
            : Column(
                children: [
                  for (final item in list)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Column(
                        children: [
                          PropertyTableRow(
                            property: item,
                            state: h.state,
                            onOpen: () => h.onOpen(item),
                          ),
                          Align(
                            alignment: Alignment.centerRight,
                            child: TextButton.icon(
                              onPressed: () => h.onMap([item]),
                              icon: const Icon(Icons.map_outlined),
                              label: const Text('Map'),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              );
      });
    }
    r.register('property_comparison', (c, p, h) {
      final list = h.resolve(p);
      return list.isEmpty
          ? const Text('No properties')
          : UiDataTable(
              props: {
                'columns': ['Property', 'Price', 'Bedrooms', 'Bathrooms'],
                'rows': [
                  for (final item in list)
                    [
                      item.locked ? 'Locked' : item.address,
                      item.locked ? '—' : item.formattedPrice,
                      item.locked ? '—' : item.beds,
                      item.locked ? '—' : item.baths,
                    ],
                ],
              },
            );
    });
    r.register('map', (c, p, h) {
      final list = h.resolve(p);
      return Column(
        children: [
          SizedBox(
            height: 260,
            child: PropertyMap(
              properties: list,
              query: Query(ids: list.map((p) => p.id).toSet()),
              config: h.config,
              state: h.state,
              schools: false,
              onOpen: h.onOpen,
              onSchoolProperties: (_) {},
            ),
          ),
          TextButton.icon(
            onPressed: list.isEmpty ? null : () => h.onMap(list),
            icon: const Icon(Icons.map),
            label: const Text('View full map'),
          ),
        ],
      );
    });
    r.register(
      'image_gallery',
      (c, p, h) => UiImageGallery(urls: (p['urls'] as List).cast<String>()),
    );
    for (final t in ['mortgage_calculator', 'rental_yield_calculator']) {
      r.register(
        t,
        (c, p, h) => UiCalculator(
          key: _calculatorKey(c, t),
          type: t,
          props: p,
          onSubmit: h.onCalculatorSubmit,
          confirmedResult: h.confirmedCalculatorResult,
          network: h.networkCalculator,
        ),
      );
    }
    r.register(
      'suggested_questions',
      (c, p, h) => Column(
        children: [
          for (final q in p['questions'] as List)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.auto_awesome_outlined),
              title: Text(q as String),
              trailing: const Icon(Icons.north_east, size: 18),
              onTap: () => h.onAsk(q),
            ),
        ],
      ),
    );
    r.register(
      'action_buttons',
      (c, p, h) => Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final a in p['actions'] as List)
            OutlinedButton(
              onPressed: () => h.action(a as Map),
              child: Text(a['label'] as String),
            ),
        ],
      ),
    );
    return r;
  }
}

class ComponentRenderer extends StatelessWidget {
  const ComponentRenderer({
    super.key,
    required this.component,
    required this.protocol,
    required this.registry,
    required this.host,
  });
  final Map<String, dynamic> component;
  final UiProtocol protocol;
  final ComponentRegistry registry;
  final UiHost host;
  @override
  Widget build(BuildContext context) {
    final type = component['type'];
    final builder = type is String ? registry[type] : null;
    Widget child;
    if (builder == null) {
      child = const Text('This component is not supported yet.');
    } else if (!protocol.validComponent(component)) {
      child = const Text('Component data is invalid.');
    } else {
      child = switch (component['state']) {
        'loading' => const Row(
          children: [
            SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            SizedBox(width: 12),
            Text('Loading…'),
          ],
        ),
        'empty' => const Text('No data available.'),
        'error' => Text(
          component['message'] as String? ?? 'Unable to load component.',
        ),
        _ => builder(
          context,
          Map<String, dynamic>.from(component['props'] as Map),
          host,
        ),
      };
    }
    return Container(
      key: ValueKey(component['id']),
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: Theme.of(context).colorScheme.outlineVariant
              .withValues(alpha: .5),
        ),
      ),
      child: Material(type: MaterialType.transparency, child: child),
    );
  }
}

class UiDataTable extends StatefulWidget {
  const UiDataTable({super.key, required this.props});
  final Map<String, dynamic> props;
  @override
  State<UiDataTable> createState() => _UiDataTableState();
}

class _UiDataTableState extends State<UiDataTable> {
  int? sort;
  bool ascending = true;
  @override
  Widget build(BuildContext context) {
    final columns = (widget.props['columns'] as List).cast<String>();
    final rows = [
      for (final row in widget.props['rows'] as List)
        List<dynamic>.from(row as List),
    ];
    if (columns.isEmpty || rows.isEmpty) return const Text('No table data');
    if (sort != null) {
      rows.sort((a, b) {
        final x = sort! < a.length ? a[sort!] : null,
            y = sort! < b.length ? b[sort!] : null;
        final v = x is num && y is num ? x.compareTo(y) : '$x'.compareTo('$y');
        return ascending ? v : -v;
      });
    }
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: DataTable(
        sortColumnIndex: sort,
        sortAscending: ascending,
        columns: [
          for (var i = 0; i < columns.length; i++)
            DataColumn(
              label: Text(columns[i]),
              onSort: (i, asc) => setState(() {
                sort = i;
                ascending = asc;
              }),
            ),
        ],
        rows: [
          for (final row in rows)
            DataRow(
              cells: [
                for (var i = 0; i < columns.length; i++)
                  DataCell(Text(i < row.length ? '${row[i] ?? '—'}' : '—')),
              ],
            ),
        ],
      ),
    );
  }
}

class UiImageGallery extends StatelessWidget {
  const UiImageGallery({super.key, required this.urls});
  final List<String> urls;
  @override
  Widget build(BuildContext context) => urls.isEmpty
      ? const Text('No images')
      : SizedBox(
          height: 180,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: urls.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (c, i) => GestureDetector(
              onTap: () => Navigator.push(
                c,
                MaterialPageRoute<void>(
                  builder: (_) => Scaffold(
                    appBar: AppBar(),
                    body: PageView.builder(
                      controller: PageController(initialPage: i),
                      itemCount: urls.length,
                      itemBuilder: (_, j) => InteractiveViewer(
                        child: Center(
                          child: AspectRatio(
                            aspectRatio: 1.4,
                            child: PropertyPhoto(
                              path: urls[j],
                              fit: BoxFit.contain,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              child: SizedBox(width: 240, child: PropertyPhoto(path: urls[i])),
            ),
          ),
        );
}

double mortgagePayment(double principal, double rate, int years) {
  final n = years * 12, r = rate / 1200;
  return r == 0 ? principal / n : principal * r / (1 - math.pow(1 + r, -n));
}

class UiCalculator extends StatefulWidget {
  const UiCalculator({
    super.key,
    required this.type,
    required this.props,
    this.onSubmit,
    this.confirmedResult,
    this.network = false,
  });
  final String type;
  final Map<String, dynamic> props;
  final Future<void> Function(Map<String, dynamic>)? onSubmit;
  final String? confirmedResult;
  final bool network;
  @override
  State<UiCalculator> createState() => _UiCalculatorState();
}

Key _calculatorKey(BuildContext context, String type) {
  final renderer = context.widget is ComponentRenderer
      ? context.widget as ComponentRenderer
      : context.findAncestorWidgetOfExactType<ComponentRenderer>();
  return ValueKey((type, renderer?.component['id']));
}

class _UiCalculatorState extends State<UiCalculator> {
  final _controllers = <String, TextEditingController>{};
  bool _dirty = false, _submitting = false;
  bool _submitSucceeded = false;
  String? _submitError;
  Map<String, dynamic>? _submitted;
  Map<String, dynamic> get _draft => {
    for (final e in _controllers.entries) e.key: num.tryParse(e.value.text),
  };
  Future<void> _submit() async {
    final submitted = _draft;
    _submitted = submitted;
    _submitSucceeded = false;
    setState(() {
      _submitting = true;
      _submitError = null;
    });
    try {
      await widget.onSubmit!(submitted);
      if (!mounted) return;
      _submitSucceeded = true;
      if (submitted.entries.every((e) => _draft[e.key] == e.value) &&
          submitted.entries.every((e) => widget.props[e.key] == e.value)) {
        _dirty = false;
        _submitted = null;
        _syncControllers();
      }
    } catch (_) {
      if (mounted) {
        _submitError =
            'Confirmation failed. Review the latest result and submit again.';
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  void initState() {
    super.initState();
    _syncControllers();
  }

  void _syncControllers() {
    for (final name in _controllers.keys.toList()) {
      if (!widget.props.containsKey(name)) {
        _controllers.remove(name)!.dispose();
      }
    }
    for (final entry in widget.props.entries) {
      final text = entry.value.toString();
      final controller = _controllers.putIfAbsent(
        entry.key,
        () => TextEditingController(text: text),
      );
      if (controller.text != text) controller.text = text;
    }
  }

  @override
  void didUpdateWidget(covariant UiCalculator oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.type != widget.type) _dirty = false;
    if (_submitSucceeded &&
        _submitted != null &&
        _submitted!.entries.every((e) => widget.props[e.key] == e.value) &&
        _submitted!.entries.every((e) => _draft[e.key] == e.value)) {
      _dirty = false;
      _submitted = null;
    }
    if (!_dirty) _syncControllers();
  }

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Widget _field(MapEntry<String, TextEditingController> entry) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextFormField(
      controller: entry.value,
      decoration: InputDecoration(
        labelText: entry.key,
        border: const OutlineInputBorder(),
      ),
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      onChanged: (_) => setState(() => _dirty = true),
    ),
  );

  Widget _recalculateButton() => FilledButton(
    key: const Key('agent-fixture-recalculate'),
    onPressed: widget.onSubmit == null ||
            _submitting ||
            calculatorResult(widget.type, _draft) == null
        ? null
        : _submit,
    child: Text(_submitting ? 'Confirming...' : 'Recalculate and confirm'),
  );

  Widget _resetButton() => TextButton(
    onPressed: _submitting
        ? null
        : () => setState(() {
            _dirty = false;
            _submitted = null;
            _submitError = null;
            _syncControllers();
          }),
    child: const Text('Use confirmed parameters'),
  );

  @override
  Widget build(BuildContext context) {
    final mortgage = widget.type == 'mortgage_calculator';
    final result = widget.network
        ? widget.confirmedResult
        : calculatorResult(widget.type, widget.props);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.network)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  mortgage ? 'Mortgage estimate' : 'Gross rental yield',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              const SizedBox(width: 12),
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    const Text('Latest confirmed result'),
                    Text(
                      result ?? 'Awaiting server confirmation',
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                  ],
                ),
              ),
            ],
          )
        else
          Text(
            mortgage ? 'Mortgage estimate' : 'Gross rental yield',
            style: Theme.of(context).textTheme.titleMedium,
          ),
        const SizedBox(height: 10),
        if (widget.network)
          LayoutBuilder(
            builder: (context, constraints) => constraints.maxWidth >= 600
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final entry in _controllers.entries)
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.only(right: 12),
                            child: _field(entry),
                          ),
                        ),
                    ],
                  )
                : Column(children: _controllers.entries.map(_field).toList()),
          )
        else
          for (final entry in _controllers.entries) _field(entry),
        if (_dirty) const Text('Draft (unsubmitted)'),
        if (_dirty && (widget.network || widget.onSubmit != null))
          Text(
            'Preview: ${calculatorResult(widget.type, _draft) ?? 'Enter valid values'} \u00b7 \u53c2\u6570\u5c1a\u672a\u63d0\u4ea4',
          ),
        if (widget.network || widget.onSubmit != null)
          if (widget.network)
            Wrap(
              spacing: 12,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                _recalculateButton(),
                if (_dirty) _resetButton(),
              ],
            )
          else
            _recalculateButton(),
        if (_submitError != null) Text(_submitError!),
        if (_dirty && !widget.network && widget.onSubmit != null)
          _resetButton(),
        if (!widget.network) ...[
          const Text('Latest confirmed result'),
          Text(
            result ?? 'Enter valid values',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
        ],
        const Text(
          'Illustrative estimate. Taxes, fees and financing costs are excluded.',
          style: TextStyle(fontSize: 11),
        ),
      ],
    );
  }
}
