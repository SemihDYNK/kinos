import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/models/playback/playback_model.dart';
import 'package:kinos/providers/video_player_provider.dart';
import 'package:kinos/wrappers/players/player_log.dart';

/// Ce qu'est devenu un titre qu'on a lancé.
enum TitleLaunch {
  playing,
  failed,

  /// Annulé, quitté ou remplacé en route : ce n'est pas une erreur, et le
  /// lecteur est peut-être déjà à un autre titre.
  dropped,
}

/// Lance [title] et suit son ouverture jusqu'au bout. [cancelled] : la
/// personne a renoncé depuis l'écran de chargement.
Future<TitleLaunch> launchTitle(
  T Function<T>(ProviderListenable<T>) read,
  PlaybackModel title,
  Duration startPosition, {
  bool Function()? cancelled,
}) async {
  final player = read(videoPlayerProvider);
  final loading = read(videoPlayerProvider.notifier).loadPlaybackItem(title, startPosition);
  // Pris avant toute attente : c'est encore le numéro de ce titre-ci.
  final request = player.playRequest;
  var loaded = false;
  var broken = false;
  try {
    loaded = await loading;
  } catch (error, stackTrace) {
    broken = true;
    playerLogger.severe('Ouverture impossible : ${redactPlayerLog('$error')}', error, stackTrace);
  }
  // Dépassé, même s'il a eu le temps de partir : l'arrêter maintenant
  // couperait le titre qui l'a remplacé.
  if (player.superseded(request)) return TitleLaunch.dropped;
  if (cancelled?.call() ?? false) {
    await player.stop();
    return TitleLaunch.dropped;
  }
  // Sans quoi l'écran de chargement restait, et le titre avec lui.
  if (broken) await player.stop();
  return loaded ? TitleLaunch.playing : TitleLaunch.failed;
}
