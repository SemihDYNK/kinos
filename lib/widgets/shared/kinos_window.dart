import 'package:flutter/material.dart';

import 'package:kinos/models/item_base_model.dart';
import 'package:kinos/models/items/images_models.dart';
import 'package:kinos/theme/app_icons.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/util/kinos_image.dart';
import 'package:kinos/widgets/shared/frosted_surface.dart';
import 'package:kinos/widgets/shared/glass_tabs.dart';

/// Le cadre des fenêtres : le titre concerné en grand, sur son image quand
/// il en a une ; le contenu ; puis un pied avec les raccourcis et les
/// actions. À poser dans une [GlassDialog] (cf. `showDialogAdaptive`).
class KinosWindow extends StatelessWidget {
  const KinosWindow({
    required this.kind,
    required this.title,
    required this.child,
    this.image,
    this.headerAction,
    this.hints = const [],
    this.actions = const [],
    this.width = AppWindow.width,
    this.compact = false,
    super.key,
  });

  /// L'image de bandeau d'un titre : son arrière-plan, sinon son affiche.
  static ImageData? imageOf(ItemBaseModel? item) =>
      item?.getPosters?.backDrop?.firstOrNull ??
      item?.images?.backDrop?.firstOrNull ??
      item?.getPosters?.primary ??
      item?.images?.primary;

  /// Ce que fait la fenêtre.
  final String kind;

  /// Sur quoi elle le fait.
  final String title;
  final ImageData? image;
  final Widget? headerAction;
  final Widget child;
  final List<Widget> hints;
  final List<Widget> actions;
  final double width;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final short =
        compact || MediaQuery.sizeOf(context).height < AppWindow.shortScreen;
    final heading = Padding(
      padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg, AppSpacing.lg, AppSpacing.lg, AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            kind,
            style: AppTypography.meta
                .copyWith(color: AppColors.textPrimary.withValues(alpha: .75)),
          ),
          Text(
            title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: short ? AppTypography.displaySmall : AppTypography.display,
          ),
        ],
      ),
    );

    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: width),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Stack(
            children: [
              if (image != null)
                SizedBox(
                  height: short
                      ? AppWindow.compactHeaderHeight
                      : AppWindow.headerHeight,
                  width: double.infinity,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      KinosImage(image: image),
                      const DecoratedBox(
                          decoration: BoxDecoration(gradient: AppWindow.veil)),
                      Align(alignment: Alignment.bottomLeft, child: heading),
                    ],
                  ),
                )
              else
                Padding(
                  padding: const EdgeInsets.only(right: AppSpacing.xxl),
                  child: SizedBox(width: double.infinity, child: heading),
                ),
              if (headerAction != null)
                Positioned(
                  top: AppSpacing.sm,
                  right: AppSpacing.sm,
                  child: headerAction!,
                ),
            ],
          ),
          Flexible(child: child),
          if (hints.isNotEmpty || actions.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg, AppSpacing.md, AppSpacing.lg, AppSpacing.lg),
              child: Row(
                children: [
                  Expanded(
                    child: Wrap(
                      spacing: AppSpacing.md,
                      runSpacing: AppSpacing.xs,
                      children: hints,
                    ),
                  ),
                  for (final action in actions) ...[
                    const SizedBox(width: AppSpacing.sm),
                    action,
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Un raccourci affiché : la touche, puis ce qu'elle fait.
class KeyHint extends StatelessWidget {
  const KeyHint(this.keys, this.label, {super.key});
  final String keys;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              border: Border.all(color: AppColors.borderStrong),
              borderRadius: AppWindow.checkRadius,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
              child: Text(keys, style: AppTypography.meta),
            ),
          ),
          const SizedBox(width: AppSpacing.xs),
          Flexible(
              child: Text(label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.meta)),
        ],
      );
}

/// Une ligne à cocher d'une fenêtre. [value] nul : état pas encore connu.
class KinosCheckRow extends StatelessWidget {
  const KinosCheckRow({
    required this.label,
    required this.value,
    required this.onTap,
    this.detail,
    this.loading = false,
    this.autofocus = false,
    this.round = false,
    this.mark,
    super.key,
  });

  /// Choix unique : une pastille ronde au lieu d'une case.
  final bool round;

  /// Remplace la case (un interrupteur, par exemple).
  final Widget? mark;

  final String label;
  final String? detail;
  final bool? value;
  final bool loading;
  final bool autofocus;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final checked = value == true;
    final row = Padding(
      padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md, vertical: AppSpacing.sm),
      child: Row(
        children: [
          Expanded(
            child: Text(label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.body),
          ),
          if (detail != null) ...[
            const SizedBox(width: AppSpacing.sm),
            Text(detail!, style: AppTypography.meta),
          ],
          const SizedBox(width: AppSpacing.sm),
          if (mark != null)
            ExcludeFocus(child: IgnorePointer(child: mark!))
          else
            SizedBox.square(
              dimension: AppWindow.checkSize,
              child: value == null && loading
                  ? const CircularProgressIndicator(strokeWidth: 2)
                  : DecoratedBox(
                      decoration: BoxDecoration(
                        color: checked ? AppColors.textPrimary : null,
                        borderRadius:
                            round ? AppMaterial.pill : AppWindow.checkRadius,
                        border: Border.all(
                            color: checked
                                ? AppColors.textPrimary
                                : AppColors.borderStrong),
                      ),
                      child: checked
                          ? const Icon(AppIcons.watched,
                              size: AppSpacing.md, color: AppColors.background)
                          : null,
                    ),
            ),
        ],
      ),
    );
    return Semantics(
      checked: checked,
      button: true,
      label: label,
      child: FocusRing(
        autofocus: autofocus,
        borderRadius: AppRadii.controlBorder,
        onActivate: onTap,
        child: checked
            ? ActiveMaterial(borderRadius: AppRadii.controlBorder, child: row)
            : row,
      ),
    );
  }
}

/// Les onglets d'une fenêtre : la capsule de verre, à la pastille glissante.
class KinosWindowTabs extends StatelessWidget {
  const KinosWindowTabs({
    required this.labels,
    required this.active,
    required this.onSelected,
    super.key,
  });

  final List<String> labels;
  final int active;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg, AppSpacing.md, AppSpacing.lg, 0),
        child: Align(
          alignment: Alignment.centerLeft,
          child: FrostedSurface(
            color: AppNavigation.surface,
            borderRadius: AppTopNavigation.capsuleBorder,
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.xxs),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: GlassTabs(activeIndex: active, children: [
                  for (final (index, label) in labels.indexed)
                    GlassTab(
                      compact: true,
                      label: label,
                      active: index == active,
                      onTap: () => onSelected(index),
                    ),
                ]),
              ),
            ),
          ),
        ),
      );
}
