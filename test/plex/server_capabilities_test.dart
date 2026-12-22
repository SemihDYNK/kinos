import 'package:auto_route/auto_route.dart';
import 'package:chopper/chopper.dart' as chopper;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:kinos/jellyfin/jellyfin_open_api.swagger.dart';
import 'package:kinos/models/account_model.dart';
import 'package:kinos/models/credentials_model.dart';
import 'package:kinos/models/item_base_model.dart';
import 'package:kinos/models/items/movie_model.dart';
import 'package:kinos/models/playback/direct_playback_model.dart';
import 'package:kinos/models/syncing/sync_item.dart';
import 'package:kinos/models/syncing/sync_settings_model.dart';
import 'package:kinos/providers/items/movies_details_provider.dart';
import 'package:kinos/providers/server_capabilities_provider.dart';
import 'package:kinos/providers/shared_provider.dart';
import 'package:kinos/providers/sync_provider.dart';
import 'package:kinos/providers/user_provider.dart';
import 'package:kinos/providers/video_player_provider.dart';
import 'package:kinos/screens/details_screens/movie_detail_screen.dart';
import 'package:kinos/screens/library_search/widgets/library_filter_chips.dart';
import 'package:kinos/screens/video_player/components/player_more_menu.dart';
import 'package:kinos/screens/video_player/components/player_subtitle_menu.dart';
import 'package:kinos/util/bitrate_helper.dart';
import 'package:kinos/util/item_base_model/item_base_model_extensions.dart';
import 'package:kinos/widgets/shared/animated_media_icon.dart';
import 'package:kinos/widgets/shared/item_actions.dart';

import '../playback/series_track_preferences_test.dart' show sub;
import '../playback/subtitle_auto_sync_test.dart' show playingWith;
import '../widgets/seerr_discovery_section_test.dart'
    show PendingDetailsRouter, shell;
import '../widgets/support/home_visual_fixture.dart' show fixtureMovies;
import 'plex_support.dart';

class _User extends User {
  _User(this.account);
  final AccountModel account;
  @override
  AccountModel? build() => account;
}

class _Film extends MovieDetails {
  _Film(this.film);
  final MovieModel film;
  @override
  MovieModel? build(String arg) => film;
  @override
  Future<chopper.Response?> fetchDetails(ItemBaseModel item) async => null;
}

class _Sync extends StateNotifier<SyncSettingsModel> implements SyncNotifier {
  _Sync() : super(SyncSettingsModel());
  @override
  Future<SyncedItem?> getSyncedItem(String? id) async => null;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Le même compte, administrateur : c'est le serveur qui décide ici, pas les
/// droits.
AccountModel account({required bool plex, bool owner = false}) => (plex
        ? plexAccount()
        : AccountModel(
            name: 'Léa',
            id: 'u',
            avatar: '',
            lastUsed: DateTime(2026),
            credentials: CredentialsModel.internal(
                serverId: 'srv', url: 'https://jelly.test')))
    .copyWith(
        policy: UserPolicy(
            isAdministrator: true,
            enableContentDownloading: true,
            enableCollectionManagement: owner,
            enableContentDeletion: owner,
            authenticationProviderId: '',
            passwordResetProviderId: ''));

void main() {
  late ProviderContainer container;

  Future<void> show(WidgetTester tester, Widget child,
      {required bool plex, bool owner = false, MovieModel? film}) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('window_manager'), (_) async => null);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    container = ProviderContainer(overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      userProvider.overrideWith(() => _User(account(plex: plex, owner: owner))),
      syncProvider.overrideWith((ref) => _Sync()),
      videoPlayerProvider.overrideWith((ref) => VideoPlayerNotifier(ref)),
      if (film != null)
        movieDetailsProvider(film.id).overrideWith(() => _Film(film)),
    ]);
    addTearDown(container.dispose);
    final router = PendingDetailsRouter();
    addTearDown(router.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(
        container: container,
        child: StackRouterScope(
            controller: router,
            stateHash: 0,
            child: shell(SliverToBoxAdapter(
                child: SizedBox(height: 900, child: child))))));
    await tester.pumpAndSettle();
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 2));
  }

  final film = fixtureMovies().first;

  test('seul un compte Plex est limité', () {
    ServerCapabilities of(bool plex) {
      final container = ProviderContainer(overrides: [
        userProvider.overrideWith(() => _User(account(plex: plex)))
      ]);
      addTearDown(container.dispose);
      return container.read(serverCapabilitiesProvider);
    }

    expect(of(true), same(ServerCapabilities.plex));
    expect(of(false), same(ServerCapabilities.jellyfin));
  });

  testWidgets('le propriétaire d’un Plex modifie ses titres, rien de plus',
      (tester) async {
    late List<ItemAction> actions, person;
    await show(tester, Consumer(builder: (context, ref, _) {
      actions = film.generateActions(context, ref);
      person = ItemBaseModel.fromBaseDto(
              const BaseItemDto(
                  id: 'person-1', name: 'Jo', type: BaseItemKind.person),
              null)
          .generateActions(context, ref);
      return const SizedBox.shrink();
    }), plex: true, owner: true);
    List<String?> labels(List<ItemAction> menu) => [
          for (final action in menu.whereType<ItemActionButton>())
            if (action.label case final Text text) text.data
        ];
    const editing = [
      'Ajouter à la collection',
      'Modifier les métadonnées',
      'Actualiser les métadonnées',
      'Identifier',
      'Supprimer',
    ];
    expect(labels(actions), containsAll(editing));
    expect(labels(actions), isNot(contains('Ajouter aux favoris')));
    for (final label in editing) {
      expect(labels(person), isNot(contains(label)));
    }
    await close(tester);
  });

  for (final plex in [true, false]) {
    final server = plex ? 'Plex' : 'Jellyfin';
    final shown = plex ? findsNothing : findsOneWidget;

    testWidgets('fiche film $server : le cœur ${plex ? 'absent' : 'présent'}',
        (tester) async {
      await show(tester, MovieDetailScreen(item: film), plex: plex, film: film);
      expect(find.byType(AnimatedFavouriteIcon), shown);
      expect(find.byType(AnimatedWatchedIcon), findsOneWidget);
      expect(find.byType(FilledButton), findsOneWidget);

      // Le clavier va de Lire au « vu », puis plus loin, sans trou.
      bool on(Finder finder) {
        final focus = FocusManager.instance.primaryFocus?.context;
        return focus != null &&
            find
                .descendant(
                    of: find.byElementPredicate((e) => e == focus),
                    matching: finder)
                .evaluate()
                .isNotEmpty;
      }

      final play = find.byType(FilledButton);
      for (var i = 0; i < 20 && !on(play); i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
      }
      expect(on(play), isTrue);
      for (var i = 0; i < (plex ? 1 : 2); i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
        await tester.pump();
      }
      expect(on(find.byType(AnimatedWatchedIcon)), isTrue);
      await close(tester);
    });

    testWidgets('menu d’une affiche $server', (tester) async {
      late List<ItemAction> actions, episode;
      await show(tester, Consumer(builder: (context, ref, _) {
        actions =
            film.copyWith(canDownload: true).generateActions(context, ref);
        // La fiche d'un épisode retire ce qu'elle montre déjà.
        episode = film.generateActions(context, ref, exclude: {
          ItemActions.markPlayed,
          ItemActions.markUnplayed,
          ItemActions.setFavorite,
        });
        return const SizedBox.shrink();
      }), plex: plex);
      String text(Widget? label) => label is Text ? label.data! : '?';
      final labels = [
        for (final action in actions.whereType<ItemActionButton>())
          text(action.label)
      ];
      for (final absent in [
        'Ajouter aux favoris',
        'Ajouter à la liste de lecture',
        'Ajouter à la collection',
        'Modifier les métadonnées',
        'Identifier',
      ]) {
        expect(labels.contains(absent), !plex, reason: '$absent : $labels');
      }
      // Le téléchargement a une étiquette calculée.
      expect(labels.contains('?'), !plex, reason: '$labels');
      expect(labels, contains('Marquer comme vu'));
      for (final menu in [actions, episode]) {
        expect(menu.last, isNot(isA<ItemActionDivider>()));
        for (var i = 1; i < menu.length; i++) {
          expect(
              menu[i] is ItemActionDivider && menu[i - 1] is ItemActionDivider,
              isFalse);
        }
      }
      await close(tester);
    });

    testWidgets('filtres $server : favoris ${plex ? 'absent' : 'présent'}',
        (tester) async {
      await show(tester, LibraryFilterChips(key: UniqueKey()), plex: plex);
      expect(find.text('Favoris'), shown);
      expect(find.text('Récursif'), findsOneWidget);
      await close(tester);
    });

    testWidgets('menus du lecteur $server', (tester) async {
      await show(
          tester,
          Column(children: [
            PlayerSubtitleMenu(close: () {}, onTrack: (_) {}, onSearch: () {}),
            PlayerMoreMenu(close: () {}, onQuality: (_, __) {}),
          ]),
          plex: plex);
      container.read(playBackModel.notifier).state =
          (playingWith([sub(4, 'eng').copyWith(url: () => 'english')])
                  as DirectPlaybackModel)
              .copyWith(bitRateOptions: const {Bitrate.original: true});
      await tester.pumpAndSettle();
      expect(find.text('Rechercher des sous-titres'), shown);
      expect(find.text('Vitesse'), findsOneWidget);
      expect(find.text('Qualité'), findsOneWidget);
      await tester.tap(find.text('Régler les sous-titres'));
      await tester.pumpAndSettle();
      expect(find.text('Recaler automatiquement'), shown);
      expect(find.text('Recaler à l’oreille'), findsOneWidget);
      expect(find.text('Calage'), findsOneWidget);
      await close(tester);
    });
  }
}
