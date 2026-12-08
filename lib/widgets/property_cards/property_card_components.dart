import 'dart:ui';
import 'package:flutter/material.dart';
import '../../core/app_language.dart';
import '../../core/catalog.dart';
import '../../data/app_state.dart';
import '../../features/property/watchlist_sheet.dart';

class PropertyPhoto extends StatelessWidget {
  const PropertyPhoto({super.key, required this.path, this.fit = BoxFit.cover});
  final BoxFit fit;
  final String path;
  @override
  Widget build(BuildContext context) {
    Widget placeholder() => ColoredBox(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: const Center(child: Icon(Icons.home_outlined, size: 48)),
    );
    if (path.isEmpty) return placeholder();
    if (path.startsWith('assets/')) {
      return Image.asset(
        path,
        fit: fit,
        errorBuilder: (_, _, _) => placeholder(),
      );
    }
    final uri = Uri.tryParse(path);
    if (uri == null || uri.scheme != 'https') return placeholder();
    return Image.network(
      path,
      fit: fit,
      errorBuilder: (_, _, _) => placeholder(),
      loadingBuilder: (_, image, progress) =>
          progress == null ? image : placeholder(),
    );
  }
}

class FavoriteButton extends StatelessWidget {
  const FavoriteButton({
    super.key,
    required this.property,
    required this.state,
  });
  final Property property;
  final AppState state;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: state,
    builder: (_, _) => IconButton.filledTonal(
      tooltip: tr(
        context,
        state.favorites.contains(property.id) ? '取消收藏' : '收藏房源',
      ),
      onPressed: () => showWatchlistSheet(context, property, state),
      iconSize: 19,
      style: IconButton.styleFrom(
        backgroundColor: Theme.of(
          context,
        ).colorScheme.surface.withValues(alpha: .7),
      ),
      icon: Icon(
        state.favorites.contains(property.id)
            ? Icons.favorite
            : Icons.favorite_border,
        color: state.favorites.contains(property.id) ? Colors.red : null,
      ),
    ),
  );
}

/// Generic photo/description geometry only; no confidential listing fields.
class LockedListingSurface extends StatelessWidget {
  const LockedListingSurface({
    super.key,
    required this.property,
    required this.state,
    required this.onOpen,
    this.compact = false,
  });
  final Property property;
  final AppState state;
  final VoidCallback onOpen;
  final bool compact;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    Widget photo() => ColoredBox(
      color: colors.surfaceContainerHighest,
      child: Center(
        child: Icon(
          Icons.home_outlined,
          size: compact ? 32 : 64,
          color: colors.onSurfaceVariant,
        ),
      ),
    );
    Widget lines() => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (final width in [0.55, 0.86, 0.7, 0.92])
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: FractionallySizedBox(
              widthFactor: width,
              child: Container(
                height: 7,
                decoration: BoxDecoration(
                  color: colors.onSurface.withValues(alpha: .28),
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
          ),
      ],
    );
    Widget frosted(Widget background, Widget foreground, String name) =>
        ClipRRect(
          key: ValueKey('locked-$name-${property.id}'),
          borderRadius: BorderRadius.circular(14),
          child: Stack(
            fit: StackFit.expand,
            children: [
              ExcludeSemantics(
                child: ImageFiltered(
                  imageFilter: ImageFilter.blur(sigmaX: 2.6, sigmaY: 2.6),
                  child: background,
                ),
              ),
              ColoredBox(color: colors.surface.withValues(alpha: .12)),
              foreground,
            ],
          ),
        );
    final imageFrame = frosted(
      photo(),
      Center(
        child: Icon(
          Icons.lock_outline_rounded,
          size: 23,
          color: colors.onSurface,
        ),
      ),
      'image',
    );
    final textFrame = frosted(
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10),
        child: lines(),
      ),
      const Padding(
        padding: EdgeInsets.symmetric(horizontal: 10),
        child: Align(alignment: Alignment.centerLeft, child: LoginLabel()),
      ),
      'text',
    );
    return Semantics(
      label: tr(context, '受限房源，登录查看'),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          onTap: onOpen,
          borderRadius: BorderRadius.circular(18),
          child: compact
              ? Padding(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  child: Row(
                    children: [
                      SizedBox(width: 62, height: 68, child: imageFrame),
                      const SizedBox(width: 12),
                      Expanded(child: SizedBox(height: 68, child: textFrame)),
                      FavoriteButton(property: property, state: state),
                    ],
                  ),
                )
              : SizedBox(
                  height: 232,
                  child: Stack(
                    children: [
                      Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(child: imageFrame),
                            const SizedBox(height: 12),
                            SizedBox(height: 68, child: textFrame),
                          ],
                        ),
                      ),
                      Positioned(
                        top: 8,
                        right: 8,
                        child: FavoriteButton(property: property, state: state),
                      ),
                    ],
                  ),
                ),
        ),
      ),
    );
  }
}

class LockedPanel extends StatelessWidget {
  const LockedPanel({super.key});
  @override
  Widget build(BuildContext context) => Semantics(
    label: tr(context, '受限房源'),
    child: Stack(
      fit: StackFit.expand,
      children: [
        // Only generic geometry is blurred. Sensitive fields never enter the tree.
        ImageFiltered(
          imageFilter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
          child: ColoredBox(
            color: Theme.of(context).colorScheme.surfaceContainerHighest,
            child: const Center(child: Icon(Icons.home_outlined, size: 44)),
          ),
        ),
        Center(
          child: Icon(
            Icons.lock_outline_rounded,
            size: 25,
            color: Theme.of(context).colorScheme.onSurface,
          ),
        ),
      ],
    ),
  );
}

class LoginLabel extends StatelessWidget {
  const LoginLabel({super.key});
  @override
  Widget build(BuildContext context) => LText(
    '登录查看',
    style: TextStyle(
      fontSize: 13,
      fontWeight: FontWeight.w500,
      height: 1.4,
      letterSpacing: .2,
      color: Theme.of(context).colorScheme.onSurface,
    ),
  );
}
