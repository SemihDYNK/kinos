import 'package:flutter/material.dart';

import 'package:kinos/models/item_base_model.dart';
import 'package:kinos/models/items/images_models.dart';
import 'package:kinos/theme/app_icons.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/util/kinos_image.dart';
import 'package:kinos/widgets/shared/frosted_surface.dart';
import 'package:kinos/widgets/shared/glass_panel.dart';
import 'package:kinos/widgets/shared/glass_tabs.dart';

export 'package:kinos/widgets/shared/glass_panel.dart' show showKinosWindow;

/// Le cadre des grandes fenêtres, dans le verre de la critique : une petite
/// image, le titre, sa ligne de contexte ; le contenu, qui défile ; un pied
/// toujours visible. S'ouvre par [showKinosWindow].
class KinosWindow extends StatelessWidget {
  const KinosWindow({
    required this.title,
    required this.child,
    this.kind,
    this.kindSpan,
    this.image,
    this.headerAction,
    this.onBack,
    this.leading,
    this.actions = const [],
    this.width = AppWindow.width,
    this.scrolls = false,
    super.key,
  });

  /// L'image d'un titre : son arrière-plan, sinon son affiche.
  static ImageData? imageOf(ItemBaseModel? item) =>
      item?.getPosters?.backDrop?.firstOrNull ??
      item?.images?.backDrop?.firstOrNull ??
      item?.getPosters?.primary ??
      item?.images?.primary;

  /// Vrai dans une fenêtre : ses champs et ses lignes sont en gélule.
  static bool holds(BuildContext context) =>
      context.getInheritedWidgetOfExactType<_WindowScope>() != null;

  /// La fenêtre, en grand.
  final String title;

  /// Sa ligne de contexte ; [kindSpan] pour en colorer une partie.
  final String? kind;
  final InlineSpan? kindSpan;
  final ImageData? image;
  final Widget? headerAction;

  /// Le retour d'une étape interne. Une page ouverte sur une autre a le sien
  /// d'office.
  final VoidCallback? onBack;
  final Widget child;

  /// Au pied, à gauche des actions.
  final Widget? leading;
  final List<Widget> actions;
  final double width;

  /// Le cadre fait défiler [child] et lui donne ses marges.
  final bool scrolls;

  @override
  Widget build(BuildContext context) {
    final panel = GlassPanel.maybeOf(context);
    final back = onBack ?? ((panel?.canGoBack ?? false) ? panel!.back : null);
    final line =
        kindSpan ?? (kind?.isNotEmpty ?? false ? TextSpan(text: kind) : null);
    final buttons = Wrap(
      alignment: WrapAlignment.end,
      spacing: AppSpacing.xs,
      runSpacing: AppSpacing.xs,
      children: actions,
    );
    return _WindowScope(
      child: Theme(
        data:
            Theme.of(context).copyWith(inputDecorationTheme: AppWindow.fields),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: width),
          child: FocusTraversalGroup(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: AppWindow.headerPadding,
                  child: Row(children: [
                    if (back != null) ...[
                      IconButton(
                        tooltip:
                            MaterialLocalizations.of(context).backButtonTooltip,
                        onPressed: back,
                        icon: const Icon(Icons.chevron_left_rounded),
                      ),
                      const SizedBox(width: AppSpacing.xs),
                    ],
                    if (image != null) ...[
                      ClipRRect(
                        borderRadius: AppPanel.imageRadius,
                        child: SizedBox.fromSize(
                            size: AppPanel.imageSize,
                            child: KinosImage(image: image)),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                    ],
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: AppTypography.sectionTitle),
                          if (line != null)
                            Text.rich(line,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: AppWindow.secondary),
                        ],
                      ),
                    ),
                    if (headerAction != null) ...[
                      const SizedBox(width: AppSpacing.sm),
                      headerAction!,
                    ],
                  ]),
                ),
                Flexible(
                    // Une liste ajouterait en haut la marge de la barre de titre.
                    child: MediaQuery.removePadding(
                  context: context,
                  removeTop: true,
                  removeBottom: true,
                  child: scrolls
                      ? SingleChildScrollView(
                          padding: AppWindow.bodyPadding, child: child)
                      : child,
                )),
                if (actions.isNotEmpty || leading != null)
                  Padding(
                    padding: AppWindow.footerPadding,
                    child: leading == null
                        ? buttons
                        : Row(children: [
                            Expanded(child: leading!),
                            const SizedBox(width: AppSpacing.md),
                            Expanded(flex: 2, child: buttons),
                          ]),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _WindowScope extends InheritedWidget {
  const _WindowScope({required super.child});

  @override
  bool updateShouldNotify(_WindowScope old) => false;
}

/// Un champ et son libellé : au-dessus dans une fenêtre, dans le champ
/// ailleurs. [builder] reçoit la décoration de départ.
class WindowField extends StatelessWidget {
  const WindowField({required this.label, required this.builder, super.key});
  final String label;
  final Widget Function(InputDecoration decoration) builder;

  @override
  Widget build(BuildContext context) {
    if (!KinosWindow.holds(context)) {
      return builder(InputDecoration(labelText: label));
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        WindowLabel(label),
        Semantics(label: label, child: builder(const InputDecoration())),
      ],
    );
  }
}

/// Le libellé au-dessus d'un champ ou d'un groupe de lignes.
class WindowLabel extends StatelessWidget {
  const WindowLabel(this.label, {super.key});
  final String label;

  @override
  Widget build(BuildContext context) => Padding(
        padding: AppWindow.labelPadding,
        child: Text(label, style: AppWindow.secondary),
      );
}

/// Un résultat à choisir : une ligne en gélule, cochée si c'est le choix.
class WindowTile extends StatelessWidget {
  const WindowTile(
      {required this.title,
      required this.subtitle,
      required this.onTap,
      this.selected = false,
      super.key});
  final Widget title;
  final Widget subtitle;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: AppSpacing.xs),
        child: Semantics(
          selected: selected,
          button: true,
          child: FocusRing(
            borderRadius: AppPanel.rowRadius,
            onActivate: onTap,
            child: ExcludeFocus(
              child: ListTile(
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: AppSpacing.md),
                shape: const RoundedRectangleBorder(
                    borderRadius: AppPanel.rowRadius),
                tileColor: AppWindow.fill,
                selectedTileColor: AppWindow.fillHover,
                selectedColor: AppColors.textPrimary,
                hoverColor: AppWindow.fill,
                selected: selected,
                title: title,
                subtitle: subtitle,
                trailing: selected ? const Icon(Icons.check_rounded) : null,
                onTap: onTap,
              ),
            ),
          ),
        ),
      );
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
        borderRadius: AppPanel.rowRadius,
        onActivate: onTap,
        child: checked
            ? ActiveMaterial(borderRadius: AppPanel.rowRadius, child: row)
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
      );
}
