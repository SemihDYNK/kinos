import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/providers/dashboard/hero_items_provider.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/util/adaptive_layout/adaptive_layout.dart';

/// Le passage d'un serveur à l'autre, pour qui le commande : deux lames de
/// verre se ferment sur la page, le nom du serveur s'y écrit, puis elles
/// s'ouvrent sur le nouvel accueil. Sans [ServerPassageView] à l'écran, tout
/// répond aussitôt.
class ServerPassage {
  _ServerPassageViewState? _view;

  /// La relecture de l'accueil pour le nouveau serveur, que les lames
  /// attendent avant de s'ouvrir.
  Future<void>? home;

  /// Ferme les lames ; rendu une fois la page cachée.
  Future<void> close(String label) async => _view?._close(label);

  /// Ouvre les lames quand l'accueil est prêt.
  Future<void> open() async => _view?._open();
}

final serverPassageProvider = Provider<ServerPassage>((ref) => ServerPassage());

/// [child], et par-dessus les lames pendant un passage.
class ServerPassageView extends ConsumerStatefulWidget {
  const ServerPassageView({required this.child, super.key});
  final Widget child;

  @override
  ConsumerState<ServerPassageView> createState() => _ServerPassageViewState();
}

class _ServerPassageViewState extends ConsumerState<ServerPassageView>
    with TickerProviderStateMixin {
  final _page = GlobalKey();
  late final ServerPassage _passage = ref.read(serverPassageProvider);

  /// 0 : lames hors de l'écran ; 1 : fermées.
  late final _blades = AnimationController(
      vsync: this,
      duration: AppServerPassage.close,
      reverseDuration: AppServerPassage.open);
  late final _name = AnimationController(
      vsync: this,
      duration: AppServerPassage.nameIn,
      reverseDuration: AppServerPassage.nameOut);

  /// Derrière le verre, de l'ancienne page (0) à la nouvelle (1).
  late final _swap =
      AnimationController(vsync: this, duration: AppServerPassage.swap);

  String? _label;
  ui.Image? _before;
  ui.Image? _after;
  bool _slow = false;
  Timer? _slowTimer;
  Future<void> _read = Future.value();

  /// Un passage commencé pendant un autre prend sa suite.
  int _turn = 0;

  @override
  void initState() {
    super.initState();
    _passage._view = this;
  }

  @override
  void dispose() {
    if (_passage._view == this) _passage._view = null;
    _slowTimer?.cancel();
    _blades.dispose();
    _name.dispose();
    _swap.dispose();
    _before?.dispose();
    _after?.dispose();
    super.dispose();
  }

  // Choisi au clavier, le passage se joue quand même : il dit où l'on va.
  bool get _still =>
      MediaQuery.disableAnimationsOf(context) ||
      MediaQuery.accessibleNavigationOf(context);

  /// La fin d'une animation, ou de son temps : une fenêtre cachée ne dessine
  /// plus, et le changement de serveur ne l'attend pas.
  Future<void> _play(TickerFuture run, Duration length) => run.orCancel
      .timeout(length * 2, onTimeout: () {})
      .catchError((Object _) {}, test: (error) => error is TickerCanceled);

  Future<void> _frame() => WidgetsBinding.instance.endOfFrame
      .timeout(AppServerPassage.swap, onTimeout: () {});

  Future<void> _close(String label) async {
    final turn = ++_turn;
    _slowTimer?.cancel();
    final fresh = _label == null;
    // Le menu qui vient de se fermer ne doit pas rester dans l'image.
    if (fresh) await _frame();
    if (!mounted || turn != _turn) return;
    final still = _still;
    setState(() {
      if (fresh) _before = _picture();
      _label = label;
      _slow = false;
    });
    _name.value = 0;
    if (still) {
      _blades.value = 1;
      _name.value = 1;
      await _frame();
    } else {
      await _play(_blades.forward(), AppServerPassage.close);
      if (!mounted || turn != _turn) return;
      _blades.value = 1;
      _name.forward();
    }
    _read = Future.delayed(still ? Duration.zero : AppServerPassage.hold);
    _slowTimer = Timer(AppServerPassage.slowAfter, () {
      if (mounted) setState(() => _slow = true);
    });
  }

  Future<void> _open() async {
    final turn = _turn;
    if (_label == null) return;
    await Future.wait([_ready(), _read]);
    if (!mounted || turn != _turn) return;
    _slowTimer?.cancel();
    if (!_still) {
      setState(() {
        _slow = false;
        _after = _picture();
      });
      await _play(_swap.forward(from: 0), AppServerPassage.swap);
      if (!mounted || turn != _turn) return;
      _swap.value = 1;
      _name.reverse();
      await Future.delayed(AppServerPassage.nameLead);
      if (!mounted || turn != _turn) return;
      await _play(_blades.reverse(), AppServerPassage.open);
      if (!mounted || turn != _turn) return;
    }
    final images = [_before, _after];
    _blades.value = 0;
    _name.value = 0;
    _swap.value = 0;
    setState(() {
      _label = _before = _after = null;
      _slow = false;
    });
    for (final image in images) {
      image?.dispose();
    }
  }

  /// L'accueil du nouveau serveur est lu, et l'image de son bandeau chargée.
  /// Jamais plus de [AppServerPassage.limit] : une page à moitié prête vaut
  /// mieux qu'un verre qui ne s'ouvre pas.
  Future<void> _ready() async {
    Future<void> load() async {
      // L'accueil apprend le changement à l'image suivante.
      await _frame();
      await _frame();
      await _passage.home;
      final movies = await ref.read(heroItemsProvider.future);
      final backdrop = movies.firstOrNull?.images?.backDrop?.firstOrNull;
      if (backdrop == null || !mounted) return;
      await precacheImage(backdrop.imageProvider, context, onError: (_, __) {});
      await _frame();
      await _frame();
    }

    try {
      await load().timeout(AppServerPassage.limit);
    } catch (_) {
      // Injoignable ou trop lent : l'accueil le dira lui-même.
    }
  }

  /// La page, petite et floue : ce qu'on en voit à travers le verre. Une
  /// image fixe, plutôt qu'un flou recalculé à chaque image.
  ui.Image? _picture() {
    final page = _page.currentContext?.findRenderObject();
    if (page is! RenderRepaintBoundary || page.size.isEmpty) return null;
    try {
      final sharp = page.toImageSync(pixelRatio: AppServerPassage.scale);
      final recorder = ui.PictureRecorder();
      Canvas(recorder).drawImage(
          sharp,
          Offset.zero,
          Paint()
            ..imageFilter = ui.ImageFilter.blur(
                sigmaX: AppServerPassage.blur * AppServerPassage.scale,
                sigmaY: AppServerPassage.blur * AppServerPassage.scale,
                tileMode: TileMode.clamp));
      final picture = recorder.endRecording();
      final blurred = picture.toImageSync(sharp.width, sharp.height);
      picture.dispose();
      sharp.dispose();
      return blurred;
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final label = _label;
    return Stack(fit: StackFit.passthrough, children: [
      ExcludeFocus(
        excluding: label != null,
        child: AnimatedBuilder(
          animation: _blades,
          // La page se pose pendant que les lames s'ouvrent.
          builder: (context, child) => Transform.scale(
              scale: 1 +
                  AppServerPassage.settle *
                      AppServerPassage.curve.transform(_blades.value),
              child: child),
          child: RepaintBoundary(key: _page, child: widget.child),
        ),
      ),
      if (label != null)
        Positioned.fill(
          child: AbsorbPointer(
            // Dit par la page dessous (`OpeningServerView`).
            child: ExcludeSemantics(
              child: Stack(children: [
                Positioned.fill(
                  child: RepaintBoundary(
                    child: CustomPaint(
                        painter: _BladesPainter(
                            before: _before,
                            after: _after,
                            closed: _blades,
                            swap: _swap)),
                  ),
                ),
                Positioned.fill(child: _Name(label, _name, slow: _slow)),
              ]),
            ),
          ),
        ),
    ]);
  }
}

/// Le nom du serveur, dans la grande typographie des titres : les lettres
/// arrivent écartées et se resserrent, comme celles de l'intro.
class _Name extends StatelessWidget {
  const _Name(this.label, this.animation, {required this.slow});
  final String label;
  final Animation<double> animation;
  final bool slow;

  @override
  Widget build(BuildContext context) {
    const style = AppTypography.heroEditorial;
    return Padding(
      padding: EdgeInsets.symmetric(
          horizontal: AdaptiveLayout.of(context).sideBarWidth +
              AppSpacing.screenPadding),
      child: Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const SizedBox(height: AppSpacing.xxl),
          AnimatedBuilder(
            animation: animation,
            builder: (context, _) {
              final shown = AppMotion.enterCurve.transform(animation.value);
              final leaving = animation.status == AnimationStatus.reverse;
              return Opacity(
                opacity: shown,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label.toUpperCase(),
                    maxLines: 1,
                    style: style.copyWith(
                        letterSpacing: style.letterSpacing! +
                            (leaving ? 0 : AppServerPassage.spread) *
                                (1 - shown)),
                  ),
                ),
              );
            },
          ),
          SizedBox(
            height: AppSpacing.xxl,
            child: AnimatedOpacity(
              opacity: slow ? 1 : 0,
              duration: AppDurations.selection,
              child: Align(
                alignment: Alignment.bottomCenter,
                child: Text('Ouverture du serveur…',
                    style: AppTypography.body.copyWith(
                        color: AppColors.textPrimary.withValues(alpha: .75))),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

/// Les deux lames, taillées dans le biais de celles du K.
class _BladesPainter extends CustomPainter {
  _BladesPainter(
      {required this.before,
      required this.after,
      required this.closed,
      required this.swap})
      : super(repaint: Listenable.merge([closed, swap]));
  final ui.Image? before;
  final ui.Image? after;
  final Animation<double> closed;
  final Animation<double> swap;

  @override
  void paint(Canvas canvas, Size size) {
    if (closed.value == 0) return;
    // La lame de droite part un souffle après l'autre.
    _blade(canvas, size, right: true, from: AppServerPassage.lag, to: 1);
    _blade(canvas, size, right: false, from: 0, to: 1 - AppServerPassage.lag);
  }

  void _blade(Canvas canvas, Size size,
      {required bool right, required double from, required double to}) {
    final shut = Interval(from, to, curve: AppServerPassage.curve)
        .transform(closed.value);
    final away =
        size.width * AppServerPassage.travel * (1 - shut) * (right ? 1 : -1);
    // Un pixel de recouvrement : pas de jour entre les lames fermées.
    final lap = right ? -1.0 : 0.0;
    final top = Offset(size.width * AppServerPassage.seamTop + away + lap, 0);
    final foot = Offset(
        size.width * AppServerPassage.seamBottom + away + lap, size.height);
    final far = right ? size.width * 2 : -size.width;
    final shape = Path()
      ..moveTo(top.dx, top.dy)
      ..lineTo(foot.dx, foot.dy)
      ..lineTo(far, size.height)
      ..lineTo(far, 0)
      ..close();
    final frame = Offset.zero & size;

    canvas.save();
    canvas.clipPath(shape);
    canvas.drawRect(frame, Paint()..color = AppColors.background);
    void seen(ui.Image? image, double opacity) {
      if (image == null || opacity == 0) return;
      canvas.drawImageRect(
          image,
          Offset.zero & Size(image.width.toDouble(), image.height.toDouble()),
          frame,
          Paint()
            ..filterQuality = FilterQuality.medium
            ..color = Colors.black.withValues(alpha: opacity));
    }

    seen(before, 1);
    seen(after, AppMotion.easeOut.transform(swap.value));
    canvas.drawRect(
        frame,
        Paint()
          ..color = AppColors.background
              .withValues(alpha: AppServerPassage.darkness));
    // Un reflet large, qui s'éteint en s'éloignant de l'arête.
    final across = right ? 1 : -1;
    canvas.drawRect(
        frame,
        Paint()
          ..shader = ui.Gradient.linear(
              Offset.lerp(top, foot, .5)!,
              Offset.lerp(top, foot, .5)! +
                  Offset(size.width * AppServerPassage.sheenWidth * across, 0),
              [
                AppColors.textPrimary.withValues(
                    alpha: AppServerPassage.sheen * (right ? .5 : 1)),
                AppColors.textPrimary.withValues(alpha: 0),
              ]));
    canvas.restore();

    // L'arête : vive en haut, éteinte en bas, comme les autres verres.
    canvas.drawLine(
        top,
        foot,
        Paint()
          ..isAntiAlias = true
          ..strokeWidth = AppServerPassage.edgeWidth
          ..shader = ui.Gradient.linear(top, foot, [
            AppColors.textPrimary
                .withValues(alpha: AppServerPassage.edge * (right ? .4 : 1)),
            AppColors.textPrimary.withValues(alpha: AppServerPassage.edgeFoot),
          ]));
  }

  @override
  bool shouldRepaint(_BladesPainter old) =>
      old.before != before || old.after != after;
}
