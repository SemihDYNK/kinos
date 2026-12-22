import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:kinos/util/motion_input.dart';
import 'package:kinos/screens/shared/flat_button.dart';
import 'package:kinos/theme.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/widgets/navigation_scaffold/components/navigation_body.dart';
import 'package:kinos/widgets/shared/poster_halo.dart';

final acceptKeys = {
  LogicalKeyboardKey.enter,
  LogicalKeyboardKey.accept,
  LogicalKeyboardKey.select,
  LogicalKeyboardKey.gameButtonA,
  LogicalKeyboardKey.space,
};

class FocusProvider extends InheritedWidget {
  final bool hasFocus;
  final bool autoFocus;

  const FocusProvider({
    super.key,
    this.hasFocus = false,
    this.autoFocus = false,
    required super.child,
  });

  static bool of(BuildContext context) {
    final widget = context.dependOnInheritedWidgetOfExactType<FocusProvider>();
    return widget?.hasFocus ?? false;
  }

  static bool autoFocusOf(BuildContext context) {
    final widget = context.dependOnInheritedWidgetOfExactType<FocusProvider>();
    return widget?.autoFocus ?? false;
  }

  @override
  bool updateShouldNotify(FocusProvider oldWidget) {
    return oldWidget.hasFocus != hasFocus;
  }
}

class FocusButton extends StatefulWidget {
  final Widget? child;
  final bool autoFocus;
  final FocusNode? focusNode;
  final List<Widget> focusedOverlays;
  final List<Widget> overlays;
  final Function(bool value)? onHover;
  final Function()? onTap;
  final Function()? onLongPress;
  final Function(TapDownDetails)? onSecondaryTapDown;
  final bool darkOverlay;
  final bool visualizeFocus;
  final bool forceFocusOutline;
  final bool focusableOverlays;
  final bool posterMotion;
  final Function(bool focus)? onFocusChanged;
  final BorderRadiusGeometry? borderRadius;
  final KeyEventResult Function(FocusNode node, KeyEvent event)? onKeyEvent;

  const FocusButton({
    this.child,
    this.autoFocus = false,
    this.focusNode,
    this.focusedOverlays = const [],
    this.overlays = const [],
    this.onHover,
    this.onTap,
    this.onLongPress,
    this.onSecondaryTapDown,
    this.darkOverlay = true,
    this.visualizeFocus = true,
    this.forceFocusOutline = false,
    this.focusableOverlays = false,
    this.posterMotion = false,
    this.onFocusChanged,
    this.borderRadius,
    this.onKeyEvent,
    super.key,
  });

  @override
  State<FocusButton> createState() => FocusButtonState();
}

class FocusButtonState extends State<FocusButton> {
  late FocusNode focusNode = widget.focusNode ?? FocusNode();
  final _bounce = GlobalKey<PressBounceState>();

  /// Jaquette : rebond au clic avant d'ouvrir la fiche (cf. [PressBounce]).
  void _tap() {
    final tap = widget.onTap;
    if (tap == null) return;
    final bounce = widget.posterMotion ? _bounce.currentState : null;
    bounce == null ? tap() : bounce.trigger(tap);
  }

  /// Le focus est arrivé à la souris : il attend une touche pour se montrer.
  bool _quiet = false;

  ValueNotifier<bool> onHover = ValueNotifier(false);
  Timer? _longPressTimer;
  bool _longPressTriggered = false;
  bool _keyDownActive = false;

  static const Duration _kLongPressTimeout = Duration(milliseconds: 500);

  KeyEventResult _handleKey(FocusNode node, KeyEvent event) {
    if (!node.hasFocus || (widget.focusableOverlays && !node.hasPrimaryFocus)) {
      return KeyEventResult.ignored;
    }

    if (widget.onKeyEvent != null) {
      final result = widget.onKeyEvent!(node, event);
      if (result == KeyEventResult.handled) return result;
    }

    if (acceptKeys.contains(event.logicalKey)) {
      if (event is KeyDownEvent) {
        if (_keyDownActive) return KeyEventResult.ignored;
        _keyDownActive = true;
        _startLongPressTimer();
      } else if (event is KeyUpEvent) {
        if (!_keyDownActive) return KeyEventResult.ignored;
        if (_longPressTriggered) {
          _resetKeyState();

          return KeyEventResult.ignored;
        }
        _cancelLongPressTimer();
        _keyDownActive = false;
        _tap();
      }
    }
    return KeyEventResult.ignored;
  }

  void _startLongPressTimer() {
    _longPressTriggered = false;
    _longPressTimer?.cancel();
    _longPressTimer = Timer(_kLongPressTimeout, () {
      _longPressTriggered = true;
      widget.onLongPress?.call();
      _resetKeyState();
    });
  }

  void _cancelLongPressTimer() {
    _longPressTimer?.cancel();
    _longPressTimer = null;
  }

  void _resetKeyState() {
    _cancelLongPressTimer();
    _keyDownActive = false;
    _longPressTriggered = false;
  }

  @override
  void dispose() {
    _resetKeyState();
    if (lastMainFocus == focusNode) {
      lastMainFocus = null;
    }
    if (widget.focusNode == null) {
      focusNode.dispose();
    }
    super.dispose();
  }

  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (widget.autoFocus && !focusNode.hasFocus) {
        focusNode.requestFocus();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    if (widget.onTap == null &&
        widget.onLongPress == null &&
        widget.onSecondaryTapDown == null) {
      return widget.child ?? const SizedBox.shrink();
    }
    if (_quiet && MotionInputBoundary.keyboardOf(context)) {
      _quiet = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && focusNode.hasFocus) onHover.value = true;
      });
    }
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (event) => onHover.value = true,
      onExit: (event) {
        onHover.value = focusNode.hasFocus && !_quiet;
        if (widget.onHover != null) {
          widget.onHover?.call(false);
        }
      },
      onHover:
          widget.onHover != null ? (event) => widget.onHover?.call(true) : null,
      child: Focus(
        focusNode: focusNode,
        autofocus: widget.autoFocus,
        canRequestFocus: widget.onTap != null ||
            widget.onLongPress != null ||
            widget.onSecondaryTapDown != null,
        skipTraversal: widget.onTap == null &&
            widget.onLongPress == null &&
            widget.onSecondaryTapDown != null,
        onFocusChange: (value) {
          widget.onFocusChanged?.call(value);
          if (value) {
            lastMainFocus = focusNode;
          }
          _quiet = value && MotionInputBoundary.pointerLast(context);
          onHover.value = value && !_quiet;
          if (_quiet) setState(() {});
        },
        onKeyEvent: _handleKey,
        child: ExcludeFocus(
          excluding: !widget.focusableOverlays,
          child: ValueListenableBuilder(
            valueListenable: onHover,
            builder: (context, value, child) {
              final hasFocus = widget.forceFocusOutline ? true : value;
              if (!widget.posterMotion) return _surface(context, hasFocus);
              final hover = PosterHoverMotion(
                active: hasFocus,
                builder: (context, reveal) =>
                    _surface(context, hasFocus, reveal: reveal),
              );
              return widget.onTap == null
                  ? hover
                  : PressBounce(key: _bounce, child: hover);
            },
          ),
        ),
      ),
    );
  }

  Widget _surface(BuildContext context, bool hasFocus, {double reveal = 1}) {
    return AnimatedContainer(
      duration: widget.posterMotion
          ? Duration.zero
          : const Duration(milliseconds: 200),
      curve: Curves.easeInOut,
      clipBehavior: Clip.hardEdge,
      decoration: BoxDecoration(
        borderRadius: widget.borderRadius ?? KinosTheme.smallShape.borderRadius,
        boxShadow: posterFocusGlow(widget.posterMotion &&
            widget.visualizeFocus &&
            (widget.forceFocusOutline || focusNode.hasFocus)),
      ),
      foregroundDecoration: BoxDecoration(
        borderRadius: widget.borderRadius ?? KinosTheme.smallShape.borderRadius,
        color:
            !widget.posterMotion && widget.darkOverlay && widget.visualizeFocus
                ? Theme.of(context)
                    .colorScheme
                    .primaryFixedDim
                    .withValues(alpha: hasFocus ? 0.10 : 0.0)
                : null,
        border: widget.visualizeFocus
            ? Border.all(
                width: widget.posterMotion
                    ? context.tokens.density.focusWidth
                    : hasFocus
                        ? 3.5
                        : 2,
                color: widget.posterMotion
                    ? (widget.forceFocusOutline || focusNode.hasFocus)
                        ? AppColors.focus
                        : Colors.transparent
                    : Theme.of(context)
                        .colorScheme
                        .primary
                        .withValues(alpha: hasFocus ? 1 : 0.0),
              )
            : null,
      ),
      child: FlatButton(
        canRequestFocus: false,
        onTap: widget.onTap == null ? null : _tap,
        onSecondaryTapDown: widget.onSecondaryTapDown,
        onLongPress: widget.onLongPress,
        child: widget.posterMotion
            ? PosterActive(
                active: hasFocus, child: widget.child ?? const SizedBox())
            : widget.child,
        overlays: [
          if (widget.overlays.isNotEmpty) ...widget.overlays,
          if (widget.focusedOverlays.isNotEmpty)
            Positioned.fill(
              child: widget.posterMotion
                  ? ExcludeFocus(
                      excluding: !hasFocus,
                      child: IgnorePointer(
                        ignoring: !hasFocus,
                        child: Opacity(
                          opacity: reveal.clamp(0.0, 1.0),
                          child: Transform.scale(
                            scale: AppMotion.posterActionScale +
                                (1 - AppMotion.posterActionScale) * reveal,
                            child: Stack(children: widget.focusedOverlays),
                          ),
                        ),
                      ),
                    )
                  : AnimatedOpacity(
                      opacity: hasFocus ? 1 : 0,
                      duration: const Duration(milliseconds: 250),
                      child: Stack(children: widget.focusedOverlays),
                    ),
            ),
        ],
      ),
    );
  }
}
