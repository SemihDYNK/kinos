import 'package:flutter_test/flutter_test.dart';

import 'package:kinos/models/item_base_model.dart';
import 'package:kinos/models/items/item_shared_models.dart';
import 'package:kinos/models/items/media_streams_model.dart';
import 'package:kinos/models/items/overview_model.dart';
import 'package:kinos/models/playback/playback_model.dart';
import 'package:kinos/models/playback/transcode_playback_model.dart';
import 'package:kinos/playback/track_choice.dart';
import 'package:kinos/util/bitrate_helper.dart';

const _film = ItemBaseModel(
  name: 'film',
  id: 'film',
  overview: OverviewModel(genres: [], summary: ''),
  parentId: null,
  playlistId: null,
  images: null,
  childCount: null,
  primaryRatio: null,
  userData: UserData(),
  canDownload: null,
  canDelete: null,
  jellyType: null,
);

TranscodePlaybackModel _title({int? audio, int? subtitle, bool low = false}) => TranscodePlaybackModel(
      item: _film,
      media: null,
      playbackInfo: null,
      mediaStreams: MediaStreamsModel(
        versionStreams: [],
        defaultAudioStreamIndex: audio,
        defaultSubStreamIndex: subtitle,
      ),
      bitRateOptions: {Bitrate.original: !low, Bitrate.b20Mbps: low},
    );

(int?, int?, bool?) _read(PlaybackModel model) => (
      model.mediaStreams?.defaultAudioStreamIndex,
      model.mediaStreams?.defaultSubStreamIndex,
      model.bitRateOptions[Bitrate.b20Mbps],
    );

void main() {
  test('un choix se reporte sans toucher aux autres', () {
    final reloaded = _title(audio: 1, subtitle: 3, low: true);
    final after = carryChoice(reloaded, from: _title(audio: 1, subtitle: 3), to: _title(audio: 2, subtitle: 3));
    expect(_read(after), (2, 3, true));
  });

  test('sans changement, le même titre revient', () {
    final title = _title(audio: 1);
    // Aucun sous-titre se dit null ou -1.
    expect(carryChoice(title, from: _title(audio: 1), to: _title(audio: 1, subtitle: -1)), same(title));
  });

  test('défait, un choix ne rend que ce qu\'il avait changé', () {
    final before = _title(audio: 1, subtitle: 3);
    final after = _title(audio: 2, subtitle: 3);
    final shown = _title(audio: 2, subtitle: 4, low: true);
    expect(_read(carryChoice(shown, from: after, to: before, undo: true)), (1, 4, true));
  });

  test('défait trop tard, il laisse le choix fait depuis', () {
    final shown = _title(audio: 5);
    expect(carryChoice(shown, from: _title(audio: 2), to: _title(audio: 1), undo: true), same(shown));
  });

  test('sans les pistes, seule la qualité est défaite', () {
    final before = _title(audio: 1);
    final after = _title(audio: 2, low: true);
    expect(_read(carryChoice(after, from: after, to: before, undo: true, tracks: false)), (2, null, false));
  });
}
