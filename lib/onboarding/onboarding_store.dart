import 'package:shared_preferences/shared_preferences.dart';

/// Le tutoriel déjà vu, par profil. Aucun secret : un simple drapeau.
class OnboardingStore {
  const OnboardingStore(this._preferences);

  final SharedPreferences _preferences;

  static String key(String serverId, String userId) =>
      'onboarding:v1:$serverId:$userId';

  bool seen(String serverId, String userId) =>
      _preferences.getBool(key(serverId, userId)) ?? false;

  Future<void> markSeen(String serverId, String userId) =>
      _preferences.setBool(key(serverId, userId), true);
}
