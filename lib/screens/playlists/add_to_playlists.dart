import 'package:flutter/material.dart';

import 'package:chopper/chopper.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:iconsax_plus/iconsax_plus.dart';

import 'package:kinos/models/item_base_model.dart';
import 'package:kinos/models/items/playlist_model.dart';
import 'package:kinos/providers/playlist_provider.dart';
import 'package:kinos/screens/shared/adaptive_dialog.dart';
import 'package:kinos/screens/shared/kinos_notification_overlay.dart';
import 'package:kinos/screens/shared/outlined_text_field.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/util/localization_helper.dart';
import 'package:kinos/widgets/shared/glass_button.dart' show glassIconButtonStyle;
import 'package:kinos/widgets/shared/kinos_window.dart';

Future<void> addItemToPlaylist(BuildContext context, List<ItemBaseModel> item) {
  return showDialogAdaptive(context: context, builder: (context) => AddToPlaylist(items: item));
}

class AddToPlaylist extends ConsumerStatefulWidget {
  final List<ItemBaseModel> items;
  const AddToPlaylist({required this.items, super.key});

  @override
  ConsumerState<ConsumerStatefulWidget> createState() => _AddToPlaylistState();
}

class _AddToPlaylistState extends ConsumerState<AddToPlaylist> {
  final TextEditingController controller = TextEditingController();
  late final provider = playlistProvider;

  @override
  void initState() {
    super.initState();
    Future.microtask(() => ref.read(provider.notifier).setItems(widget.items));
  }

  Future<void> _create() async {
    final name = controller.text.trim();
    if (name.isEmpty) return;
    final response =
        await ref.read(provider.notifier).addToNewPlaylist(name: name);
    if (!mounted) return;
    _report(response, context.localized.addedToPlaylist(name));
    setState(() => controller.text = '');
  }

  @override
  Widget build(BuildContext context) {
    final playListProvider = ref.watch(provider);
    final single = widget.items.length == 1 ? widget.items.first : null;
    final entries = playListProvider.collections.entries.toList();
    return KinosWindow(
      kind: single != null
          ? context.localized.addToPlaylist
          : context.localized.addItemsToPlaylist(widget.items.length),
      title: single?.title ?? '${widget.items.length} titres',
      image: KinosWindow.imageOf(single),
      headerAction: IconButton(
        style: glassIconButtonStyle,
        tooltip: context.localized.refresh,
        onPressed: () => ref.read(provider.notifier).setItems(widget.items),
        icon: const Icon(IconsaxPlusLinear.refresh),
      ),
      hints: const [
        KeyHint('↑ ↓', 'choisir'),
        KeyHint('Entrée', 'cocher'),
        KeyHint('Échap', 'fermer'),
      ],
      actions: [
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(context.localized.close),
        )
      ],
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg, AppSpacing.md, AppSpacing.lg, 0),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedTextField(
                    label: context.localized.addToNewPlaylist,
                    controller: controller,
                    onChanged: (value) => setState(() {}),
                    onSubmitted: (value) => _create(),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                OutlinedButton(
                  onPressed: controller.text.trim().isEmpty ? null : _create,
                  child: const Text('Créer'),
                ),
              ],
            ),
          ),
          if (playListProvider.isLoading && entries.isEmpty)
            const Padding(
              padding: EdgeInsets.all(AppSpacing.lg),
              child: CircularProgressIndicator(),
            ),
          Flexible(
            child: ListView.builder(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(
                  AppSpacing.md, AppSpacing.sm, AppSpacing.md, 0),
              itemCount: entries.length,
              itemBuilder: (context, index) {
                final entry = entries[index];
                final count = entry.key.childCount;
                return KinosCheckRow(
                  autofocus: index == 0,
                  label: entry.key.name,
                  detail: count == null || count == 0
                      ? null
                      : '$count ${count > 1 ? 'titres' : 'titre'}',
                  value: entry.value,
                  loading: playListProvider.isLoading,
                  onTap: () => _toggle(entry.key, entry.value == true),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  void _report(Response response, String success) => KinosSnack.show(
        response.isSuccessful
            ? success
            : '${context.localized.somethingWentWrong} - (${response.statusCode}) - ${response.base.reasonPhrase}',
        context: context,
      );

  Future<void> _toggle(PlaylistModel playlist, bool contains) async {
    final notifier = ref.read(provider.notifier);
    final response = contains
        ? await notifier.removeFromPlaylist(playlist: playlist)
        : await notifier.addToPlaylist(playlist: playlist);
    if (!mounted) return;
    _report(
      response,
      contains
          ? context.localized.removedFromPlaylist(playlist.name)
          : context.localized.addedToPlaylist(playlist.name),
    );
  }
}
