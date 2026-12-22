import 'dart:ui' show ImageFilter;
import 'package:flutter/material.dart' as m;
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/theme/glass_filter.dart';
import 'package:kinos/widgets/shared/glass_button.dart';
import 'package:kinos/widgets/shared/pill_face.dart';

/// Le panneau de verre de Kinos : menus, fenêtres, badges. Un verre mat, sans
/// contour ni reflet ([glassFilter]), un voile sombre et une ombre portée
/// ([depth]) qui le détachent de la page. Jamais un flou de tout l'écran.
///
/// Les petits badges posés par dizaines sur les jaquettes se passent d'ombre :
/// `depth: false`. [legacy] garde l'ancien verre, pour le lecteur seul, en
/// attendant sa propre maquette.
class FrostedSurface extends m.StatelessWidget {
  const FrostedSurface(
      {required this.child,
      m.BorderRadius? borderRadius,
      this.depth = true,
      this.legacy = false,
      super.key})
      : borderRadius = borderRadius ??
            (legacy ? AppRadii.legacySheetBorder : AppRadii.sheetBorder);
  final m.Widget child;
  final m.BorderRadius borderRadius;
  final bool depth;
  final bool legacy;

  @override
  m.Widget build(m.BuildContext context) {
    final opaque = m.MediaQuery.highContrastOf(context);
    if (legacy && !opaque) {
      return _LegacyGlass(
          borderRadius: borderRadius, depth: depth, child: child);
    }
    final surface = m.DecoratedBox(
      decoration: m.BoxDecoration(
          color: opaque ? AppColors.surfaceHigh : AppGlass.panelVeil),
      // Ink must paint above the veil rather than on the page's Material.
      child: m.Material(
          type: m.MaterialType.transparency,
          textStyle: m.DefaultTextStyle.of(context).style,
          child: child),
    );
    final panel = m.ClipRRect(
        borderRadius: borderRadius,
        child: opaque
            ? surface
            : m.BackdropFilter(filter: glassFilter(), child: surface));
    if (!depth || opaque) return panel;
    return m.CustomPaint(painter: MaterialShadow(borderRadius), child: panel);
  }
}

/// L'ancien verre, gardé pour le lecteur : graphite translucide, voile plus
/// clair en haut, liseré lumineux et lueur du bas ([MaterialLight]).
class _LegacyGlass extends m.StatelessWidget {
  const _LegacyGlass(
      {required this.borderRadius, required this.depth, required this.child});
  final m.BorderRadius borderRadius;
  final bool depth;
  final m.Widget child;

  @override
  m.Widget build(m.BuildContext context) {
    final panel = m.ClipRRect(
        borderRadius: borderRadius,
        child: m.BackdropFilter(
            filter: ImageFilter.blur(
                sigmaX: AppGlass.legacyBlur, sigmaY: AppGlass.legacyBlur),
            child: m.DecoratedBox(
              decoration: m.BoxDecoration(
                color: AppGlass.legacySurface,
                borderRadius: borderRadius,
                border: m.Border.all(color: AppMaterial.edge),
              ),
              child: m.CustomPaint(
                painter: MaterialLight(borderRadius),
                child: m.Material(
                    type: m.MaterialType.transparency,
                    textStyle: m.DefaultTextStyle.of(context).style,
                    child: child),
              ),
            )));
    if (!depth) return panel;
    return m.CustomPaint(painter: MaterialShadow(borderRadius), child: panel);
  }
}

/// Ce que [MaterialLight] éclaire.
enum MaterialKind {
  /// Panneau : lueur du bas en bande ; de la taille d'une commande
  /// (sélecteur, onglets, puce), la lumière d'un bouton.
  panel,

  /// Bouton de verre : la lueur suit son contour, et un point de brillance
  /// avive son liseré.
  button,

  /// Bouton principal, plein : la lumière d'un bouton, en blanc, et des
  /// liserés plus marqués.
  primary,
}

/// La lumière de la matière, peinte sous le contenu d'un panneau : voile
/// vertical, lueur du bas et liseré du bord haut. [active] l'avive pour
/// l'élément sélectionné (onglet, puce, segment).
class MaterialLight extends m.CustomPainter {
  const MaterialLight(this.borderRadius,
      {this.active = false,
      this.glow,
      this.rim,
      this.kind = MaterialKind.panel,
      this.shine});
  final m.BorderRadius borderRadius;
  final bool active;

  /// La lueur du bas, teintée (bouton d'une fiche) ; blanche sinon.
  final m.Color? glow;

  /// La couleur des reflets des bords (haut et bas) : la teinte claire
  /// d'une fiche ; blanche sinon. Leur intensité ne change pas.
  final m.Color? rim;

  final MaterialKind kind;

  /// La couleur du point de brillance d'un bouton : la teinte vive d'une
  /// fiche ; un blanc atténué sinon.
  final m.Color? shine;

  @override
  void paint(m.Canvas canvas, m.Size size) {
    if (size.isEmpty) return;
    final bounds = m.Offset.zero & size;
    final rrect = borderRadius.toRRect(bounds);
    final primary = kind == MaterialKind.primary;
    // La lumière d'un bouton : pour lui, et pour un panneau de sa taille.
    final lit = kind != MaterialKind.panel ||
        (size.height >= AppMaterial.controlMinHeight &&
            size.height <= AppMaterial.controlMaxHeight);
    canvas.save();
    canvas.clipRRect(rrect);
    if (!primary) {
      canvas.drawRect(
          bounds,
          m.Paint()
            ..shader = const m.LinearGradient(
              begin: m.Alignment.topCenter,
              end: m.Alignment.bottomCenter,
              colors: [AppMaterial.sheenTop, AppMaterial.sheenBottom],
            ).createShader(bounds));
    }
    if (lit) {
      _paintButtonLight(canvas, bounds, rrect);
    } else {
      _paintGlowBand(canvas, size);
    }
    canvas.restore();
    // Liseré : le contour, clair en haut, éteint après quelques pixels sur
    // les flancs, puis qui revient, plus faible, sur le bord bas.
    final top = (AppMaterial.highlightDepth / size.height).clamp(0.0, .5);
    final bottom =
        (1 - AppMaterial.lowlightDepth / size.height).clamp(top, 1.0);
    canvas.drawRRect(
        rrect.deflate(.5),
        m.Paint()
          ..style = m.PaintingStyle.stroke
          ..strokeWidth = 1
          ..shader = m.LinearGradient(
            begin: m.Alignment.topCenter,
            end: m.Alignment.bottomCenter,
            stops: [0, top, bottom, 1],
            colors: [
              _tinted(primary
                  ? AppMaterial.primaryHighlight
                  : active
                      ? AppMaterial.activeHighlight
                      : AppMaterial.highlight),
              _tinted(const m.Color(0x00FFFFFF)),
              _tinted(const m.Color(0x00FFFFFF)),
              _tinted(
                  primary ? AppMaterial.primaryLowlight : AppMaterial.lowlight),
            ],
          ).createShader(bounds));
    if (lit) _paintShineRim(canvas, bounds, rrect);
  }

  /// La lueur d'un panneau : une bande qui monte du bas.
  void _paintGlowBand(m.Canvas canvas, m.Size size) {
    final glowHeight = (size.height * AppMaterial.glowFraction)
        .clamp(0.0, AppMaterial.glowMaxHeight);
    final glow =
        m.Rect.fromLTRB(0, size.height - glowHeight, size.width, size.height);
    canvas.drawRect(
        glow,
        m.Paint()
          ..shader = m.LinearGradient(
            begin: m.Alignment.bottomCenter,
            end: m.Alignment.topCenter,
            colors: [
              this.glow ?? (active ? AppMaterial.activeGlow : AppMaterial.glow),
              (this.glow ?? AppMaterial.glow).withValues(alpha: 0),
            ],
          ).createShader(glow));
  }

  /// La lueur d'un bouton, qui épouse son contour : tout ce qui déborde
  /// d'une copie de sa forme, agrandie puis remontée vers la gauche,
  /// flouté. Il n'en reste qu'un croissant en bas, vers la droite.
  /// Puis le reflet léger du haut à gauche. Peint sous le découpage du
  /// bouton.
  void _paintButtonLight(m.Canvas canvas, m.Rect bounds, m.RRect rrect) {
    final scale = (bounds.height / AppMaterial.buttonReferenceHeight)
        .clamp(AppMaterial.controlScaleMin, AppMaterial.controlScaleMax);
    const white = m.Color(0xFFFFFFFF);
    final base = kind == MaterialKind.primary
        ? white.withValues(alpha: AppMaterial.primaryGlow)
        : glow?.withValues(alpha: AppMaterial.buttonGlowTint) ??
            white.withValues(alpha: AppMaterial.buttonGlowNeutral);
    final color = active
        ? base.withValues(
            alpha: (base.a + AppMaterial.buttonGlowActive).clamp(0.0, 1.0))
        : base;
    canvas.drawPath(
        m.Path()
          ..fillType = m.PathFillType.evenOdd
          ..addRect(bounds.inflate(AppMaterial.buttonGlowBlur * 3))
          ..addRRect(rrect
              .inflate(AppMaterial.buttonGlowInset * scale)
              .shift(AppMaterial.buttonGlowOffset * scale)),
        m.Paint()
          ..color = color
          ..maskFilter = m.MaskFilter.blur(
              m.BlurStyle.normal,
              m.Shadow.convertRadiusToSigma(
                  AppMaterial.buttonGlowBlur * scale)));
    final shine = _shine;
    // Le reflet reste près du bout gauche, même sur une forme très large.
    final head = m.Rect.fromLTWH(
        bounds.left,
        bounds.top,
        bounds.width.clamp(0.0, bounds.height * AppMaterial.shineSpotReach),
        bounds.height);
    final spot = m.Size(head.width * AppMaterial.shineSpotSize.width,
        head.height * AppMaterial.shineSpotSize.height);
    final center = AppMaterial.shineSpotCenter.withinRect(head);
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.scale(1, spot.height / spot.width);
    canvas.drawCircle(
        m.Offset.zero,
        spot.width,
        m.Paint()
          ..shader = m.RadialGradient(
            colors: [
              shine.withValues(alpha: shine.a * AppMaterial.shineSpot),
              shine.withValues(alpha: 0),
            ],
            stops: const [0, AppMaterial.shineSpotFade],
          ).createShader(
              m.Rect.fromCircle(center: m.Offset.zero, radius: spot.width)));
    canvas.restore();
  }

  /// Le point de brillance : le liseré s'avive autour de 10 h, vu depuis
  /// le centre du bout gauche (le centre d'un bouton rond), pour qu'il
  /// reste sur l'arrondi d'une forme large au lieu de glisser vers son
  /// milieu.
  void _paintShineRim(m.Canvas canvas, m.Rect bounds, m.RRect rrect) {
    final shine = _shine;
    final clear = shine.withValues(alpha: 0);
    final pivot = (bounds.height / bounds.width).clamp(0.0, 1.0) - 1;
    canvas.drawRRect(
        rrect.deflate(.5),
        m.Paint()
          ..style = m.PaintingStyle.stroke
          ..strokeWidth = 1
          ..shader = m.SweepGradient(
            center: m.Alignment(pivot, 0),
            colors: [clear, clear, shine, clear, clear],
            stops: const [
              0,
              AppMaterial.shineAngle - AppMaterial.shineSpread,
              AppMaterial.shineAngle,
              AppMaterial.shineAngle + AppMaterial.shineSpread,
              1,
            ],
          ).createShader(bounds));
  }

  /// La teinte vive sur une fiche ; blanc sur le bouton principal, blanc
  /// atténué ailleurs.
  m.Color get _shine =>
      shine ??
      (kind == MaterialKind.primary
          ? const m.Color(0xFFFFFFFF)
          : rim != null
              ? vividOf(rim!)
              : const m.Color(0xFFFFFFFF)
                  .withValues(alpha: AppMaterial.shineNeutral));

  /// Un reflet blanc, dans la teinte [rim] à la même intensité.
  m.Color _tinted(m.Color white) =>
      rim == null ? white : rim!.withValues(alpha: white.a);

  @override
  bool shouldRepaint(MaterialLight oldDelegate) =>
      oldDelegate.borderRadius != borderRadius ||
      oldDelegate.active != active ||
      oldDelegate.glow != glow ||
      oldDelegate.rim != rim ||
      oldDelegate.kind != kind ||
      oldDelegate.shine != shine;
}

/// La monture du bouton principal, peinte hors de lui seulement : une
/// bande de verre bordée d'un trait fin et, avec [halo], un halo de sa
/// couleur.
class PrimaryMount extends m.CustomPainter {
  const PrimaryMount(this.borderRadius, this.color,
      {this.halo = 0, this.haloColor});
  final m.BorderRadius borderRadius;
  final m.Color color;

  /// La couleur du halo ; [color] par défaut.
  final m.Color? haloColor;

  /// La force du halo ; 0 pour aucun.
  final double halo;

  @override
  void paint(m.Canvas canvas, m.Size size) {
    if (size.isEmpty) return;
    final rrect = borderRadius.toRRect(m.Offset.zero & size);
    const width = AppMaterial.primaryMountWidth;
    canvas.save();
    canvas.clipPath(m.Path()
      ..fillType = m.PathFillType.evenOdd
      ..addRect((m.Offset.zero & size).inflate(AppMaterial.primaryHaloBlur * 2))
      ..addRRect(rrect));
    if (halo > 0) {
      canvas.drawRRect(
          rrect,
          m.Paint()
            ..color = (haloColor ?? color).withValues(alpha: halo)
            ..maskFilter = m.MaskFilter.blur(
                m.BlurStyle.normal,
                m.Shadow.convertRadiusToSigma(
                    AppMaterial.primaryHaloBlur / 2)));
    }
    canvas.drawRRect(
        rrect.inflate(width / 2),
        m.Paint()
          ..style = m.PaintingStyle.stroke
          ..strokeWidth = width
          ..color = color.withValues(alpha: AppMaterial.primaryMount));
    canvas.drawRRect(
        rrect.inflate(width + .5),
        m.Paint()
          ..style = m.PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = color.withValues(alpha: AppMaterial.primaryMountEdge));
    canvas.restore();
  }

  @override
  bool shouldRepaint(PrimaryMount oldDelegate) =>
      oldDelegate.borderRadius != borderRadius ||
      oldDelegate.color != color ||
      oldDelegate.haloColor != haloColor ||
      oldDelegate.halo != halo;
}

/// Ombre portée d'un panneau translucide, peinte seulement hors de sa
/// forme : sous le verre, elle assombrirait ce qu'on voit à travers.
class MaterialShadow extends m.CustomPainter {
  const MaterialShadow(this.borderRadius);
  final m.BorderRadius borderRadius;

  @override
  void paint(m.Canvas canvas, m.Size size) {
    if (size.isEmpty) return;
    final rrect = borderRadius.toRRect(m.Offset.zero & size);
    final reach = AppMaterial.shadowBlur * 2 + AppMaterial.shadowOffset.dy;
    canvas.save();
    canvas.clipPath(m.Path()
      ..fillType = m.PathFillType.evenOdd
      ..addRect((m.Offset.zero & size).inflate(reach))
      ..addRRect(rrect));
    canvas.drawRRect(
        rrect.shift(AppMaterial.shadowOffset),
        m.Paint()
          ..color = AppMaterial.shadow
          ..maskFilter = m.MaskFilter.blur(m.BlurStyle.normal,
              m.Shadow.convertRadiusToSigma(AppMaterial.shadowBlur / 2)));
    canvas.restore();
  }

  @override
  bool shouldRepaint(MaterialShadow oldDelegate) =>
      oldDelegate.borderRadius != borderRadius;
}

/// Fond d'un élément sélectionné dans un groupe (onglet de la capsule,
/// ligne d'une fenêtre) : le remplissage d'un choix actif, sans contour.
class ActiveMaterial extends m.StatelessWidget {
  const ActiveMaterial(
      {this.borderRadius = AppMaterial.pill, this.child, super.key});
  final m.BorderRadius borderRadius;
  final m.Widget? child;

  @override
  m.Widget build(m.BuildContext context) => m.DecoratedBox(
        decoration: m.BoxDecoration(
          color: activePillFill(context),
          borderRadius: borderRadius,
        ),
        child: child ?? const m.SizedBox.expand(),
      );
}

m.Widget _dialog(m.BuildContext context, m.Dialog dialog) {
  final panel = m.Dialog(
    insetPadding: dialog.insetPadding,
    insetAnimationDuration: dialog.insetAnimationDuration,
    insetAnimationCurve: dialog.insetAnimationCurve,
    alignment: dialog.alignment,
    constraints: dialog.constraints,
    semanticsRole: dialog.semanticsRole,
    backgroundColor: m.Colors.transparent,
    surfaceTintColor: m.Colors.transparent,
    elevation: 0,
    shape: const m.RoundedRectangleBorder(borderRadius: AppRadii.sheetBorder),
    child: FrostedSurface(child: dialog.child ?? const m.SizedBox.shrink()),
  );
  final animation = m.ModalRoute.of(context)?.animation;
  if (animation == null || !AppMotion.enabled(context)) return panel;
  return m.AnimatedBuilder(
    animation: animation,
    child: panel,
    builder: (context, child) => m.Transform.translate(
      offset: m.Offset(0,
          AppSpacing.sm * (1 - AppMotion.easeOut.transform(animation.value))),
      child: child,
    ),
  );
}

class GlassDialog extends m.Dialog {
  const GlassDialog(
      {super.key,
      super.backgroundColor,
      super.elevation,
      super.shadowColor,
      super.surfaceTintColor,
      super.insetAnimationDuration,
      super.insetAnimationCurve,
      super.insetPadding,
      super.clipBehavior,
      super.shape,
      super.alignment,
      super.child,
      super.semanticsRole,
      super.constraints});
  const GlassDialog.fullscreen(
      {super.key,
      super.backgroundColor,
      super.insetAnimationDuration,
      super.insetAnimationCurve,
      super.child,
      super.semanticsRole})
      : super.fullscreen();
  @override
  m.Widget build(m.BuildContext context) => _dialog(context, this);
}

class GlassAlertDialog extends m.AlertDialog {
  const GlassAlertDialog(
      {super.key,
      super.icon,
      super.iconPadding,
      super.iconColor,
      super.title,
      super.titlePadding,
      super.titleTextStyle,
      super.content,
      super.contentPadding,
      super.contentTextStyle,
      super.actions,
      super.actionsPadding,
      super.actionsAlignment,
      super.actionsOverflowAlignment,
      super.actionsOverflowDirection,
      super.actionsOverflowButtonSpacing,
      super.buttonPadding,
      super.backgroundColor,
      super.elevation,
      super.shadowColor,
      super.surfaceTintColor,
      super.semanticLabel,
      super.insetPadding,
      super.clipBehavior,
      super.shape,
      super.alignment,
      super.constraints,
      super.scrollable});
  @override
  m.Widget build(m.BuildContext context) =>
      _dialog(context, super.build(context) as m.Dialog);
}

class GlassSimpleDialog extends m.SimpleDialog {
  const GlassSimpleDialog(
      {super.key,
      super.title,
      super.titlePadding,
      super.titleTextStyle,
      super.children,
      super.contentPadding,
      super.backgroundColor,
      super.elevation,
      super.shadowColor,
      super.surfaceTintColor,
      super.semanticLabel,
      super.insetPadding,
      super.clipBehavior,
      super.shape,
      super.alignment,
      super.constraints});
  @override
  m.Widget build(m.BuildContext context) =>
      _dialog(context, super.build(context) as m.Dialog);
}

List<m.PopupMenuEntry<T>> _entries<T>(List<m.PopupMenuEntry<T>> items,
        {m.Offset? anchor}) =>
    items.isEmpty ? items : [_GlassMenuEntry<T>(items, anchor: anchor)];

class _GlassMenuEntry<T> extends m.PopupMenuEntry<T> {
  const _GlassMenuEntry(this.items, {this.anchor});
  final List<m.PopupMenuEntry<T>> items;

  /// Le point d'où le menu s'ouvre (le clic) : il en sort.
  final m.Offset? anchor;
  @override
  double get height => items.fold(0, (total, item) => total + item.height);
  @override
  bool represents(T? value) => items.any((item) => item.represents(value));
  @override
  m.State<_GlassMenuEntry<T>> createState() => _GlassMenuEntryState<T>();
}

/// Le menu apparaît d'un coup, depuis son point d'ancrage : un léger
/// agrandissement et un fondu, au lieu du déroulé ligne à ligne de
/// Material.
class _GlassMenuEntryState<T> extends m.State<_GlassMenuEntry<T>>
    with m.SingleTickerProviderStateMixin {
  late final _controller =
      m.AnimationController(vsync: this, duration: AppDurations.menuIn);
  late final _curve =
      m.CurvedAnimation(parent: _controller, curve: AppMotion.enterCurve);
  m.Alignment _origin = m.Alignment.topLeft;

  @override
  void initState() {
    super.initState();
    // Première image invisible : le menu est posé, on sait alors de quel
    // coin il sort (il peut s'ouvrir vers le haut ou la gauche près d'un
    // bord).
    m.WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final box = context.findRenderObject() as m.RenderBox?;
      final anchor = widget.anchor;
      if (box != null && box.hasSize && anchor != null) {
        final rect = box.localToGlobal(m.Offset.zero) & box.size;
        _origin = m.Alignment(
            ((anchor.dx - rect.left) / rect.width * 2 - 1).clamp(-1.0, 1.0),
            ((anchor.dy - rect.top) / rect.height * 2 - 1).clamp(-1.0, 1.0));
      }
      if (AppMotion.enabled(context)) {
        _controller.forward();
      } else {
        _controller.value = 1;
      }
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  m.Widget build(m.BuildContext context) => m.AnimatedBuilder(
        animation: _curve,
        builder: (context, child) => m.Opacity(
          opacity: _curve.value,
          child: m.Transform.scale(
            scale: AppMotion.menuInScale +
                (1 - AppMotion.menuInScale) * _curve.value,
            alignment: _origin,
            child: child,
          ),
        ),
        child: FrostedSurface(
            child: m.Padding(
                padding: const m.EdgeInsets.all(AppSpacing.xs),
                child: m.Column(
                    mainAxisSize: m.MainAxisSize.min,
                    crossAxisAlignment: m.CrossAxisAlignment.stretch,
                    // Les lignes arrivent en cascade, juste après le menu.
                    children: [
                      for (final (i, item) in widget.items.indexed)
                        _MenuLine(
                            animation: m.CurvedAnimation(
                                parent: _controller,
                                curve: m.Interval(
                                    (i * AppMotion.menuLineStep).clamp(0.0, .6),
                                    1,
                                    curve: AppMotion.enterCurve)),
                            // Chaque ligne a sa surface : le reflet du
                            // survol s'y peint, arrondi avec elle, et non
                            // sur le menu en rectangle.
                            child: m.ClipRRect(
                                borderRadius: AppRadii.controlBorder,
                                child: m.Material(
                                    type: m.MaterialType.transparency,
                                    child: item))),
                    ]))),
      );
}

/// Une ligne de menu qui entre (fondu, légère descente) avec son menu.
class _MenuLine extends m.StatelessWidget {
  const _MenuLine({required this.animation, required this.child});
  final m.Animation<double> animation;
  final m.Widget child;

  @override
  m.Widget build(m.BuildContext context) => m.AnimatedBuilder(
        animation: animation,
        child: child,
        builder: (context, child) => m.FadeTransition(
          opacity: m.AlwaysStoppedAnimation(animation.value),
          child: m.Transform.translate(
              offset:
                  m.Offset(0, -AppMotion.menuLineDrop * (1 - animation.value)),
              child: child),
        ),
      );
}

Future<T?> showGlassMenu<T>({
  required m.BuildContext context,
  m.RelativeRect? position,
  m.PopupMenuPositionBuilder? positionBuilder,
  required List<m.PopupMenuEntry<T>> items,
  double? elevation,
  m.Color? shadowColor,
  m.Color? surfaceTintColor,
  String? semanticLabel,
  m.ShapeBorder? shape,
  m.EdgeInsetsGeometry? menuPadding,
  m.Color? color,
  bool useRootNavigator = false,
  m.BoxConstraints? constraints,
  m.Clip clipBehavior = m.Clip.none,
  m.RouteSettings? routeSettings,
  m.AnimationStyle? popUpAnimationStyle,
  bool? requestFocus,
}) =>
    m.showMenu<T>(
        context: context,
        position: position,
        positionBuilder: positionBuilder,
        items: _entries(items,
            anchor: position == null
                ? null
                : m.Offset(position.left, position.top)),
        elevation: 0,
        color: m.Colors.transparent,
        surfaceTintColor: m.Colors.transparent,
        shadowColor: shadowColor,
        semanticLabel: semanticLabel,
        shape:
            const m.RoundedRectangleBorder(borderRadius: AppRadii.sheetBorder),
        menuPadding: m.EdgeInsets.zero,
        useRootNavigator: useRootNavigator,
        constraints: constraints,
        clipBehavior: clipBehavior,
        routeSettings: routeSettings,
        // L'entrée est portée par le menu lui-même (cf.
        // [_GlassMenuEntryState]) ; la route ne fait que le fondu de sortie.
        popUpAnimationStyle: AppMotion.enabled(context)
            ? popUpAnimationStyle ??
                const m.AnimationStyle(
                    duration: Duration.zero,
                    reverseDuration: AppDurations.menuOut,
                    curve: AppMotion.easeOut,
                    reverseCurve: AppMotion.exitCurve)
            : m.AnimationStyle.noAnimation,
        requestFocus: requestFocus);

class GlassPopupMenuButton<T> extends m.PopupMenuButton<T> {
  GlassPopupMenuButton({
    super.key,
    super.onOpened,
    super.onSelected,
    super.onCanceled,
    super.tooltip,
    super.shadowColor,
    super.padding,
    super.child,
    super.borderRadius,
    super.splashRadius,
    super.icon,
    super.iconSize,
    super.offset,
    super.enabled,
    super.iconColor,
    super.enableFeedback,
    super.constraints,
    super.position,
    super.clipBehavior,
    super.useRootNavigator,
    m.AnimationStyle? popUpAnimationStyle,
    super.routeSettings,
    super.style,
    super.requestFocus,
    required m.PopupMenuItemBuilder<T> itemBuilder,
    m.Color? color,
    m.Color? surfaceTintColor,
    double? elevation,
    m.EdgeInsetsGeometry? menuPadding,
    m.ShapeBorder? shape,
  }) : super(
            popUpAnimationStyle: popUpAnimationStyle ??
                const m.AnimationStyle(
                    duration: Duration.zero,
                    reverseDuration: AppDurations.menuOut,
                    curve: AppMotion.easeOut,
                    reverseCurve: AppMotion.exitCurve),
            itemBuilder: (context) => _entries(itemBuilder(context)),
            color: m.Colors.transparent,
            surfaceTintColor: m.Colors.transparent,
            elevation: 0,
            menuPadding: m.EdgeInsets.zero,
            shape: const m.RoundedRectangleBorder(
                borderRadius: AppRadii.sheetBorder));
}
