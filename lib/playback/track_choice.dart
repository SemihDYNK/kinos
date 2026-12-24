import 'package:flutter/foundation.dart' show mapEquals;

import 'package:kinos/models/items/media_streams_model.dart';
import 'package:kinos/models/playback/direct_playback_model.dart';
import 'package:kinos/models/playback/offline_playback_model.dart';
import 'package:kinos/models/playback/playback_model.dart';
import 'package:kinos/models/playback/transcode_playback_model.dart';

/// [onto] avec ce qui change de [from] à [to] : la piste audio, les
/// sous-titres, la qualité. Le reste de [onto] ne bouge pas.
///
/// [undo] : défait un choix refusé, seulement là où [onto] l'a encore. Sans
/// [tracks], la qualité seule.
PlaybackModel carryChoice(
  PlaybackModel onto, {
  required PlaybackModel from,
  required PlaybackModel to,
  bool undo = false,
  bool tracks = true,
}) {
  int audioOf(PlaybackModel model) => model.mediaStreams?.defaultAudioStreamIndex ?? -1;
  int subtitleOf(PlaybackModel model) => model.mediaStreams?.defaultSubStreamIndex ?? -1;
  int? moved(int Function(PlaybackModel model) of) =>
      tracks && of(from) != of(to) && (!undo || of(onto) == of(from)) ? of(to) : null;

  final audio = moved(audioOf);
  final subtitle = moved(subtitleOf);
  final quality = !mapEquals(from.bitRateOptions, to.bitRateOptions) &&
          (!undo || mapEquals(onto.bitRateOptions, from.bitRateOptions))
      ? to.bitRateOptions
      : null;
  if (audio == null && subtitle == null && quality == null) return onto;

  MediaStreamsModel? streams() =>
      onto.mediaStreams?.copyWith(defaultAudioStreamIndex: audio, defaultSubStreamIndex: subtitle);
  return switch (onto) {
    DirectPlaybackModel model => model.copyWith(mediaStreams: streams, bitRateOptions: quality),
    TranscodePlaybackModel model => model.copyWith(mediaStreams: streams, bitRateOptions: quality),
    OfflinePlaybackModel model => model.copyWith(mediaStreams: streams),
    _ => onto,
  };
}
