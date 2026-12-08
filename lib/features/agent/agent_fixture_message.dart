import 'package:flutter/material.dart';

import '../../data/app_state.dart';
import '../generative_ui/protocol.dart';
import '../generative_ui/renderer.dart';

class AgentFixtureMessage extends StatelessWidget {
  const AgentFixtureMessage({
    super.key,
    required this.snapshot,
    required this.protocol,
    required this.state,
    required this.onSubmit,
  });
  final Map<String, dynamic> snapshot;
  final UiProtocol protocol;
  final AppState state;
  final Future<void> Function(Map<String, dynamic>) onSubmit;
  static final registry = ComponentRegistry.standard();
  @override
  Widget build(BuildContext context) {
    final network = state.mortgageHttpEnabled;
    final components = protocol.components(
      snapshot['uiMessage'] as Map<String, dynamic>,
    );
    final metrics = components.where((c) => c['type'] == 'metric_card');
    final value = metrics.isEmpty ? null : metrics.first['props']['value'];
    final host = UiHost(
      state: state,
      properties: const {},
      onOpen: (_) {},
      onMap: (_) {},
      onAsk: (_) {},
      onCalculatorSubmit: network && snapshot['status'] == 'running'
          ? null
          : onSubmit,
      calculatorMetric: true,
      networkCalculator: network,
      confirmedCalculatorResult: value is num
          ? '${value.toStringAsFixed(2)} CAD'
          : null,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(snapshot['message']['content'] as String),
        if (network) Text('Status: ${snapshot['status']}'),
        if (network && snapshot['error'] != null)
          const Text('Server run did not complete successfully.'),
        for (final component in protocol.components(
          snapshot['uiMessage'] as Map<String, dynamic>,
        ))
          ComponentRenderer(
            key: ValueKey(component['id']),
            component: component,
            protocol: protocol,
            registry: registry,
            host: host,
          ),
      ],
    );
  }
}
