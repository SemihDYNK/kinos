import 'package:flutter/material.dart';
import 'package:kinos/screens/settings/rows/setting_row.dart';
import 'package:kinos/theme/app_theme.dart';

import 'package:kinos/util/adaptive_layout/adaptive_layout.dart';
import 'package:kinos/widgets/shared/enum_selection.dart';
import 'package:kinos/widgets/shared/item_actions.dart';
import 'package:kinos/widgets/shared/modal_bottom_sheet.dart';

class SettingsListTileCheckbox extends StatelessWidget {
  final Widget label;
  final Widget? subLabel;
  final Function(bool?)? onChanged;
  final bool value;
  const SettingsListTileCheckbox({
    required this.label,
    this.subLabel,
    this.onChanged,
    required this.value,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
        toggled: value,
        child: SettingsListTile(
          label: label,
          subLabel: subLabel,
          onTap: onChanged != null
              ? () {
                  onChanged!(!value);
                }
              : null,
          trailing: Align(
              alignment: AlignmentDirectional.centerEnd,
              child: SettingSwitch(on: value)),
        ));
  }
}

class SettingsListTileEnum extends StatelessWidget {
  final Widget label;
  final Widget? subLabel;
  final String? current;
  final Widget? currentWidget;
  final List<ItemAction> Function(BuildContext context) itemBuilder;
  final bool selected;
  final bool autoFocus;
  final IconData? icon;
  final Widget? leading;
  final bool trailingInlineWithLabel;
  final Color? contentColor;

  const SettingsListTileEnum({
    required this.label,
    this.subLabel,
    this.current,
    this.currentWidget,
    required this.itemBuilder,
    this.selected = false,
    this.autoFocus = false,
    this.icon,
    this.leading,
    this.trailingInlineWithLabel = false,
    this.contentColor,
    super.key,
  }) : assert(
          current != null || currentWidget != null,
          "At least one of 'current' or 'currentWidget' must be provided",
        );

  @override
  Widget build(BuildContext context) {
    final itemList = itemBuilder(context);
    final useBottomSheet =
        AdaptiveLayout.inputDeviceOf(context) == InputDevice.dPad;
    final hasMultipleItems = itemList.length > 1;

    void openSelectionSheet() {
      if (!hasMultipleItems) return;
      showBottomSheetPill(
        context: context,
        content: (context, scrollController) => ListView(
          shrinkWrap: true,
          controller: scrollController,
          children: [
            const SizedBox(height: 6),
            ...itemList.map((e) => e.toListItem(context)),
          ],
        ),
      );
    }

    return SettingsListTile(
      label: label,
      subLabel: subLabel,
      selected: selected,
      autoFocus: autoFocus,
      icon: icon,
      leading: leading,
      trailingInlineWithLabel: trailingInlineWithLabel,
      contentColor: contentColor,
      onTap: useBottomSheet ? openSelectionSheet : null,
      trailing: EnumBox(
        current: current,
        currentWidget: currentWidget,
        autoFocus: autoFocus,
        itemBuilder: itemBuilder,
      ),
    );
  }
}

class SettingsListTile extends StatefulWidget {
  final Widget label;
  final Widget? subLabel;
  final Widget? trailing;
  final bool selected;
  final bool autoFocus;
  final IconData? icon;
  final Widget? leading;
  final bool trailingInlineWithLabel;
  final bool navigation;
  final bool valueAsTrailing;
  final Color? contentColor;
  final VoidCallback? onTap;
  const SettingsListTile({
    required this.label,
    this.subLabel,
    this.trailing,
    this.selected = false,
    this.autoFocus = false,
    this.leading,
    this.icon,
    this.trailingInlineWithLabel = false,
    this.navigation = false,
    this.valueAsTrailing = false,
    this.contentColor,
    this.onTap,
    super.key,
  });

  @override
  State<SettingsListTile> createState() => _SettingsListTileState();
}

class _SettingsListTileState extends State<SettingsListTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final ink = widget.contentColor ?? AppColors.textPrimary;
    final value =
        widget.trailing ?? (widget.valueAsTrailing ? widget.subLabel : null);
    final hint =
        widget.navigation || widget.valueAsTrailing ? null : widget.subLabel;
    final leading =
        widget.leading ?? (widget.icon == null ? null : Icon(widget.icon));
    final onTap = widget.onTap;
    final row = LayoutBuilder(
      builder: (context, constraints) => AnimatedContainer(
        duration:
            AppMotion.enabled(context) ? AppDurations.hover : Duration.zero,
        constraints: const BoxConstraints(minHeight: AppSettings.rowHeight),
        padding: AppSettings.rowPadding,
        decoration: BoxDecoration(
          borderRadius: AppSettings.rowRadius,
          color: widget.selected
              ? AppSettings.navActive
              : _hovered && onTap != null
                  ? AppSettings.rowHover
                  : AppSettings.rowHover.withValues(alpha: 0),
        ),
        child: Row(children: [
          if (leading != null) ...[
            IconTheme.merge(data: IconThemeData(color: ink), child: leading),
            const SizedBox(width: AppSpacing.md),
          ],
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DefaultTextStyle.merge(
                    style: AppSettings.label.copyWith(color: ink),
                    child: widget.label),
                if (hint != null)
                  DefaultTextStyle.merge(
                      style: AppSettings.hint.copyWith(
                          color: widget.contentColor ?? AppSettings.softer),
                      child: hint),
              ],
            ),
          ),
          if (value != null) ...[
            const SizedBox(width: AppSettings.rowGap),
            ConstrainedBox(
              constraints: BoxConstraints(
                  maxWidth: (constraints.maxWidth * AppSettings.valueShare)
                      .clamp(0, AppManagementLayout.settingsValueWidth)
                      .toDouble()),
              child: DefaultTextStyle.merge(
                  style: AppSettings.label.copyWith(color: AppSettings.soft),
                  child: value),
            ),
          ],
          if (onTap != null && widget.valueAsTrailing) ...[
            const SizedBox(width: AppSpacing.xxs),
            Icon(Icons.chevron_right_rounded,
                size: AppDetailLayout.popoverCheckSize,
                color: AppSettings.soft),
          ],
        ]),
      ),
    );
    // Même alignement qu'une ligne active, dont l'anneau prend de la place.
    if (onTap == null) {
      return Padding(
          padding: EdgeInsets.all(FocusRing.boxInset(context) / 2), child: row);
    }
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: FocusRing(
        onActivate: onTap,
        autofocus: widget.autoFocus,
        borderRadius: AppSettings.rowRadius,
        child: ExcludeFocus(child: row),
      ),
    );
  }
}
