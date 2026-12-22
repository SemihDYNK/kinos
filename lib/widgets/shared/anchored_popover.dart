import 'package:kinos/widgets/shared/animated_media_icon.dart';
import 'package:kinos/widgets/shared/frosted_surface.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

import 'package:kinos/theme/app_theme.dart';

/// Voile ancré sur son déclencheur — pour un choix simple qui ne
/// justifie ni une feuille modale ni un panneau plein cadre. Reprend le
/// principe de positionnement de `ArrRejectionTooltip` ([OverlayPortal] +
/// `CustomSingleChildLayout`), mais interactif : fermeture au clic
/// extérieur et à Échap (avec retour du focus au déclencheur), et un
/// contenu dont la largeur suit le sien plutôt qu'un panneau pleine
/// hauteur.
///
/// Le contenu (fourni par [popoverBuilder]) reçoit un callback `close` —
/// à appeler une fois un choix fait, pour fermer sans attendre Échap.
/// Pour une liste de choix, cf. [PopoverOptionList], pensé pour être posé
/// directement dedans.
class AnchoredPopover extends StatefulWidget {
  final Widget child;
  final Widget Function(BuildContext context, VoidCallback close)
      popoverBuilder;
  final AnchoredPopoverController? controller;

  /// Côté préféré — au-dessus par défaut (boutons de barre d'outils en
  /// bas d'écran) ; bascule de l'autre côté tout seul si la place manque.
  final AxisDirection preferredDirection;

  /// Appelé à l'ouverture et à la fermeture — le popover est un
  /// `OverlayPortal` (posé au-dessus de tout, y compris un voile qui
  /// s'estompe) : un appelant dont le déclencheur peut disparaître
  /// (fondu d'inactivité...) doit pouvoir s'en garder informé, plutôt
  /// que de laisser un popover flotter sans plus rien qui l'ancre
  /// visuellement.
  final ValueChanged<bool>? onOpenChanged;

  /// Aligne le bord droit du voile sur celui du déclencheur plutôt que
  /// leurs bords gauches — pour un déclencheur posé en fin de rangée.
  final bool alignEnd;

  /// Remplace les bornes par défaut d'un choix simple (largeur
  /// [AppDetailLayout.popoverMinWidth]–[AppDetailLayout.popoverMaxWidth],
  /// demi-hauteur d'écran) pour un contenu plus riche, comme la recherche.
  final BoxConstraints? constraints;

  /// Faux quand le déclencheur garde lui-même le focus (un champ de saisie
  /// dont le voile n'affiche que les résultats) : le voile ne prend alors
  /// pas le focus à l'ouverture et ne le rend pas à la fermeture.
  final bool manageFocus;

  /// Écart entre le déclencheur (ou [anchorKey]) et le voile. Plus large que
  /// le cadre d'une barre qui porte le déclencheur (8 px de marge autour de
  /// lui, plus 8 px de respiration), pour ne jamais empiéter
  /// dessus.
  final double gap;

  /// Positionne le voile par rapport à un autre widget que le déclencheur
  /// (ex. toute la barre qui le contient) ; le déclencheur reste celui dont
  /// les clics ne referment pas le voile.
  final GlobalKey? anchorKey;

  /// Le voile se déroule depuis son bord accroché (de haut en bas quand il
  /// pend sous le déclencheur, de bas en haut quand il s'ouvre au-dessus)
  /// au lieu de grandir depuis le déclencheur. C'est l'animation de tous les
  /// menus ancrés de l'app.
  final bool unroll;

  /// Le verre du lecteur (cf. [FrostedSurface.legacy]).
  final bool legacyGlass;

  const AnchoredPopover({
    required this.child,
    required this.popoverBuilder,
    this.controller,
    this.preferredDirection = AxisDirection.up,
    this.onOpenChanged,
    this.alignEnd = false,
    this.constraints,
    this.manageFocus = true,
    this.gap = AppSpacing.md,
    this.anchorKey,
    this.unroll = true,
    this.legacyGlass = false,
    super.key,
  });

  @override
  State<AnchoredPopover> createState() => _AnchoredPopoverState();
}

/// Permet d'ouvrir/fermer un [AnchoredPopover] depuis l'extérieur (ex. un
/// raccourci clavier qui doit ouvrir le même popover que le bouton).
class AnchoredPopoverController {
  _AnchoredPopoverState? _state;

  void show() => _state?._show();
  void hide() => _state?._hide();
  void toggle() => (_state?._open ?? false) ? hide() : show();
  bool get isOpen => _state?._open ?? false;

  /// Vrai tant qu'un [AnchoredPopover] monté utilise ce contrôleur.
  bool get isAttached => _state != null;
}

class _AnchoredPopoverState extends State<AnchoredPopover>
    with SingleTickerProviderStateMixin {
  final _overlayController = OverlayPortalController();
  final _targetKey = GlobalKey();
  final _panelKey = GlobalKey();
  bool _open = false;
  AnimationController? _revealController;
  AnimationController get _reveal => _revealController ??= AnimationController(
      vsync: this,
      duration: widget.unroll ? AppDurations.unroll : AppDurations.popover,
      reverseDuration: AppDurations.menuOut)
    ..addStatusListener((status) {
      if (status == AnimationStatus.dismissed) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && !_open && _reveal.isDismissed) {
            _overlayController.hide();
          }
        });
      }
    });
  final _scopeNode = FocusScopeNode(debugLabel: 'AnchoredPopoverScope');
  FocusNode? _returnFocus;

  @override
  void initState() {
    super.initState();
    widget.controller?._state = this;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!AppMotion.enabled(context) && _reveal.isAnimating) {
      _reveal.value = _open ? 1 : 0;
    }
  }

  @override
  void didUpdateWidget(covariant AnchoredPopover oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      if (oldWidget.controller?._state == this) {
        oldWidget.controller?._state = null;
      }
      widget.controller?._state = this;
    }
  }

  @override
  void dispose() {
    if (widget.controller?._state == this) widget.controller?._state = null;
    _revealController?.dispose();
    _scopeNode.dispose();
    super.dispose();
  }

  void _show() {
    if (_open) return;
    _returnFocus =
        widget.manageFocus ? FocusManager.instance.primaryFocus : null;
    setState(() => _open = true);
    _overlayController.show();
    if (AppMotion.enabled(context)) {
      _reveal.animateTo(1, curve: AppMotion.easeOut);
    } else {
      _reveal.value = 1;
    }
    widget.onOpenChanged?.call(true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_open || !widget.manageFocus) return;
      // Ne prend le focus que si rien à l'intérieur ne l'a déjà réclamé
      // lui-même (ex. l'auto-focus de PopoverOptionList) — sinon on le
      // lui disputerait au lieu de le lui laisser (bug constaté : les
      // flèches n'atteignaient plus la liste). Nécessaire quand même
      // pour le cas où le déclencheur gardait le focus au clavier avant
      // l'ouverture (autofocus ne vole jamais un focus déjà posé
      // ailleurs) et pour un contenu sans rien de focalisable lui-même.
      if (!_scopeNode.hasFocus) _scopeNode.requestFocus();
    });
  }

  void _hide() {
    if (!_open) return;
    setState(() => _open = false);
    if (AppMotion.enabled(context) && _reveal.value > 0) {
      _reveal.animateBack(0, curve: AppMotion.easeOut);
    } else {
      _reveal.value = 0;
      _overlayController.hide();
    }
    widget.onOpenChanged?.call(false);
    final returnFocus = _returnFocus;
    _returnFocus = null;
    if (returnFocus != null && returnFocus.canRequestFocus) {
      returnFocus.requestFocus();
    }
  }

  @override
  Widget build(BuildContext context) {
    return OverlayPortal(
      controller: _overlayController,
      overlayChildBuilder: (context) => IgnorePointer(
          ignoring: !_open,
          child: ExcludeFocus(
              excluding: !_open,
              child: _PopoverOverlay(
                targetKey: _targetKey,
                anchorKey: widget.anchorKey ?? _targetKey,
                panelKey: _panelKey,
                reveal: _reveal,
                preferredDirection: widget.preferredDirection,
                alignEnd: widget.alignEnd,
                constraints: widget.constraints,
                manageFocus: widget.manageFocus,
                gap: widget.gap,
                unroll: widget.unroll,
                legacyGlass: widget.legacyGlass,
                scopeNode: _scopeNode,
                onDismiss: _hide,
                builder: (context) => widget.popoverBuilder(context, _hide),
              ))),
      child: KeyedSubtree(key: _targetKey, child: widget.child),
    );
  }
}

class _PopoverOverlay extends StatelessWidget {
  final GlobalKey targetKey;
  final GlobalKey anchorKey;
  final GlobalKey panelKey;
  final Animation<double> reveal;
  final AxisDirection preferredDirection;
  final bool alignEnd;
  final BoxConstraints? constraints;
  final bool manageFocus;
  final double gap;
  final bool unroll;
  final bool legacyGlass;
  final FocusScopeNode scopeNode;
  final VoidCallback onDismiss;
  final WidgetBuilder builder;

  const _PopoverOverlay({
    required this.targetKey,
    required this.anchorKey,
    required this.panelKey,
    required this.reveal,
    required this.preferredDirection,
    required this.alignEnd,
    required this.constraints,
    required this.manageFocus,
    required this.gap,
    required this.unroll,
    required this.legacyGlass,
    required this.scopeNode,
    required this.onDismiss,
    required this.builder,
  });

  @override
  Widget build(BuildContext context) {
    final targetBox =
        targetKey.currentContext?.findRenderObject() as RenderBox?;
    // Un déclencheur tout juste remplacé (ex. bouton devenu champ) n'a pas
    // encore de taille pendant cette construction : on attend sa mise en
    // page plutôt que de lire une taille qui n'existe pas.
    if (targetBox == null || !targetBox.attached || !targetBox.hasSize) {
      return const SizedBox.shrink();
    }
    final targetPosition = targetBox.localToGlobal(Offset.zero);
    final targetSize = targetBox.size;
    final anchorBox =
        anchorKey.currentContext?.findRenderObject() as RenderBox? ?? targetBox;
    final anchorReady = anchorBox.attached && anchorBox.hasSize;
    final anchorPosition =
        anchorReady ? anchorBox.localToGlobal(Offset.zero) : targetPosition;
    final anchorSize = anchorReady ? anchorBox.size : targetSize;

    return Stack(
      children: [
        // Clic extérieur : ferme, ne consomme pas le clic lui-même
        // (l'utilisateur peut agir directement sur ce qu'il visait). Sans
        // gestion du focus, le déclencheur (un champ) reste hors de cette
        // zone : ses clics lui reviennent entièrement.
        Positioned.fill(
          child: _HitTestHole(
            hole: manageFocus ? null : targetPosition & targetSize,
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onTap: onDismiss,
            ),
          ),
        ),
        CustomSingleChildLayout(
          delegate: _PopoverLayoutDelegate(
            targetGlobalPosition: anchorPosition,
            targetSize: anchorSize,
            preferredDirection: preferredDirection,
            alignEnd: alignEnd,
            gap: gap,
          ),
          // FocusScope, pas Focus : Échap doit être attrapé qu'importe
          // quel descendant détient le focus réel (ex. l'option en
          // surbrillance de PopoverOptionList) — un `Focus` simple ici
          // ne verrait l'évènement que s'il détenait lui-même le focus,
          // ce qui entrerait en conflit avec l'auto-focus du contenu.
          // `node: scopeNode` (stable, pas recréé à chaque frame) plutôt
          // que `autofocus: true` ici : `_show()` ne lui demande le focus
          // que si rien à l'intérieur ne l'a déjà réclamé lui-même (ex.
          // l'auto-focus de PopoverOptionList) — les deux coopèrent au
          // lieu de se le disputer.
          child: FocusScope(
            node: scopeNode,
            onKeyEvent: (node, event) {
              if (event is! KeyDownEvent) return KeyEventResult.ignored;
              if (event.logicalKey == LogicalKeyboardKey.escape) {
                onDismiss();
                return KeyEventResult.handled;
              }
              return KeyEventResult.ignored;
            },
            child: Material(
              color: Colors.transparent,
              child: ConstrainedBox(
                key: panelKey,
                // Largeur dictée par le contenu (bornée pour rester
                // lisible et tenir sur un petit écran) — jamais pleine
                // hauteur : un choix simple, pas un panneau.
                constraints: constraints ??
                    BoxConstraints(
                      minWidth: AppDetailLayout.popoverMinWidth,
                      maxWidth: AppDetailLayout.popoverMaxWidth,
                      maxHeight: MediaQuery.sizeOf(context).height * 0.5,
                    ),
                child: unroll
                    ? _unrolled(context, anchorPosition & anchorSize)
                    : FadeTransition(
                        opacity: reveal,
                        child: AnimatedBuilder(
                          animation: reveal,
                          child: FrostedSurface(
                              legacy: legacyGlass, child: builder(context)),
                          builder: (context, child) {
                            final panel = panelKey.currentContext
                                ?.findRenderObject() as RenderBox?;
                            var pivot = Offset.zero;
                            if (panel != null && panel.hasSize) {
                              final origin = panel.globalToLocal(
                                  targetPosition +
                                      targetSize.center(Offset.zero));
                              pivot = Offset(
                                  origin.dx.clamp(0, panel.size.width),
                                  origin.dy.clamp(0, panel.size.height));
                            }
                            return Transform.translate(
                                offset: Offset(
                                    0, AppSpacing.xs * (1 - reveal.value)),
                                child: Transform.scale(
                                  alignment: Alignment.topLeft,
                                  origin: pivot,
                                  scale: AppMotion.menuScale +
                                      (1 - AppMotion.menuScale) * reveal.value,
                                  child: child,
                                ));
                          },
                        ),
                      ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

extension on _PopoverOverlay {
  /// Le cadre s'allonge depuis son bord accroché, contenu découvert au fur
  /// et à mesure : un rideau qui descend (ou remonte, au-dessus).
  Widget _unrolled(BuildContext context, Rect anchor) {
    final preferredTop = preferredDirection != AxisDirection.up;
    final alignment =
        preferredTop ? Alignment.topCenter : Alignment.bottomCenter;
    // Une fois déroulé, le voile suit aussi les changements de hauteur de
    // son contenu (résultats qui arrivent, qui changent) au lieu de sauter.
    // Jamais d'AnimatedSize à durée nulle : sans mouvement, pas d'animation.
    final content = AppMotion.enabled(context)
        ? AnimatedSize(
            duration: AppDurations.unroll,
            curve: AppMotion.easeOut,
            alignment: alignment,
            child: builder(context))
        : builder(context);
    return FadeTransition(
      opacity: CurvedAnimation(
          parent: reveal, curve: const Interval(0, AppMotion.unrollFadeEnd)),
      // Le rideau couvre le cadre lui-même (bordure, coins, fond flouté),
      // pas seulement son contenu : sinon le cadre apparaît à pleine taille
      // dès la première image et l'animation ne se voit plus.
      child: AnimatedBuilder(
        animation: reveal,
        child: FrostedSurface(legacy: legacyGlass, child: content),
        builder: (context, child) => UnrollReveal(
            factor: reveal.value.clamp(0.0, 1.0),
            anchorY: anchor.center.dy,
            child: child),
      ),
    );
  }
}

/// Révèle une part ([factor]) de son enfant depuis le bord proche du
/// déclencheur, sans changer la taille qu'il annonce : le placement du menu
/// se calcule donc toujours sur sa hauteur complète. Avec une hauteur qui
/// grandit, un long menu passait du côté « au-dessus » à « en dessous » en
/// plein déroulé, et le sens s'inversait.
///
/// Le sens vient de la place réelle du menu au moment de peindre : au-dessus
/// du déclencheur ([anchorY]), le rideau monte depuis le bas ; en dessous, il
/// descend depuis le haut.
class UnrollReveal extends SingleChildRenderObjectWidget {
  const UnrollReveal(
      {required this.factor, required this.anchorY, super.child, super.key});
  final double factor;
  final double anchorY;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      RenderUnrollReveal(factor, anchorY);

  @override
  void updateRenderObject(
      BuildContext context, RenderUnrollReveal renderObject) {
    renderObject
      ..factor = factor
      ..anchorY = anchorY;
  }
}

class RenderUnrollReveal extends RenderProxyBox {
  RenderUnrollReveal(this._factor, this._anchorY);

  double _factor;
  double _anchorY;

  set factor(double value) {
    if (value == _factor) return;
    _factor = value;
    markNeedsPaint();
  }

  set anchorY(double value) {
    if (value == _anchorY) return;
    _anchorY = value;
    markNeedsPaint();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (child == null) return;
    if (_factor >= 1) {
      layer = null;
      super.paint(context, offset);
      return;
    }
    final above = localToGlobal(size.center(Offset.zero)).dy < _anchorY;
    final shown = size.height * _factor;
    final rect =
        Rect.fromLTWH(0, above ? size.height - shown : 0, size.width, shown);
    layer = context.pushClipRect(
      needsCompositing,
      offset,
      rect,
      super.paint,
      oldLayer: layer as ClipRectLayer?,
    );
  }
}

/// Laisse passer les pointeurs dans [hole] (coordonnées globales), comme si
/// son enfant n'y était pas.
class _HitTestHole extends SingleChildRenderObjectWidget {
  const _HitTestHole({required this.hole, super.child});
  final Rect? hole;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderHitTestHole(hole);

  @override
  void updateRenderObject(
          BuildContext context, _RenderHitTestHole renderObject) =>
      renderObject.hole = hole;
}

class _RenderHitTestHole extends RenderProxyBox {
  _RenderHitTestHole(this.hole);
  Rect? hole;

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    final hole = this.hole;
    if (hole != null && hole.contains(localToGlobal(position))) return false;
    return super.hitTest(result, position: position);
  }
}

class _PopoverLayoutDelegate extends SingleChildLayoutDelegate {
  final Offset targetGlobalPosition;
  final Size targetSize;
  final AxisDirection preferredDirection;
  final bool alignEnd;
  final double gap;

  static const margin = AppSpacing.xs;

  const _PopoverLayoutDelegate({
    required this.targetGlobalPosition,
    required this.targetSize,
    required this.preferredDirection,
    required this.alignEnd,
    required this.gap,
  });

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      constraints.loosen();

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    // Aligné sur le bord gauche du déclencheur (ou droit, [alignEnd]),
    // borné pour ne jamais déborder à droite ni à gauche.
    var dx = alignEnd
        ? targetGlobalPosition.dx + targetSize.width - childSize.width
        : targetGlobalPosition.dx;
    final maxDx = size.width - childSize.width - margin;
    dx = dx.clamp(margin, maxDx < margin ? margin : maxDx);

    final above = targetGlobalPosition.dy - childSize.height - gap;
    final below = targetGlobalPosition.dy + targetSize.height + gap;
    final fitsAbove = above >= margin;
    final fitsBelow = below + childSize.height <= size.height - margin;

    // Se replace tout seul s'il sortirait de l'écran du côté préféré.
    var dy = switch (preferredDirection) {
      AxisDirection.up => fitsAbove ? above : (fitsBelow ? below : margin),
      _ => fitsBelow ? below : (fitsAbove ? above : margin),
    };
    final maxDy = size.height - childSize.height - margin;
    dy = dy.clamp(margin, maxDy < margin ? margin : maxDy);

    return Offset(dx, dy);
  }

  @override
  bool shouldRelayout(covariant _PopoverLayoutDelegate oldDelegate) =>
      oldDelegate.targetGlobalPosition != targetGlobalPosition ||
      oldDelegate.targetSize != targetSize ||
      oldDelegate.preferredDirection != preferredDirection ||
      oldDelegate.alignEnd != alignEnd ||
      oldDelegate.gap != gap;
}

/// Une option d'un [PopoverOptionList].
class PopoverOption {
  final Widget content;
  final bool selected;
  final VoidCallback? onSelect;

  /// Pour un réglage : flèche gauche (-1) ou droite (1), répétée tant
  /// qu'elle est tenue.
  final ValueChanged<int>? onAdjust;

  /// Titre ou consigne au-dessus de la ligne, hors du parcours.
  final String? heading;

  /// Faux : la ligne s'éteint et le clavier la saute.
  final bool enabled;

  const PopoverOption(
      {required this.content,
      this.selected = false,
      this.onSelect,
      this.onAdjust,
      this.heading,
      this.enabled = true});
}

/// Liste de choix pour l'intérieur d'un [AnchoredPopover] — flèches
/// haut/bas pour parcourir, Entrée pour choisir (ferme le popover
/// ensuite via [onSelected]), focus visible sur l'option courante.
class PopoverOptionList extends StatefulWidget {
  final List<PopoverOption> options;

  /// Appelé après qu'une option a été activée (clic ou Entrée) — a
  /// généralement pour effet de fermer le popover englobant.
  final VoidCallback? onSelected;

  /// Ligne en surbrillance à l'ouverture, si aucune n'est choisie.
  final int initialIndex;

  /// Faux pour une page de réglages, où rien ne se coche : la place de la
  /// coche est rendue aux lignes.
  final bool checks;

  const PopoverOptionList(
      {required this.options,
      this.onSelected,
      this.initialIndex = 0,
      this.checks = true,
      super.key});

  @override
  State<PopoverOptionList> createState() => _PopoverOptionListState();
}

class _PopoverOptionListState extends State<PopoverOptionList> {
  late int _index = widget.initialIndex;
  final _rowKeys = <int, GlobalKey>{};

  @override
  void initState() {
    super.initState();
    final selected = widget.options.indexWhere((option) => option.selected);
    if (selected >= 0) _index = selected;
  }

  /// La ligne active suivante dans ce sens, amenée à l'écran.
  void _move(int by) {
    var next = _index + by;
    while (next >= 0 &&
        next < widget.options.length &&
        !widget.options[next].enabled) {
      next += by;
    }
    if (next < 0 || next >= widget.options.length) return;
    setState(() => _index = next);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final row = _rowKeys[_index]?.currentContext;
      if (row == null || !row.mounted) return;
      for (final policy in const [
        ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
        ScrollPositionAlignmentPolicy.keepVisibleAtStart,
      ]) {
        Scrollable.ensureVisible(row, alignmentPolicy: policy);
      }
    });
  }

  @override
  void didUpdateWidget(covariant PopoverOptionList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_index >= widget.options.length) {
      _index = widget.options.isEmpty ? 0 : widget.options.length - 1;
    }
  }

  void _activate(int index) {
    if (!widget.options[index].enabled) return;
    setState(() => _index = index);
    widget.options[index].onSelect?.call();
    widget.onSelected?.call();
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    final options = widget.options;
    final adjust =
        _index < options.length && event is! KeyUpEvent && _index >= 0
            ? options[_index].onAdjust
            : null;
    if (adjust != null) {
      switch (event.logicalKey) {
        case LogicalKeyboardKey.arrowLeft:
          adjust(-1);
          return KeyEventResult.handled;
        case LogicalKeyboardKey.arrowRight:
          adjust(1);
          return KeyEventResult.handled;
      }
    }
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    switch (event.logicalKey) {
      case LogicalKeyboardKey.arrowDown:
        if (options.isNotEmpty) _move(1);
        return KeyEventResult.handled;
      case LogicalKeyboardKey.arrowUp:
        if (options.isNotEmpty) _move(-1);
        return KeyEventResult.handled;
      case LogicalKeyboardKey.enter:
      case LogicalKeyboardKey.numpadEnter:
        if (options.isNotEmpty) _activate(_index.clamp(0, options.length - 1));
        return KeyEventResult.handled;
      default:
        return KeyEventResult.ignored;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.options.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(AppSpacing.md),
        child: Text('Rien à choisir ici.',
            style: TextStyle(color: AppColors.textSecondary)),
      );
    }
    return Focus(
      autofocus: true,
      onKeyEvent: _onKey,
      child: ListView.builder(
        shrinkWrap: true,
        padding: const EdgeInsets.all(AppSpacing.xs),
        itemCount: widget.options.length,
        itemBuilder: (context, index) {
          final option = widget.options[index];
          final row = AnimatedContainer(
            key: _rowKeys.putIfAbsent(index, GlobalKey.new),
            duration:
                AppMotion.enabled(context) ? AppDurations.hover : Duration.zero,
            curve: AppMotion.easeOut,
            decoration: BoxDecoration(
              borderRadius: AppRadii.controlBorder,
              color: index == _index
                  ? AppDetailLayout.popoverHighlight
                  : Colors.transparent,
              border: Border.all(
                  color: index == _index
                      ? AppColors.borderStrong
                      : Colors.transparent),
            ),
            child: InkWell(
              borderRadius: AppRadii.controlBorder,
              // Le focus reste à la liste, qui porte les flèches.
              canRequestFocus: false,
              onTap: option.enabled ? () => _activate(index) : null,
              onHover: (hovering) {
                if (hovering && option.enabled && _index != index) setState(() => _index = index);
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.sm, vertical: AppSpacing.sm),
                child: Row(
                  children: [
                    Expanded(child: option.content),
                    if (widget.checks) ...[
                      const SizedBox(width: AppSpacing.xs),
                      AnimatedWatchedIcon(
                        selected: option.selected,
                        circled: false,
                        size: AppDetailLayout.popoverCheckSize,
                        color: AppColors.textPrimary,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          );
          final heading = option.heading;
          if (heading == null && option.enabled) return row;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (heading != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(AppSpacing.sm,
                      AppSpacing.sm, AppSpacing.sm, AppSpacing.xxs),
                  child: Text(heading,
                      style: Theme.of(context)
                          .textTheme
                          .bodySmall
                          ?.copyWith(color: AppColors.textSecondary)),
                ),
              option.enabled
                  ? row
                  : Opacity(opacity: AppDetailLayout.popoverDisabledOpacity, child: row),
            ],
          );
        },
      ),
    );
  }
}
