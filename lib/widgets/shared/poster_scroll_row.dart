import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:kinos/widgets/shared/poster_halo.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/util/localization_helper.dart';
import 'package:kinos/widgets/shared/poster_caption.dart';
import 'package:kinos/widgets/shared/poster_lift_room.dart';

/// Une ligne de jaquettes défilante : chevrons à la souris, flèches au
/// clavier. Partagée par les rangées Seerr et « Du moment » de l'accueil.
class PosterScrollRow extends StatefulWidget {
  final String title;
  final String? titleTooltip;
  final int itemCount;
  final Widget Function(int index, FocusNode focusNode) itemBuilder;
  const PosterScrollRow(
      {super.key,
      required this.title,
      required this.itemCount,
      required this.itemBuilder,
      this.titleTooltip});
  @override
  State<PosterScrollRow> createState() => _PosterScrollRowState();
}

class _PosterScrollRowState extends State<PosterScrollRow> {
  final _scroll = ScrollController();
  final _nodes = <FocusNode>[];
  @override
  void dispose() {
    _scroll.dispose();
    for (final node in _nodes) {
      node.dispose();
    }
    super.dispose();
  }

  /// La position visée : un second appui pendant le glissement part d'elle.
  double? _target;

  Duration get _duration => MediaQuery.disableAnimationsOf(context)
      ? Duration.zero
      : AppDurations.rowScroll;

  Future<void> _move(double delta) async {
    if (!_scroll.hasClients) return;
    final target = ((_target ?? _scroll.offset) + delta)
        .clamp(0.0, _scroll.position.maxScrollExtent);
    if (_duration == Duration.zero) {
      _scroll.jumpTo(target);
      return;
    }
    _target = target;
    await _scroll.animateTo(target,
        duration: _duration, curve: AppMotion.easeOut);
    if (_target == target) _target = null;
  }

  @override
  Widget build(BuildContext context) =>
      LayoutBuilder(builder: (context, constraints) {
        while (_nodes.length < widget.itemCount) {
          _nodes.add(FocusNode());
        }
        final title = Text(widget.title,
            style: Theme.of(context).textTheme.headlineMedium);
        final columns = context.tokens.density.columnsFor(constraints.maxWidth);
        final width =
            (constraints.maxWidth - AppSpacing.gridGap * (columns - 1)) /
                columns;
        final height = (width - FocusRing.contentInset(context)) *
                AppMedia.posterHeightRatio +
            posterCaptionHeight(context) +
            FocusRing.contentInset(context);
        return HaloLayer(
          child: FocusTraversalGroup(
              policy: OrderedTraversalPolicy(),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      Expanded(
                          child: widget.titleTooltip == null
                              ? title
                              : Tooltip(
                                  message: widget.titleTooltip!, child: title)),
                      for (final direction in [-1, 1])
                        FocusTraversalOrder(
                          order: NumericFocusOrder(direction < 0 ? 2 : 3),
                          child: FocusRing(
                            onActivate: () =>
                                _move(direction * constraints.maxWidth),
                            child: ExcludeFocus(
                                child: IconButton(
                              onPressed: () =>
                                  _move(direction * constraints.maxWidth),
                              tooltip: direction < 0
                                  ? context.localized.discoveryScrollPrevious
                                  : context.localized.discoveryScrollNext,
                              icon: Icon(direction < 0
                                  ? Icons.chevron_left
                                  : Icons.chevron_right),
                            )),
                          ),
                        ),
                    ]),
                    const SizedBox(height: AppSpacing.sm),
                    FocusTraversalOrder(
                        order: const NumericFocusOrder(1),
                        child: FocusTraversalGroup(
                          policy: WidgetOrderTraversalPolicy(),
                          child: Focus(
                              canRequestFocus: false,
                              onKeyEvent: (node, event) {
                                if (event is! KeyDownEvent &&
                                    event is! KeyRepeatEvent) {
                                  return KeyEventResult.ignored;
                                }
                                final current =
                                    _nodes.indexWhere((node) => node.hasFocus);
                                if (current < 0) return KeyEventResult.ignored;
                                final rtl = Directionality.of(context) ==
                                    TextDirection.rtl;
                                final delta = event.logicalKey ==
                                        LogicalKeyboardKey.arrowRight
                                    ? (rtl ? -1 : 1)
                                    : event.logicalKey ==
                                            LogicalKeyboardKey.arrowLeft
                                        ? (rtl ? 1 : -1)
                                        : 0;
                                final next = current + delta;
                                if (delta == 0 ||
                                    next < 0 ||
                                    next >= widget.itemCount) {
                                  return KeyEventResult.ignored;
                                }
                                _nodes[next].requestFocus();
                                final target = _nodes[next].context;
                                if (target != null) {
                                  Scrollable.ensureVisible(target,
                                      alignment: 0.5,
                                      duration: _duration,
                                      curve: AppMotion.easeOut);
                                }
                                return KeyEventResult.handled;
                              },
                              child: ScrollConfiguration(
                                behavior: ScrollConfiguration.of(context)
                                    .copyWith(scrollbars: false),
                                child: PosterLiftRoom(
                                    height: height,
                                    builder: (context, room) =>
                                        SingleChildScrollView(
                                          controller: _scroll,
                                          padding: room,
                                          physics:
                                              const NeverScrollableScrollPhysics(),
                                          scrollDirection: Axis.horizontal,
                                          child: Row(children: [
                                            for (var index = 0;
                                                index < widget.itemCount;
                                                index++)
                                              Padding(
                                                  padding: EdgeInsetsDirectional
                                                      .only(
                                                          end: index ==
                                                                  widget.itemCount -
                                                                      1
                                                              ? 0
                                                              : AppSpacing
                                                                  .gridGap),
                                                  child: SizedBox(
                                                      width: width,
                                                      height: height,
                                                      child: widget.itemBuilder(
                                                          index,
                                                          _nodes[index]))),
                                          ]),
                                        )),
                              )),
                        )),
                  ])),
        );
      });
}
