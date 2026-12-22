import 'package:flutter/material.dart';

import 'package:chopper/chopper.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/models/item_base_model.dart';
import 'package:kinos/models/items/playlist_model.dart';
import 'package:kinos/providers/playlist_provider.dart';
import 'package:kinos/screens/shared/kinos_notification_overlay.dart';
import 'package:kinos/util/localization_helper.dart';
import 'package:kinos/widgets/shared/kinos_window.dart';
import 'package:kinos/screens/shared/add_to_panel.dart';
import 'package:kinos/widgets/shared/glass_panel.dart';

Future<void> addItemToPlaylist(BuildContext context, List<ItemBaseModel> item) {
  return showGlassPanel<void>(context, builder: (_) => AddToPlaylist(items: item));
}

class AddToPlaylist extends ConsumerStatefulWidget {
  final List<ItemBaseModel> items;
  const AddToPlaylist({required this.items, super.key});

  @override
  ConsumerState<ConsumerStatefulWidget> createState() => _AddToPlaylistState();
}

class _AddToPlaylistState extends ConsumerState<AddToPlaylist> {
  late final provider = playlistProvider;

  @override
  void initState() {
    super.initState();
    Future.microtask(() => ref.read(provider.notifier).setItems(widget.items));
  }

  Future<void> _create(String name) async {
    final response =
        await ref.read(provider.notifier).addToNewPlaylist(name: name);
    if (!mounted) return;
    _report(response, context.localized.addedToPlaylist(name));
  }

  @override
  Widget build(BuildContext context) {
    final playListProvider = ref.watch(provider);
    final single = widget.items.length == 1 ? widget.items.first : null;
    final entries = playListProvider.collections.entries.toList();
    return AddToPanel(
      title: single != null
          ? context.localized.addToPlaylist
          : context.localized.addItemsToPlaylist(widget.items.length),
      subtitle: single?.title ?? '${widget.items.length} titres',
      image: KinosWindow.imageOf(single),
      newLabel: context.localized.addToNewPlaylist,
      loading: playListProvider.isLoading,
      onCreate: _create,
      entries: [
        for (final entry in entries)
          (
            name: entry.key.name,
            count: entry.key.childCount,
            value: entry.value,
            onTap: () => _toggle(entry.key, entry.value == true),
          ),
      ],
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
