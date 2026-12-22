import 'package:flutter/material.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/jellyfin/enum_models.dart';
import 'package:kinos/models/items/images_models.dart';
import 'package:kinos/providers/server_capabilities_provider.dart';
import 'package:kinos/providers/user_provider.dart';
import 'package:kinos/screens/shared/kinos_notification_overlay.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/util/localization_helper.dart';
import 'package:kinos/widgets/shared/frosted_surface.dart';
import 'package:kinos/widgets/shared/kinos_window.dart';

Future<void> showRefreshPopup(
    BuildContext context, String itemId, String itemName,
    {ImageData? image}) async {
  return showDialog(
    context: context,
    builder: (context) => GlassDialog(
      child: RefreshPopupDialog(itemId: itemId, name: itemName, image: image),
    ),
  );
}

class RefreshPopupDialog extends ConsumerStatefulWidget {
  final String itemId;
  final String name;
  final ImageData? image;

  const RefreshPopupDialog(
      {required this.itemId, required this.name, this.image, super.key});

  @override
  ConsumerState<ConsumerStatefulWidget> createState() =>
      _RefreshPopupDialogState();
}

class _RefreshPopupDialogState extends ConsumerState<RefreshPopupDialog> {
  MetadataRefresh refreshMode = MetadataRefresh.defaultRefresh;
  bool replaceAllMetadata = false;
  bool replaceTrickplayImages = false;

  Future<void> _refresh() async {
    await KinosSnack.showResponse(
      ref.read(userProvider.notifier).refreshMetaData(
            widget.itemId,
            metadataRefreshMode: refreshMode,
            replaceAllMetadata: replaceAllMetadata,
          ),
      successTitle: context.localized.scanningName(widget.name),
    );
    if (mounted) Navigator.of(context).pop();
  }

  Widget _toggle(String label, bool value, ValueChanged<bool> onChanged) =>
      KinosCheckRow(
        label: label,
        value: value,
        mark: Switch(value: value, onChanged: onChanged),
        onTap: () => onChanged(!value),
      );

  @override
  Widget build(BuildContext context) {
    final plex = ref.watch(serverCapabilitiesProvider).owner;
    return KinosWindow(
      kind: context.localized.refreshMetadata,
      title: widget.name,
      image: widget.image,
      compact: true,
      hints: const [KeyHint('Échap', 'fermer')],
      actions: [
        OutlinedButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(context.localized.cancel),
        ),
        FilledButton(
          autofocus: plex,
          onPressed: _refresh,
          child: Text(context.localized.refresh),
        ),
      ],
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: AppSpacing.sm),
            // Plex n'a qu'une façon d'actualiser.
            for (final mode in plex
                ? const <MetadataRefresh>[]
                : MetadataRefresh.values)
              KinosCheckRow(
                round: true,
                autofocus: mode == refreshMode,
                label: mode.label(context),
                value: mode == refreshMode,
                onTap: () => setState(() => refreshMode = mode),
              ),
            if (!plex && refreshMode != MetadataRefresh.defaultRefresh) ...[
              const SizedBox(height: AppSpacing.sm),
              _toggle(
                context.localized.replaceExistingImages,
                replaceAllMetadata,
                (value) => setState(() => replaceAllMetadata = value),
              ),
              _toggle(
                context.localized.regenerateTrickplayImages,
                replaceTrickplayImages,
                (value) => setState(() => replaceTrickplayImages = value),
              ),
            ],
            Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Text(
                  plex
                      ? 'Plex relit les informations. Les champs modifiés à la main ne changent pas.'
                      : context.localized.refreshPopupContentMetadata,
                  style: AppTypography.meta),
            ),
          ],
        ),
      ),
    );
  }
}
