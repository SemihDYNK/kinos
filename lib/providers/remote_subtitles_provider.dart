import 'dart:convert';
import 'dart:typed_data';

import 'package:kinos/jellyfin/jellyfin_open_api.swagger.dart';
import 'package:kinos/providers/api_provider.dart';
import 'package:kinos/providers/service_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final remoteSubtitleServiceProvider =
    Provider((ref) => RemoteSubtitleService(ref.read(jellyApiProvider)));

bool isRemoteSubtitleDownloadStatus(int statusCode) =>
    statusCode >= 200 && statusCode < 300;

enum RemoteSubtitleStep { search, fetch, save }

class RemoteSubtitleException implements Exception {
  const RemoteSubtitleException(this.statusCode,
      [this.step = RemoteSubtitleStep.search]);

  final int statusCode;
  final RemoteSubtitleStep step;

  String get message => switch ((statusCode, step)) {
        (401 || 403, _) =>
          'Ton compte n’a pas le droit de gérer les sous-titres sur ce serveur.',
        (_, RemoteSubtitleStep.search) =>
          'Le serveur a refusé la recherche (erreur $statusCode).',
        (_, RemoteSubtitleStep.fetch) =>
          'Le fournisseur n’a pas livré ce sous-titre (erreur $statusCode). '
              'Essaie un autre résultat. Si tous échouent, vérifie dans '
              'Jellyfin le compte du fournisseur et son quota du jour.',
        (_, RemoteSubtitleStep.save) =>
          'Le serveur n’a pas pu enregistrer ce sous-titre (erreur $statusCode).',
      };

  @override
  String toString() => message;
}

/// Un sous-titre récupéré chez le fournisseur.
class RemoteSubtitleFile {
  const RemoteSubtitleFile({
    required this.id,
    required this.name,
    required this.language,
    required this.format,
    required this.bytes,
    this.isForced = false,
    this.isHearingImpaired = false,
  });

  final String id;
  final String name;

  /// Code de langue à trois lettres, tel que Jellyfin le donne.
  final String language;

  /// Extension du fichier (« srt », « ass »…), en minuscules.
  final String format;
  final Uint8List bytes;
  final bool isForced;
  final bool isHearingImpaired;
}

/// L'extension annoncée, réduite à des lettres et chiffres : elle sert à
/// nommer un fichier.
String remoteSubtitleFormat(String? format) {
  final clean =
      (format ?? '').toLowerCase().replaceAll(RegExp('[^a-z0-9]'), '');
  return clean.isEmpty ? 'srt' : clean;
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

  /// Récupère le fichier lui-même : un refus du fournisseur se voit ici.
  Future<RemoteSubtitleFile> fetch(
      RemoteSubtitleInfo subtitle, String language) async {
    final response = await _api.fetchRemoteSubtitle(subtitle.id!);
    if (!isRemoteSubtitleDownloadStatus(response.statusCode) ||
        response.bodyBytes.isEmpty) {
      throw RemoteSubtitleException(
          response.statusCode, RemoteSubtitleStep.fetch);
    }
    final known = subtitle.threeLetterISOLanguageName ?? '';
    return RemoteSubtitleFile(
      id: subtitle.id!,
      name: subtitle.name ?? 'Sous-titre',
      language: known.isEmpty ? language : known,
      format: remoteSubtitleFormat(subtitle.format),
      bytes: response.bodyBytes,
      isForced: subtitle.forced ?? false,
      isHearingImpaired: subtitle.hearingImpaired ?? false,
    );
  }

  /// L'enregistre sur le serveur, pour les prochaines lectures.
  Future<void> save(String itemId, RemoteSubtitleFile file) async {
    final statusCode = await _api.uploadSubtitle(
      itemId,
      UploadSubtitleDto(
        language: file.language,
        format: file.format,
        isForced: file.isForced,
        isHearingImpaired: file.isHearingImpaired,
        data: base64Encode(file.bytes),
      ),
    );
    if (!isRemoteSubtitleDownloadStatus(statusCode)) {
      throw RemoteSubtitleException(statusCode, RemoteSubtitleStep.save);
    }
  }
}
