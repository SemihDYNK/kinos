import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/widgets/shared/anchored_popover.dart';
import 'package:kinos/widgets/shared/item_actions.dart';

/// Un réglage de la demande : une ligne en gélule, le nom à gauche, la valeur
/// à droite. Sa liste s'ouvre dessous ; Échap ou la flèche gauche la referme
/// et rend le focus à la ligne. Une seule valeur : la ligne est inerte.
class SeerrOptionRow extends StatefulWidget {
  final String label;
  final String value;
  final Widget? valueWidget;

  /// Plusieurs choix à la suite : la liste reste ouverte.
  final bool multiple;
  final List<ItemAction> Function(BuildContext context) itemBuilder;

  const SeerrOptionRow({
    required this.label,
    required this.value,
    this.valueWidget,
    this.multiple = false,
    required this.itemBuilder,
    super.key,
  });

  @override
  State<SeerrOptionRow> createState() => _SeerrOptionRowState();
}

class _SeerrOptionRowState extends State<SeerrOptionRow> {
  final _controller = AnchoredPopoverController();
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final items = widget.itemBuilder(context);
    final open = items.length > 1 ? _controller.toggle : null;
    return AnchoredPopover(
      controller: _controller,
      preferredDirection: AxisDirection.down,
      alignEnd: true,
      gap: AppSpacing.xs,
      popoverBuilder: (context, close) => CallbackShortcuts(
        bindings: {const SingleActivator(LogicalKeyboardKey.arrowLeft): close},
        child: PopoverOptionList(
          options: [
            for (final item in items.whereType<ItemActionButton>())
              PopoverOption(
                content: item.label ?? const SizedBox.shrink(),
                selected: item.selected,
                onSelect: () {
                  item.action?.call();
                  if (!widget.multiple) close();
                },
              ),
          ],
        ),
      ),
      child: Semantics(
        button: open != null,
        child: FocusRing(
          borderRadius: AppPanel.rowRadius,
          onActivate: open,
          child: ExcludeFocus(
            child: InkWell(
              borderRadius: AppPanel.rowRadius,
              onTap: open,
              onHover: (value) => setState(() => _hovered = value),
              child: Ink(
                padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md, vertical: AppSpacing.sm),
                decoration: BoxDecoration(
                  borderRadius: AppPanel.rowRadius,
                  color: _hovered && open != null
                      ? AppWindow.fillHover
                      : AppWindow.fill,
                ),
                child: Row(children: [
                  Text(widget.label, style: AppTypography.cardTitle),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: widget.valueWidget ??
                          Text(widget.value,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppWindow.secondary),
                    ),
                  ),
                  if (open != null) ...[
                    const SizedBox(width: AppSpacing.xs),
                    const Icon(Icons.keyboard_arrow_down_rounded,
                        size: AppSpacing.lg),
                  ],
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
