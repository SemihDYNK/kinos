import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:kinos/jellyfin/jellyfin_open_api.swagger.dart';
import 'package:kinos/l10n/generated/app_localizations.dart';
import 'package:kinos/models/account_model.dart';
import 'package:kinos/models/seerr_credentials_model.dart';
import 'package:kinos/models/syncing/database_item.dart';
import 'package:kinos/providers/cultures_provider.dart';
import 'package:kinos/providers/database_provider.dart';
import 'package:kinos/providers/home_preferences_provider.dart';
import 'package:kinos/providers/seerr_user_provider.dart';
import 'package:kinos/providers/shared_provider.dart';
import 'package:kinos/providers/user_provider.dart';
import 'package:kinos/screens/settings/profile_settings_page.dart';
import 'package:kinos/screens/settings/settings_list_tile.dart';
import 'package:kinos/services/tmdb_key_store.dart';
import 'package:kinos/seerr/seerr_models.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/upcoming/upcoming_providers.dart';
import 'package:kinos/upcoming/upcoming_store.dart';
import 'package:kinos/util/adaptive_layout/adaptive_layout.dart';
import 'package:kinos/util/adaptive_layout/adaptive_layout_model.dart';
import 'package:kinos/util/poster_defaults.dart';

import '../profiles/kinos_profile_test.dart' show TestUser, account;

const _golden = String.fromEnvironment('SETTINGS_PNG');

class _Cultures extends Cultures {
  @override
  List<CultureDto> build() => const [];
}

class _SeerrUser extends SeerrUser {
  @override
  SeerrUserModel? build() => null;
}

class _Upcoming extends UpcomingController {
  _Upcoming(Ref ref) : super(ref, null) {
    state = const UpcomingState(
        loaded: true, settings: UpcomingSettings(enabled: true, region: 'FR'));
  }
}

class _Preferences extends HomePreferencesNotifier {
  _Preferences(super.ref);
  @override
  Future<void> load() async {}
}

void main() {
  setUpAll(() async {
    if (_golden.isEmpty) return;
    TestWidgetsFlutterBinding.ensureInitialized();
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

  testWidgets('the page tells the person from the account', (tester) async {
    tester.view.physicalSize = const Size(1000, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final AccountModel user = account('salon', 'moi').copyWith(
        seerrCredentials: const SeerrCredentialsModel(
            serverUrl: 'https://seerr.test', apiKey: 'essai'));
    await tester.pumpWidget(ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          userProvider.overrideWith(() => TestUser(user)),
          tmdbApiKeyProvider.overrideWith((ref) async => null),
          appDatabaseProvider.overrideWith((ref) {
            final db = AppDatabase(ref, NativeDatabase.memory());
            ref.onDispose(db.close);
            return db;
          }),
          seerrUserProvider.overrideWith(_SeerrUser.new),
          upcomingProvider.overrideWith((ref) => _Upcoming(ref)),
          culturesProvider.overrideWith(_Cultures.new),
          homePreferencesProvider.overrideWith(_Preferences.new),
        ],
        child: MaterialApp(
            theme: buildAppTheme(),
            locale: const Locale('fr'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: const AdaptiveLayout(
                data: AdaptiveLayoutModel(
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
                child: ProfileSettingsPage()))));
    await tester.pump(const Duration(milliseconds: 300));

    double top(Finder finder) => tester.getTopLeft(finder).dy;
    final person = top(find.text('Profil Kinos'));
    final server = top(find.text('Compte sur Serveur salon'));
    expect(person, lessThan(server));
    for (final label in [
      'Prochainement',
      'Photo de profil',
      'Amis Letterboxd',
      'Affiches TMDB'
    ]) {
      expect(top(find.text(label).first), inExclusiveRange(person, server),
          reason: label);
    }
    for (final label in [
      'Mot de passe',
      'Seerr',
      'Mode incognito sur ce compte'
    ]) {
      expect(top(find.text(label).first), greaterThan(server), reason: label);
    }
    // Chaque réglage n'est qu'à un endroit.
    final labels = [
      for (final tile
          in tester.widgetList<SettingsListTile>(find.byType(SettingsListTile)))
        if (tile.label case Text(:final data?)) data
    ];
    expect(labels.toSet(), hasLength(labels.length));
    if (_golden.isNotEmpty) {
      await expectLater(find.byType(ProfileSettingsPage),
          matchesGoldenFile(File(_golden).absolute.uri));
    }
  });
}
