import 'package:collection/collection.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/jellyfin/jellyfin_open_api.enums.swagger.dart';
import 'package:kinos/models/home_model.dart';
import 'package:kinos/models/item_base_model.dart';
import 'package:kinos/models/items/channel_model.dart';
import 'package:kinos/profiles/servers/server_session.dart';
import 'package:kinos/providers/api_provider.dart';
import 'package:kinos/providers/live_tv_provider.dart';
import 'package:kinos/providers/service_provider.dart';
import 'package:kinos/providers/settings/client_settings_provider.dart';
import 'package:kinos/providers/views_provider.dart';
import 'package:kinos/util/list_extensions.dart';

/// Sans limite, Jellyfin cherche l'épisode suivant de chaque série entamée.
const _nextUpLimit = 24;

/// Les reprises de [lists] en une seule rangée, la dernière regardée d'abord.
List<ItemBaseModel> mergeResume(List<List<ItemBaseModel>> lists) {
  final never = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime played(ItemBaseModel item) => item.userData.lastPlayed ?? never;
  return [
    for (final list in lists)
      for (final item in list)
        // Hors ligne, le filtre « à reprendre » n'est pas appliqué.
        if (item.userData.playbackPositionTicks > 0) item,
  ].sorted((a, b) => played(b).compareTo(played(a)));
}

final dashboardProvider = StateNotifierProvider<DashboardNotifier, HomeModel>((ref) {
  return DashboardNotifier(ref);
});

class DashboardNotifier extends StateNotifier<HomeModel> {
  DashboardNotifier(this.ref) : super(HomeModel());

  final Ref ref;

  late final JellyService api = ref.read(jellyApiProvider);

  Future<void> fetchNextUpAndResume() async {
    if (state.loading) return;
    state = state.copyWith(loading: true);
    try {
      await onThisServer(ref, _fetchNextUpAndResume);
    } finally {
      // Une requête en échec ne doit pas bloquer les actualisations suivantes.
      if (mounted) state = state.copyWith(loading: false);
    }
  }

  Future<void> _fetchNextUpAndResume(void Function() check) async {
    final viewTypes =
        ref.read(viewsProvider.select((value) => value.dashboardViews)).map((e) => e.collectionType).toSet().toList();
    final limit = 16;

    final imagesToFetch = {
      ImageType.logo,
      ImageType.thumb,
      ImageType.primary,
      ImageType.backdrop,
      ImageType.banner,
    }.toList();

    final fieldsToFetch = {
      ItemFields.parentid,
      ItemFields.mediastreams,
      ItemFields.mediasources,
      ItemFields.candelete,
      ItemFields.candownload,
      ItemFields.primaryimageaspectratio,
      ItemFields.overview,
      ItemFields.airtime,
    };

    if (viewTypes.containsAny([CollectionType.livetv])) {
      List<ChannelModel> channels = (await api.liveTvChannelsGet(limit: limit))
              .body
              ?.items
              ?.map((e) => ChannelModel.fromBaseDto(e, ref))
              .toList() ??
          [];

      channels = await Future.wait(
        channels.map(
          (e) async {
            final programs = await ref.read(liveTvProvider.notifier).fetchProgramsForChannel(e);
            return e.copyChannelWith(
              programs: programs,
            );
          },
        ),
      );

      state = state.copyWith(activePrograms: channels);
    } else {
      state = state.copyWith(activePrograms: []);
    }

    // Toutes les bibliothèques, même celles décochées des ajouts récents.
    final allTypes = ref.read(viewsProvider).views.map((e) => e.collectionType).toList();
    if (allTypes.containsAny([CollectionType.movies, CollectionType.tvshows])) {
      // Comme les onglets Films et Séries, et non `/UserItems/Resume` : cette
      // route oublie les bibliothèques décochées des ajouts récents. Films et
      // épisodes ont chacun leur limite, sinon les uns évincent les autres.
      final responses = await Future.wait([
        for (final kinds in const [
          [BaseItemKind.movie],
          [BaseItemKind.episode, BaseItemKind.video],
        ])
          api.itemsGet(
            recursive: true,
            includeItemTypes: kinds,
            filters: [ItemFilter.isresumable],
            sortBy: [ItemSortBy.dateplayed],
            sortOrder: [SortOrder.descending],
            enableImageTypes: imagesToFetch,
            fields: fieldsToFetch.toList(),
            enableUserData: true,
            enableTotalRecordCount: false,
            limit: limit,
          ),
      ]);
      check();
      if (responses.every((response) => response.isSuccessful)) {
        state = state.copyWith(
          resumeVideo: mergeResume([for (final response in responses) response.body?.items ?? const []]),
        );
      }
    }

    if (viewTypes.contains(CollectionType.music)) {
      final resumeAudioResponse = await api.usersUserIdItemsResumeGet(
        enableImageTypes: imagesToFetch,
        fields: fieldsToFetch.toList(),
        mediaTypes: [MediaType.audio],
        enableTotalRecordCount: false,
        limit: limit,
      );

      state = state.copyWith(
        resumeAudio: resumeAudioResponse.body?.items?.map((e) => ItemBaseModel.fromBaseDto(e, ref)).toList(),
      );
    }

    if (viewTypes.contains(CollectionType.books)) {
      final resumeBookResponse = await api.usersUserIdItemsResumeGet(
        enableImageTypes: imagesToFetch,
        fields: fieldsToFetch.toList(),
        mediaTypes: [MediaType.book],
        enableTotalRecordCount: false,
        limit: limit,
      );

      state = state.copyWith(
        resumeBooks: resumeBookResponse.body?.items?.map((e) => ItemBaseModel.fromBaseDto(e, ref)).toList(),
      );
    }

    final nextResponse = await api.showsNextUpGet(
      limit: _nextUpLimit,
      nextUpDateCutoff: DateTime.now().subtract(
          ref.read(clientSettingsProvider.select((value) => value.nextUpDateCutoff ?? const Duration(days: 28)))),
      fields: fieldsToFetch.toList(),
      enableImageTypes: imagesToFetch,
      imageTypeLimit: 1,
    );

    final next = nextResponse.body?.items
            ?.map(
              (e) => ItemBaseModel.fromBaseDto(e, ref),
            )
            .toList() ??
        [];

    check();
    state = state.copyWith(nextUp: next);
  }

  void clear() {
    state = HomeModel();
  }
}
