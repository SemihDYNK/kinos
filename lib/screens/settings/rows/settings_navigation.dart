import 'package:flutter/material.dart';

import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/widgets/shared/anchored_popover.dart';

/// Une page dans la liste de gauche ; celle ouverte reste allumée.
class SettingsNavigationRow extends StatelessWidget {
  const SettingsNavigationRow(
      {required this.title,
      required this.active,
      required this.onOpen,
      super.key});
  final String title;
  final bool active;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) => Semantics(
        selected: active,
        button: true,
        child: FocusRing(
          borderRadius: AppMaterial.pill,
          autofocus: active,
          onActivate: onOpen,
          child: AnimatedContainer(
            duration: AppMotion.enabled(context)
                ? AppDurations.selection
                : Duration.zero,
            height: AppSettings.navigationRow,
            alignment: AlignmentDirectional.centerStart,
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
            decoration: BoxDecoration(
              borderRadius: AppMaterial.pill,
              color: active
                  ? AppSettings.navActive
                  : AppSettings.navActive.withValues(alpha: 0),
            ),
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: active
                  ? AppSettings.label.copyWith(
                      fontWeight: FontWeight.w600,
                      fontVariations: const [FontVariation('wght', 600)])
                  : AppSettings.label.copyWith(color: AppSettings.soft),
            ),
          ),
        ),
      );
}

/// Fenêtre étroite : la page ouverte, et les autres dans son menu.
class SettingsJump extends StatefulWidget {
  const SettingsJump({required this.title, required this.pages, super.key});

  /// La page ouverte.
  final String title;
  final List<PopoverOption> pages;

  @override
  State<SettingsJump> createState() => _SettingsJumpState();
}

class _SettingsJumpState extends State<SettingsJump> {
  final _menu = AnchoredPopoverController();

  @override
  Widget build(BuildContext context) => AnchoredPopover(
        controller: _menu,
        preferredDirection: AxisDirection.down,
        gap: AppSpacing.xxs,
        constraints: const BoxConstraints(
            minWidth: AppSettings.menuWidth,
            maxWidth: AppSettings.menuWidth,
            maxHeight: AppSettings.menuMaxHeight),
        popoverBuilder: (context, close) => PopoverOptionList(
          onSelected: close,
          options: widget.pages,
        ),
        child: FocusRing(
          borderRadius: AppMaterial.pill,
          autofocus: true,
          onActivate: _menu.toggle,
          child: Container(
            height: AppSettings.navigationRow,
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
            decoration: const BoxDecoration(
                borderRadius: AppMaterial.pill, color: AppSettings.navActive),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Text(widget.title, style: AppSettings.label),
              const SizedBox(width: AppSpacing.xs),
              Icon(Icons.keyboard_arrow_down_rounded,
                  size: AppDetailLayout.popoverCheckSize,
                  color: AppSettings.softer),
            ]),
          ),
        ),
      );
}
