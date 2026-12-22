import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/material.dart' hide ConnectionState;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:kinos/jellyfin/jellyfin_open_api.swagger.dart';
import 'package:kinos/l10n/generated/app_localizations.dart';
import 'package:kinos/models/account_model.dart';
import 'package:kinos/models/item_base_model.dart';
import 'package:kinos/models/seerr_credentials_model.dart';
import 'package:kinos/models/syncing/database_item.dart';
import 'package:kinos/providers/connectivity_provider.dart';
import 'package:kinos/providers/cultures_provider.dart';
import 'package:kinos/providers/dashboard/hero_items_provider.dart';
import 'package:kinos/providers/database_provider.dart';
import 'package:kinos/providers/home_preferences_provider.dart';
import 'package:kinos/providers/seerr_user_provider.dart';
import 'package:kinos/providers/shared_provider.dart';
import 'package:kinos/providers/sync_provider.dart';
import 'package:kinos/providers/update_provider.dart';
import 'package:kinos/providers/user_provider.dart';
import 'package:kinos/seerr/seerr_models.dart';
import 'package:kinos/services/tmdb_key_store.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/upcoming/upcoming_providers.dart';
import 'package:kinos/upcoming/upcoming_store.dart';
import 'package:kinos/util/adaptive_layout/adaptive_layout.dart';
import 'package:kinos/util/adaptive_layout/adaptive_layout_model.dart';
import 'package:kinos/util/motion_input.dart';
import 'package:kinos/util/poster_defaults.dart';

import '../profiles/kinos_profile_test.dart' show TestUser, account;

class _Online extends ConnectivityStatus {
  @override
  ConnectionState build() => ConnectionState.ethernet;
}

class _Cultures extends Cultures {
  @override
  List<CultureDto> build() => const [];
}

class _SeerrUser extends SeerrUser {
  @override
  SeerrUserModel? build() => null;
}

/// Aucune recherche de version pendant les tests.
class NoUpdate extends Update {
  @override
  UpdatesModel build() => UpdatesModel();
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

/// Une personne reliée à un serveur, avec Seerr.
final AccountModel settingsUser = account('salon', 'moi').copyWith(
    policy: const UserPolicy(
        enableContentDownloading: true,
        authenticationProviderId: '',
        passwordResetProviderId: ''),
    seerrCredentials: const SeerrCredentialsModel(
        serverUrl: 'https://seerr.test', apiKey: 'essai'));

/// Montre [child] comme dans l'app, sans réseau. [size] choisit la mise en
/// page : deux colonnes à partir de 1 000 px à côté de la barre.
Future<ProviderContainer> showSettings(WidgetTester tester, Widget child,
    {Size size = const Size(1500, 1000), AccountModel? user}) async {
  final folder = Directory.systemTemp.createTempSync('kinos-reglages');
  addTearDown(() => folder.deleteSync(recursive: true));
  for (final (channel, answer) in [
    ('plugins.flutter.io/path_provider', folder.path),
  ]) {
    tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(MethodChannel(channel), (_) async => answer);
  }
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final container = ProviderContainer(overrides: [
    sharedPreferencesProvider.overrideWithValue(prefs),
    userProvider.overrideWith(() => TestUser(user ?? settingsUser)),
    tmdbApiKeyProvider.overrideWith((ref) async => null),
    appDatabaseProvider.overrideWith((ref) {
      final db = AppDatabase(ref, NativeDatabase.memory());
      ref.onDispose(db.close);
      return db;
    }),
    heroItemsProvider.overrideWith((ref) async => const <ItemBaseModel>[]),
    seerrUserProvider.overrideWith(_SeerrUser.new),
    upcomingProvider.overrideWith((ref) => _Upcoming(ref)),
    culturesProvider.overrideWith(_Cultures.new),
    updateProvider.overrideWith(NoUpdate.new),
    connectivityStatusProvider.overrideWith(_Online.new),
    syncProvider.overrideWith((ref) => SyncNotifier(ref, folder)),
    homePreferencesProvider.overrideWith(_Preferences.new),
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
          builder: (context, page) => MotionInputBoundary(
              child: AdaptiveLayout(
                  data: const AdaptiveLayoutModel(
                      viewSize: ViewSize.desktop,
                      layoutMode: LayoutMode.dual,
                      inputDevice: InputDevice.pointer,
                      platform: TargetPlatform.linux,
                      isDesktop: true,
                      posterDefaults: PosterDefaults(size: 180, ratio: 2 / 3),
                      controller: {},
                      sideBarWidth: 0,
                      topBarHeight: 60,
                      statusBarHeight: 0),
                  child: page!)),
          home: Scaffold(backgroundColor: AppColors.background, body: child))));
  await settle(tester);
  return container;
}

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}
