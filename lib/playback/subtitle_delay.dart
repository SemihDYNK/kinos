import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/models/item_base_model.dart';
import 'package:kinos/models/items/media_streams_model.dart';
import 'package:kinos/providers/database_provider.dart';
import 'package:kinos/providers/user_provider.dart';
import 'package:kinos/providers/video_player_provider.dart';

/// Au-delà, deux repères ne désignent plus la même réplique.
const subtitleDelayLimit = Duration(minutes: 5);

/// Le décalage des sous-titres affichés (négatif : en avance), retenu par
/// titre et par piste, pour le profil actif.
///
/// Il appartient à un fichier de sous-titres : une autre piste ou un autre
/// épisode repart du sien, zéro par défaut. mpv, lui, garde sa valeur d'un
/// fichier au suivant ; elle est donc reposée à chaque changement de piste.
final subtitleDelayProvider =
    NotifierProvider<SubtitleDelay, Duration>(SubtitleDelay.new);

class SubtitleDelay extends Notifier<Duration> {
  String? _key;
  int _turn = 0;

  @override
  Duration build() => Duration.zero;

  String? get _scope {
    final user = ref.read(userProvider);
    return user == null
        ? null
        : '${user.credentials.serverId}:${user.id}:subtitle-delay:v1';
  }

  /// Le rang d'une piste change quand une piste externe s'ajoute : il ne
  /// sert pas à la reconnaître.
  static String? keyFor(ItemBaseModel item, SubStreamModel? stream) =>
      stream == null || stream.index < 0
          ? null
          : [
              item.id,
              stream.language,
              stream.codec,
              stream.isExternal ? 'ext' : 'int',
              if (stream.isForced) 'forced',
              if (stream.isHearingImpaired) 'sdh',
              stream.title,
            ].join('|');

  /// Reprend le décalage retenu pour la piste qui vient d'être choisie.
  Future<Duration> restore(ItemBaseModel item, SubStreamModel? stream) async {
    final turn = ++_turn;
    final key = _key = keyFor(item, stream);
    state = Duration.zero;
    final scope = _scope;
    if (key == null || scope == null) return state;
    try {
      final row =
          await ref.read(appDatabaseProvider).getSetting(key, scope: scope);
      final saved = int.tryParse(row?.value ?? '');
      // Une autre piste, ou un réglage fait entre-temps, a le dernier mot.
      if (turn == _turn && saved != null) {
        state = Duration(milliseconds: saved);
      }
    } catch (_) {
      // La lecture ne dépend jamais de ce souvenir.
    }
    return state;
  }

  /// Applique et retient [delay].
  Future<void> set(Duration delay) async {
    _turn++;
    if (delay > subtitleDelayLimit) delay = subtitleDelayLimit;
    if (delay < -subtitleDelayLimit) delay = -subtitleDelayLimit;
    state = delay;
    final key = _key;
    final scope = _scope;
    // Par le conteneur, pas `videoPlayerProvider` : le lecteur lit déjà ce
    // réglage, la dépendance serait circulaire.
    await ref
        .read(activeVideoPlayerHolderProvider)
        .wrapper
        ?.setSubtitleDelay(delay);
    if (key == null || scope == null) return;
    try {
      final database = ref.read(appDatabaseProvider);
      delay == Duration.zero
          ? await database.deleteSetting(key, scope: scope)
          : await database.setSetting(key, '${delay.inMilliseconds}',
              scope: scope);
    } catch (_) {
      // Le décalage reste appliqué, seulement pas retenu.
    }
  }
}

/// Le décalage qui fait coïncider une réplique entendue à [heard] et lue à
/// [read], alors que [current] était appliqué.
Duration alignedSubtitleDelay(
        {required Duration current,
        required Duration heard,
        required Duration read}) =>
    current + heard - read;
