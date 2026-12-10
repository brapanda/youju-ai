import 'package:flutter/material.dart';
import 'dart:async';

import '../../core/catalog.dart';
import '../../core/app_language.dart';
import '../../data/app_state.dart';
import '../../data/guest_agent.dart';
import '../../widgets/property_cards/property_cards.dart';
import 'area_report.dart';

/// Server text and preview share the same cards as the rest of the application.
class GuestAgentBubble extends StatelessWidget {
  const GuestAgentBubble({
    super.key,
    required this.message,
    required this.reply,
    required this.restore,
    required this.retryRestore,
    required this.state,
    required this.onOpen,
    required this.onViewAll,
    required this.onMap,
  });
  final GuestAgentMessage message;
  final GuestAgentReply<Property>? reply;
  final Future<List<Property>> Function() restore;
  final VoidCallback retryRestore;
  final AppState state;
  final void Function(Property, List<Property>) onOpen;
  final ValueChanged<Map<String, dynamic>> onViewAll;
  final ValueChanged<Map<String, dynamic>> onMap;

  @override
  Widget build(BuildContext context) {
    final selection = reply?.selection ?? message.savedSelection;
    final user = message.role == 'user';
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final timestamp = DateTime.tryParse(message.createdAt ?? '')?.toLocal();
    return Align(
      alignment: user ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: EdgeInsets.only(bottom: 18, left: user ? 32 : 0),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: user ? colors.secondaryContainer : colors.surfaceContainerLow,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Icon(
                  user ? Icons.person_outline : Icons.auto_awesome_outlined,
                  size: 16,
                  color: user ? colors.onSecondaryContainer : colors.primary,
                ),
                LText(
                  user ? '你' : 'Youju Agent',
                  style: theme.textTheme.labelLarge,
                ),
                if (timestamp != null)
                  Text(
                    MaterialLocalizations.of(context).formatTimeOfDay(
                      TimeOfDay.fromDateTime(timestamp),
                      alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(
                        context,
                      ),
                    ),
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Semantics(
              label: message.role,
              child:
                  !user &&
                      (message.content.contains('| ---') ||
                          message.content.contains('https://'))
                  ? AreaReport(message.content)
                  : Text(
                      message.content,
                      style: theme.textTheme.bodyLarge?.copyWith(
                        height: 1.55,
                        color: user
                            ? colors.onSecondaryContainer
                            : colors.onSurface,
                      ),
                    ),
            ),
            if (!user) ...[
              if (reply?.hasPreview == true)
                _cards(context, reply!.preview)
              else if (reply == null &&
                  (selection != null || message.previewIds != null))
                FutureBuilder<List<Property>>(
                  future: restore(),
                  builder: (context, snapshot) {
                    if (snapshot.connectionState != ConnectionState.done) {
                      return const LText('正在恢复房源卡片…');
                    }
                    if (snapshot.hasError) {
                      return TextButton.icon(
                        icon: const Icon(Icons.refresh),
                        label: const LText('重新加载房源卡片'),
                        onPressed: retryRestore,
                      );
                    }
                    return _cards(context, snapshot.requireData);
                  },
                ),
              if (selection != null)
                Wrap(
                  spacing: 10,
                  children: [
                    OutlinedButton.icon(
                      icon: const Icon(Icons.view_list_outlined, size: 18),
                      onPressed: () => onViewAll(selection),
                      label: const LText('查看全部'),
                    ),
                    TextButton.icon(
                      icon: const Icon(Icons.map_outlined, size: 18),
                      onPressed: () => onMap(selection),
                      label: const LText('查看地图'),
                    ),
                  ],
                ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _cards(BuildContext context, List<Property> preview) {
    final theme = Theme.of(context);
    final names = preview
        .where((p) => !p.locked)
        .map((p) => p.sourceName)
        .whereType<String>()
        .where((s) => s.trim().isNotEmpty)
        .toSet();
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Icon(
                Icons.storage_outlined,
                size: 16,
                color: theme.colorScheme.primary,
              ),
              LText('房源目录', style: theme.textTheme.labelLarge),
              if (names.isNotEmpty)
                Text(names.join(' · '), style: theme.textTheme.labelSmall),
            ],
          ),
          const SizedBox(height: 8),
          if (preview.isEmpty)
            const LText('当前筛选暂无房源预览')
          else
            PropertyTable(
              properties: preview,
              state: state,
              onOpen: (p) => onOpen(p, preview),
            ),
        ],
      ),
    );
  }
}

/// The JSON endpoint returns one complete response. Only show what the client
/// knows while it is in flight; source badges belong to confirmed previews.
class GuestAgentWait extends StatefulWidget {
  const GuestAgentWait({super.key, required this.clock});
  final Stopwatch clock;
  @override
  State<GuestAgentWait> createState() => _GuestAgentWaitState();
}

class _GuestAgentWaitState extends State<GuestAgentWait> {
  late final Timer timer;
  @override
  void initState() {
    super.initState();
    timer = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));
  }

  @override
  void dispose() {
    timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final seconds = widget.clock.elapsed.inSeconds;
    final elapsed =
        '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
    return Semantics(
      container: true,
      excludeSemantics: true,
      label: '${tr(context, '已提交问题，等待回复…')} $elapsed',
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 2, 22, 8),
        child: Row(
          children: [
            const SizedBox.square(
              dimension: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            const SizedBox(width: 10),
            const Expanded(child: LText('已提交问题，等待回复…')),
            const Icon(Icons.schedule_outlined, size: 15),
            const SizedBox(width: 4),
            Text(elapsed, style: Theme.of(context).textTheme.labelMedium),
          ],
        ),
      ),
    );
  }
}
