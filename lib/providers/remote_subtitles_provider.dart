import 'package:kinos/jellyfin/jellyfin_open_api.swagger.dart';
import 'package:kinos/providers/api_provider.dart';
import 'package:kinos/providers/service_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final remoteSubtitleServiceProvider =
    Provider((ref) => RemoteSubtitleService(ref.read(jellyApiProvider)));

bool isRemoteSubtitleDownloadStatus(int statusCode) =>
    statusCode >= 200 && statusCode < 300;

class RemoteSubtitleException implements Exception {
  const RemoteSubtitleException(this.statusCode);

  final int statusCode;

  String get message => switch (statusCode) {
        401 || 403 =>
          'Ton compte n’a pas le droit de gérer les sous-titres sur ce serveur.',
        _ => 'Le serveur a refusé la recherche (erreur $statusCode).',
      };

  @override
  String toString() => message;
}

class RemoteSubtitleService {
  const RemoteSubtitleService(this._api);

  final JellyService _api;

  Future<List<RemoteSubtitleInfo>> search(
      String itemId, String language) async {
    final response = await _api.itemsItemIdRemoteSearchSubtitlesLanguageGet(
      itemId: itemId,
      language: language,
    );
    // Un refus n'est pas une liste vide : le dire, au lieu d'annoncer
    // qu'aucun sous-titre n'existe.
    if (!response.isSuccessful) {
      throw RemoteSubtitleException(response.statusCode);
    }
    return response.body ?? const [];
  }

  Future<void> download(String itemId, String subtitleId) async {
    final statusCode = await _api.downloadRemoteSubtitle(
      itemId: itemId,
      subtitleId: subtitleId,
    );
    if (!isRemoteSubtitleDownloadStatus(statusCode)) {
      throw RemoteSubtitleException(statusCode);
    }
  }
}
