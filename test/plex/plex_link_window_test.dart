import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:kinos/l10n/generated/app_localizations.dart';
import 'package:kinos/plex/plex_account.dart';
import 'package:kinos/plex/plex_auth.dart';
import 'package:kinos/plex/plex_client.dart';
import 'package:kinos/plex/plex_link_window.dart';
import 'package:kinos/profiles/servers/add_server_window.dart';
import 'package:kinos/profiles/servers/kinos_profile.dart';
import 'package:kinos/profiles/servers/profile_providers.dart';
import 'package:kinos/profiles/servers/server_linker.dart';
import 'package:kinos/providers/discovery_provider.dart';
import 'package:kinos/providers/shared_provider.dart';
import 'package:kinos/providers/user_provider.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/util/adaptive_layout/adaptive_layout.dart';
import 'package:kinos/util/adaptive_layout/adaptive_layout_model.dart';
import 'package:kinos/util/poster_defaults.dart';

import '../profiles/kinos_profile_test.dart' show TestUser, account;
import '../support/fake_secure_storage_platform.dart';
import 'plex_support.dart';

const _shots = String.fromEnvironment('PLEX_PNG');

class _Auth extends PlexAuth {
  _Auth(this.world, String deviceId) : super(deviceId: deviceId);
  final _World world;

  @override
  Future<PlexPin> start() async {
    world.devices.add(deviceId);
    if (world.down) throw const PlexUnreachable('pins');
    return (
      id: 1,
      code: 'code',
      page: Uri.parse('https://app.plex.tv/auth#?code=code'),
      expiresAt: DateTime(2100)
    );
  }

  @override
  Future<String?> waitForApproval(PlexPin pin,
      {required bool Function() cancelled}) async {
    final token = await world.approval.future;
    return cancelled() ? null : token;
  }

  @override
  Future<PlexAccount> account(String token) async => lea;
  @override
  Future<List<PlexServer>> servers(String token) async => world.servers;
  @override
  Future<void> signOut(String token) async => world.closed.add(token);
}

class _World {
  late Completer<String?> approval;
  List<PlexServer> servers = [plexServer()];
  bool down = false;
  bool opens = true;
  LinkFailure? failure;
  final devices = <String>[];
  final closed = <String>[];
  final linked = <(String, String)>[];
  final copied = <String>[];
}

class _Linker extends ServerLinker {
  _Linker(super.ref, this.world);
  final _World world;
  @override
  Future<LinkFailure?> linkPlex(PlexAccount owner, PlexServer server,
      {required String deviceId}) async {
    world.linked.add((server.machineId, deviceId));
    return world.failure;
  }
}

class _Nothing extends ServerDiscovery {
  @override
  Stream<List<DiscoveryInfo>> build() => Stream.value(const []);
}

void main() {
  late _World world;
  late List<bool> results;
  final home = account('a', 'moi', url: 'https://a.test');

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    if (_shots.isEmpty) return;
    final fonts =
        jsonDecode(await rootBundle.loadString('FontManifest.json')) as List;
    for (final family in fonts) {
      final loader = FontLoader(family['family'] as String);
      for (final font in family['fonts'] as List) {
        loader.addFont(rootBundle.load(font['asset'] as String));
      }
      await loader.load();
    }
  });

  setUp(() {
    world = _World();
    results = [];
  });

  Future<void> shot(WidgetTester tester, String name) async {
    if (_shots.isEmpty) return;
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile(File('$_shots/$name.png').absolute.uri));
  }

  // L'indicateur d'attente tourne sans fin : jamais `pumpAndSettle` avec lui.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> show(WidgetTester tester,
      {bool visible = true,
      List<String> linked = const [],
      Future<void> Function(BuildContext)? open}) async {
    // Créé ici : dans le temps du test, pas celui de `setUp`.
    world.approval = Completer();
    FakeSecureStoragePlatform.install();
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        world.copied.add((call.arguments as Map)['text'] as String);
      }
      return null;
    });
    final container = ProviderContainer(overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      userProvider.overrideWith(() => TestUser(home)),
      plexVisibleProvider.overrideWithValue(visible),
      plexAuthProvider.overrideWithValue((device) => _Auth(world, device)),
      plexPageOpenerProvider.overrideWithValue((_) async => world.opens),
      serverLinkerProvider.overrideWith((ref) => _Linker(ref, world)),
      serverDiscoveryProvider.overrideWith(_Nothing.new),
    ]);
    addTearDown(container.dispose);
    await container
        .read(profilesProvider.notifier)
        .save(KinosProfile.single(home).copyWith(servers: [
          ProfileServer.of(home),
          for (final id in linked) ProfileServer.of(plexAccount(machineId: id))
        ]));
    await tester.pumpWidget(UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
            debugShowCheckedModeBanner: false,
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
            home: Builder(
                builder: (context) => Center(
                    child: TextButton(
                        onPressed: () async => open != null
                            ? open(context)
                            : results.add(await showPlexLinkWindow(context,
                                firstLogin: false)),
                        child: const Text('ouvrir')))))));
    await tester.tap(find.text('ouvrir'));
    await settle(tester);
  }

  Future<void> approve(WidgetTester tester) async {
    world.approval.complete('jeton-compte');
    await settle(tester);
  }

  PlexServer named(String id, String name) =>
      plexServer(machineId: id, name: name);

  testWidgets('one server: linked without asking', (tester) async {
    await show(tester);
    expect(
        find.text('Autorisez Kinos sur la page Plex ouverte dans votre '
            'navigateur.'),
        findsOneWidget);
    await shot(tester, 'plex-attente');
    await approve(tester);
    expect(world.linked, [('abc', world.devices.single)]);
    expect(results, [true]);
    expect(world.closed, isEmpty);
    await tester.pump(const Duration(seconds: 10));
  });

  testWidgets('several: a list for the keyboard, the first free one focused',
      (tester) async {
    world.servers = [
      named('abc', 'Chez Léa'),
      named('def', 'Chez Max'),
      named('ghi', 'Chez Zoé')
    ];
    await show(tester, linked: ['abc']);
    await approve(tester);
    expect(world.linked, isEmpty);
    expect(find.text('Déjà dans votre profil'), findsOneWidget);
    await shot(tester, 'plex-choix');
    await tester.tap(find.text('Chez Léa'));
    await settle(tester);
    expect(world.linked, isEmpty);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await settle(tester);
    expect(world.linked.single.$1, 'def');
    expect(results, [true]);
    await tester.pump(const Duration(seconds: 10));
  });

  testWidgets('the only server is already linked: it says so', (tester) async {
    await show(tester, linked: ['abc']);
    await approve(tester);
    expect(find.text('Déjà dans votre profil'), findsOneWidget);
    await tester.tap(find.text('Annuler'));
    await settle(tester);
    expect(world.linked, isEmpty);
    expect(world.closed, ['jeton-compte']);
    expect(results, [false]);
  });

  testWidgets('no server: accept the invitation, then try again',
      (tester) async {
    world.servers = [];
    await show(tester);
    await approve(tester);
    expect(find.textContaining("Acceptez d'abord l'invitation"), findsOne);
    await shot(tester, 'plex-aucun');
    world.servers = [plexServer()];
    await tester.tap(find.text('Réessayer'));
    await settle(tester);
    // Le même accord : rien à refaire dans le navigateur.
    expect(world.devices, hasLength(1));
    expect(world.linked, hasLength(1));
    await tester.pump(const Duration(seconds: 10));
  });

  testWidgets('closed while waiting, then approved: nothing is linked',
      (tester) async {
    await show(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await settle(tester);
    expect(results, [false]);
    await approve(tester);
    expect(world.linked, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the link can be copied when no browser opens', (tester) async {
    world.opens = false;
    await show(tester);
    expect(find.textContaining("Le navigateur ne s'est pas ouvert"), findsOne);
    await tester.tap(find.text('Copier le lien'));
    await settle(tester);
    expect(world.copied, ['https://app.plex.tv/auth#?code=code']);
    await tester.pump(const Duration(seconds: 10));
  });

  testWidgets('expired, unreachable or refused: a message and a fresh start',
      (tester) async {
    await show(tester);
    world.approval.complete(null);
    await settle(tester);
    expect(find.text('La demande a expiré.'), findsOneWidget);
    world.down = true;
    await tester.tap(find.text('Réessayer'));
    await settle(tester);
    expect(find.text('Plex ne répond pas.'), findsOneWidget);
    world
      ..down = false
      ..approval = Completer()
      ..failure = LinkFailure.unreachable;
    await tester.tap(find.text('Réessayer'));
    await settle(tester);
    await approve(tester);
    expect(find.text(LinkFailure.unreachable.message), findsOneWidget);
    // Un nouvel appareil à chaque fois.
    expect(world.devices.toSet(), hasLength(3));
    expect(results, isEmpty);
  });

  for (final visible in [true, false]) {
    testWidgets('the Plex button, only when Plex is shown ($visible)',
        (tester) async {
      await show(tester, visible: visible, open: showAddServerWindow);
      expect(find.text('Se connecter avec Plex'),
          visible ? findsOneWidget : findsNothing);
      if (!visible) return;
      await shot(tester, 'plex-ajouter');
      await tester.ensureVisible(find.text('Se connecter avec Plex'));
      await settle(tester);
      await tester.tap(find.text('Se connecter avec Plex'));
      await settle(tester);
      await approve(tester);
      expect(world.linked, hasLength(1));
      // Les deux fenêtres se ferment.
      expect(find.byType(AddServerWindow), findsNothing);
      await tester.pump(const Duration(seconds: 10));
    });
  }
}
