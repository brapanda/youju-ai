import 'package:flutter/material.dart';

import '../../core/catalog.dart';
import '../../data/app_state.dart';
import '../../data/guest_agent.dart';
import '../../widgets/property_cards/property_cards.dart';

/// Server text and preview share the same cards as the rest of the application.
class GuestAgentBubble extends StatelessWidget {
  const GuestAgentBubble({
    super.key,
    required this.message,
    required this.reply,
    required this.state,
    required this.onOpen,
    required this.onMap,
  });
  final GuestAgentMessage message;
  final GuestAgentReply<Property>? reply;
  final AppState state;
  final void Function(Property, List<Property>) onOpen;
  final ValueChanged<Map<String, dynamic>> onMap;

  @override
  Widget build(BuildContext context) {
    final preview = reply?.preview ?? const <Property>[];
    final selection = reply?.selection;
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: message.role == 'user'
            ? CrossAxisAlignment.end
            : CrossAxisAlignment.start,
        children: [
          Semantics(label: message.role, child: Text(message.content)),
          if (message.role == 'assistant' && reply != null) ...[
            if (preview.isEmpty) const Text('No preview listings'),
            if (preview.isNotEmpty)
              PropertyTable(
                properties: preview,
                state: state,
                onOpen: (p) => onOpen(p, preview),
              ),
            if (selection != null)
              Wrap(
                spacing: 10,
                children: [
                  OutlinedButton(
                    onPressed: () => onMap(selection),
                    child: const Text('View all'),
                  ),
                  TextButton(
                    onPressed: () => onMap(selection),
                    child: const Text('View map'),
                  ),
                ],
              ),
          ],
        ],
      ),
    );
  }
}
