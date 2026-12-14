import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import 'package:kinos/models/items/media_streams_model.dart';
import 'package:kinos/models/playback/playback_model.dart';
import 'package:kinos/playback/subtitle_align.dart';
import 'package:kinos/playback/subtitle_delay.dart';
import 'package:kinos/providers/video_player_provider.dart';

/// Deux équipes de sous-titrage ne font pas démarrer leurs répliques au même
/// instant : en dessous, l'écart ne dit plus laquelle a raison.
const subtitleSyncPrecision = Duration(milliseconds: 500);

/// Le temps laissé au serveur : il lit tout le fichier la première fois.
const _patience = Duration(minutes: 10);

/// Le contenu d'un fichier de sous-titres, sur le serveur ou sur ce disque.
final subtitleFileLoaderProvider =
    Provider<Future<Uint8List> Function(String url)>((ref) => (url) async {
          if (!url.startsWith(RegExp('https?://'))) {
            return File(url).readAsBytes();
          }
          final response = await http.get(Uri.parse(url)).timeout(_patience);
          // Sans l'adresse : elle porte le jeton.
          if (response.statusCode != 200) {
            throw HttpException('HTTP ${response.statusCode}');
          }
          return response.bodyBytes;
        });

enum SubtitleAutoSyncStatus {
  idle,
  working,

  /// Le décalage trouvé est appliqué.
  applied,

  /// La piste était déjà à sa place, à [subtitleSyncPrecision] près.
  alreadyInSync,

  /// La piste affichée n'est pas du texte (image, incrustée).
  unreadable,

  /// Aucune autre piste texte complète dans le fichier.
  noReference,

  /// Ni décalage ni vitesse sûrs entre les deux pistes.
  noMatch,

  /// Une piste n'a pas pu être lue.
  failed,
}

class SubtitleAutoSyncState {
  const SubtitleAutoSyncState(
      [this.status = SubtitleAutoSyncStatus.idle,
      this.reference,
      this.gap = Duration.zero,
      this.speed = 1]);

  final SubtitleAutoSyncStatus status;

  /// La piste du fichier qui a servi de repère.
  final SubStreamModel? reference;

  /// L'écart mesuré avec elle, décalage en cours compris.
  final Duration gap;

  /// La vitesse appliquée, si elle vient d'être changée ; sinon 1.
  final double speed;
}

bool _isText(SubStreamModel stream) => const {
      'subrip',
      'srt',
      'ass',
      'ssa',
      'webvtt',
      'vtt',
      'mov_text',
      'text',
    }.contains(stream.codec.toLowerCase());

/// Pistes qui ne suivent pas les dialogues, quand leur nom l'avoue.
final _partial = RegExp('forc|comment|signs|songs', caseSensitive: false);

/// Les pistes intégrées qui peuvent servir de repère, la meilleure d'abord.
///
/// Intégrées seulement : une piste externe peut être décalée elle aussi.
List<SubStreamModel> subtitleSyncReferences(
    SubStreamModel shown, List<SubStreamModel> streams,
    {String? audioLanguage}) {
  int rank(SubStreamModel stream) =>
      (stream.language == shown.language
          ? 0
          : stream.language == audioLanguage
              ? 2
              : 4) +
      (stream.isHearingImpaired ? 1 : 0);

  final found = [
    for (final stream in streams)
      if (stream.index >= 0 &&
          stream.index != shown.index &&
          !stream.isExternal &&
          !stream.isForced &&
          !_partial.hasMatch(stream.title) &&
          (stream.url?.isNotEmpty ?? false) &&
          _isText(stream))
        stream,
  ];
  return found
    ..sort((a, b) => rank(a) != rank(b)
        ? rank(a).compareTo(rank(b))
        : a.index.compareTo(b.index));
}

/// Recale les sous-titres affichés sur une autre piste du fichier, quand
/// l'utilisateur le demande.
///
/// Jamais de lui-même : la première demande fait lire tout le fichier au
/// serveur, qui en sort d'un coup toutes les pistes et les garde. Cette
/// lecture ne s'annule pas, même en partant : une demande en cours n'est
/// donc jamais doublée, et les pistes lues restent en mémoire pour ce titre.
final subtitleAutoSyncProvider =
    NotifierProvider<SubtitleAutoSync, SubtitleAutoSyncState>(
        SubtitleAutoSync.new);

class SubtitleAutoSync extends Notifier<SubtitleAutoSyncState> {
  /// Pistes essayées tour à tour. Depuis Jellyfin 10.10, la première lecture
  /// les sort toutes : les suivantes ne coûtent presque rien au serveur.
  static const _attempts = 3;

  String? _item;
  SubtitleTiming? _applied;
  final _cues = <String, Future<List<SubtitleCue>>>{};

  @override
  SubtitleAutoSyncState build() {
    // Un résultat ne vaut que pour la piste affichée.
    ref.listen(playBackModel.select(_keyOf), (_, __) {
      state = const SubtitleAutoSyncState();
    });
    // Réglé à la main : le message ne dit plus vrai.
    ref.listen(subtitleDelayProvider, (_, timing) {
      if (timing != _applied) state = const SubtitleAutoSyncState();
    });
    return const SubtitleAutoSyncState();
  }

  static String? _keyOf(PlaybackModel? model) => model == null
      ? null
      : SubtitleDelay.keyFor(model.item, model.defaultSubStream);

  Future<List<SubtitleCue>> _read(SubStreamModel stream) {
    final url = stream.url!;
    return _cues[url] ??= () async {
      try {
        return await parseSubtitleCuesInBackground(
            await ref.read(subtitleFileLoaderProvider)(url));
      } catch (_) {
        _cues.remove(url);
        rethrow;
      }
    }();
  }

  Future<void> run() async {
    if (state.status == SubtitleAutoSyncStatus.working) return;
    final model = ref.read(playBackModel);
    final shown = model.defaultSubStream;
    final key = _keyOf(model);
    if (model == null || shown == null || key == null) {
      state = const SubtitleAutoSyncState(SubtitleAutoSyncStatus.unreadable);
      return;
    }
    if (_item != model.item.id) _cues.clear();
    _item = model.item.id;

    if (!_isText(shown) || (shown.url?.isEmpty ?? true)) {
      state = const SubtitleAutoSyncState(SubtitleAutoSyncStatus.unreadable);
      return;
    }
    final references = subtitleSyncReferences(
        shown, model.subStreams ?? const [],
        audioLanguage: model.defaultAudioStream?.language);
    if (references.isEmpty) {
      state = const SubtitleAutoSyncState(SubtitleAutoSyncStatus.noReference);
      return;
    }

    // Pas `const` : cet objet reconnaît la demande à son retour.
    // ignore: prefer_const_constructors
    final turn = state = SubtitleAutoSyncState(SubtitleAutoSyncStatus.working);
    final before = ref.read(subtitleDelayProvider);
    _applied = null;
    SubtitleAutoSyncState result;
    SubtitleTiming? found;
    try {
      (result, found) = await _compare(shown, references, before);
    } catch (_) {
      result = const SubtitleAutoSyncState(SubtitleAutoSyncStatus.failed);
    }
    // Une autre piste, ou un réglage fait entre-temps, a le dernier mot.
    if (!identical(state, turn) || _keyOf(ref.read(playBackModel)) != key) {
      return;
    }
    if (ref.read(subtitleDelayProvider) != before) {
      state = const SubtitleAutoSyncState();
      return;
    }
    state = result;
    if (found != null) {
      _applied = found;
      await ref
          .read(subtitleDelayProvider.notifier)
          .set(found.delay, speed: found.speed);
    }
  }

  Future<(SubtitleAutoSyncState, SubtitleTiming?)> _compare(
      SubStreamModel shown,
      List<SubStreamModel> references,
      SubtitleTiming before) async {
    final cues = await _read(shown);
    if (cues.length < subtitleAlignMinCues) {
      return (
        const SubtitleAutoSyncState(SubtitleAutoSyncStatus.noMatch),
        null
      );
    }
    SubStreamModel? unmatched;
    for (final reference in references.take(_attempts)) {
      // L'une après l'autre : la première lecture sert aux suivantes.
      final other = await _read(reference);
      final found = await alignSubtitlesInBackground(
          shown: cues, reference: other, limit: subtitleDelayLimit);
      switch (found.status) {
        case SubtitleAlignStatus.tooFewCues:
          continue;
        case SubtitleAlignStatus.noMatch:
          // Peut-être une piste de panneaux ou de chansons : voir la suivante.
          unmatched ??= reference;
        case SubtitleAlignStatus.aligned:
          final gap = found.offset - before.delay;
          final sameSpeed = found.speed == before.speed;
          return sameSpeed && gap.abs() < subtitleSyncPrecision
              ? (
                  SubtitleAutoSyncState(
                      SubtitleAutoSyncStatus.alreadyInSync, reference, gap),
                  null
                )
              : (
                  SubtitleAutoSyncState(SubtitleAutoSyncStatus.applied,
                      reference, gap, sameSpeed ? 1 : found.speed),
                  (delay: found.offset, speed: found.speed)
                );
      }
    }
    return (
      unmatched == null
          ? const SubtitleAutoSyncState(SubtitleAutoSyncStatus.noReference)
          : SubtitleAutoSyncState(SubtitleAutoSyncStatus.noMatch, unmatched),
      null
    );
  }
}
