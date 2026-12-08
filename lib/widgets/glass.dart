import '../core/app_language.dart';
import 'dart:ui';
import 'package:flutter/material.dart';

/// A clipped backdrop keeps blur bounded to the control, not the whole screen.
class GlassPanel extends StatelessWidget {
  const GlassPanel({
    super.key,
    required this.child,
    this.radius = 24,
    this.padding = EdgeInsets.zero,
    this.tint,
    this.blur = 18,
  });
  final Widget child;
  final double radius, blur;
  final EdgeInsetsGeometry padding;
  final Color? tint;
  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color:
                tint ??
                (dark ? const Color(0xB31F2227) : const Color(0xCFFFFFFF)),
            borderRadius: BorderRadius.circular(radius),
            border: Border.all(
              color: dark
                  ? Colors.white.withValues(alpha: .09)
                  : Colors.black.withValues(alpha: .055),
            ),
          ),
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

class Atmosphere extends StatelessWidget {
  const Atmosphere({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topRight,
        end: Alignment.bottomLeft,
        stops: const [0, .48, 1],
        colors: Theme.of(context).brightness == Brightness.dark
            ? const [Color(0xFF172C36), Color(0xFF101216), Color(0xFF28211E)]
            : const [Color(0xFFF0F6F5), Color(0xFFFAFAFA), Color(0xFFF4F0EB)],
      ),
    ),
    child: child,
  );
}

class DevelopmentLabel extends StatelessWidget {
  const DevelopmentLabel({super.key});
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
    child: Row(
      children: [
        Container(
          width: 5,
          height: 5,
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.primary,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: LText(
            'DEVELOPMENT MOCK · 合成样例，非真实房源',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 10,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ],
    ),
  );
}

class AppearanceMenu extends StatelessWidget {
  const AppearanceMenu({
    super.key,
    required this.mode,
    required this.onChanged,
  });
  final ThemeMode mode;
  final ValueChanged<ThemeMode> onChanged;
  @override
  Widget build(BuildContext context) => PopupMenuButton<ThemeMode>(
    key: const Key('theme-toggle'),
    tooltip: tr(context, '外观'),
    icon: const Icon(Icons.contrast_rounded, size: 21),
    initialValue: mode,
    onSelected: onChanged,
    itemBuilder: (_) => const [
      PopupMenuItem(value: ThemeMode.system, child: LText('跟随系统')),
      PopupMenuItem(value: ThemeMode.light, child: LText('浅色')),
      PopupMenuItem(value: ThemeMode.dark, child: LText('深色')),
    ],
  );
}

class GlassNavigationBar extends StatelessWidget {
  const GlassNavigationBar({
    super.key,
    required this.selectedIndex,
    required this.onChanged,
    this.embedded = false,
  });
  final int selectedIndex;
  final ValueChanged<int> onChanged;
  final bool embedded;
  static const labels = ['Agent', '地图', '市场', '新闻', '工具/收藏'];
  static const icons = [
    Icons.auto_awesome_outlined,
    Icons.map_outlined,
    Icons.storefront_outlined,
    Icons.rss_feed_rounded,
    Icons.bookmarks_outlined,
  ];
  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final bar = LayoutBuilder(
      builder: (context, box) {
        final width = (box.maxWidth - 8) / 5;
        return SizedBox(
          height: 72,
          child: Stack(
            children: [
              AnimatedPositioned(
                key: const Key('navigation-selection'),
                duration: const Duration(milliseconds: 330),
                curve: Curves.easeOutCubic,
                left: 4 + selectedIndex * width,
                top: 4,
                bottom: 4,
                width: width,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(32),
                    color: dark
                        ? Colors.white.withValues(alpha: .085)
                        : Colors.black.withValues(alpha: .065),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: dark ? .04 : .45),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Row(
                  children: List.generate(5, (i) {
                    final selected = i == selectedIndex;
                    final color = Theme.of(context).colorScheme.onSurface
                        .withValues(alpha: selected ? 1 : .51);
                    return Expanded(
                      child: Semantics(
                        button: true,
                        selected: selected,
                        label: tr(context, labels[i]),
                        child: ExcludeSemantics(
                          child: InkWell(
                            key: Key('nav-$i'),
                            borderRadius: BorderRadius.circular(32),
                            onTap: () => onChanged(i),
                            child: SizedBox(
                              height: 72,
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  AnimatedScale(
                                    scale: selected ? 1.08 : .94,
                                    duration: const Duration(milliseconds: 280),
                                    curve: Curves.easeOutBack,
                                    child: Icon(
                                      icons[i],
                                      size: 25,
                                      color: color,
                                    ),
                                  ),
                                  const SizedBox(height: 5),
                                  AnimatedDefaultTextStyle(
                                    duration: const Duration(milliseconds: 220),
                                    style: TextStyle(
                                      fontFamily: Theme.of(
                                        context,
                                      ).textTheme.bodyMedium?.fontFamily,
                                      fontSize: 10.5,
                                      fontWeight: selected
                                          ? FontWeight.w600
                                          : FontWeight.w400,
                                      color: color,
                                    ),
                                    child: LText(labels[i], maxLines: 1),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  }),
                ),
              ),
            ],
          ),
        );
      },
    );

    return SafeArea(
      top: false,
      bottom: !embedded,
      minimum: embedded
          ? EdgeInsets.zero
          : const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: GlassPanel(
        radius: 38,
        blur: embedded ? 0 : 18,
        tint: embedded
            ? Colors.transparent
            : dark
            ? const Color(0xD418191E)
            : const Color(0xDDFDFDFD),
        child: bar,
      ),
    );
  }
}
