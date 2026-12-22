import 'package:flutter_test/flutter_test.dart';

import 'package:kinos/jellyfin/jellyfin_open_api.swagger.dart';
import 'package:kinos/models/items/episode_model.dart';
import 'package:kinos/stats/follow_elsewhere.dart';
import 'package:kinos/stats/viewing_log.dart';

import 'seen_elsewhere_test.dart' show title;

ViewingEvent seen(int episode, DateTime at,
        {String server = 'b', DatePrecision precision = DatePrecision.day}) =>
    ViewingEvent(
        identity: 'e$episode$server',
        kind: 'episode',
        title: 'É$episode',
        season: 1,
        episode: episode,
        at: at,
        precision: precision,
        sources: const {ViewingSource.kinos},
        servers: {server},
        seriesTmdbId: 70);

EpisodeModel episode(int number,
        {int season = 1, bool played = false, int ticks = 0}) =>
    EpisodeModel.fromBaseDto(
        BaseItemDto(
            id: 's${season}e$number',
            name: 'É$number',
            seriesId: 'office',
            parentIndexNumber: season,
            indexNumber: number,
            userData: UserItemDataDto(
                played: played, playbackPositionTicks: ticks)),
        null);

void main() {
  final office = title(BaseItemKind.series, 'office', 70);
  final day = DateTime(2026, 12, 20, 21);
  final since = DateTime(2026, 12, 1);
  List<FollowedSeries> follow(List<ViewingEvent> events) =>
      followedSeries(events, [office], '', since: since);

  test('episode 7 seen on the other server brings episode 8', () {
    final target = follow([seen(6, day.subtract(const Duration(days: 1))),
      seen(7, day)]).single;
    expect((target.season, target.episode), (1, 7));
    final next =
        nextEpisode(target, [episode(9), episode(7), episode(8)], const {});
    expect(next!.episode, 8);
    final row = FollowedElsewhere(series: [(at: target, next: next)]);
    expect(row.applyTo(const []).single.id, 's1e8');
    // Ce serveur en était resté à l'épisode 3.
    expect(row.applyTo([episode(3)]).single.id, 's1e8');
    // Ou il est plus avancé : rien ne change.
    expect(row.applyTo([episode(9, ticks: 5)]).single.id, 's1e9');
    // L'onglet Films n'en montre pas.
    expect(row.applyTo(const [], addSeries: false), isEmpty);
  });

  test('the next season follows, a finished series brings nothing', () {
    final target = follow([seen(7, day)]).single;
    expect(nextEpisode(target, [episode(1, season: 2)], const {})!.season, 2);
    expect(nextEpisode(target, [episode(7)], const {}), isNull);
    expect(
        nextEpisode(target, [episode(8), episode(9)], const {'office|1|8'})!
            .episode,
        9);
  });

  test('seen here since, too old, or without a day: the server decides', () {
    expect(
        follow([
          seen(7, day),
          seen(8, day.add(const Duration(hours: 1)), server: '')
        ]),
        isEmpty);
    expect(follow([seen(7, DateTime(2026, 10))]), isEmpty);
    expect(follow([seen(7, day, precision: DatePrecision.month)]), isEmpty);
  });
}
