import 'package:flutter/material.dart';

import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/widgets/shared/frosted_surface.dart';

/// Les boutons de verre sous [GlassTint] prennent la teinte claire de
/// l'image courante ([AppTokens.heroLight]) : le bouton Lire en est rempli,
/// les autres boutons en reçoivent un voile et une lueur. Posé par une
/// fiche ; ailleurs, les boutons restent neutres.
class GlassTint extends InheritedWidget {
  const GlassTint({required super.child, super.key});

  /// La teinte claire sous une fiche teintée ; null ailleurs, ou quand
  /// l'image n'a pas donné de teinte (le blanc neutre).
  static Color? lightOf(BuildContext context) {
    if (context.getInheritedWidgetOfExactType<GlassTint>() == null) {
      return null;
    }
    final light = context.tokens.heroLight;
    return light == AppColors.textPrimary ? null : light;
  }

  @override
  bool updateShouldNotify(GlassTint oldWidget) => false;
}

/// Le texte secondaire : teinté sous une fiche ([GlassTint]), gris neutre
/// ailleurs. Sa teinte garde son contraste contre le fond de la fiche.
Color secondaryTextOf(BuildContext context) =>
    context.getInheritedWidgetOfExactType<GlassTint>() == null
        ? AppColors.textSecondary
        : context.tokens.heroTextSecondary;

bool _active(Set<WidgetState> states) =>
    states.contains(WidgetState.hovered) ||
    states.contains(WidgetState.focused) ||
    states.contains(WidgetState.pressed);

/// Le fond d'un bouton secondaire (contour, icône) : un verre discret,
/// liseré blanc en haut et en bas, lueur qui monte du bas ; teinté sous
/// [GlassTint]. Au survol, il grossit un peu, son contour et son liseré
/// s'avivent et une ombre le détache ; il s'enfonce à l'appui.
Widget glassButtonBackground(
        BuildContext context, Set<WidgetState> states, Widget? child) =>
    _GlassFace(states: states, primary: false, child: child);

/// Le fond du bouton principal (Lire) : plein, blanc ou, sous [GlassTint],
/// la teinte claire de l'image ; mêmes réactions au survol et à l'appui.
Widget glassPrimaryBackground(
        BuildContext context, Set<WidgetState> states, Widget? child) =>
    states.contains(WidgetState.disabled)
        ? child ?? const SizedBox()
        : _GlassFace(states: states, primary: true, child: child);

class _GlassFace extends StatelessWidget {
  const _GlassFace(
      {required this.states, required this.primary, required this.child});
  final Set<WidgetState> states;
  final bool primary;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final light = GlassTint.lightOf(context);
    final active = _active(states);
    final pressed = states.contains(WidgetState.pressed);
    final duration =
        AppMotion.enabled(context) ? AppDurations.hover : Duration.zero;
    final fill = primary
        ? light ?? AppColors.textPrimary
        : light == null
            ? (active ? AppMaterial.activeFill : AppMaterial.idleFill)
            : light.withValues(
                alpha:
                    active ? AppMaterial.tintFillActive : AppMaterial.tintFill);
    return AnimatedScale(
      scale: pressed
          ? AppMaterial.pressScale
          : active
              ? (primary
                  ? AppMaterial.primaryHoverScale
                  : AppMaterial.hoverScale)
              : 1,
      duration: duration,
      curve: AppMotion.easeOut,
      child: CustomPaint(
        // L'ombre, hors du bouton seulement, quand il se détache.
        painter: active ? const MaterialShadow(AppMaterial.pill) : null,
        child: AnimatedContainer(
          duration: duration,
          curve: AppMotion.easeOut,
          decoration: BoxDecoration(
            color: fill,
            borderRadius: AppMaterial.pill,
            border: primary
                ? null
                : Border.all(color: () {
                    final edge =
                        active ? AppMaterial.hoverEdge : AppMaterial.idleEdge;
                    return light?.withValues(alpha: edge.a) ?? edge;
                  }()),
          ),
          child: CustomPaint(
            painter: MaterialLight(AppMaterial.pill,
                active: active,
                glow: primary
                    ? null
                    : light?.withValues(alpha: AppMaterial.tintGlow),
                // Les reflets des bords prennent la teinte de la fiche.
                rim: primary ? null : light),
            child: child,
          ),
        ),
      ),
    );
  }
}

/// Un bouton rond de verre (favori, vu, plus…), le même matériau que les
/// boutons secondaires du thème.
const glassIconButtonStyle = ButtonStyle(
  foregroundColor: WidgetStatePropertyAll(AppColors.textPrimary),
  backgroundColor: WidgetStatePropertyAll(Colors.transparent),
  overlayColor: WidgetStatePropertyAll(Colors.transparent),
  // Le contour est peint par le verre, qui grossit avec lui au survol.
  side: WidgetStatePropertyAll(BorderSide.none),
  shape: WidgetStatePropertyAll(CircleBorder()),
  backgroundBuilder: glassButtonBackground,
  animationDuration: AppDurations.hover,
);
