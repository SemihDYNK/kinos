import 'package:flutter/material.dart';

import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/widgets/shared/pill_face.dart';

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

/// La teinte vive d'une fiche, pour les points de brillance : la teinte
/// claire pleinement saturée, à peine plus sombre. Une teinte presque
/// grise reste telle quelle.
Color vividOf(Color light) {
  final hsl = HSLColor.fromColor(light);
  if (hsl.saturation < AppMaterial.vividSaturationFloor) return light;
  return hsl
      .withSaturation(1)
      .withLightness(
          (hsl.lightness - AppMaterial.vividLightnessDrop).clamp(0.0, 1.0))
      .toColor();
}

/// Donne aux icônes d'un bouton de verre la teinte claire de la fiche
/// ([GlassTint]) ; sans effet ailleurs. Les libellés restent blancs. Sous le
/// focus clavier, le bouton est blanc : l'icône passe au noir avec lui.
class GlassInk extends StatelessWidget {
  const GlassInk({required this.child, super.key});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final light = GlassTint.lightOf(context);
    return light == null || PillFace.focusedOf(context)
        ? child
        : IconTheme.merge(data: IconThemeData(color: light), child: child);
  }
}

/// Le texte secondaire : teinté sous une fiche ([GlassTint]), gris neutre
/// ailleurs. Sa teinte garde son contraste contre le fond de la fiche.
Color secondaryTextOf(BuildContext context) =>
    context.getInheritedWidgetOfExactType<GlassTint>() == null
        ? AppColors.textSecondary
        : context.tokens.heroTextSecondary;

/// Le fond d'un bouton secondaire (thème, bouton rond) : [PillFace].
Widget glassButtonBackground(
        BuildContext context, Set<WidgetState> states, Widget? child) =>
    _face(states, child);

/// Le fond du bouton principal (Lire) : [PillFace] pleine.
Widget glassPrimaryBackground(
        BuildContext context, Set<WidgetState> states, Widget? child) =>
    states.contains(WidgetState.disabled)
        ? child ?? const SizedBox()
        : _face(states, child, primary: true);

Widget _face(Set<WidgetState> states, Widget? child, {bool primary = false}) =>
    PillFace(
        hovered: states.contains(WidgetState.hovered),
        focused: states.contains(WidgetState.focused),
        pressed: states.contains(WidgetState.pressed),
        selected: states.contains(WidgetState.selected),
        primary: primary,
        child: child);

/// Sous un bouton de piste posé sur l'image : la teinte de la fiche.
BoxDecoration trackPillGround(BuildContext context) => BoxDecoration(
    borderRadius: AppMaterial.pill,
    color: context.tokens.heroTint
        .withValues(alpha: AppDetailLayout.trackPillTint));

/// Un bouton rond (favori, vu, plus…), la même face que les boutons
/// secondaires du thème.
const glassIconButtonStyle = ButtonStyle(
  foregroundColor: WidgetStatePropertyAll(AppColors.textPrimary),
  backgroundColor: WidgetStatePropertyAll(Colors.transparent),
  overlayColor: WidgetStatePropertyAll(Colors.transparent),
  side: WidgetStatePropertyAll(BorderSide.none),
  shape: WidgetStatePropertyAll(CircleBorder()),
  backgroundBuilder: glassButtonBackground,
  animationDuration: AppDurations.hover,
);
