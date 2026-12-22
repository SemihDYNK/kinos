import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'package:kinos/l10n/generated/app_localizations.dart';
import 'package:kinos/providers/seerr_user_provider.dart';
import 'package:kinos/seerr/seerr_models.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/upcoming/upcoming_providers.dart';
import 'package:kinos/upcoming/upcoming_store.dart';
import 'package:kinos/util/adaptive_layout/adaptive_layout.dart';
import 'package:kinos/util/adaptive_layout/adaptive_layout_model.dart';
import 'package:kinos/util/poster_defaults.dart';
import 'package:kinos/jellyfin/jellyfin_open_api.swagger.dart';
import 'package:kinos/models/account_model.dart';
import 'package:kinos/plex/plex_access.dart';
import 'package:kinos/plex/plex_auth.dart';
import 'package:kinos/plex/plex_client.dart';
import 'package:kinos/plex/plex_connection.dart';
import 'package:kinos/plex/plex_link_window.dart';
import 'package:kinos/plex/plex_translator.dart';
import 'package:kinos/profiles/servers/kinos_profile.dart';
import 'package:kinos/profiles/servers/profile_providers.dart';
import 'package:kinos/screens/settings/pages/servers_page.dart';
import 'package:kinos/providers/shared_provider.dart';
import 'package:kinos/providers/user_provider.dart';
import 'package:kinos/screens/video_player/components/player_motion.dart';
import 'package:kinos/stats/other_servers_backfill.dart';

import '../profiles/kinos_profile_test.dart' show TestUser, account;
import '../support/fake_secure_storage_platform.dart';
import 'plex_support.dart';

class _SeerrUser extends SeerrUser {
  @override
  SeerrUserModel? build() => const SeerrUserModel(displayName: 'Camille');
}

class _Upcoming extends UpcomingController {
  _Upcoming(Ref ref) : super(ref, null) {
    state = const UpcomingState(
        loaded: true, settings: UpcomingSettings(enabled: true, region: 'FR'));
  }
}

/// Un compte plex.tv dont on choisit les réponses.
class _Auth extends PlexAuth {
  _Auth(this.world) : super(deviceId: 'neuf');
  final _World world;

  @override
  Future<PlexPin> start() async => (
        id: 1,
        code: 'code',
        page: Uri.parse('https://app.plex.tv/auth'),
        expiresAt: DateTime(2100)
      );
  @override
  Future<String?> waitForApproval(PlexPin pin,
          {required bool Function() cancelled}) async =>
      'jeton-compte-neuf';
  @override
  Future<PlexAccount> account(String token) async => (
        id: world.owner,
        name: world.owner == '42' ? 'Léa' : 'Max',
        avatar: '',
        token: token
      );
  @override
  Future<List<PlexServer>> servers(String token) async {
    world.asked++;
    if (world.down) throw const PlexUnreachable('resources');
    if (world.accountRefused && token == 'jeton-compte') {
      throw const PlexUnauthorized();
    }
    return world.servers;
  }

  @override
  Future<void> signOut(String token) async => world.closed.add(token);
}

class _World {
  int asked = 0;
  bool down = false;
  bool accountRefused = false;
  String owner = '42';
  List<PlexServer> servers = [plexServer()];
  final closed = <String>[];
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _World world;
  late ProviderContainer container;
  final plex = plexAccount();

  setUp(() => world = _World());

  Future<void> start({AccountModel? open, bool several = true}) async {
    FakeSecureStoragePlatform.install();
    plugIn();
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    container = ProviderContainer(overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      userProvider.overrideWith(() => TestUser(open ?? plex)),
      plexAuthProvider.overrideWithValue((_) => _Auth(world)),
      plexIdentityProvider
          .overrideWithValue((_) => Future<String?>.value('abc')),
      plexPageOpenerProvider.overrideWithValue((_) async => true),
      seerrUserProvider.overrideWith(_SeerrUser.new),
      upcomingProvider.overrideWith((ref) => _Upcoming(ref)),
      serverReadDatesProvider.overrideWith((ref) async => const {}),
    ]);
    addTearDown(container.dispose);
    final home = account('a', 'moi', url: 'https://a.test');
    final accounts = container.read(sharedUtilityProvider);
    await accounts.getAccounts();
    await accounts.saveAccounts([plex, if (several) home]);
    await accounts.secureCredentials
        .savePlexAccountToken('plex-abc', plex.id, 'jeton-compte');
    await container.read(profilesProvider.notifier).save(
            KinosProfile.single(plex).copyWith(servers: [
          ProfileServer.of(plex),
          if (several) ProfileServer.of(home)
        ]));
  }

  PlexAccess access() => container.read(plexAccessProvider('plex-abc'));
  Future<void> refused([AccountModel? account]) => container
      .read(plexAccessCheckProvider)
      .refused(account ?? container.read(userProvider)!);

  group('jeton refusé', () {
    test('le compte aussi : à reconnecter, le serveur reste', () async {
      await start();
      world.accountRefused = true;
      await refused();
      expect(access(), PlexAccess.reconnect);
      expect(container.read(currentProfileProvider)!.servers, hasLength(2));
      expect(await container.read(sharedUtilityProvider).getAccounts(),
          hasLength(2));
    });

    test('partage retiré : dit une fois, sans boucle', () async {
      await start();
      world.servers = [plexServer(machineId: 'autre')];
      await Future.wait([refused(), refused(), refused()]);
      expect(access(), PlexAccess.removed);
      expect(world.asked, 1);
    });

    test('jeton renouvelé par Plex : repris sans rien demander', () async {
      await start();
      world.servers = [plexServer(token: 'jeton-neuf')];
      await refused();
      expect(access(), PlexAccess.ok);
      expect(container.read(userProvider)!.credentials.token, 'jeton-neuf');
    });

    test('le même jeton refusé deux fois : à reconnecter', () async {
      await start();
      await refused();
      expect(access(), PlexAccess.ok);
      await refused();
      expect(access(), PlexAccess.reconnect);
      // Et si le serveur répond de nouveau, l'avertissement s'efface.
      container.read(plexAccessCheckProvider).answered(plex, true);
      expect(access(), PlexAccess.ok);
    });

    test('plex.tv muet : on n’en conclut rien', () async {
      await start();
      world.down = true;
      await refused();
      expect(access(), PlexAccess.ok);
    });
  });

  test('film refusé à distance : ni adresse, ni conversion', () async {
    await start();
    final sent = <http.Request>[];
    final allowed = <bool>[];
    var code = 403;
    final api = createPlexApi(PlexTranslator(
        plex: PlexClient(
            server: () => (url: 'https://loin.test', token: 'jeton'),
            deviceId: 'appareil',
            client: fakePlex({
              '/library/metadata/10': {
                'Metadata': [
                  {
                    'ratingKey': '10',
                    'type': 'movie',
                    'title': 'Le Phare',
                    'Media': [
                      {
                        'id': 7,
                        'Part': [
                          {'id': 70, 'key': '/library/parts/70/file.mkv'}
                        ]
                      }
                    ]
                  }
                ]
              },
              '/library/parts/70/file.mkv': (Uri _) => code,
            }, sent)),
        account: plex,
        preferences: await SharedPreferences.getInstance(),
        onFileAccess: allowed.add));
    Future<PlaybackInfoResponse> open() async =>
        (await api.itemsItemIdPlaybackInfoPost(
                itemId: '10', body: const PlaybackInfoDto()))
            .body!;
    for (code in [402, 403]) {
      final info = await open();
      expect(info.mediaSources, isEmpty);
      expect(info.errorCode, PlaybackErrorCode.notallowed);
    }
    expect(allowed, [false, false]);
    expect(sent.where((r) => r.url.path.contains('transcode')), isEmpty);
    expect(sent.last.method, 'HEAD');
    // Une panne n'est pas un refus : la lecture est tentée.
    code = 500;
    expect((await open()).mediaSources, hasLength(1));
    expect(allowed, hasLength(2));
  });

  test('le message remplace « impossible de lire » sur ce serveur', () async {
    await start();
    String? message() =>
        plexPlaybackRefusal(container.read, container.read(userProvider));
    expect(message(), isNull);
    container.read(plexAccessCheckProvider).file(plex, false);
    expect(message(), startsWith('Plex demande un Plex Pass'));
    container.read(plexAccessCheckProvider).file(plex, true);
    expect(message(), isNull);
    expect(
        plexPlaybackRefusal(
            container.read, account('a', 'moi', url: 'https://a.test')),
        isNull);
  });

  Widget host(Widget child) => UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
          theme: buildAppTheme(),
          locale: const Locale('fr'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (context, page) => AdaptiveLayout(
              data: const AdaptiveLayoutModel(
                  viewSize: ViewSize.desktop,
                  layoutMode: LayoutMode.dual,
                  inputDevice: InputDevice.pointer,
                  platform: TargetPlatform.linux,
                  isDesktop: true,
                  posterDefaults: PosterDefaults(size: 180, ratio: 2 / 3),
                  controller: {},
                  sideBarWidth: 0,
                  topBarHeight: 0,
                  statusBarHeight: 0),
              child: page!),
          home: child));
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 12; i++) {
      // Les comptes s'enregistrent l'un après l'autre, d'un test à l'autre.
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  testWidgets('la page Serveurs dit quoi faire, et reconnecte', (tester) async {
    await start();
    container.read(plexAccessProvider('plex-abc').notifier).state =
        PlexAccess.reconnect;
    await tester.pumpWidget(host(const ServersSettingsPage()));
    await settle(tester);
    expect(find.textContaining(PlexAccess.reconnect.message), findsOneWidget);
    await tester.tap(find.text('Chez Léa').first);
    await settle(tester);
    // Un autre compte Plex ne prend pas la place du premier.
    world.owner = '7';
    await tester.tap(find.text('Reconnecter'));
    await settle(tester);
    expect(find.text('Ce compte Plex est celui de Max. Reconnectez Léa.'),
        findsOneWidget);
    expect(access(), PlexAccess.reconnect);
    world.owner = '42';
    world.servers = [plexServer(token: 'jeton-neuf')];
    await tester.tap(find.text('Réessayer'));
    await settle(tester);
    expect(access(), PlexAccess.ok);
    expect(container.read(userProvider)!.credentials.token, 'jeton-neuf');
    expect(
        await container
            .read(sharedUtilityProvider)
            .secureCredentials
            .readPlexAccountToken('plex-abc', plex.id),
        'jeton-compte-neuf');
    // L'accord donné pour rien est rendu ; le bon est gardé.
    expect(world.closed, ['jeton-compte-neuf']);
    await tester.pump(const Duration(seconds: 10));
  });

  testWidgets('Plex seul dans le profil : la ligne reconnecte d’un clic',
      (tester) async {
    await start(several: false);
    container.read(plexAccessProvider('plex-abc').notifier).state =
        PlexAccess.reconnect;
    world.owner = '7';
    await tester.pumpWidget(host(const ServersSettingsPage()));
    await settle(tester);
    await tester.tap(find.text('Chez Léa').first);
    await settle(tester);
    expect(find.text('Reconnecter Plex'), findsOneWidget);
  });

  testWidgets('connexion trop lente : le lecteur dit quoi faire',
      (tester) async {
    await start();
    await tester.pumpWidget(host(const PlayerBufferingIndicator(
        buffering: true, slowHint: 'Baissez la qualité')));
    await tester.pump(const Duration(seconds: 5));
    expect(find.text('Baissez la qualité'), findsNothing);
    await tester.pump(const Duration(seconds: 6));
    expect(find.text('Baissez la qualité'), findsOneWidget);
    await tester.pumpWidget(host(const PlayerBufferingIndicator(
        buffering: false, slowHint: 'Baissez la qualité')));
    await tester.pump();
    expect(find.text('Baissez la qualité'), findsNothing);
  });
}
