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
/// [GlassTint].
Widget glassButtonBackground(
    BuildContext context, Set<WidgetState> states, Widget? child) {
  final light = GlassTint.lightOf(context);
  final active = _active(states);
  final fill = light == null
      ? (active ? AppMaterial.activeFill : AppMaterial.idleFill)
      : light.withValues(
          alpha: active ? AppMaterial.tintFillActive : AppMaterial.tintFill);
  return DecoratedBox(
    decoration: BoxDecoration(color: fill, borderRadius: AppMaterial.pill),
    child: CustomPaint(
      painter: MaterialLight(AppMaterial.pill,
          active: active, glow: light?.withValues(alpha: AppMaterial.tintGlow)),
      child: child,
    ),
  );
}

/// Le fond du bouton principal (Lire) : plein, blanc ou, sous [GlassTint],
/// la teinte claire de l'image ; un reflet discret en haut.
Widget glassPrimaryBackground(
    BuildContext context, Set<WidgetState> states, Widget? child) {
  if (states.contains(WidgetState.disabled)) return child ?? const SizedBox();
  final light = GlassTint.lightOf(context);
  return DecoratedBox(
    decoration: BoxDecoration(
        color: light ?? AppColors.textPrimary, borderRadius: AppMaterial.pill),
    child: CustomPaint(
      painter: MaterialLight(AppMaterial.pill, active: _active(states)),
      child: child,
    ),
  );
}

/// Un bouton rond de verre (favori, vu, plus…), le même matériau que les
/// boutons secondaires du thème.
const glassIconButtonStyle = ButtonStyle(
  foregroundColor: WidgetStatePropertyAll(AppColors.textPrimary),
  backgroundColor: WidgetStatePropertyAll(Colors.transparent),
  overlayColor: WidgetStatePropertyAll(Colors.transparent),
  side: WidgetStatePropertyAll(BorderSide(color: AppMaterial.idleEdge)),
  shape: WidgetStatePropertyAll(CircleBorder()),
  backgroundBuilder: glassButtonBackground,
  animationDuration: AppDurations.hover,
);
