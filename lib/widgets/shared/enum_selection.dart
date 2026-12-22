import 'package:flutter/material.dart';

import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/widgets/shared/anchored_popover.dart';
import 'package:kinos/widgets/shared/ensure_visible.dart';
import 'package:kinos/widgets/shared/item_actions.dart';

class EnumBox<T> extends StatefulWidget {
  final String? current;
  final Widget? currentWidget;
  final bool autoFocus;
  final List<ItemAction> Function(BuildContext context) itemBuilder;
  final Function(bool focused)? onFocusChanged;

  const EnumBox({
    this.current,
    this.currentWidget,
    this.autoFocus = false,
    required this.itemBuilder,
    this.onFocusChanged,
    super.key,
  }) : assert(current != null || currentWidget != null,
            "At least one of 'current' or 'currentWidget' must be provided");

  @override
  State<EnumBox<T>> createState() => _EnumBoxState<T>();
}

class _EnumBoxState<T> extends State<EnumBox<T>> {
  // Champ d'état : le popover doit rester rattaché au même contrôleur si ce
  // widget se reconstruit (ex. valeur courante changée ailleurs) pendant
  // qu'il est ouvert.
  final _controller = AnchoredPopoverController();
  bool _hovered = false;

  List<PopoverOption> _options(List<ItemAction> items) {
    return items.whereType<ItemActionButton>().map((item) {
      return PopoverOption(
        content: item.label ?? const SizedBox.shrink(),
        selected: item.selected,
        onSelect: () => item.action?.call(),
      );
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final items = widget.itemBuilder(context);
    final opens = items.length > 1;
    final style = AppSettings.label
        .copyWith(color: opens ? AppColors.textPrimary : AppSettings.soft);
    final value = widget.currentWidget != null
        ? DefaultTextStyle.merge(style: style, child: widget.currentWidget!)
        : Text(widget.current ?? '',
            maxLines: 1, overflow: TextOverflow.ellipsis, style: style);
    if (!opens) {
      return Align(
          alignment: AlignmentDirectional.centerEnd,
          widthFactor: 1,
          heightFactor: 1,
          child: value);
    }
    return Align(
      alignment: AlignmentDirectional.centerEnd,
      widthFactor: 1,
      heightFactor: 1,
      child: AnchoredPopover(
        controller: _controller,
        preferredDirection: AxisDirection.down,
        alignEnd: true,
        gap: AppSpacing.xxs,
        popoverBuilder: (context, close) => PopoverOptionList(
          onSelected: close,
          options: _options(items),
        ),
        child: Focus(
          canRequestFocus: false,
          skipTraversal: true,
          onFocusChange: widget.onFocusChanged ??
              (focused) {
                if (focused) context.ensureVisible();
              },
          child: FocusRing(
            autofocus: widget.autoFocus,
            borderRadius: AppMaterial.pill,
            onActivate: _controller.toggle,
            child: MouseRegion(
              onEnter: (_) => setState(() => _hovered = true),
              onExit: (_) => setState(() => _hovered = false),
              child: AnimatedContainer(
                duration: AppMotion.enabled(context)
                    ? AppDurations.hover
                    : Duration.zero,
                padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md, vertical: AppSpacing.xs),
                decoration: BoxDecoration(
                  borderRadius: AppMaterial.pill,
                  color: _hovered ? AppWindow.fillHover : AppWindow.fill,
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Flexible(child: value),
                  const SizedBox(width: AppSpacing.xxs),
                  Icon(Icons.keyboard_arrow_down_rounded,
                      size: AppDetailLayout.popoverCheckSize,
                      color: AppSettings.soft),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class EnumSelection<T> extends StatelessWidget {
  final Widget label;
  final String current;
  final Widget? currentWidget;
  final List<ItemAction> Function(BuildContext context) itemBuilder;
  const EnumSelection({
    super.key,
    required this.label,
    required this.current,
    this.currentWidget,
    required this.itemBuilder,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      textStyle: Theme.of(context).textTheme.titleMedium,
      child: SizedBox(
        width: double.infinity,
        child: Wrap(
          spacing: 12,
          runSpacing: 12,
          alignment: WrapAlignment.spaceBetween,
          runAlignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            DefaultTextStyle.merge(
              style: AppSettings.label,
              child: label,
            ),
            EnumBox(
                current: current,
                currentWidget: currentWidget,
                itemBuilder: itemBuilder),
          ].toList(),
        ),
      ),
    );
  }
}
