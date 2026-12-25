// ignore_for_file: public_member_api_docs, sort_constructors_first
import 'dart:async';

import 'package:flutter/material.dart';

import 'package:collection/collection.dart';

import 'package:kinos/util/adaptive_layout/adaptive_layout.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/theme/app_icons.dart';
import 'package:kinos/widgets/shared/glass_panel.dart';

abstract class ItemAction {
  PopupMenuEntry toPopupMenuItem({bool useIcons = false});
  Widget toListItem(BuildContext context,
      {bool useIcons = false, bool shouldPop = true});
  Widget toButton();
}

class ItemActionDivider extends ItemAction {
  @override
  PopupMenuEntry toPopupMenuItem({bool useIcons = false}) =>
      const PopupMenuDivider(height: 3);

  @override
  Widget toListItem(BuildContext context,
          {bool useIcons = false, bool shouldPop = true}) =>
      const Divider();

  @override
  Widget toButton() => const VerticalDivider();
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
}

extension ItemActionExtension on List<ItemAction> {
  List<PopupMenuEntry> popupMenuItems({bool useIcons = false}) =>
      map((e) => e.toPopupMenuItem(useIcons: useIcons))
          .whereNotIndexed(
              (index, element) => (index == 0 && element is PopupMenuDivider))
          .toList();

  List<Widget> listTileItems(BuildContext context,
      {bool useIcons = false, bool shouldPop = true}) {
    return map((e) =>
            e.toListItem(context, useIcons: useIcons, shouldPop: shouldPop))
        .whereNotIndexed((index, element) => (index == 0 && element is Divider))
        .toList();
  }
}
