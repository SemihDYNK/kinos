import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/screens/settings/rows/settings_target.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/util/adaptive_layout/adaptive_layout.dart';
import 'package:kinos/util/motion_input.dart';
import 'package:kinos/widgets/shared/anchored_popover.dart';

/// Un choix proposé par une ligne de réglage.
class SettingOption {
  const SettingOption(this.label, this.onSelect,
      {this.selected = false, this.hint});
  final String label;
  final String? hint;
  final bool selected;
  final VoidCallback onSelect;
}

enum _Kind { action, choice, toggle, stepper, block }

/// Un réglage, décrit une seule fois : la page l'affiche, la recherche le
/// retrouve par [label], [hint] et [words].
class SettingRow extends ConsumerStatefulWidget {
  /// Une action, ou une valeur qui s'ouvre ailleurs.
  const SettingRow(
      {required this.label,
      this.hint,
      this.words = '',
      this.value,
      this.dot,
      this.danger = false,
      this.muted = false,
      this.trailing,
      this.onTap,
      this.onMove,
      this.menu = const [],
      super.key})
      : _kind = _Kind.action,
        options = const [],
        multiple = false,
        on = false,
        onChanged = null,
        onAdjust = null,
        child = null;

  /// Un choix dans un petit menu ancré sous la ligne.
  const SettingRow.choice(
      {required this.label,
      required this.options,
      this.hint,
      this.words = '',
      this.value,
      this.dot,
      this.multiple = false,
      super.key})
      : _kind = _Kind.choice,
        menu = const [],
        danger = false,
        muted = false,
        trailing = null,
        onTap = null,
        onMove = null,
        on = false,
        onChanged = null,
        onAdjust = null,
        child = null;

  const SettingRow.toggle(
      {required this.label,
      required this.on,
      required this.onChanged,
      this.hint,
      this.words = '',
      this.trailing,
      this.onMove,
      this.menu = const [],
      super.key})
      : _kind = _Kind.toggle,
        value = null,
        dot = null,
        danger = false,
        muted = !on,
        onTap = null,
        options = const [],
        multiple = false,
        onAdjust = null,
        child = null;

  /// − et + ; flèches gauche et droite au clavier.
  const SettingRow.stepper(
      {required this.label,
      required String this.value,
      required ValueChanged<int> this.onAdjust,
      this.hint,
      this.words = '',
      super.key})
      : _kind = _Kind.stepper,
        menu = const [],
        dot = null,
        danger = false,
        muted = false,
        trailing = null,
        onTap = null,
        onMove = null,
        options = const [],
        multiple = false,
        on = false,
        onChanged = null,
        child = null;

  /// Un réglage qui se montre lui-même (choix sur image, aperçu).
  const SettingRow.block(
      {required this.label,
      required Widget this.child,
      this.words = '',
      super.key})
      : _kind = _Kind.block,
        menu = const [],
        hint = null,
        value = null,
        dot = null,
        danger = false,
        muted = false,
        trailing = null,
        onTap = null,
        onMove = null,
        options = const [],
        multiple = false,
        on = false,
        onChanged = null,
        onAdjust = null;

  final _Kind _kind;
  final String label;
  final String? hint;
  final String words;
  final String? value;

  /// Pastille devant la valeur : verte si relié, éteinte sinon.
  final bool? dot;
  final bool danger;
  final bool muted;
  final Widget? trailing;
  final VoidCallback? onTap;

  /// Alt + flèche haut (-1) ou bas (1).
  final ValueChanged<int>? onMove;
  final List<SettingOption> options;

  /// Les autres actions de la ligne, derrière trois points à côté d'elle.
  final List<SettingOption> menu;
  final bool multiple;
  final bool on;
  final ValueChanged<bool>? onChanged;
  final ValueChanged<int>? onAdjust;
  final Widget? child;

  bool get isBlock => _kind == _Kind.block;

  /// Ce que la ligne affiche à droite, aussi montré par la recherche.
  String get shownValue => switch (_kind) {
        _Kind.toggle => on ? 'Activé' : 'Désactivé',
        _Kind.choice => value ??
            options.where((o) => o.selected).map((o) => o.label).join(', '),
        _ => value ?? '',
      };

  @override
  ConsumerState<SettingRow> createState() => _SettingRowState();
}

class _AdjustIntent extends Intent {
  const _AdjustIntent(this.step);
  final int step;
}

class _MoveIntent extends Intent {
  const _MoveIntent(this.step);
  final int step;
}

class _SettingRowState extends ConsumerState<SettingRow> {
  final _node = FocusNode();
  final _menu = AnchoredPopoverController();
  bool _hasFocus = false;
  bool _hovered = false;
  bool _open = false;

  /// La souris est sur la ligne, ou le clavier dans la ligne : ses autres
  /// actions se montrent.
  bool _over = false;
  bool _within = false;
  SettingsTarget? _shown;
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    _node.dispose();
    super.dispose();
  }

  void _activate() {
    switch (widget._kind) {
      case _Kind.action:
        widget.onTap?.call();
      case _Kind.choice:
        _menu.toggle();
      case _Kind.toggle:
        widget.onChanged?.call(!widget.on);
      case _Kind.stepper || _Kind.block:
        break;
    }
  }

  /// La recherche a mené ici : la ligne vient dans la vue et s'éclaire.
  void _show(SettingsTarget target) {
    _shown = target;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final node =
          widget.isBlock ? _node.traversalDescendants.firstOrNull : _node;
      node?.requestFocus();
      Scrollable.ensureVisible(context,
          alignment: .3,
          duration: AppMotion.enabled(context)
              ? AppDurations.pillSlide
              : Duration.zero,
          curve: AppMotion.easeOut);
      _timer?.cancel();
      _timer = Timer(AppDurations.settingsSpot, () {
        if (!mounted) return;
        final current = ref.read(settingsTargetProvider.notifier);
        if (identical(current.state, target)) current.state = null;
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final page = SettingsPageScope.of(context);
    final target = ref.watch(settingsTargetProvider);
    final lit =
        target != null && target.page == page && target.label == widget.label;
    if (lit && !identical(_shown, target)) _show(target);

    if (widget.isBlock) {
      return Focus(
        focusNode: _node,
        canRequestFocus: false,
        skipTraversal: true,
        child: widget.child!,
      );
    }
    final keyboard = MotionInputBoundary.keyboardOf(context) ||
        !MotionInputBoundary.pointerLast(context);
    final row = _surface(context, focused: _hasFocus && keyboard, lit: lit);
    if (widget._kind == _Kind.choice) {
      return _popover(row, widget.options, widget.multiple);
    }
    if (widget.menu.isEmpty) return row;
    final reveal = _over ||
        (_within && keyboard) ||
        _open ||
        AdaptiveLayout.inputDeviceOf(context) == InputDevice.touch;
    final line = Row(children: [
      Expanded(child: row),
      _popover(
        FocusRing(
          borderRadius: AppMaterial.pill,
          onActivate: _menu.toggle,
          child: Semantics(
            button: true,
            label: 'Plus d\'actions : ${widget.label}',
            child: AnimatedOpacity(
              opacity: reveal ? 1 : 0,
              duration: AppMotion.enabled(context)
                  ? AppDurations.hover
                  : Duration.zero,
              child: SizedBox.square(
                dimension: AppSettings.stepButton,
                child: Icon(Icons.more_horiz_rounded,
                    size: AppDetailLayout.popoverCheckSize,
                    color: AppSettings.softer),
              ),
            ),
          ),
        ),
        widget.menu,
        false,
      ),
    ]);
    return MouseRegion(
      onEnter: (_) => setState(() => _over = true),
      onExit: (_) => setState(() => _over = false),
      child: Focus(
        canRequestFocus: false,
        skipTraversal: true,
        onFocusChange: (value) => setState(() => _within = value),
        child: line,
      ),
    );
  }

  Widget _popover(Widget child, List<SettingOption> options, bool multiple) =>
      AnchoredPopover(
        controller: _menu,
        alignEnd: true,
        preferredDirection: AxisDirection.down,
        gap: AppSpacing.xxs,
        constraints: const BoxConstraints(
            minWidth: AppSettings.menuWidth,
            maxWidth: AppSettings.menuWidth,
            maxHeight: AppSettings.menuMaxHeight),
        onOpenChanged: (open) => setState(() => _open = open),
        popoverBuilder: (context, close) => PopoverOptionList(
          onSelected: multiple ? null : close,
          options: [
            for (final option in options)
              PopoverOption(
                selected: option.selected,
                // Le menu rend d'abord le focus à la ligne : une fenêtre ouverte
                // par le choix doit pouvoir le prendre ensuite.
                onSelect: multiple
                    ? option.onSelect
                    : () => WidgetsBinding.instance
                        .addPostFrameCallback((_) => option.onSelect()),
                content: option.hint == null
                    ? Text(option.label)
                    : Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(option.label),
                          Text(option.hint!,
                              style: AppSettings.hint
                                  .copyWith(color: AppSettings.softer)),
                        ],
                      ),
              ),
          ],
        ),
        child: child,
      );

  Widget _surface(BuildContext context,
      {required bool focused, required bool lit}) {
    final onAdjust = widget.onAdjust;
    final onMove = widget.onMove;
    final active = widget._kind == _Kind.stepper ||
        widget._kind == _Kind.choice ||
        widget.onTap != null ||
        widget.onChanged != null;
    return Semantics(
      button: widget._kind == _Kind.action && widget.onTap != null,
      toggled: widget._kind == _Kind.toggle ? widget.on : null,
      expanded: widget._kind == _Kind.choice ? _open : null,
      child: FocusableActionDetector(
        focusNode: _node,
        enabled: active,
        mouseCursor:
            active ? SystemMouseCursors.click : SystemMouseCursors.basic,
        onFocusChange: (value) => setState(() => _hasFocus = value),
        onShowHoverHighlight: (value) => setState(() => _hovered = value),
        shortcuts: {
          const SingleActivator(LogicalKeyboardKey.enter):
              const ActivateIntent(),
          const SingleActivator(LogicalKeyboardKey.space):
              const ActivateIntent(),
          const SingleActivator(LogicalKeyboardKey.select):
              const ActivateIntent(),
          if (onAdjust != null) ...{
            const SingleActivator(LogicalKeyboardKey.arrowLeft):
                const _AdjustIntent(-1),
            const SingleActivator(LogicalKeyboardKey.arrowRight):
                const _AdjustIntent(1),
          },
          if (onMove != null) ...{
            const SingleActivator(LogicalKeyboardKey.arrowUp, alt: true):
                const _MoveIntent(-1),
            const SingleActivator(LogicalKeyboardKey.arrowDown, alt: true):
                const _MoveIntent(1),
          },
        },
        actions: {
          ActivateIntent:
              CallbackAction<ActivateIntent>(onInvoke: (_) => _activate()),
          _AdjustIntent: CallbackAction<_AdjustIntent>(
              onInvoke: (intent) => onAdjust?.call(intent.step)),
          _MoveIntent: CallbackAction<_MoveIntent>(
              onInvoke: (intent) => onMove?.call(intent.step)),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: active ? _activate : null,
          child: AnimatedContainer(
            duration:
                AppMotion.enabled(context) ? AppDurations.hover : Duration.zero,
            constraints: const BoxConstraints(minHeight: AppSettings.rowHeight),
            padding: AppSettings.rowPadding,
            decoration: BoxDecoration(
              borderRadius: AppSettings.rowRadius,
              color: focused
                  ? AppColors.focus
                  : _open || lit
                      ? AppSettings.rowOpen
                      : _hovered && active
                          ? AppSettings.rowHover
                          : AppSettings.rowHover.withValues(alpha: 0),
              boxShadow: focused ? AppSettings.focusGlow : null,
            ),
            child: LayoutBuilder(
                builder: (context, constraints) =>
                    _content(context, focused, constraints.maxWidth)),
          ),
        ),
      ),
    );
  }

  Widget _content(BuildContext context, bool focused, double width) {
    final hint = widget.hint;
    final ink = focused
        ? AppSettings.focusInk
        : widget.danger
            ? AppSettings.danger
            : widget.muted && widget.onMove != null
                ? AppSettings.softer
                : AppColors.textPrimary;
    final soft = focused ? AppSettings.focusSoftInk : AppSettings.soft;
    final value = widget.value ??
        (widget._kind == _Kind.choice ? widget.shownValue : null);
    return Row(children: [
      Expanded(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.label, style: AppSettings.label.copyWith(color: ink)),
            if (hint != null && hint.isNotEmpty)
              Text(hint,
                  style: AppSettings.hint.copyWith(
                      color: focused
                          ? AppSettings.focusSoftInk
                          : AppSettings.softer)),
          ],
        ),
      ),
      if (widget._kind == _Kind.stepper) ...[
        const SizedBox(width: AppSpacing.sm),
        _StepButton(
            icon: Icons.remove_rounded,
            label: 'Diminuer',
            color: ink,
            onStep: () => widget.onAdjust!(-1)),
        ConstrainedBox(
          constraints:
              const BoxConstraints(minWidth: AppSettings.stepValueWidth),
          child: Text(value ?? '',
              textAlign: TextAlign.center,
              style: AppSettings.label.copyWith(
                  color: focused ? AppSettings.focusInk : AppSettings.soft,
                  fontFeatures: const [FontFeature.tabularFigures()])),
        ),
        _StepButton(
            icon: Icons.add_rounded,
            label: 'Augmenter',
            color: ink,
            onStep: () => widget.onAdjust!(1)),
      ] else if (value != null && value.isNotEmpty) ...[
        const SizedBox(width: AppSettings.rowGap),
        if (widget.dot != null) ...[
          Container(
            width: AppManagementLayout.statusDotSize,
            height: AppManagementLayout.statusDotSize,
            decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: widget.dot!
                    ? AppSettings.connected
                    : AppSettings.disconnected),
          ),
          const SizedBox(width: AppSpacing.xs),
        ],
        ConstrainedBox(
          constraints: BoxConstraints(maxWidth: width * AppSettings.valueShare),
          child: Text(value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.end,
              style: AppSettings.label.copyWith(color: soft)),
        ),
      ],
      if (widget.trailing != null) ...[
        const SizedBox(width: AppSpacing.xs),
        IconTheme.merge(
            data: IconThemeData(color: ink), child: widget.trailing!),
      ],
      if (widget._kind == _Kind.choice ||
          (widget._kind == _Kind.action &&
              widget.onTap != null &&
              widget.trailing == null &&
              !widget.danger)) ...[
        const SizedBox(width: AppSpacing.xxs),
        Icon(
            widget._kind == _Kind.choice
                ? Icons.keyboard_arrow_down_rounded
                : Icons.chevron_right_rounded,
            size: AppDetailLayout.popoverCheckSize,
            color: soft),
      ],
      if (widget._kind == _Kind.toggle) ...[
        const SizedBox(width: AppSettings.rowGap),
        SettingSwitch(on: widget.on, focused: focused),
      ],
    ]);
  }
}

/// L'interrupteur des réglages, dans une ligne qui porte le focus.
class SettingSwitch extends StatelessWidget {
  const SettingSwitch({required this.on, this.focused = false, super.key});
  final bool on;
  final bool focused;

  @override
  Widget build(BuildContext context) {
    final duration =
        AppMotion.enabled(context) ? AppDurations.selection : Duration.zero;
    const knob = AppSettings.switchInset * 2; // marge du haut et du bas
    return AnimatedContainer(
      duration: duration,
      width: AppSettings.switchSize.width,
      height: AppSettings.switchSize.height,
      padding: const EdgeInsets.all(AppSettings.switchInset),
      decoration: BoxDecoration(
        borderRadius: AppMaterial.pill,
        color: on
            ? (focused ? AppSettings.focusInk : AppColors.textPrimary)
            : (focused ? AppSettings.switchOffFocused : AppSettings.switchOff),
      ),
      child: AnimatedAlign(
        duration: duration,
        curve: AppMotion.easeOut,
        alignment: on ? Alignment.centerRight : Alignment.centerLeft,
        child: AnimatedContainer(
          duration: duration,
          width: AppSettings.switchSize.height - knob,
          height: AppSettings.switchSize.height - knob,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: on
                ? (focused ? AppColors.focus : AppSettings.focusInk)
                : (focused
                    ? AppSettings.switchKnobFocused
                    : AppSettings.switchKnob),
          ),
        ),
      ),
    );
  }
}

/// Un pas au clic, puis en continu tant que le bouton est tenu. Hors du
/// parcours au clavier : les flèches de la ligne le font.
class _StepButton extends StatefulWidget {
  const _StepButton(
      {required this.icon,
      required this.label,
      required this.color,
      required this.onStep});
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onStep;

  @override
  State<_StepButton> createState() => _StepButtonState();
}

class _StepButtonState extends State<_StepButton> {
  static const _wait = Duration(milliseconds: 400);
  static const _pace = Duration(milliseconds: 60);
  Timer? _timer;

  void _start() {
    widget.onStep();
    _timer?.cancel();
    _timer = Timer(
        _wait, () => _timer = Timer.periodic(_pace, (_) => widget.onStep()));
  }

  void _stop() => _timer?.cancel();

  @override
  void dispose() {
    _stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: widget.label,
        onTap: widget.onStep,
        excludeSemantics: true,
        child: Listener(
          onPointerDown: (event) {
            if (event.buttons == kPrimaryButton) _start();
          },
          onPointerUp: (_) => _stop(),
          onPointerCancel: (_) => _stop(),
          child: Material(
            type: MaterialType.transparency,
            child: InkResponse(
              canRequestFocus: false,
              radius: AppSettings.stepButton / 2,
              onTap: () {},
              child: SizedBox.square(
                dimension: AppSettings.stepButton,
                child: Icon(widget.icon,
                    size: AppDetailLayout.popoverCheckSize,
                    color: widget.color),
              ),
            ),
          ),
        ),
      );
}
