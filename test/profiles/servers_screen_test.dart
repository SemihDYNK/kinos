import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:kinos/l10n/generated/app_localizations.dart';
import 'package:kinos/models/account_model.dart';
import 'package:kinos/models/seerr_credentials_model.dart';
import 'package:kinos/profiles/servers/kinos_profile.dart';
import 'package:kinos/profiles/servers/profile_providers.dart';
import 'package:kinos/profiles/servers/profile_tiles.dart';
import 'package:kinos/profiles/servers/server_linker.dart';
import 'package:kinos/providers/discovery_provider.dart';
import 'package:kinos/providers/seerr_user_provider.dart';
import 'package:kinos/providers/shared_provider.dart';
import 'package:kinos/providers/update_provider.dart';
import 'package:kinos/providers/user_provider.dart';
import 'package:kinos/screens/login/login_user_grid.dart';
import 'package:kinos/screens/settings/pages/servers_page.dart';
import 'package:kinos/screens/settings/rows/settings_page.dart';
import 'package:kinos/screens/settings/rows/settings_search.dart';
import 'package:kinos/seerr/seerr_models.dart';
import 'package:kinos/stats/other_servers_backfill.dart';
import 'package:kinos/theme/app_icons.dart';
import 'package:kinos/widgets/navigation_scaffold/components/profile_menu.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/upcoming/upcoming_providers.dart';
import 'package:kinos/upcoming/upcoming_store.dart';
import 'package:kinos/util/adaptive_layout/adaptive_layout.dart';
import 'package:kinos/util/adaptive_layout/adaptive_layout_model.dart';
import 'package:kinos/util/poster_defaults.dart';

import '../settings/settings_host.dart' show NoUpdate;
import 'kinos_profile_test.dart' show TestUser, account;

/// Un dossier où écrire les écrans : `--dart-define=SERVERS_PNG=…` avec
/// `--update-goldens`.
const _shots = String.fromEnvironment('SERVERS_PNG');

AccountModel named(String server, String label, String user) {
  final base = account(server, user, url: 'https://$server.exemple');
  return base.copyWith(
      name: user, credentials: base.credentials.copyWith(serverName: label));
}

final home = named('a', 'Maison', 'Camille').copyWith(
    seerrCredentials: const SeerrCredentialsModel(
        serverUrl: 'https://seerr.test', apiKey: 'essai'));
final friend = named('b', 'Chez Léa', 'camille-lea');
final both = KinosProfile.single(home)
    .copyWith(servers: [ProfileServer.of(home), ProfileServer.of(friend)]);

class _Accounts implements SharedUtility {
  @override
  Future<List<AccountModel>> getAccounts() async => [home, friend];
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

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

class _Discovery extends ServerDiscovery {
  @override
  Stream<List<DiscoveryInfo>> build() => Stream.value(const [
        DiscoveryInfo(
            id: 'b',
            name: 'Chez Léa',
            address: 'https://b.exemple',
            endPointAddress: null)
      ]);
}

class _Linker extends ServerLinker {
  _Linker(super.ref);
  static LinkFailure? found;
  static LinkFailure? linked;
  static int links = 0;

  @override
  Future<FoundServer> find(String url) async => (
        address: url,
        serverId: 'b',
        serverName: 'Chez Léa',
        failure: found,
      );

  @override
  Future<LinkFailure?> link(
      {required String url,
      required String userName,
      required String password}) async {
    links++;
    return linked;
  }
}

void main() {
  late WidgetRef widgetRef;
  late BuildContext pageContext;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            const MethodChannel('plugins.flutter.io/path_provider'),
            (_) async => Directory.systemTemp.path);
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
    _Linker.found = null;
    _Linker.linked = null;
    _Linker.links = 0;
  });

  Future<void> shot(WidgetTester tester, String name) async {
    if (_shots.isEmpty) return;
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile(File('$_shots/$name.png').absolute.uri));
  }

  Future<ProviderContainer> show(WidgetTester tester,
      {bool several = true, Widget? child}) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final container = ProviderContainer(overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      sharedUtilityProvider.overrideWithValue(_Accounts()),
      userProvider.overrideWith(() => TestUser(home)),
      seerrUserProvider.overrideWith(_SeerrUser.new),
      updateProvider.overrideWith(NoUpdate.new),
      upcomingProvider.overrideWith((ref) => _Upcoming(ref)),
      serverDiscoveryProvider.overrideWith(_Discovery.new),
      serverLinkerProvider.overrideWith(_Linker.new),
      serverReadDatesProvider.overrideWith((ref) async =>
          {'b': DateTime.now().subtract(const Duration(hours: 3, minutes: 5))}),
    ]);
    addTearDown(container.dispose);
    if (several) await container.read(profilesProvider.notifier).save(both);
    await tester.pumpWidget(UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: buildAppTheme(),
            locale: const Locale('fr'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            // Comme dans l'app : au-dessus des fenêtres.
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
            home: Consumer(builder: (context, ref, _) {
              widgetRef = ref;
              pageContext = context;
              return child ?? const ServersSettingsPage();
            }))));
    await tester.pumpAndSettle();
    return container;
  }

  testWidgets('one server: nothing to open, name or remove', (tester) async {
    await show(tester, several: false);
    // Le serveur, puis ses réglages sous son nom.
    expect(find.text('Maison'), findsNWidgets(2));
    expect(find.text('Jellyfin, compte Camille'), findsOneWidget);
    expect(find.text('Ouvert'), findsOneWidget);
    expect(find.text('Seerr'), findsOneWidget);
    await tester.tap(find.text('Maison').first);
    await tester.pumpAndSettle();
    expect(find.text('Retirer'), findsNothing);
    expect(find.text('Renommer'), findsNothing);
    await shot(tester, 'serveurs-un');
  });

  testWidgets('two servers: their account, their journal and Seerr',
      (tester) async {
    await show(tester);
    expect(
        find.text('Jellyfin, compte Camille, Seerr connecté'), findsOneWidget);
    expect(find.text('Jellyfin, compte camille-lea, lu il y a 3 h'),
        findsOneWidget);
    expect(find.text('Seerr'), findsOneWidget);
    await shot(tester, 'serveurs-deux');
    // Le serveur ouvert ne propose pas de s'ouvrir.
    await tester.tap(find.text('Maison').first);
    await tester.pumpAndSettle();
    expect(find.text('Ouvrir ce serveur'), findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Chez Léa'));
    await tester.pumpAndSettle();
    expect(find.text('Ouvrir ce serveur'), findsOneWidget);
    await shot(tester, 'serveurs-menu');
    await tester.tap(find.text('Retirer'));
    await tester.pumpAndSettle();
    expect(find.text('Retirer Chez Léa ?'), findsOneWidget);
    expect(
        find.text('Kinos oublie ce serveur et son compte Seerr. '
            'Vos séances restent dans le journal.'),
        findsOneWidget);
    await shot(tester, 'serveurs-retirer');
  });

  testWidgets('each failure shows its message and keeps the form',
      (tester) async {
    await show(tester, several: false);
    await tester.tap(find.text('Ajouter un serveur'));
    await tester.pumpAndSettle();
    await shot(tester, 'ajouter-serveur');
    for (final failure in [
      LinkFailure.unreachable,
      LinkFailure.alreadyLinked
    ]) {
      _Linker.found = failure;
      await tester.tap(find.text('https://b.exemple'));
      await tester.pumpAndSettle();
      expect(find.text(failure.message), findsOneWidget);
    }
    _Linker.found = null;
    await tester.tap(find.text('https://b.exemple'));
    await tester.pumpAndSettle();
    final fields = find.byType(TextField);
    expect(fields, findsNWidgets(2));
    // Sans nom, rien ne part.
    await tester.tap(find.text('Ajouter'));
    await tester.pumpAndSettle();
    expect(_Linker.links, 0);
    await tester.enterText(fields.first, 'camille');
    await tester.enterText(fields.last, 'essai');
    for (final failure in [
      LinkFailure.badCredentials,
      LinkFailure.ownProfile,
      LinkFailure.notSaved
    ]) {
      _Linker.linked = failure;
      await tester.tap(find.text('Ajouter'));
      await tester.pumpAndSettle();
      expect(find.text(failure.message), findsOneWidget);
      expect(find.text('camille'), findsOneWidget);
      if (failure == LinkFailure.badCredentials) {
        await shot(tester, 'ajouter-compte');
      }
    }
    _Linker.linked = null;
    await tester.tap(find.text('Ajouter'));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);
    await tester.pump(const Duration(seconds: 10));
  });

  testWidgets('settings search finds the servers and Seerr', (tester) async {
    await show(tester);
    final all = allSettings(pageContext, widgetRef);
    expect(searchSettings(all, 'ajouter un serveur').first.page,
        SettingsPage.servers);
    expect(searchSettings(all, 'overseerr').single.page, SettingsPage.servers);
    await tester.pumpAndSettle();
  });

  testWidgets('the menu marks the open server and answers to the keyboard',
      (tester) async {
    await show(tester,
        child: Scaffold(
            body: Align(
                alignment: Alignment.topLeft,
                child: Consumer(
                    builder: (context, ref, _) => TextButton(
                        onPressed: () => showProfileMenu(context, ref),
                        child: const Text('menu'))))));
    await tester.tap(find.text('menu'));
    await tester.pumpAndSettle();
    Finder check(String label) => find.descendant(
        of: find.ancestor(of: find.text(label), matching: find.byType(Row)),
        matching: find.byIcon(AppIcons.watched));
    expect(check('Maison'), findsOneWidget);
    expect(check('Chez Léa'), findsNothing);
    // Choisir celui qui est ouvert ne fait rien.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.text('Maison'), findsNothing);
    expect(widgetRef.read(userProvider)!.id, 'Camille');
  });

  testWidgets('the profiles screen shows one tile for two servers',
      (tester) async {
    await show(tester,
        child: Scaffold(
            body: Center(
                child: LoginUserGrid(tiles: [
          ...profileTiles([home, friend, named('a', 'Maison', 'Sacha')], [both])
        ]))));
    expect(find.text('Camille'), findsOneWidget);
    expect(find.text('camille-lea'), findsNothing);
    expect(find.text('Sacha'), findsOneWidget);
    await shot(tester, 'connexion');
  });
}
