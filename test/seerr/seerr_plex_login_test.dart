import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:chopper/chopper.dart' as chopper;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:kinos/l10n/generated/app_localizations.dart';
import 'package:kinos/models/account_model.dart';
import 'package:kinos/models/seerr_credentials_model.dart';
import 'package:kinos/plex/plex_auth.dart';
import 'package:kinos/plex/plex_link_window.dart';
import 'package:kinos/providers/seerr_api_provider.dart';
import 'package:kinos/providers/seerr_service_provider.dart';
import 'package:kinos/providers/seerr_user_provider.dart';
import 'package:kinos/providers/shared_provider.dart';
import 'package:kinos/providers/user_provider.dart';
import 'package:kinos/screens/settings/widgets/seerr_connection_dialog.dart';
import 'package:kinos/seerr/seerr_chopper_service.dart';
import 'package:kinos/seerr/seerr_json_converter.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/util/adaptive_layout/adaptive_layout.dart';

import '../onboarding/step_harness.dart';
import '../plex/plex_support.dart';
import '../profiles/kinos_profile_test.dart' show account;

const _shots = String.fromEnvironment('SEERR_PNG');

class _World {
  final approval = Completer<String?>();
  final devices = <String>[];
  final closed = <String>[];
  final sent = <http.Request>[];
  bool opens = true;
  http.Response answer = http.Response('{"id":1}', 200,
      headers: {'set-cookie': 'connect.sid=abc; Path=/'});
}

class _Auth extends PlexAuth {
  _Auth(this.world, String deviceId) : super(deviceId: deviceId);
  final _World world;
  @override
  Future<PlexPin> start() async {
    world.devices.add(deviceId);
    return (
      id: 1,
      code: 'code',
      page: Uri.parse('https://app.plex.tv/auth#?code=code'),
      expiresAt: DateTime(2100)
    );
  }

  @override
  Future<String?> waitForApproval(PlexPin pin,
          {required bool Function() cancelled}) =>
      world.approval.future;
  @override
  Future<void> signOut(String token) async => world.closed.add(token);
}

class _User extends User {
  _User(this.account);
  final AccountModel account;
  @override
  AccountModel? build() => account;
  @override
  void setSeerrServerUrl(String? value) =>
      _set((c) => c.copyWith(serverUrl: value ?? ''));
  @override
  void setSeerrSessionCookie(String? value) =>
      _set((c) => c.copyWith(sessionCookie: value ?? ''));
  @override
  void setSeerrApiKey(String? value) =>
      _set((c) => c.copyWith(apiKey: value ?? ''));
  void _set(SeerrCredentialsModel Function(SeerrCredentialsModel c) change) =>
      state = state!.copyWith(
          seerrCredentials:
              change(state!.seerrCredentials ?? const SeerrCredentialsModel()));
}

class _Seerr extends SeerrApi {
  _Seerr(this.world);
  final _World world;
  @override
  SeerrService build() => SeerrService(
      ref,
      SeerrChopperService.create(chopper.ChopperClient(
          client: MockClient((request) async {
            world.sent.add(request);
            return world.answer;
          }),
          converter: const SeerrJsonConverter(),
          interceptors: [SeerrRequest(ref)])));
}

void main() {
  late _World world;
  late ProviderContainer container;
  setUp(() => world = _World());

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

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> shot(WidgetTester tester, String name) async {
    if (_shots.isEmpty) return;
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile(File('$_shots/$name.png').absolute.uri));
  }

  Future<void> show(WidgetTester tester, {bool plex = true}) async {
    final user = (plex ? plexAccount() : account('a', 'moi', url: 'https://a'))
        .copyWith(
            seerrCredentials:
                const SeerrCredentialsModel(serverUrl: 'http://127.0.0.1:9'));
    tester.view.physicalSize = const Size(900, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    container = ProviderContainer(overrides: [
      sharedPreferencesProvider
          .overrideWithValue(await SharedPreferences.getInstance()),
      userProvider.overrideWith(() => _User(user)),
      seerrUserProvider.overrideWith(FakeSeerrUser.new),
      seerrApiProvider.overrideWith(() => _Seerr(world)),
      plexAuthProvider.overrideWithValue((device) => _Auth(world, device)),
      plexPageOpenerProvider.overrideWithValue((_) async => world.opens),
    ]);
    addTearDown(container.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: buildAppTheme(),
            locale: const Locale('fr'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            builder: (context, page) =>
                AdaptiveLayout(data: desktopLayout, child: page!),
            home: Builder(
                builder: (context) => Center(
                    child: TextButton(
                        onPressed: () => showSeerrConnectionDialog(context),
                        child: const Text('ouvrir')))))));
    await tester.tap(find.text('ouvrir'));
    await settle(tester);
  }

  /// La vérification de l'adresse passe par le réseau : dans le vrai temps.
  Future<void> start(WidgetTester tester) async {
    await tester.tap(find.text('Se connecter avec Plex'));
    for (var i = 0; i < 200 && world.devices.isEmpty; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump();
    }
    await settle(tester);
  }

  Future<void> approve(WidgetTester tester) async {
    world.approval.complete('jeton-seerr');
    bool answered() =>
        find.text('exemple').evaluate().isNotEmpty ||
        find.text('Se connecter avec Plex').evaluate().isNotEmpty ||
        world.closed.isNotEmpty;
    for (var i = 0; i < 250 && !answered(); i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump();
    }
    await settle(tester);
  }

  SeerrCredentialsModel? saved() =>
      container.read(userProvider)?.seerrCredentials;

  testWidgets('un compte Plex se voit proposer Plex, pas Jellyfin',
      (tester) async {
    await show(tester);
    expect(find.text('Plex'), findsOneWidget);
    expect(find.text('Jellyfin'), findsNothing);
    expect(find.text('Local'), findsOneWidget);
    await shot(tester, 'seerr-plex');
  });

  testWidgets('un compte Jellyfin garde sa fenêtre', (tester) async {
    await show(tester, plex: false);
    expect(find.text('Jellyfin'), findsOneWidget);
    expect(find.text('Plex'), findsNothing);
  });

  testWidgets('accord donné : la session Seerr est gardée, et l\'accord aussi',
      (tester) async {
    await show(tester);
    await start(tester);
    expect(find.text('Copier le lien'), findsOneWidget);
    await shot(tester, 'seerr-plex-attente');
    await approve(tester);
    expect(world.sent.single.url.path, '/api/v1/auth/plex');
    expect(jsonDecode(world.sent.single.body), {'authToken': 'jeton-seerr'});
    expect(saved()?.sessionCookie, 'connect.sid=abc');
    expect(world.closed, isEmpty);
    // Un appareil à part : pas celui du serveur relié.
    expect(world.devices.single,
        isNot(container.read(userProvider)!.credentials.deviceId));
    expect(find.text('exemple'), findsWidgets);
    await tester.pump(const Duration(seconds: 10));
  });

  testWidgets('compte refusé : dit quoi faire, et rend l\'accord',
      (tester) async {
    world.answer = http.Response('{"message":"Access denied."}', 403);
    await show(tester);
    await start(tester);
    await approve(tester);
    expect(find.textContaining('Importer depuis Plex'), findsOneWidget);
    expect(world.closed, ['jeton-seerr']);
    expect(saved()?.sessionCookie, isEmpty);
    expect(find.text('Se connecter avec Plex'), findsOneWidget);
  });

  testWidgets('Seerr sans Plex : le dit', (tester) async {
    world.answer = http.Response('{"error":"Plex login is disabled"}', 500);
    await show(tester);
    await start(tester);
    await approve(tester);
    expect(
        find.textContaining('n\'accepte pas les comptes Plex'), findsOneWidget);
  });

  testWidgets('panne de Seerr : l\'accord n\'est pas retiré', (tester) async {
    world.answer = http.Response('{"message":"Unable to authenticate."}', 500);
    await show(tester);
    await start(tester);
    await approve(tester);
    expect(find.textContaining('500'), findsOneWidget);
    expect(world.closed, isEmpty);
  });

  testWidgets('annulé : un accord tardif est rendu, rien n\'est envoyé',
      (tester) async {
    await show(tester);
    await start(tester);
    await tester.tap(find.text('Local'));
    await settle(tester);
    await approve(tester);
    expect(world.closed, ['jeton-seerr']);
    expect(world.sent, isEmpty);
    expect(saved()?.sessionCookie, isEmpty);
  });

  testWidgets('navigateur fermé : le lien se copie', (tester) async {
    world.opens = false;
    final copied = <String>[];
    tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied.add((call.arguments as Map)['text'] as String);
      }
      return null;
    });
    await show(tester);
    await start(tester);
    expect(find.textContaining('ne s\'est pas ouvert'), findsOneWidget);
    await tester.tap(find.text('Copier le lien'));
    await settle(tester);
    expect(copied.single, contains('app.plex.tv'));
    await tester.pump(const Duration(seconds: 10));
  });
}
