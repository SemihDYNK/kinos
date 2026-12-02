import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import 'package:kinos/letterboxd/friends/letterboxd_friends_providers.dart'
    show letterboxdFriendsAccountProvider;
import 'package:kinos/models/items/images_models.dart';
import 'package:kinos/ratings/kinos_ratings.dart';
import 'package:kinos/screens/shared/kinos_icon.dart' show KinosIcon;
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/upcoming/upcoming_models.dart' show tmdbImage;
import 'package:kinos/util/kinos_image.dart';
import 'package:kinos/widgets/shared/glass_button.dart' show GlassTint;

import '../stats_screen.dart' show formatHours, statsPortraitProvider;
import '../viewing_log.dart';
import 'wrapped_canvas.dart';
import 'wrapped_data.dart';
import 'wrapped_export.dart' show WrappedPage;
import 'wrapped_habits.dart';
import 'wrapped_media.dart';
import 'wrapped_more.dart';
import '../viewing_stats.dart' show Ranked;
import 'wrapped_motion.dart';

part 'wrapped_scene_kit.dart';
part 'wrapped_scenes_time.dart';
part 'wrapped_scenes_taste.dart';
part 'wrapped_scenes_series.dart';
part 'wrapped_scenes_you.dart';
part 'wrapped_stories.dart';
part 'wrapped_tickets.dart';

/// Une diapo : son identifiant (stable d'un calcul à l'autre), sa durée en
/// secondes, son contenu (posé sur la toile 16:9, dans une
/// [WrappedClock]), la teinte de son acte (l'aura) et ses traits, que le
/// calque partagé fait glisser d'une diapo à l'autre.
class WrappedSlide {
  const WrappedSlide(
      {required this.id,
      required this.seconds,
      required this.builder,
      this.tint = AppColors.heroFallback,
      this.marks = const []});
  final String id;
  final double seconds;
  final WidgetBuilder builder;
  final Color tint;
  final List<WrappedMark> marks;

  /// Un carton d'acte : il se laisse traverser à la sortie.
  bool get isAct => id.startsWith('act');
}

/// Ce que les diapos lisent : les données, les images et les teintes.
class WrappedInputs {
  const WrappedInputs(
      {required this.data,
      required this.art,
      required this.tints,
      required this.ratings,
      this.finished = const [],
      this.nextYear = const [],
      this.abandoned = const [],
      this.anime = const {},
      this.returning = const [],
      this.userName});
  final WrappedData data;
  final Map<String, WrappedArt> art;
  final Map<String, Color> tints;
  final Map<String, KinosRating> ratings;

  /// Les séries terminées (demandées à Jellyfin), et les films conseillés
  /// pour l'an prochain : vides tant qu'ils ne sont pas arrivés.
  final List<WrappedFinished> finished;
  final List<WrappedPick> nextYear;

  /// Les séries laissées de côté, les anime parmi les séries, et les
  /// séries qui reviennent : vides tant qu'ils ne sont pas arrivés.
  final List<WrappedAbandoned> abandoned;
  final Set<String> anime;
  final List<WrappedReturning> returning;

  /// Le nom affiché sur les stories (à l'export, si demandé).
  final String? userName;

  WrappedInputs withName(String? name) => WrappedInputs(
      data: data,
      art: art,
      tints: tints,
      ratings: ratings,
      finished: finished,
      nextYear: nextYear,
      abandoned: abandoned,
      anime: anime,
      returning: returning,
      userName: name);

  ImageData? backdrop(ViewingEvent e) => art[e.identity]?.backdrop;
  ImageData? poster(ViewingEvent e) => art[e.identity]?.poster;
  ImageData? seriesPoster(String name) => art['series:$name']?.poster;
  Color tint(ViewingEvent? e) =>
      (e == null ? null : tints[e.identity]) ?? AppColors.heroFallback;
  Color seriesTint(String? name) =>
      (name == null ? null : tints['series:$name']) ?? AppColors.heroFallback;

  int? rating(ViewingEvent e) => (ratings[e.identity] ??
          (e.jellyfinId == null ? null : ratings['jellyfin:${e.jellyfinId}']))
      ?.value;
}

const _locale = 'fr';

/// « 4,5 » : une note sur 10, en étoiles.
String _stars(int value) => NumberFormat('0.#', _locale).format(value / 2);

/// « 4,1 » : une note du public sur 10, ramenée sur 5.
String _publicNumber(double value) =>
    NumberFormat('0.0', _locale).format(value / 2);

/// « ★★★★½ » : une note sur 10 en étoiles dessinées.
String _starGlyphs(int value) =>
    '${'★' * (value ~/ 2)}${value.isOdd ? '½' : ''}';

String _plural(int n, String one, String many) =>
    '${NumberFormat.decimalPattern(_locale).format(n)} ${n > 1 ? many : one}';

String _films(int n) => _plural(n, 'film', 'films');

/// Les heures d'une durée, arrondies.
int _hours(int seconds) => (seconds / 3600).round();

String _number(num n) => NumberFormat.decimalPattern(_locale).format(n);

const _weekdays = [
  'lundi',
  'mardi',
  'mercredi',
  'jeudi',
  'vendredi',
  'samedi',
  'dimanche'
];

/// Les diapos de l'année, dans l'ordre des quatre actes. Une diapo sans
/// matière n'existe pas.
List<WrappedSlide> buildWrappedSlides(WrappedInputs w) {
  final data = w.data;
  final stats = data.stats;
  final films = {for (final e in data.timeline) e.identity: e}.values.toList();
  final genreTop = [...data.genreFilms]
    ..sort((a, b) => (w.rating(b) ?? 0).compareTo(w.rating(a) ?? 0));
  final filmOfYear = data.filmOfYear?.event;

  // Une teinte par acte : l'aura de toutes ses diapos.
  final timeTint = w.tint([
    ...data.timeline
        .where((e) => e.knowsMonth && e.at.month - 1 == stats.busiestBucket),
    ...films,
  ].firstOrNull);
  final tasteTint = w.tint(genreTop.firstOrNull ?? films.firstOrNull);
  final seriesTint = w.seriesTint(data.series.firstOrNull?.name);
  final youTint = w.tint(filmOfYear ?? films.firstOrNull);

  // Les traits partagés : tiges des mois → histogramme des notes → heures
  // de la journée ; épisodes des séries → horloge du marathon.
  final monthMarks = _monthMarks(stats.buckets, stats.busiestBucket);
  final ratingMarks = _ratingMarks(stats.ratings);
  final hourMarks =
      data.hours == null ? const <WrappedMark>[] : _hourMarks(data.hours!);
  final rows = _seriesRows(data.series);
  final seriesMarks = _seriesMarks(rows);
  final marathon = data.marathon;
  final marathonMarks = marathon == null
      ? const <WrappedMark>[]
      : _marathonMarks(rows, _marathonTimes(data, marathon));

  // L'anime : la part de ses épisodes, et l'anime le plus regardé.
  final animeSeries = [
    for (final s in data.allSeries)
      if (w.anime.contains(s.name)) s
  ];
  final animeEpisodes =
      animeSeries.fold(0, (sum, s) => sum + s.episodes.length);
  final allEpisodes =
      data.allSeries.fold(0, (sum, s) => sum + s.episodes.length);
  final threads =
      w.finished.isNotEmpty || w.abandoned.isNotEmpty || w.returning.isNotEmpty;

  return [
    WrappedSlide(
        id: 'opening',
        seconds: AppWrapped.opening,
        tint: timeTint,
        builder: (_) => _OpeningScene(inputs: w)),
    WrappedSlide(
        id: 'act1',
        seconds: AppWrapped.act,
        tint: timeTint,
        builder: (_) => const _ActScene(numeral: 'I', title: 'Le temps')),
    if (data.timeline.isNotEmpty || stats.seconds > 0)
      WrappedSlide(
          id: 'time',
          seconds: AppWrapped.time,
          tint: timeTint,
          marks: monthMarks,
          builder: (_) => _TimeScene(inputs: w)),
    if (stats.average != null)
      WrappedSlide(
          id: 'ratings',
          seconds: AppWrapped.ratings,
          tint: timeTint,
          marks: ratingMarks,
          builder: (_) => _RatingsScene(inputs: w)),
    if (data.hours case final hours?)
      WrappedSlide(
          id: 'when',
          seconds: AppWrapped.when,
          tint: timeTint,
          marks: hourMarks,
          builder: (_) => _WhenScene(hours: hours)),
    if (stats.streak != null || stats.busiestDay != null)
      WrappedSlide(
          id: 'rhythm',
          seconds: AppWrapped.rhythm,
          tint: timeTint,
          builder: (_) => _RhythmScene(inputs: w)),
    if (data.versus case final versus?)
      WrappedSlide(
          id: 'versus',
          seconds: AppWrapped.versus,
          tint: timeTint,
          builder: (_) => _VersusScene(year: data.year, versus: versus)),
    WrappedSlide(
        id: 'act2',
        seconds: AppWrapped.act,
        tint: tasteTint,
        builder: (_) => const _ActScene(numeral: 'II', title: 'Les goûts')),
    if (stats.genres.isNotEmpty)
      WrappedSlide(
          id: 'genre',
          seconds: AppWrapped.genre,
          tint: tasteTint,
          builder: (_) => _GenreScene(inputs: w)),
    if (stats.directors.isNotEmpty)
      WrappedSlide(
          id: 'directors',
          seconds: AppWrapped.person,
          tint: tasteTint,
          builder: (_) => _CardsScene(inputs: w, directing: true)),
    if (stats.actors.isNotEmpty)
      WrappedSlide(
          id: 'actors',
          seconds: AppWrapped.person,
          tint: tasteTint,
          builder: (_) => _CardsScene(inputs: w, directing: false)),
    if (data.friendsDisagree ?? data.friendsAgree case final take?)
      WrappedSlide(
          id: 'friends',
          seconds: AppWrapped.friends,
          tint: tasteTint,
          builder: (_) => _FriendsScene(
              inputs: w, take: take, disagree: data.friendsDisagree != null)),
    if (data.publicLoves case final take?)
      WrappedSlide(
          id: 'public-loves',
          seconds: AppWrapped.hotTake,
          tint: tasteTint,
          builder: (_) => _HotTakeScene(inputs: w, take: take, youLove: false)),
    if (data.youLove case final take?)
      WrappedSlide(
          id: 'you-love',
          seconds: AppWrapped.hotTake,
          tint: tasteTint,
          builder: (_) => _HotTakeScene(inputs: w, take: take, youLove: true)),
    if (data.publicAgreement case final gap?)
      WrappedSlide(
          id: 'agreement',
          seconds: AppWrapped.hotTake,
          tint: tasteTint,
          builder: (_) => _AgreementScene(inputs: w, gap: gap)),
    if (data.voyage.length >= 2)
      WrappedSlide(
          id: 'voyage',
          seconds: AppWrapped.voyage,
          tint: tasteTint,
          builder: (_) => _VoyageScene(inputs: w)),
    if (data.world case final world?)
      WrappedSlide(
          id: 'world',
          seconds: AppWrapped.world,
          tint: tasteTint,
          builder: (_) => _WorldScene(world: world)),
    if (stats.elsewhere > 0)
      WrappedSlide(
          id: 'elsewhere',
          seconds: AppWrapped.elsewhere,
          tint: tasteTint,
          builder: (_) => _ElsewhereScene(inputs: w, count: stats.elsewhere)),
    if (data.records case final records?)
      WrappedSlide(
          id: 'records',
          seconds: AppWrapped.records,
          tint: tasteTint,
          builder: (_) => _RecordsScene(inputs: w, records: records)),
    // Acte III : les séries, s'il y en a.
    if (data.series.isNotEmpty) ...[
      WrappedSlide(
          id: 'act3',
          seconds: AppWrapped.act,
          tint: seriesTint,
          builder: (_) => const _ActScene(numeral: 'III', title: 'Les séries')),
      WrappedSlide(
          id: 'series',
          seconds: AppWrapped.genre,
          tint: seriesTint,
          marks: seriesMarks,
          builder: (_) => _SeriesScene(inputs: w, rows: rows)),
      if (marathon != null)
        WrappedSlide(
            id: 'marathon',
            seconds: AppWrapped.genre,
            tint: seriesTint,
            marks: marathonMarks,
            builder: (_) => _MarathonScene(
                marathon: marathon, times: _marathonTimes(data, marathon))),
      if (data.pace case final pace?
          when pace.series != marathon?.series || marathon == null)
        WrappedSlide(
            id: 'pace',
            seconds: AppWrapped.pace,
            tint: seriesTint,
            builder: (_) => _PaceScene(inputs: w, pace: pace)),
      if (threads)
        WrappedSlide(
            id: 'threads',
            seconds: AppWrapped.finished,
            tint: seriesTint,
            builder: (_) => _ThreadsScene(inputs: w)),
      if (animeEpisodes >= AppWrapped.animeMinEpisodes && allEpisodes > 0)
        WrappedSlide(
            id: 'anime',
            seconds: AppWrapped.anime,
            tint: seriesTint,
            builder: (_) => _AnimeScene(
                inputs: w,
                names: [for (final s in animeSeries) s.name],
                share: animeEpisodes / allEpisodes,
                top: animeSeries.first.name,
                episodes: animeSeries.first.episodes.length)),
      if (data.channel case final channel?)
        WrappedSlide(
            id: 'channel',
            seconds: AppWrapped.channel,
            tint: seriesTint,
            builder: (_) => _ChannelScene(inputs: w, channel: channel)),
      WrappedSlide(
          id: 'series-of-year',
          seconds: AppWrapped.genre,
          tint: seriesTint,
          builder: (_) =>
              _SeriesOfYearScene(inputs: w, series: data.series.first)),
    ],
    // Acte IV : vous.
    WrappedSlide(
        id: 'act4',
        seconds: AppWrapped.act,
        tint: youTint,
        builder: (_) => const _ActScene(numeral: 'IV', title: 'Vous')),
    WrappedSlide(
        id: 'profile',
        seconds: AppWrapped.profile,
        tint: youTint,
        builder: (_) => _ProfileScene(
            inputs: w,
            profile: data.profile,
            genres: stats.genres,
            year: data.year)),
    if (data.soulmate case final soulmate?)
      WrappedSlide(
          id: 'soulmate',
          seconds: AppWrapped.soulmate,
          tint: youTint,
          builder: (_) => _SoulmateScene(inputs: w, soulmate: soulmate)),
    if (w.nextYear.isNotEmpty)
      WrappedSlide(
          id: 'next-year',
          seconds: AppWrapped.nextYear,
          tint: youTint,
          builder: (_) => _NextYearScene(inputs: w)),
    if (data.filmOfYear case final best?)
      WrappedSlide(
          id: 'film-of-year',
          seconds: AppWrapped.filmOfYear,
          tint: w.tint(best.event),
          builder: (_) => _FilmOfYearScene(inputs: w, best: best)),
    if (data.ever case final ever?)
      WrappedSlide(
          id: 'ever',
          seconds: AppWrapped.ever,
          tint: youTint,
          builder: (_) => _EverScene(year: data.year, ever: ever)),
    WrappedSlide(
        id: 'recap',
        seconds: AppWrapped.recap,
        tint: youTint,
        builder: (_) => _RecapScene(inputs: w)),
  ];
}

/// Une diapo posée dans son état final, avec son aura et ses traits :
/// l'image exportée.
class WrappedSlideStill extends StatelessWidget {
  const WrappedSlideStill(this.slide, {super.key});
  final WrappedSlide slide;

  @override
  Widget build(BuildContext context) => Stack(fit: StackFit.expand, children: [
        WrappedAura(tint: slide.tint, animate: false),
        WrappedCanvas(
          child: Stack(fit: StackFit.expand, children: [
            WrappedMarksStill(slide.marks),
            Builder(builder: slide.builder),
          ]),
        ),
      ]);
}

/// La couleur franche d'un fond de carte (l'accueil) : saturation bornée,
/// clarté fixe ; le papier crème pour un film sans couleur.
Color storyColor(Color tint) {
  final hsl = HSLColor.fromColor(tint);
  if (hsl.saturation < AppWrapped.storyGraySaturation) {
    return AppWrapped.storyPaper;
  }
  return hsl
      .withSaturation(hsl.saturation
          .clamp(AppWrapped.storySaturationMin, AppWrapped.storySaturationMax))
      .withLightness(AppWrapped.storyLightness)
      .toColor();
}

/// L'encre d'une carte : claire sur un fond sombre, sombre sur un fond
/// clair (l'ocre, le crème).
Color storyInk(Color ground) => ground.computeLuminance() > .3
    ? AppColors.background
    : AppColors.textPrimary;
