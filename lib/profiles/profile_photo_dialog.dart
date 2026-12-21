import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/profiles/profile_photo.dart';
import 'package:kinos/profiles/servers/profile_providers.dart';
import 'package:kinos/screens/shared/kinos_notification_overlay.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/util/custom_cache_manager.dart';
import 'package:kinos/util/localization_helper.dart';
import 'package:kinos/util/string_extensions.dart';
import 'package:kinos/widgets/shared/frosted_surface.dart';
import 'package:kinos/widgets/shared/kinos_window.dart';

Future<void> showProfilePhotoDialog(BuildContext context) => showDialog(
      context: context,
      builder: (context) => const GlassDialog(child: ProfilePhotoDialog()),
    );

/// La photo du profil actif : la changer ou la retirer.
class ProfilePhotoDialog extends ConsumerStatefulWidget {
  const ProfilePhotoDialog({super.key});

  @override
  ConsumerState<ProfilePhotoDialog> createState() => _ProfilePhotoDialogState();
}

class _ProfilePhotoDialogState extends ConsumerState<ProfilePhotoDialog> {
  bool _busy = false;

  Future<void> _run(Future<bool> Function() action) async {
    setState(() => _busy = true);
    var ok = false;
    try {
      ok = await action();
    } catch (_) {
      ok = false;
    }
    if (!mounted) return;
    setState(() => _busy = false);
    if (!ok) {
      KinosSnack.show('Le serveur a refusé la photo.', context: context);
    }
  }

  Future<void> _change() async {
    final picked = await FilePicker.platform
        .pickFiles(type: FileType.image, withData: true);
    final bytes = picked?.files.firstOrNull?.bytes;
    if (bytes == null || !mounted) return;
    final size = await compute(readImageSize, bytes);
    if (!mounted) return;
    if (size == null) {
      KinosSnack.show('Cette image ne peut pas être lue.', context: context);
      return;
    }
    final cropped = await showDialog<Uint8List>(
      context: context,
      builder: (context) => GlassDialog(
        child: ProfilePhotoCropper(
            bytes: bytes, width: size.width, height: size.height),
      ),
    );
    if (cropped == null || !mounted) return;
    await _run(() => ref.read(profilePhotoProvider).upload(cropped));
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(profileUserProvider);
    final initials = ColoredBox(
      color: AppColors.surfaceHigh,
      child: Center(
        child:
            Text(user?.name.getInitials() ?? '', style: AppTypography.display),
      ),
    );
    return KinosWindow(
      kind: 'Photo de profil',
      title: user?.name ?? '',
      hints: const [KeyHint('Échap', 'fermer')],
      actions: [
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(context.localized.close),
        ),
      ],
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: AppSpacing.md,
          children: [
            ClipOval(
              child: SizedBox.square(
                dimension: AppWindow.avatarSize,
                child: _busy
                    ? const Center(child: CircularProgressIndicator())
                    : CachedNetworkImage(
                        imageUrl: user?.avatar ?? '',
                        cacheManager: CustomCacheManager.instance,
                        fit: BoxFit.cover,
                        placeholder: (_, __) => initials,
                        errorWidget: (_, __, ___) => initials,
                      ),
              ),
            ),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              alignment: WrapAlignment.center,
              children: [
                OutlinedButton(
                  autofocus: true,
                  onPressed: _busy ? null : _change,
                  child: const Text('Changer la photo'),
                ),
                OutlinedButton(
                  onPressed: _busy
                      ? null
                      : () => _run(ref.read(profilePhotoProvider).remove),
                  child: const Text('Retirer'),
                ),
              ],
            ),
            const Text(
              'La photo est enregistrée sur Jellyfin : elle suit sur tous '
              'les appareils.',
              textAlign: TextAlign.center,
              style: AppTypography.meta,
            ),
          ],
        ),
      ),
    );
  }
}

/// Recadrage en cercle : glisser ou flèches pour déplacer, molette, curseur
/// ou +/− pour zoomer. Rend le carré découpé, en JPEG.
class ProfilePhotoCropper extends StatefulWidget {
  const ProfilePhotoCropper({
    required this.bytes,
    required this.width,
    required this.height,
    super.key,
  });

  final Uint8List bytes;
  final int width;
  final int height;

  @override
  State<ProfilePhotoCropper> createState() => _ProfilePhotoCropperState();
}

class _ProfilePhotoCropperState extends State<ProfilePhotoCropper> {
  static const _maxZoom = 4.0;
  static const _step = 16.0;

  double _zoom = 1;
  late Offset _center = Offset(widget.width / 2, widget.height / 2);
  bool _saving = false;

  ({double left, double top, double side}) get _crop => profileCrop(
      widget.width.toDouble(),
      widget.height.toDouble(),
      _zoom,
      _center.dx,
      _center.dy);

  double get _scale => AppWindow.cropSize / _crop.side;

  /// Déplace l'image de [delta] pixels d'écran.
  void _move(Offset delta) => setState(() {
        final moved = _center - delta / _scale;
        final next = profileCrop(widget.width.toDouble(),
            widget.height.toDouble(), _zoom, moved.dx, moved.dy);
        // Recalé sur le carré borné : pas de course à vide au retour.
        _center = Offset(next.left + next.side / 2, next.top + next.side / 2);
      });

  void _setZoom(double zoom) =>
      setState(() => _zoom = zoom.clamp(1.0, _maxZoom));

  Future<void> _save() async {
    setState(() => _saving = true);
    final crop = _crop;
    final jpeg = await compute(cropProfilePhoto, (
      bytes: widget.bytes,
      left: crop.left,
      top: crop.top,
      side: crop.side,
    ));
    if (mounted) Navigator.of(context).pop(jpeg);
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.arrowLeft) {
      _move(const Offset(_step, 0));
    } else if (key == LogicalKeyboardKey.arrowRight) {
      _move(const Offset(-_step, 0));
    } else if (key == LogicalKeyboardKey.arrowUp) {
      _move(const Offset(0, _step));
    } else if (key == LogicalKeyboardKey.arrowDown) {
      // En butée basse, la flèche rend la main aux boutons.
      final crop = _crop;
      if (crop.top >= widget.height - crop.side - .5) {
        return KeyEventResult.ignored;
      }
      _move(const Offset(0, -_step));
    } else if (event.character == '+') {
      _setZoom(_zoom + .1);
    } else if (event.character == '-') {
      _setZoom(_zoom - .1);
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final crop = _crop;
    final scale = _scale;
    return KinosWindow(
      kind: 'Photo de profil',
      title: 'Recadrer',
      hints: const [
        KeyHint('← ↑ → ↓', 'déplacer'),
        KeyHint('+ −', 'zoomer'),
      ],
      actions: [
        OutlinedButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(context.localized.cancel),
        ),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: Text(context.localized.save),
        ),
      ],
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Focus(
              autofocus: true,
              onKeyEvent: _onKey,
              onFocusChange: (_) => setState(() {}),
              child: Builder(
                builder: (context) => DecoratedBox(
                  position: DecorationPosition.foreground,
                  decoration: BoxDecoration(
                    border: Border.all(
                      color: Focus.of(context).hasFocus
                          ? AppColors.focus
                          : Colors.transparent,
                      width: context.tokens.density.focusWidth,
                    ),
                  ),
                  child: Listener(
                    onPointerSignal: (signal) {
                      if (signal is PointerScrollEvent) {
                        _setZoom(_zoom - signal.scrollDelta.dy / 400);
                      }
                    },
                    child: GestureDetector(
                      onPanUpdate: (details) => _move(details.delta),
                      child: ClipRect(
                        child: SizedBox.square(
                          dimension: AppWindow.cropSize,
                          child: Stack(
                            children: [
                              Positioned(
                                left: -crop.left * scale,
                                top: -crop.top * scale,
                                width: widget.width * scale,
                                height: widget.height * scale,
                                child: Image.memory(widget.bytes,
                                    fit: BoxFit.fill, gaplessPlayback: true),
                              ),
                              const Positioned.fill(
                                child: CustomPaint(painter: _CircleVeil()),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.lg, vertical: AppSpacing.sm),
              child: Row(
                children: [
                  const Text('Zoom', style: AppTypography.meta),
                  Expanded(
                    child: Slider(
                      value: _zoom,
                      min: 1,
                      max: _maxZoom,
                      onChanged: _setZoom,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Assombrit tout ce qui sort du cercle.
class _CircleVeil extends CustomPainter {
  const _CircleVeil();

  @override
  void paint(Canvas canvas, Size size) {
    final circle = Offset.zero & size;
    canvas.drawPath(
      Path()
        ..fillType = PathFillType.evenOdd
        ..addRect(circle)
        ..addOval(circle),
      Paint()..color = AppColors.scrim.withValues(alpha: .6),
    );
    canvas.drawOval(
      circle.deflate(1),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = AppColors.textPrimary,
    );
  }

  @override
  bool shouldRepaint(_CircleVeil oldDelegate) => false;
}
