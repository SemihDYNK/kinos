import 'dart:async';

import 'dart:ui' show SemanticsRole;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import 'package:kinos/models/items/images_models.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/util/kinos_image.dart';
import 'package:kinos/util/motion_input.dart';
import 'package:kinos/widgets/shared/anchored_popover.dart';
import 'package:kinos/widgets/shared/frosted_surface.dart';

/// Ouvre [builder] dans le panneau de verre : une page de plus si un panneau
/// est déjà ouvert, sinon un panneau à [anchor] (à défaut, au dernier clic ou à
/// l'élément qui a le focus ; au centre avec [centered]).
///
/// Dans une page, `Navigator.pop()` (ou `pop(false)`) revient à la page
/// d'avant ; une vraie réponse ferme tout le panneau, sauf si la page la rend à
/// la précédente ([returns]). La flèche gauche, sans voisin de ce côté, revient
/// aussi en arrière ; pas dans une grille ([leftIsBack]).
Future<T?> showGlassPanel<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  RelativeRect? anchor,
  bool centered = false,
  bool returns = false,
  bool leftIsBack = true,
  bool window = false,
  bool dismissible = true,
  String? semanticLabel,
}) async {
  final page = _PanelPage(builder,
      returns: returns,
      leftIsBack: leftIsBack,
      window: window,
      dismissible: dismissible);
  final open = _GlassPanelRoute._open;
  final panel = open != null && open.isCurrent ? open._panel.currentState : null;
  if (panel != null && !panel._finishing) {
    panel._push(page);
    return (await page.answer.future) as T?;
  }
  final navigator = Navigator.of(context, rootNavigator: true);
  final overlay = navigator.overlay?.context.findRenderObject() as RenderBox?;
  final result = await navigator.push<Object?>(_GlassPanelRoute(
    page,
    anchor: centered ? null : anchor ?? _lastAnchor(context, overlay),
    label: semanticLabel ??
        MaterialLocalizations.of(context).popupMenuLabel,
    motion: AppMotion.enabled(context),
    plain: PlainGround.of(context),
  ));
  return result as T?;
}

/// Ouvre une grande fenêtre (cf. `KinosWindow`) au centre, page intacte
/// derrière. Demandée depuis une autre fenêtre, elle en devient une page :
/// jamais deux l'une sur l'autre. Échap ou un clic à côté revient alors à la
/// fenêtre d'avant. [dismissible] faux : seuls ses boutons la ferment.
Future<T?> showKinosWindow<T>(BuildContext context,
        {required WidgetBuilder builder, bool dismissible = true}) =>
    showGlassPanel<T>(context,
        builder: builder,
        centered: true,
        returns: true,
        leftIsBack: false,
        window: true,
        dismissible: dismissible,
        semanticLabel: MaterialLocalizations.of(context).dialogLabel);

/// Là où l'action vient d'être demandée.
RelativeRect? _lastAnchor(BuildContext context, RenderBox? overlay) {
  final pointer = MotionInputBoundary.lastPointer;
  final focus = FocusManager.instance.primaryFocus;
  final Offset? at;
  if (pointer != null) {
    at = pointer;
  } else if (focus != null && focus is! FocusScopeNode) {
    at = focus.rect.bottomLeft + const Offset(0, AppSpacing.xs);
  } else {
    at = null;
  }
  if (at == null) return null;
  final local = overlay?.globalToLocal(at) ?? at;
  return RelativeRect.fromLTRB(local.dx, local.dy, local.dx, local.dy);
}

/// Demande une confirmation dans le panneau. [danger] : le bouton est rouge, et
/// le focus part sur « Annuler ».
Future<bool> confirmInPanel(
  BuildContext context, {
  required String title,
  required String accept,
  String? body,
  String? subtitle,
  ImageData? image,
  String? cancel,
  bool danger = false,
  bool centered = false,
}) async =>
    await showGlassPanel<bool>(
      context,
      centered: centered,
      builder: (context) => PanelPage(
        title: title,
        subtitle: subtitle,
        image: image,
        body: body,
        actions: [
          OutlinedButton(
            autofocus: danger,
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(cancel ??
                MaterialLocalizations.of(context).cancelButtonLabel),
          ),
          if (danger)
            OutlinedButton(
              style: PanelPage.dangerStyle,
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(accept),
            )
          else
            FilledButton(
              autofocus: true,
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(accept),
            ),
        ],
      ),
    ) ??
    false;

class _PanelPage {
  _PanelPage(this.builder,
      {this.returns = false,
      this.leftIsBack = true,
      this.window = false,
      this.dismissible = true});
  final WidgetBuilder builder;
  final bool returns;
  final bool leftIsBack;
  final bool window;
  final bool dismissible;
  final key = GlobalKey();
  final answer = Completer<Object?>();
  final scope = FocusScopeNode(debugLabel: 'glass-panel-page');

  void complete([Object? value]) {
    if (!answer.isCompleted) answer.complete(value);
  }
}

class _GlassPanelRoute extends PopupRoute<Object?> {
  _GlassPanelRoute(this.first,
      {required this.anchor,
      required this.label,
      required this.motion,
      required this.plain});

  /// Le panneau à l'écran : les pages suivantes s'y ajoutent.
  static _GlassPanelRoute? _open;

  final _PanelPage first;
  final RelativeRect? anchor;
  final String label;
  final bool motion;

  /// Demandé depuis une page noire (cf. [PlainGround]).
  final bool plain;
  final _panel = GlobalKey<GlassPanelState>();

  @override
  void install() {
    super.install();
    _open = this;
  }

  @override
  void dispose() {
    if (_open == this) _open = null;
    super.dispose();
  }

  // Le clic à côté est traité par le panneau (il garde un texte saisi).
  @override
  bool get barrierDismissible => false;
  @override
  Color? get barrierColor => null;
  @override
  String? get barrierLabel => null;

  @override
  Duration get transitionDuration =>
      motion ? AppDurations.panelIn : Duration.zero;
  @override
  Duration get reverseTransitionDuration =>
      motion ? AppDurations.menuOut : Duration.zero;

  @override
  bool get willHandlePopInternally =>
      (_panel.currentState?._handlesPop ?? false) ||
      super.willHandlePopInternally;

  @override
  bool didPop(Object? result) {
    final panel = _panel.currentState;
    if (panel != null && panel._handlesPop) {
      panel._popPage(result);
      return false;
    }
    panel?._completeAll();
    if (_open == this) _open = null;
    return super.didPop(result);
  }

  @override
  Widget buildPage(BuildContext context, Animation<double> animation,
          Animation<double> secondaryAnimation) {
    final panel = GlassPanel._(
        key: _panel,
        route: this,
        first: first,
        anchor: anchor,
        label: label,
        animation: animation);
    return plain ? PlainGround(child: panel) : panel;
  }
}

/// Le panneau unique de Kinos : menus, confirmations et choix sont ses pages.
/// Cf. [showGlassPanel].
class GlassPanel extends StatefulWidget {
  const GlassPanel._(
      {required this.route,
      required this.first,
      required this.anchor,
      required this.label,
      required this.animation,
      super.key});
  final ModalRoute<Object?> route;
  final _PanelPage first;
  final RelativeRect? anchor;
  final String label;
  final Animation<double> animation;

  static GlassPanelState? maybeOf(BuildContext context) =>
      context.findAncestorStateOfType<GlassPanelState>();

  /// La prochaine fermeture emporte tout le panneau, pas une seule page.
  static void finish(BuildContext context) =>
      maybeOf(context)?._finishing = true;

  @override
  State<GlassPanel> createState() => GlassPanelState();
}

class GlassPanelState extends State<GlassPanel>
    with SingleTickerProviderStateMixin {
  late final List<_PanelPage> _pages = [widget.first];

  /// Toutes les pages créées : leurs focus sont libérés avec le panneau.
  late final List<_PanelPage> _created = [widget.first];

  /// La page à l'écran : celle qui sort le reste le temps de s'effacer.
  late _PanelPage _shown = widget.first;
  bool _finishing = false;
  bool _back = false;

  late final _swap = AnimationController(
      vsync: this,
      value: 1,
      duration: AppDurations.panelIn,
      reverseDuration: AppDurations.menuOut);

  bool get canGoBack => _pages.length > 1;
  bool get _handlesPop => canGoBack && !_finishing;

  @override
  void initState() {
    super.initState();
    // Un menu ouvert au clavier part de sa première ligne ; à la souris, rien
    // n'est allumé avant la première flèche.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _takeFocus(_shown,
          first: MotionInputBoundary.keyboardOf(context));
    });
  }

  @override
  void dispose() {
    _completeAll();
    _swap.dispose();
    for (final page in _created) {
      page.scope.dispose();
    }
    super.dispose();
  }

  void _completeAll() {
    for (final page in _created) {
      page.complete();
    }
  }

  void _push(_PanelPage page) {
    _pages.add(page);
    _created.add(page);
    _show(page, back: false);
  }

  void _popPage(Object? result) {
    final page = _pages.last;
    if (result == null || result == false || page.returns || _overWindow) {
      _pages.removeLast();
      page.complete(result);
      _show(_pages.last, back: true);
      return;
    }
    page.complete(result);
    // La réponse peut appeler une page de plus : on ne ferme qu'après.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _pages.last == page) close();
    });
    SchedulerBinding.instance.ensureVisualUpdate();
  }

  /// La page est posée sur une fenêtre : sa réponse y ramène.
  bool get _overWindow => canGoBack && _pages[_pages.length - 2].window;

  /// Échap ou un clic à côté.
  void _dismiss() {
    if (!_pages.last.dismissible) return;
    if (_overWindow) return back();
    if (widget.route.popDisposition == RoutePopDisposition.doNotPop) return;
    close();
  }

  /// Revient à la page précédente.
  void back() {
    if (canGoBack) _popPage(null);
  }

  /// Ferme tout le panneau.
  void close() {
    final route = widget.route;
    if (!route.isActive) return;
    _finishing = true;
    route.isCurrent
        ? route.navigator?.pop()
        : route.navigator?.removeRoute(route);
  }

  /// Lance l'action d'une ligne qui ouvre une page. Sans page ouverte, le
  /// panneau n'a plus de raison d'être.
  Future<void> runOpening(FutureOr<void> Function() action) async {
    final before = _created.length;
    await action();
    if (mounted && _created.length == before) close();
  }

  Future<void> _show(_PanelPage page, {required bool back}) async {
    final motion = AppMotion.enabled(context);
    if (motion) await _swap.reverse().orCancel.catchError((_) {});
    // Une autre page a pu être demandée pendant la sortie.
    if (!mounted || _pages.last != page) return;
    setState(() {
      _back = back;
      _shown = page;
    });
    motion ? unawaited(_swap.forward()) : _swap.value = 1;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _shown == page) _takeFocus(page, first: true);
    });
  }

  void _takeFocus(_PanelPage page, {required bool first}) {
    if (page.scope.hasFocus && page.scope.focusedChild != null) return;
    page.scope.requestFocus();
    if (!first) return;
    // Un `autofocus` de la page (« Annuler », un champ) ne s'applique qu'à la
    // prochaine microtâche : il passe avant la première commande.
    scheduleMicrotask(() {
      if (mounted && page.scope.focusedChild == null) _focusFirst(page);
    });
  }

  void _focusFirst(_PanelPage page) {
    final nodes = page.scope.traversalDescendants;
    if (nodes.isEmpty) return;
    FocusTraversalPolicy.defaultTraversalRequestFocusCallback(nodes.first);
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final typing =
        FocusManager.instance.primaryFocus?.context?.widget is EditableText ||
            FocusManager.instance.primaryFocus?.context
                    ?.findAncestorWidgetOfExactType<EditableText>() !=
                null;
    final focused = _shown.scope.focusedChild;
    switch (event.logicalKey) {
      case LogicalKeyboardKey.escape:
        _dismiss();
        return KeyEventResult.handled;
      case LogicalKeyboardKey.arrowDown || LogicalKeyboardKey.arrowUp
          when focused == null:
        _focusFirst(_shown);
        return KeyEventResult.handled;
      case LogicalKeyboardKey.arrowLeft when !typing && canGoBack && _shown.leftIsBack:
        final moved = focused != null &&
            focused.context != null &&
            focused.focusInDirection(TraversalDirection.left);
        if (!moved) back();
        return KeyEventResult.handled;
      default:
        return KeyEventResult.ignored;
    }
  }

  /// Un clic à côté ferme, sauf si un texte a été saisi.
  void _outside() {
    var typed = false;
    void visit(Element element) {
      final widget = element.widget;
      if (widget is EditableText &&
          !widget.readOnly &&
          widget.controller.text.trim().isNotEmpty) {
        typed = true;
      }
      if (!typed) element.visitChildren(visit);
    }

    _shown.key.currentContext?.visitChildElements(visit);
    if (!typed) _dismiss();
  }

  @override
  Widget build(BuildContext context) {
    final motion = AppMotion.enabled(context);
    final pages = Stack(children: [
      for (final page in {..._pages, _shown})
        Offstage(
          key: page.key,
          offstage: page != _shown,
          child: TickerMode(
            enabled: page == _shown,
            child: FocusScope(
                node: page.scope, child: Builder(builder: page.builder)),
          ),
        ),
    ]);
    final sized = motion
        ? AnimatedSize(
            duration: AppDurations.panelIn,
            curve: AppMotion.enterCurve,
            alignment: Alignment.topLeft,
            child: pages)
        : pages;
    final surface = FrostedSurface(
      plain: PlainGround.of(context),
      child: AnimatedBuilder(
        animation: _swap,
        child: sized,
        builder: (context, child) {
          final leaving = _swap.status == AnimationStatus.reverse;
          final t = leaving
              ? _swap.value
              : AppMotion.enterCurve.transform(_swap.value);
          return IgnorePointer(
            ignoring: leaving,
            child: Opacity(
              opacity: t,
              child: Transform.translate(
                  offset: leaving
                      ? Offset.zero
                      : Offset(
                          (_back ? -1 : 1) * AppPanel.slide * (1 - t), 0),
                  child: child),
            ),
          );
        },
      ),
    );
    final anchor = widget.anchor;
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onKeyEvent: _onKey,
      child: Stack(children: [
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _outside,
            onSecondaryTap: _outside,
          ),
        ),
        CustomSingleChildLayout(
          delegate: _PanelLayout(anchor),
          child: Semantics(
            scopesRoute: true,
            namesRoute: true,
            explicitChildNodes: true,
            label: widget.label,
            child: AnimatedBuilder(
              animation: widget.animation,
              child: Material(type: MaterialType.transparency, child: surface),
              builder: (context, child) {
                final closing =
                    widget.animation.status == AnimationStatus.reverse;
                final t = widget.animation.value;
                // Le panneau se déroule depuis son point d'ancrage ; il
                // s'efface d'un coup.
                return Opacity(
                  opacity: closing
                      ? t
                      : (t / AppMotion.unrollFadeEnd).clamp(0.0, 1.0),
                  child: UnrollReveal(
                    factor: closing ? 1 : AppMotion.enterCurve.transform(t),
                    anchorY: anchor?.top ?? 0,
                    child: child,
                  ),
                );
              },
            ),
          ),
        ),
      ]),
    );
  }
}

/// Pose le panneau à son ancre et le garde dans la fenêtre.
class _PanelLayout extends SingleChildLayoutDelegate {
  const _PanelLayout(this.anchor);
  final RelativeRect? anchor;

  static const margin = AppSpacing.sm;

  /// Une fenêtre au centre laisse voir la page tout autour.
  static const centeredMargin = AppSpacing.xl;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      constraints
          .deflate(EdgeInsets.all(anchor == null ? centeredMargin : margin))
          .loosen();

  @override
  Offset getPositionForChild(Size size, Size child) {
    final anchor = this.anchor;
    if (anchor == null) {
      return size.center(Offset.zero) - child.center(Offset.zero);
    }
    // Plus près du bord droit : le panneau s'aligne sur ce côté de l'ancre.
    final x = anchor.left > anchor.right
        ? size.width - anchor.right - child.width
        : anchor.left;
    double inside(double value, double room) =>
        value.clamp(margin, room < margin ? margin : room);
    return Offset(inside(x, size.width - child.width - margin),
        inside(anchor.top, size.height - child.height - margin));
  }

  @override
  bool shouldRelayout(_PanelLayout old) => old.anchor != anchor;
}

/// Une page du panneau, disposée comme la critique : une petite image, le
/// titre, sa ligne de contexte, le contenu, puis les actions, toujours
/// visibles.
class PanelPage extends StatelessWidget {
  const PanelPage({
    required this.title,
    this.subtitle,
    this.image,
    this.body,
    this.child,
    this.actions = const [],
    this.width = AppPanel.width,
    super.key,
  });

  final String title;
  final String? subtitle;
  final ImageData? image;
  final String? body;
  final Widget? child;
  final List<Widget> actions;
  final double width;

  static const dangerStyle = ButtonStyle(
    foregroundColor: WidgetStatePropertyAll(AppColors.error),
    iconColor: WidgetStatePropertyAll(AppColors.error),
  );

  @override
  Widget build(BuildContext context) {
    final panel = GlassPanel.maybeOf(context);
    final secondary = AppTypography.body
        .copyWith(color: AppColors.textPrimary.withValues(alpha: .88));
    return SizedBox(
      width: width,
      child: Padding(
        padding: AppPanel.padding,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(children: [
              if (panel?.canGoBack ?? false) ...[
                IconButton(
                  tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                  onPressed: panel!.back,
                  icon: const Icon(Icons.chevron_left_rounded),
                ),
                const SizedBox(width: AppSpacing.xs),
              ],
              if (image != null) ...[
                ClipRRect(
                  borderRadius: AppPanel.imageRadius,
                  child: SizedBox.fromSize(
                      size: AppPanel.imageSize,
                      child: KinosImage(image: image)),
                ),
                const SizedBox(width: AppSpacing.sm),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.sectionTitle),
                    if (subtitle != null)
                      Text(subtitle!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: secondary),
                  ],
                ),
              ),
            ]),
            if (body != null) ...[
              const SizedBox(height: AppSpacing.md),
              Flexible(
                  child: SingleChildScrollView(
                      child: Text(body!, style: secondary))),
            ],
            if (child != null) ...[
              const SizedBox(height: AppSpacing.sm),
              Flexible(child: child!),
            ],
            if (actions.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.md),
              OverflowBar(
                alignment: MainAxisAlignment.end,
                overflowAlignment: OverflowBarAlignment.end,
                spacing: AppSpacing.xs,
                overflowSpacing: AppSpacing.xs,
                children: actions,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Une page de lignes : le menu.
class PanelMenu extends StatelessWidget {
  const PanelMenu({required this.items, this.constraints, super.key});
  final List<PopupMenuEntry<dynamic>> items;
  final BoxConstraints? constraints;

  @override
  Widget build(BuildContext context) {
    final animation = ModalRoute.of(context)?.animation;
    return Semantics(
      role: SemanticsRole.menu,
      container: true,
      explicitChildNodes: true,
      child: ConstrainedBox(
      constraints: constraints ??
          const BoxConstraints(
              minWidth: AppMenu.minWidth, maxWidth: AppMenu.maxWidth),
      child: IntrinsicWidth(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.xs),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, item) in items.indexed)
                _line(animation, i, PanelRow(child: item)),
            ],
          ),
        ),
      ),
    ));
  }

  /// Les lignes arrivent en cascade, juste après le panneau.
  Widget _line(Animation<double>? animation, int index, Widget row) {
    if (animation == null) return row;
    final start = (index * AppMotion.menuLineStep).clamp(0.0, .6);
    return AnimatedBuilder(
      animation: animation,
      child: row,
      builder: (context, child) {
        final t = animation.status == AnimationStatus.reverse
            ? 1.0
            : Interval(start, 1, curve: AppMotion.enterCurve)
                .transform(animation.value);
        return Opacity(
          opacity: t,
          child: Transform.translate(
              offset: Offset(0, -AppMotion.menuLineDrop * (1 - t)),
              child: child),
        );
      },
    );
  }
}

/// Une ligne de menu en gélule : voile au survol, blanche sous le focus.
class PanelRow extends StatefulWidget {
  const PanelRow({required this.child, super.key});
  final Widget child;

  /// Vrai dans une ligne qui a le focus : elle est blanche, son contenu passe
  /// au noir.
  static bool focusedOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_RowFocus>()?.focused ?? false;

  @override
  State<PanelRow> createState() => _PanelRowState();
}

class _PanelRowState extends State<PanelRow> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ink = _focused ? AppColors.background : AppColors.textPrimary;
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onFocusChange: (value) => setState(() => _focused = value),
      child: _RowFocus(
        focused: _focused,
        child: Theme(
          data: theme.copyWith(
            focusColor: Colors.transparent,
            hoverColor: _focused ? Colors.transparent : AppPanel.rowHover,
            iconTheme: theme.iconTheme.copyWith(color: ink),
            popupMenuTheme: theme.popupMenuTheme.copyWith(
                labelTextStyle: WidgetStatePropertyAll(
                    AppTypography.cardTitle.copyWith(color: ink))),
          ),
          child: IconTheme.merge(
            data: IconThemeData(color: ink),
            child: ClipRRect(
              borderRadius: AppPanel.rowRadius,
              child: Material(
                  color: _focused ? AppColors.focus : Colors.transparent,
                  child: widget.child),
            ),
          ),
        ),
      ),
    );
  }
}

/// Une ligne qui ne ferme pas le panneau : un choix qui se coche
/// ([selected]), ou l'entrée d'une page ([opens]) avec sa valeur à droite.
class PanelChoice extends StatelessWidget {
  const PanelChoice(
      {required this.label,
      required this.onTap,
      this.value,
      this.selected = false,
      this.opens = false,
      super.key});
  final Widget label;
  final String? value;
  final bool selected;
  final bool opens;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => PanelRow(
        child: Builder(builder: (context) {
          final ink = PanelRow.focusedOf(context)
              ? AppColors.background
              : AppColors.textPrimary;
          return InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md, vertical: AppSpacing.sm),
              child: Row(children: [
                Expanded(
                  child: DefaultTextStyle(
                      style: AppTypography.cardTitle.copyWith(color: ink),
                      child: label),
                ),
                if (value != null)
                  Expanded(
                    child: Text(value!,
                        textAlign: TextAlign.end,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.body
                            .copyWith(color: ink.withValues(alpha: .75))),
                  ),
                if (opens)
                  const Icon(Icons.chevron_right_rounded)
                else if (selected)
                  const Icon(Icons.check_rounded),
              ]),
            ),
          );
        }),
      );
}

class _RowFocus extends InheritedWidget {
  const _RowFocus({required this.focused, required super.child});
  final bool focused;

  @override
  bool updateShouldNotify(_RowFocus old) => old.focused != focused;
}

/// Une ligne de menu. Avec [opensPage], son action ouvre une page du panneau
/// au lieu de le fermer.
class PanelMenuItem<T> extends PopupMenuItem<T> {
  const PanelMenuItem({
    super.value,
    super.onTap,
    super.enabled,
    super.height,
    super.padding,
    this.opensPage = false,
    required super.child,
    super.key,
  });
  final bool opensPage;

  @override
  PopupMenuItemState<T, PanelMenuItem<T>> createState() =>
      _PanelMenuItemState<T>();
}

class _PanelMenuItemState<T> extends PopupMenuItemState<T, PanelMenuItem<T>> {
  @override
  void handleTap() {
    final panel = GlassPanel.maybeOf(context);
    final action = widget.onTap;
    if (panel != null && widget.opensPage && action != null) {
      // Au retour, le focus retombe sur cette ligne, même après un clic.
      Focus.maybeOf(context, createDependency: false)
          ?.traversalDescendants
          .firstOrNull
          ?.requestFocus();
      unawaited(panel.runOpening(action));
      return;
    }
    // Une ligne sans réponse ferme tout, même depuis une deuxième page.
    if (panel != null && widget.value == null) GlassPanel.finish(context);
    super.handleTap();
  }
}
