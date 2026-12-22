import 'package:flutter/material.dart';

import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/widgets/shared/frosted_surface.dart';
import 'package:kinos/widgets/shared/scroll_glass.dart';

/// Des onglets dans une capsule de verre (la barre du haut, les saisons
/// d'une série) : l'onglet actif porte une pastille éclairée qui glisse,
/// avec un léger rebond, d'un onglet à l'autre.
class GlassTabs extends StatefulWidget {
  const GlassTabs({
    required this.activeIndex,
    required this.children,
    this.borderRadius = AppTopNavigation.tabBorder,
    this.glow,
    super.key,
  });

  /// La barre du haut : une nappe de lumière de cette couleur ([NavGlow]) au
  /// lieu d'une pastille.
  final Color? glow;

  /// L'onglet actif ; null : aucun (pas de pastille).
  final int? activeIndex;
  final List<Widget> children;
  final BorderRadius borderRadius;

  @override
  State<GlassTabs> createState() => _GlassTabsState();
}

class _GlassTabsState extends State<GlassTabs> {
  final _rowKey = GlobalKey();
  final _tabKeys = <GlobalKey>[];

  /// Bord gauche et largeur de l'onglet actif, dans la rangée.
  ({double left, double width})? _indicator;

  void _measure() {
    if (!mounted) return;
    final index = widget.activeIndex;
    if (index == null || index >= _tabKeys.length) return;
    final row = _rowKey.currentContext?.findRenderObject() as RenderBox?;
    final tab =
        _tabKeys[index].currentContext?.findRenderObject() as RenderBox?;
    if (row == null || tab == null || !row.hasSize || !tab.hasSize) return;
    final left = tab.localToGlobal(Offset.zero, ancestor: row).dx;
    final width = tab.size.width;
    final current = _indicator;
    if (current == null ||
        (left - current.left).abs() > .01 ||
        (width - current.width).abs() > .01) {
      setState(() => _indicator = (left: left, width: width));
    }
  }

  @override
  Widget build(BuildContext context) {
    while (_tabKeys.length < widget.children.length) {
      _tabKeys.add(GlobalKey());
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
    final indicator = _indicator;
    return Stack(clipBehavior: Clip.none, children: [
      if (indicator != null && widget.activeIndex != null)
        Positioned.fill(
          child: IgnorePointer(
              child: TweenAnimationBuilder<Rect?>(
            tween: RectTween(
                end: Rect.fromLTWH(indicator.left, 0, indicator.width, 0)),
            duration: AppMotion.enabled(context)
                ? AppDurations.pillSlide
                : Duration.zero,
            curve: AppMotion.pillSpring,
            builder: (_, rect, __) => Stack(clipBehavior: Clip.none, children: [
              Positioned(
                left: rect!.left,
                width: rect.width,
                top: 0,
                bottom: 0,
                child: KeyedSubtree(
                  key: const ValueKey('glass-tabs-indicator'),
                  child: widget.glow != null
                      ? NavGlow(color: widget.glow!)
                      : ActiveMaterial(borderRadius: widget.borderRadius),
                ),
              ),
            ]),
          )),
        ),
      // Le survol ne repeint que cette couche, jamais le flou en dessous.
      RepaintBoundary(
        child: Row(
            key: _rowKey,
            mainAxisSize: MainAxisSize.min,
            // Un écart entre onglets : le survol ne touche jamais la pastille
            // de l'onglet actif.
            spacing: AppSpacing.xxs,
            children: [
              for (var i = 0; i < widget.children.length; i++)
                KeyedSubtree(key: _tabKeys[i], child: widget.children[i]),
            ]),
      ),
    ]);
  }
}

/// Un onglet de [GlassTabs] : texte plein quand il est actif, un peu
/// effacé sinon ; focus visible, activable au clavier.
class GlassTab extends StatelessWidget {
  const GlassTab(
      {required this.label,
      required this.active,
      required this.onTap,
      this.borderRadius = AppTopNavigation.tabBorder,
      this.compact = false,
      this.focusNode,
      super.key});
  final FocusNode? focusNode;
  final String label;
  final bool active;
  final VoidCallback onTap;
  final BorderRadius borderRadius;

  /// Plus fin (les saisons d'une série) que la barre du haut.
  final bool compact;

  @override
  Widget build(BuildContext context) => FocusRing(
        onActivate: onTap,
        focusNode: focusNode,
        borderRadius: borderRadius,
        child: SizedBox(
          height: compact
              ? AppDetailLayout.seasonTabHeight
              : AppNavigation.rowHeight,
          child: Center(
            child: Padding(
              padding: EdgeInsets.symmetric(
                  horizontal:
                      compact ? AppSpacing.md + AppSpacing.xxs : AppSpacing.md),
              child: AnimatedDefaultTextStyle(
                duration: AppMotion.enabled(context)
                    ? AppDurations.hover
                    : Duration.zero,
                style: (compact
                        ? Theme.of(context).textTheme.bodyMedium!
                        : Theme.of(context).textTheme.titleSmall!)
                    .copyWith(
                        color: active
                            ? AppColors.textPrimary
                            : AppColors.textPrimary.withValues(alpha: .75)),
                child: Text(label),
              ),
            ),
          ),
        ),
      );
}
