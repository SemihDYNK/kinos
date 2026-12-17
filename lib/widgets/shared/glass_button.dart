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
/// ([GlassTint]) ; sans effet ailleurs. Les libellés restent blancs.
class GlassInk extends StatelessWidget {
  const GlassInk({required this.child, super.key});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final light = GlassTint.lightOf(context);
    return light == null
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

bool _active(Set<WidgetState> states) =>
    states.contains(WidgetState.hovered) ||
    states.contains(WidgetState.focused) ||
    states.contains(WidgetState.pressed);

/// Le fond d'un bouton secondaire (contour, icône) : un verre, liseré en
/// haut et en bas, lueur du bas qui suit le contour et point de brillance
/// vers 10 h ; teinté sous [GlassTint]. Au survol, il grossit un peu, son contour et son liseré
/// s'avivent et une ombre le détache ; il s'enfonce à l'appui.
Widget glassButtonBackground(
        BuildContext context, Set<WidgetState> states, Widget? child) =>
    _GlassFace(states: states, primary: false, child: child);

/// Le fond du bouton principal (Lire) : plein, blanc ou, sous [GlassTint],
/// la teinte claire de l'image, avec ses liserés, monté dans une bande de
/// verre et, sur une fiche, entouré d'un halo ; mêmes réactions au survol
/// et à l'appui.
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
        // Hors du bouton seulement : l'ombre quand il se détache, ou la
        // monture du bouton principal.
        painter: primary
            ? PrimaryMount(AppMaterial.pill, light ?? AppColors.textPrimary,
                // Le halo dans la teinte vive, pas dans sa version pâle.
                haloColor: light == null
                    ? null
                    : HSLColor.fromColor(light)
                        .withSaturation(AppMaterial.primaryHaloSaturation)
                        .withLightness(AppMaterial.primaryHaloLightness)
                        .toColor(),
                halo: light == null
                    ? 0
                    : active
                        ? AppMaterial.primaryHaloActive
                        : AppMaterial.primaryHalo)
            : active
                ? const MaterialShadow(AppMaterial.pill)
                : null,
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
                kind: primary ? MaterialKind.primary : MaterialKind.button,
                glow: primary ? null : light,
                // Les reflets des bords prennent la teinte de la fiche, et
                // le point de brillance sa version vive.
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
