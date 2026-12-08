import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import '../../core/app_language.dart';
import '../../core/catalog.dart';
import 'detail_data.dart';

/// Share public fields only; no fabricated public URL or restricted details.
String propertyShareText(Property property) {
  if (property.locked) return 'Youju AI';
  final data = DetailData(property);
  return [
    'Youju AI',
    data.closePrice == null
        ? property.formattedPrice
        : '${data.closedLabel} ${data.closePrice}',
    data.fullAddress ?? property.address,
    if (data.listingId != null) 'Listing ID: ${data.listingId}',
  ].join('\n');
}

Future<void> showPropertyShareSheet(BuildContext context, Property property) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    constraints: const BoxConstraints(maxWidth: 640),
    builder: (_) => _PropertyShareSheet(property: property),
  );
}

class _PropertyShareSheet extends StatefulWidget {
  const _PropertyShareSheet({required this.property});
  final Property property;
  @override
  State<_PropertyShareSheet> createState() => _PropertyShareSheetState();
}

class _PropertyShareSheetState extends State<_PropertyShareSheet> {
  bool busy = false;

  Future<void> share(BuildContext anchor) async {
    final box = anchor.findRenderObject() as RenderBox?;
    final origin = box == null
        ? null
        : box.localToGlobal(Offset.zero) & box.size;
    setState(() => busy = true);
    try {
      await SharePlus.instance.share(
        ShareParams(
          text: propertyShareText(widget.property),
          title: tr(context, '分享房源'),
          subject: tr(context, '房源信息'),
          sharePositionOrigin: origin,
        ),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(tr(context, '当前无法打开系统分享，可复制房源摘要'))),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              tr(context, '分享房源'),
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: colors.surfaceContainerLow,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                propertyShareText(widget.property),
                style: const TextStyle(height: 1.6),
              ),
            ),
            const SizedBox(height: 12),
            Builder(
              builder: (anchor) => ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.ios_share_outlined),
                title: Text(tr(context, '微信、短信及其他应用')),
                subtitle: Text(tr(context, '可用应用由系统提供')),
                trailing: busy
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.chevron_right),
                onTap: busy ? null : () => share(anchor),
              ),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.copy_outlined),
              title: Text(tr(context, '复制房源摘要')),
              onTap: () async {
                await Clipboard.setData(
                  ClipboardData(text: propertyShareText(widget.property)),
                );
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(tr(context, '房源摘要已复制'))),
                  );
                }
              },
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              enabled: false,
              leading: const Icon(Icons.widgets_outlined),
              title: Text(tr(context, '微信小程序')),
              subtitle: Text(tr(context, '小程序分享暂未开通')),
            ),
          ],
        ),
      ),
    );
  }
}
