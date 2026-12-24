import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';

import 'package:kinos/providers/video_player_provider.dart';
import 'package:kinos/stats/viewing_recorder.dart';

final _log = Logger('Bootstrap');

/// Le temps laissé à la fermeture pour rapporter l'arrêt et noter la séance.
/// Au-delà, le rapport attend dans `playback_queue`.
const closePlaybackLimit = Duration(seconds: 3);

/// Arrête la lecture avant de quitter Kinos : position envoyée et séance
/// notée. Ne lève rien et n'attend jamais plus de `limit`.
final closePlaybackProvider = Provider<Future<void> Function({Duration limit})>(
    (ref) => ({Duration limit = closePlaybackLimit}) async {
          Future<void> finish() async {
            await ref.read(videoPlayerProvider).stop(settle: Duration.zero);
            await ref.read(viewingRecorderProvider).settled(limit: limit);
          }

          try {
            await finish().timeout(limit);
          } catch (error) {
            _log.warning('Fermé sans attendre la fin de la lecture (${error.runtimeType})');
          }
        });
