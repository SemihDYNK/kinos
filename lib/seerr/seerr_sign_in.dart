import 'package:kinos/models/seerr_credentials_model.dart';
import 'package:kinos/providers/user_provider.dart';

/// Le Seerr à ouvrir après la connexion à Jellyfin. [proposed] vient du
/// dernier compte utilisé sur ce serveur, parfois celui d'une autre personne :
/// sauf si l'adresse est saisie à la main ([typed]), celle du compte passe
/// avant.
String seerrAddressFor(String proposed,
        {required bool typed, SeerrCredentialsModel? saved}) =>
    typed || saved == null || saved.serverUrl.isEmpty
        ? proposed
        : saved.serverUrl;

/// Ouvre une session sur le Seerr de [url] et la garde dans le compte ouvert.
/// Faux si la clé API enregistrée pour lui ([saved]) sert toujours : une
/// session, elle, expire. Un refus remet ce qui était enregistré.
Future<bool> openSeerrSession(User user,
    {required String url,
    required SeerrCredentialsModel? saved,
    required Future<String> Function() authenticate,
    String? cookie}) async {
  if (cookie == null && (saved?.hasApiKeyFor(url) ?? false)) return false;
  // Les identifiants d'un Seerr ne partent jamais vers un autre.
  if (saved != null && !saved.isFor(url)) {
    user
      ..logoutSeerr()
      ..clearSeerrCustomHeaders();
  }
  user.setSeerrServerUrl(url);
  try {
    final session = cookie ?? await authenticate();
    user
      ..setSeerrSessionCookie(session)
      ..setSeerrApiKey('');
    return true;
  } catch (_) {
    if (saved != null) user.setSeerrCredentials(saved);
    rethrow;
  }
}
