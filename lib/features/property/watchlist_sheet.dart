import 'package:flutter/material.dart';
import '../../core/app_language.dart';
import '../../core/catalog.dart';
import '../../data/app_state.dart';

Future<void> showWatchlistSheet(
  BuildContext context,
  Property property,
  AppState state,
) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  constraints: const BoxConstraints(maxWidth: 560),
  builder: (_) => _WatchlistSheet(property: property, state: state),
);

class _WatchlistSheet extends StatefulWidget {
  const _WatchlistSheet({required this.property, required this.state});
  final Property property;
  final AppState state;
  @override
  State<_WatchlistSheet> createState() => _WatchlistSheetState();
}

class _WatchlistSheetState extends State<_WatchlistSheet> {
  late final folders = widget.state.watchlists
      .map((folder) => folder.copy())
      .toList();
  Future<void> create() async {
    var nameInput = '';
    final value = await showDialog<String>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const LText('新建收藏夹'),
        content: TextField(
          key: const Key('watchlist-name'),
          onChanged: (value) => nameInput = value,
          autofocus: true,
          maxLength: 60,
          decoration: InputDecoration(labelText: tr(context, '文件夹名称')),
          onSubmitted: (value) {
            if (value.trim().isNotEmpty) Navigator.pop(dialog, value);
          },
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: const LText('取消'),
          ),
          FilledButton(
            onPressed: () {
              if (nameInput.trim().isNotEmpty) {
                Navigator.pop(dialog, nameInput);
              }
            },
            child: const LText('创建'),
          ),
        ],
      ),
    );
    if (value == null || !mounted) return;
    final name = uniqueWatchlistName(
      value,
      folders.map(
        (folder) =>
            folder.id == 'default' ? tr(context, folder.name) : folder.name,
      ),
    );
    setState(
      () => folders.add(
        Watchlist('local-${DateTime.now().microsecondsSinceEpoch}', name, {
          widget.property.id,
        }),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        20 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const LText(
            '保存到收藏夹',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 12),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final folder in folders)
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    secondary: const Icon(Icons.folder_outlined),
                    title: Text(
                      folder.id == 'default'
                          ? tr(context, folder.name)
                          : folder.name,
                    ),
                    value: folder.ids.contains(widget.property.id),
                    onChanged: (selected) => setState(() {
                      selected == true
                          ? folder.ids.add(widget.property.id)
                          : folder.ids.remove(widget.property.id);
                    }),
                  ),
              ],
            ),
          ),
          TextButton.icon(
            key: const Key('watchlist-create'),
            onPressed: create,
            icon: const Icon(Icons.create_new_folder_outlined),
            label: const LText('新建收藏夹'),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => Navigator.pop(context),
                  child: const LText('取消'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(
                  key: const Key('watchlist-save'),
                  onPressed: () {
                    widget.state.saveWatchlists(folders);
                    Navigator.pop(context);
                  },
                  child: const LText('保存'),
                ),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}
