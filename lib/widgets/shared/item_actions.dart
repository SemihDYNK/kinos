// ignore_for_file: public_member_api_docs, sort_constructors_first
import 'dart:async';

import 'package:flutter/material.dart';

import 'package:collection/collection.dart';

import 'package:kinos/util/adaptive_layout/adaptive_layout.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/theme/app_icons.dart';
import 'package:kinos/util/focus_provider.dart';
import 'package:kinos/widgets/shared/ensure_visible.dart';
import 'package:kinos/widgets/shared/glass_panel.dart';

abstract class ItemAction {
  Widget toMenuItemButton();
  PopupMenuEntry toPopupMenuItem({bool useIcons = false});
  Widget toLabel();
  Widget toListItem(BuildContext context,
      {bool useIcons = false, bool shouldPop = true});
  Widget toButton();
  Widget toGroupButton(BuildContext context,
      {required bool useIcons, required bool shouldPop});
}

class ItemActionDivider extends ItemAction {
  Widget toWidget() => const Divider();

  @override
  Divider toMenuItemButton() => const Divider();

  @override
  PopupMenuEntry toPopupMenuItem({bool useIcons = false}) =>
      const PopupMenuDivider(height: 3);

  @override
  Widget toLabel() => Container();

  @override
  Widget toListItem(BuildContext context,
          {bool useIcons = false, bool shouldPop = true}) =>
      const Divider();

  @override
  Widget toButton() => const VerticalDivider();

  @override
  Widget toGroupButton(BuildContext context,
          {required bool useIcons, required bool shouldPop}) =>
      const Divider();
}

class ItemActionButton extends ItemAction {
  final bool selected;
  final Widget? icon;
  final Widget? label;
  final FutureOr<void> Function()? action;
  final Color? backgroundColor;
  final Color? foregroundColor;

  /// L'action ouvre une page du panneau : le menu reste derrière elle.
  final bool opensPage;
  ItemActionButton({
    this.selected = false,
    this.icon,
    this.label,
    this.action,
    this.backgroundColor,
    this.foregroundColor,
    this.opensPage = false,
  });

  ItemActionButton copyWith({
    bool? selected,
    Widget? icon,
    Widget? label,
    Future<void> Function()? action,
    Color? backgroundColor,
    Color? foregroundColor,
    bool? opensPage,
  }) {
    return ItemActionButton(
      selected: selected ?? this.selected,
      icon: icon ?? this.icon,
      label: label ?? this.label,
      action: action ?? this.action,
      backgroundColor: backgroundColor ?? this.backgroundColor,
      foregroundColor: foregroundColor ?? this.foregroundColor,
      opensPage: opensPage ?? this.opensPage,
    );
  }

  Color _resolveForegroundColor(BuildContext context) {
    final theme = Theme.of(context);
    final baseColor = foregroundColor ??
        (selected
            ? theme.colorScheme.onPrimaryContainer
            : theme.colorScheme.onSurface);
    return baseColor.withAlpha(action == null ? 75 : 255);
  }

  Color _resolveBackgroundColor(BuildContext context) {
    final theme = Theme.of(context);
    return backgroundColor ??
        (selected ? theme.colorScheme.primaryContainer : Colors.transparent);
  }

  @override
  MenuItemButton toMenuItemButton() => MenuItemButton(
        leadingIcon: icon,
        onPressed: action,
        style: ButtonStyle(
          backgroundColor: backgroundColor == null
              ? null
              : WidgetStatePropertyAll(backgroundColor),
          foregroundColor: foregroundColor == null
              ? null
              : WidgetStatePropertyAll(foregroundColor),
          iconColor: foregroundColor == null
              ? null
              : WidgetStatePropertyAll(foregroundColor),
        ),
        child: label,
      );

  @override
  Widget toButton() => backgroundColor != null
      ? IconButton.filled(
          onPressed: action,
          style: ButtonStyle(
            backgroundColor: WidgetStatePropertyAll(backgroundColor),
            foregroundColor: WidgetStatePropertyAll(foregroundColor),
          ),
          icon: icon ?? const SizedBox.shrink(),
        )
      : IconButton(
          tooltip: label != null
              ? (label is Text ? (label as Text).data : null)
              : null,
          onPressed: action,
          icon: icon ?? const SizedBox.shrink(),
        );

  @override
  PopupMenuItem toPopupMenuItem({bool useIcons = false}) {
    return PanelMenuItem(
      opensPage: opensPage,
      onTap: action,
      enabled: action != null,
      height: AppPageLayout.toolbarHeight,
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
      child: Builder(
        builder: (context) {
          // Une ligne blanche garde le rouge d'une suppression.
          final resolvedForegroundColor =
              PanelRow.focusedOf(context) && foregroundColor == null
                  ? AppColors.background
                  : _resolveForegroundColor(context);

          final child = Row(children: [
            if (useIcons) ...[
              SizedBox.square(dimension: AppMotion.iconGrid, child: icon),
              const SizedBox(width: AppSpacing.sm),
            ],
            if (label != null) Expanded(child: label!),
            if (selected) ...[
              const SizedBox(width: AppSpacing.sm),
              Icon(AppIcons.watched,
                  size: AppMotion.iconGrid, color: resolvedForegroundColor),
            ],
          ]);

          return IconTheme(
            data: IconThemeData(color: resolvedForegroundColor),
            child: DefaultTextStyle.merge(
              style: TextStyle(color: resolvedForegroundColor),
              child: child,
            ),
          );
        },
      ),
    );
  }

  @override
  Widget toLabel() {
    return label ?? const Text("Empty");
  }

  @override
  Widget toListItem(BuildContext context,
      {bool useIcons = false, bool shouldPop = true}) {
    final foregroundColor = _resolveForegroundColor(context);
    final background = _resolveBackgroundColor(context);
    return ElevatedButton(
      autofocus:
          AdaptiveLayout.inputDeviceOf(context) == InputDevice.dPad && selected,
      style: ButtonStyle(
        backgroundColor: WidgetStatePropertyAll(background),
        padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: AppSpacing.sm)),
        shape: const WidgetStatePropertyAll(
            RoundedRectangleBorder(borderRadius: AppRadii.controlBorder)),
        minimumSize:
            const WidgetStatePropertyAll(Size(0, AppPageLayout.toolbarHeight)),
        elevation: const WidgetStatePropertyAll(0),
        foregroundColor: WidgetStatePropertyAll(foregroundColor),
        iconColor: WidgetStatePropertyAll(foregroundColor),
      ),
      onPressed: action == null
          ? null
          : () {
              if (shouldPop) {
                Navigator.of(context).pop();
              }
              action?.call();
            },
      child: useIcons
          ? Builder(
              builder: (context) {
                return IconTheme(
                  data: IconThemeData(color: foregroundColor),
                  child: Row(
                    children: [
                      if (icon != null) icon!,
                      const SizedBox(width: 8),
                      if (label != null) Flexible(child: label!),
                    ],
                  ),
                );
              },
            )
          : DefaultTextStyle.merge(
              style: TextStyle(color: foregroundColor),
              child: label ?? const SizedBox.shrink(),
            ),
    );
  }

  @override
  Widget toGroupButton(BuildContext context,
      {required bool useIcons, required bool shouldPop}) {
    final backgroundColor = selected
        ? Theme.of(context).colorScheme.primaryContainer
        : Theme.of(context).colorScheme.surfaceContainer;
    final foregroundColor = selected
        ? Theme.of(context).colorScheme.onPrimaryContainer
        : Theme.of(context).colorScheme.onSurface;

    final labelWidget = label ?? const Text("");
    final textStyle = Theme.of(context)
            .textTheme
            .bodyLarge
            ?.copyWith(color: foregroundColor, fontWeight: FontWeight.bold) ??
        TextStyle(
          color: foregroundColor,
          fontWeight: FontWeight.bold,
        );
    return Builder(
      builder: (buttonContext) {
        return FocusButton(
          onTap: () {
            if (shouldPop) {
              Navigator.of(context).pop();
            }
            action?.call();
          },
          onFocusChanged: (focus) {
            if (focus) {
              buttonContext.ensureVisible(
                alignment: 0,
                onlyNearest: true,
              );
            }
          },
          child: Container(
            decoration: BoxDecoration(
              color: backgroundColor,
              borderRadius: BorderRadius.circular(8),
            ),
            alignment: Alignment.center,
            constraints: const BoxConstraints(minHeight: 40, minWidth: 60),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: DefaultTextStyle(
              style: textStyle,
              child: labelWidget,
            ),
          ),
        );
      },
    );
  }
}

extension ItemActionExtension on List<ItemAction> {
  List<PopupMenuEntry> popupMenuItems({bool useIcons = false}) =>
      map((e) => e.toPopupMenuItem(useIcons: useIcons))
          .whereNotIndexed(
              (index, element) => (index == 0 && element is PopupMenuDivider))
          .toList();

  List<Widget> menuItemButtonItems() => map((e) => e.toMenuItemButton())
      .whereNotIndexed((index, element) => (index == 0 && element is Divider))
      .toList();

  List<Widget> listTileItems(BuildContext context,
      {bool useIcons = false, bool shouldPop = true}) {
    return map((e) =>
            e.toListItem(context, useIcons: useIcons, shouldPop: shouldPop))
        .whereNotIndexed((index, element) => (index == 0 && element is Divider))
        .toList();
  }

  List<Widget> groupButtons(BuildContext context,
      {bool useIcons = false, bool shouldPop = true}) {
    return map((e) =>
            e.toGroupButton(context, useIcons: useIcons, shouldPop: shouldPop))
        .whereNotIndexed((index, element) => (index == 0 && element is Divider))
        .toList();
  }
}
