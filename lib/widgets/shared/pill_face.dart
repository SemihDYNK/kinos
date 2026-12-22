import 'package:flutter/material.dart';

import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/widgets/shared/glass_button.dart';

/// La face d'une commande de Kinos : une seule forme, la gélule, sans contour
/// ni reflet. Son état se lit au remplissage (le premier vrai gagne) :
///
/// - focus clavier : blanc plein, texte et icônes noirs, anneau net et halo ;
/// - action principale ([primary]) : la teinte claire de la fiche, ou blanc ;
/// - choix actif ([selected]) : un voile de cette teinte ;
/// - survol : le même voile, un peu plus fort ;
/// - repos : un voile léger, ou rien pour un choix d'un groupe
///   (`idleFill: false`).
class PillFace extends StatelessWidget {
  const PillFace({
    this.hovered = false,
    this.focused = false,
    this.pressed = false,
    this.selected = false,
    this.primary = false,
    this.idleFill = true,
    required this.child,
    super.key,
  });

  final bool hovered;

  /// Le focus du bouton lui-même. Celui d'un [FocusRing] en gélule autour de
  /// lui compte aussi, sans second anneau.
  final bool focused;
  final bool pressed;
  final bool selected;
  final bool primary;
  final bool idleFill;
  final Widget? child;

  /// Vrai sous une commande focalisée : son contenu passe au noir.
  static bool focusedOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_PillFocus>()?.focused ??
      false;

  @override
  Widget build(BuildContext context) {
    final focused = this.focused || FocusRing.focusedOf(context);
    final light = GlassTint.lightOf(context) ?? AppColors.textPrimary;
    final tinted = light != AppColors.textPrimary;
    final lifted = hovered || pressed || focused;
    final fill = focused
        ? AppColors.focus
        : primary
            ? light
            : selected
                ? activePillFill(context)
                : hovered || pressed
                    ? light.withValues(alpha: AppPill.hoverTint)
                    : idleFill
                        ? AppPill.idle
                        : AppPill.idle.withValues(alpha: 0);
    // Un halo court, dehors seulement : sous un voile, il l'éclaircirait. Pour
    // Lire et le focus seuls : autour de chaque choix, il brouillait la page.
    final glow = focused
        ? AppPill.focusGlow
        : primary && (tinted || lifted)
            ? AppPill.glow
            : 0.0;
    final duration =
        AppMotion.enabled(context) ? AppDurations.hover : Duration.zero;
    final content = child ?? const SizedBox();
    return AnimatedScale(
      scale: pressed
          ? AppMaterial.pressScale
          : lifted && !selected
              ? AppMaterial.primaryHoverScale
              : 1,
      duration: duration,
      curve: AppMotion.easeOut,
      child: CustomPaint(
        foregroundPainter: this.focused ? const _FocusRingPainter() : null,
        child: AnimatedContainer(
          duration: duration,
          curve: AppMotion.easeOut,
          decoration: BoxDecoration(
            color: fill,
            borderRadius: AppMaterial.pill,
            boxShadow: [
              BoxShadow(
                  color: (focused ? AppColors.focus : light)
                      .withValues(alpha: glow),
                  blurRadius:
                      focused ? AppPill.focusGlowBlur : AppPill.glowBlur,
                  blurStyle: BlurStyle.outer),
            ],
          ),
          child: _PillFocus(
            focused: focused,
            child: DefaultTextStyle.merge(
              style:
                  focused ? const TextStyle(color: AppColors.background) : null,
              child: IconTheme.merge(
                data:
                    IconThemeData(color: focused ? AppColors.background : null),
                child: content,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Le remplissage d'un choix actif : la teinte claire sur une fiche, un blanc
/// léger ailleurs.
Color activePillFill(BuildContext context) =>
    GlassTint.lightOf(context)?.withValues(alpha: AppPill.selectedTint) ??
    AppPill.selectedNeutral;

class _PillFocus extends InheritedWidget {
  const _PillFocus({required this.focused, required super.child});
  final bool focused;

  @override
  bool updateShouldNotify(_PillFocus oldWidget) => focused != oldWidget.focused;
}

/// L'anneau net d'un bouton focalisé, à quelques pixels de lui.
class _FocusRingPainter extends CustomPainter {
  const _FocusRingPainter();

  @override
  void paint(Canvas canvas, Size size) => canvas.drawRRect(
      AppMaterial.pill.toRRect((Offset.zero & size).inflate(AppPill.focusGap)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = AppPill.focusStroke
        ..color = AppColors.focus);

  @override
  bool shouldRepaint(_FocusRingPainter oldDelegate) => false;
}
