import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/models/item_base_model.dart';
import 'package:kinos/models/items/media_streams_model.dart';
import 'package:kinos/providers/database_provider.dart';
import 'package:kinos/providers/user_provider.dart';
import 'package:kinos/providers/video_player_provider.dart';

/// Au-delà, deux repères ne désignent plus la même réplique.
const subtitleDelayLimit = Duration(minutes: 5);

/// Où tombent les sous-titres affichés : leur temps fois [speed], plus
/// [delay] (négatif : en avance). C'est aussi l'ordre de mpv.
typedef SubtitleTiming = ({Duration delay, double speed});

const SubtitleTiming subtitleTimingZero = (delay: Duration.zero, speed: 1.0);

/// Le décalage et la vitesse des sous-titres affichés, retenus par titre et
/// par piste, pour le profil actif.
///
/// Il appartient à un fichier de sous-titres : une autre piste ou un autre
/// épisode repart du sien, zéro par défaut. mpv, lui, garde sa valeur d'un
/// fichier au suivant ; elle est donc reposée à chaque changement de piste.
final subtitleDelayProvider =
    NotifierProvider<SubtitleDelay, SubtitleTiming>(SubtitleDelay.new);

class SubtitleDelay extends Notifier<SubtitleTiming> {
  String? _key;
  int _turn = 0;

  @override
  SubtitleTiming build() => subtitleTimingZero;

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

  /// « -1250 », ou « -1250@1.0427… » quand la vitesse change aussi.
  static SubtitleTiming? _parse(String? value) {
    final [delay, ...speed] = (value ?? '').split('@');
    final milliseconds = int.tryParse(delay);
    if (milliseconds == null) return null;
    final factor = speed.isEmpty ? 1.0 : double.tryParse(speed.first);
    return factor == null || factor <= 0
        ? null
        : (delay: Duration(milliseconds: milliseconds), speed: factor);
  }

  /// Reprend le décalage retenu pour la piste qui vient d'être choisie.
  Future<SubtitleTiming> restore(
      ItemBaseModel item, SubStreamModel? stream) async {
    final turn = ++_turn;
    final key = _key = keyFor(item, stream);
    state = subtitleTimingZero;
    final scope = _scope;
    if (key == null || scope == null) return state;
    try {
      final row =
          await ref.read(appDatabaseProvider).getSetting(key, scope: scope);
      final saved = _parse(row?.value);
      // Une autre piste, ou un réglage fait entre-temps, a le dernier mot.
      if (turn == _turn && saved != null) {
        state = saved;
      }
    } catch (_) {
      // La lecture ne dépend jamais de ce souvenir.
    }
    return state;
  }

  /// Applique et retient [delay], à la vitesse en cours ou à [speed].
  Future<void> set(Duration delay, {double? speed}) async {
    _turn++;
    if (delay > subtitleDelayLimit) delay = subtitleDelayLimit;
    if (delay < -subtitleDelayLimit) delay = -subtitleDelayLimit;
    final timing = state = (delay: delay, speed: speed ?? state.speed);
    final key = _key;
    final scope = _scope;
    // Par le conteneur, pas `videoPlayerProvider` : le lecteur lit déjà ce
    // réglage, la dépendance serait circulaire.
    await ref
        .read(activeVideoPlayerHolderProvider)
        .wrapper
        ?.setSubtitleTiming(timing);
    if (key == null || scope == null) return;
    try {
      final database = ref.read(appDatabaseProvider);
      final saved = '${delay.inMilliseconds}'
          '${timing.speed == 1 ? '' : '@${timing.speed}'}';
      timing == subtitleTimingZero
          ? await database.deleteSetting(key, scope: scope)
          : await database.setSetting(key, saved, scope: scope);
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
