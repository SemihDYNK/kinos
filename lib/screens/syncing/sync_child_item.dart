import 'package:flutter/material.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/models/items/album_model.dart';
import 'package:kinos/models/items/audio_model.dart';
import 'package:kinos/models/items/episode_model.dart';
import 'package:kinos/models/items/season_model.dart';
import 'package:kinos/models/syncing/sync_item.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/screens/syncing/widgets/synced_album_item.dart';
import 'package:kinos/screens/syncing/widgets/synced_audio_item.dart';
import 'package:kinos/screens/syncing/widgets/synced_season_poster.dart';

import 'widgets/synced_episode_item.dart';

class ChildSyncWidget extends ConsumerStatefulWidget {
  final SyncedItem syncedChild;
  const ChildSyncWidget({
    required this.syncedChild,
    super.key,
  });

  @override
  ConsumerState<ConsumerStatefulWidget> createState() => _ChildSyncWidgetState();
}

class _ChildSyncWidgetState extends ConsumerState<ChildSyncWidget> {
  late SyncedItem syncedItem = widget.syncedChild;

  @override
  Widget build(BuildContext context) {
    final baseItem = syncedItem.itemModel;
    if (baseItem == null) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: DecoratedBox(
        decoration: const BoxDecoration(
          color: AppMaterial.idleFill,
          borderRadius: AppRadii.controlBorder,
        ),
        child: Padding(
          padding: const EdgeInsets.all(8.0),
          child: Row(
            children: [
              Flexible(
                child: switch (baseItem) {
                  SeasonModel season => SyncedSeasonPoster(
                      syncedItem: syncedItem,
                      season: season,
                    ),
                  EpisodeModel episode => SyncedEpisodeItem(
                      episode: episode,
                      syncedItem: syncedItem,
                    ),
                  AlbumModel album => SyncedAlbumItem(
                      syncedItem: syncedItem,
                      album: album,
                    ),
                  AudioModel audio => SyncedAudioItem(
                      audio: audio,
                      syncedItem: syncedItem,
                    ),
                  _ => const SizedBox.shrink(),
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
