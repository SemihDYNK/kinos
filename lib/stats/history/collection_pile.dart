import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'package:kinos/theme/app_theme.dart';

/// Une pile ouverte sur place : ses tickets quittent la case et se déplient
/// sur la grille floutée. Un clic à côté, Échap ou [PileSpreadState.close]
/// les y remettent.
class PileSpread extends StatefulWidget {
  const PileSpread({
    required this.origin,
    required this.title,
    required this.count,
    required this.padding,
    required this.itemCount,
    required this.itemBuilder,
    required this.onClosed,
    super.key,
  });

  /// La case de la pile, dans le repère de la page.
  final Rect origin;
  final String title;
  final String count;

  /// Les marges de la page ; [EdgeInsets.top] laisse la capsule du haut.
  final EdgeInsets padding;
  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;

  /// Les tickets sont revenus dans la case.
  final VoidCallback onClosed;

  @override
  State<PileSpread> createState() => PileSpreadState();
}

class PileSpreadState extends State<PileSpread>
    with SingleTickerProviderStateMixin {
  late final _spread =
      AnimationController(vsync: this, duration: AppDurations.pageSwap);
  late final _curve = CurvedAnimation(
      parent: _spread,
      curve: AppMotion.enterCurve,
      reverseCurve: AppMotion.enterCurve.flipped);
  final _scroll = ScrollController();
  var _started = false;
  var _closing = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (AppMotion.enabled(context)) {
      _spread.forward();
    } else {
      _spread.value = 1;
    }
  }

  Future<void> close() async {
    if (_closing) return;
    _closing = true;
    if (AppMotion.enabled(context)) await _spread.reverse().orCancel;
    if (mounted) widget.onClosed();
  }

  @override
  void dispose() {
    _curve.dispose();
    _spread.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return LayoutBuilder(builder: (context, box) {
      final size = widget.origin.size;
      final padding = widget.padding;
      const gap = AppSpacing.md;
      const line = AppSpacing.lg;
      final room = box.maxWidth - padding.horizontal;
      final columns = math.max(1, ((room + gap) / (size.width + gap)).floor());
      final used = math.min(columns, widget.itemCount);
      final rows = (widget.itemCount / columns).ceil();
      final width = used * size.width + (used - 1) * gap;
      final height = rows * size.height + (rows - 1) * line;
      // Le titre au-dessus des tickets, l'ensemble au milieu quand il tient.
      const head = AppSpacing.xxl;
      final free = box.maxHeight - padding.top - head - height - AppSpacing.xxl;
      final first = padding.top + math.max(0.0, free / 2) + head;
      final left = padding.left + math.max(0.0, (room - width) / 2);
      final content = math.max(box.maxHeight, first + height + AppSpacing.xxl);
      Rect target(int i) =>
          Offset(left + (i % columns) * (size.width + gap),
              first + (i ~/ columns) * (size.height + line)) &
          size;

      return AnimatedBuilder(
        animation: _curve,
        builder: (context, _) {
          final t = _curve.value;
          final shift = _scroll.hasClients ? _scroll.offset : 0.0;
          final home = widget.origin.shift(Offset(0, shift));
          // Dans la case, les tickets sont en pile.
          Rect start(int i) => home.shift(Offset(
              AppHistoryLayout.pilePeek * math.min(i, 2) / 2,
              -AppHistoryLayout.pileLift * math.min(i, 2)));
          return Stack(children: [
            Positioned.fill(
              child: ClipRect(
                child: BackdropFilter(
                  filter: ui.ImageFilter.blur(
                      sigmaX: AppGlass.blur * t, sigmaY: AppGlass.blur * t),
                  child: ColoredBox(
                      color: AppColors.scrim
                          .withValues(alpha: AppHistoryLayout.pileScrim * t)),
                ),
              ),
            ),
            Positioned.fill(
              child: SingleChildScrollView(
                controller: _scroll,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: close,
                  child: SizedBox(
                    height: content,
                    child: Stack(clipBehavior: Clip.none, children: [
                      Positioned(
                        left: left,
                        right: padding.right,
                        top: first - head,
                        child: Opacity(
                          opacity: t.clamp(0.0, 1.0),
                          child: Row(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Flexible(
                                  child: Text(widget.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: text.headlineMedium),
                                ),
                                const SizedBox(width: AppSpacing.md),
                                Text(widget.count,
                                    style: AppTypography.meta.copyWith(
                                        color: AppColors.textSecondary)),
                              ]),
                        ),
                      ),
                      // Le ticket de devant en dernier : peint par-dessus.
                      for (var i = widget.itemCount - 1; i >= 0; i--)
                        Positioned.fromRect(
                          key: ValueKey(i),
                          rect: Rect.lerp(start(i), target(i), t)!,
                          child: Transform.rotate(
                            angle: AppHistoryLayout.pileTilt *
                                math.min(i, 2) *
                                (1 - t),
                            alignment: Alignment.bottomCenter,
                            child: widget.itemBuilder(context, i),
                          ),
                        ),
                    ]),
                  ),
                ),
              ),
            ),
          ]);
        },
      );
    });
  }
}
