part of 'wrapped_slides.dart';

// ---------------------------------------------------------------------------
// Ouverture et acte I : le temps
// ---------------------------------------------------------------------------

/// La place des graphiques en bas de la toile : de [_chartLeft] sur
/// [_chartSpan] pixels.
const _chartLeft = 160.0;
const _chartSpan = 1280.0;

/// Les tiges des mois : une par mois, plus haute quand on a davantage
/// regardé, le mois le plus chargé plus épais et plus lumineux.
List<WrappedMark> _monthMarks(List<int> buckets, int? peak) {
  if (buckets.isEmpty) return const [];
  final top = buckets.fold(0, math.max);
  final column = _chartSpan / buckets.length;
  return [
    for (final (i, v) in buckets.indexed)
      WrappedMark(
          base: Offset(_chartLeft + column * (i + .5), 760),
          length: top == 0 ? 6 : math.max(6, v / top * 150),
          width: i == peak ? 12 : 8,
          opacity: i == peak ? 1 : .8,
          glow: i == peak ? 1 : .35,
          sway: true),
  ];
}

/// L'histogramme des notes, de ½ à 5 étoiles : la note la plus donnée
/// en blanc plein.
const _ratingGap = 18.0;
double get _ratingWidth => (_chartSpan - 9 * _ratingGap) / 10;
const _ratingBase = 730.0;
const _ratingHeight = 330.0;

List<WrappedMark> _ratingMarks(List<int> ratings) {
  if (ratings.length != 10) return const [];
  final top = ratings.fold(0, math.max);
  return [
    for (final (i, v) in ratings.indexed)
      WrappedMark(
          base: Offset(
              _chartLeft + i * (_ratingWidth + _ratingGap) + _ratingWidth / 2,
              _ratingBase),
          length: top == 0 ? 0 : v / top * _ratingHeight,
          width: _ratingWidth,
          radius: 10,
          footRadius: 4,
          opacity: v == top && top > 0 ? .95 : .16),
  ];
}

/// Les vingt-quatre heures de la journée : l'heure la plus regardée en
/// blanc plein.
List<WrappedMark> _hourMarks(WrappedHours hours) {
  final top = hours.hours.fold(0, math.max);
  final column = _chartSpan / 24;
  return [
    for (final (h, v) in hours.hours.indexed)
      WrappedMark(
          base: Offset(_chartLeft + column * (h + .5), 730),
          length: top == 0 ? 0 : math.max(4, v / top * 260),
          width: 18,
          radius: 9,
          footRadius: 3,
          opacity: v == top && top > 0 ? .95 : .3),
  ];
}

class _OpeningScene extends StatelessWidget {
  const _OpeningScene({required this.inputs});
  final WrappedInputs inputs;

  @override
  Widget build(BuildContext context) {
    final spread = WrappedClock.at(context, 0,
        length: AppWrapped.opening, curve: Curves.linear);
    const size = AppWrappedCanvas.hero * 1.1;
    final outline = TextStyle(
      fontFamily: AppTypography.heroEditorial.fontFamily,
      fontWeight: FontWeight.w700,
      fontSize: size,
      height: AppWrappedCanvas.displayHeight,
      letterSpacing: size * (-.04 + .09 * spread),
      foreground: Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = _inkAt(.85),
    );
    final hook = inputs.data.hook;
    return _Scene(children: [
      _Centered(children: [
        WrappedRise(at: 0, child: Text('${inputs.data.year}', style: outline)),
        WrappedRise(
            at: .3,
            child: Text('Votre année', style: _display(AppWrappedCanvas.mid))),
        const SizedBox(height: AppWrappedCanvas.gutter * 1.2),
        const _Eyebrow('Kinos présente', at: .6),
        if (hook != null) ...[
          const SizedBox(height: AppWrappedCanvas.gutter * 2),
          WrappedRise(
            at: 2.4,
            child: SizedBox(
              width: 900,
              child: Text('« ${hook.text} »',
                  textAlign: TextAlign.center,
                  style: _text(AppWrappedCanvas.lead)
                      .copyWith(fontStyle: FontStyle.italic)),
            ),
          ),
        ],
      ]),
    ]);
  }
}

/// Les heures devant l'écran, en très grand, sur les tiges des mois.
class _TimeScene extends StatelessWidget {
  const _TimeScene({required this.inputs});
  final WrappedInputs inputs;

  @override
  Widget build(BuildContext context) {
    final data = inputs.data;
    final stats = data.stats;
    final peak = stats.busiestBucket;
    final hours = _hours(stats.seconds);
    final streak = stats.streak;
    final busy = stats.busiestDay;
    final column = _chartSpan / 12;
    Widget fact(String big, String small, double at) => WrappedRise(
          at: at,
          child: Column(children: [
            Text(big, style: _display(AppWrappedCanvas.stat * .9)),
            const SizedBox(height: 6),
            Text(small, style: _text(AppWrappedCanvas.caption + 1)),
          ]),
        );
    return _Scene(children: [
      Positioned(
        left: 0,
        right: 0,
        top: 110,
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          if (peak != null && stats.buckets[peak] > 0)
            fact(
                toBeginningOfSentenceCase(DateFormat('MMMM', _locale)
                    .format(DateTime(data.year, peak + 1))),
                'votre mois · ${formatHours(stats.buckets[peak])}',
                1.2),
          if (streak != null) ...[
            const SizedBox(width: 90),
            fact('${streak.days} jours', 'd\'affilée', 1.35),
          ],
          if (busy != null) ...[
            const SizedBox(width: 90),
            fact(DateFormat('d MMM', _locale).format(busy.day),
                'journée record · ${formatHours(busy.seconds)}', 1.5),
          ],
        ]),
      ),
      _Centered(top: -120, children: [
        WrappedRise(
          at: 0,
          child: WrappedCount(
              value: hours >= 1 ? hours : stats.seconds ~/ 60,
              at: .25,
              format: (v) => _number(v),
              style: _display(AppWrappedCanvas.hero * .9)),
        ),
        WrappedRise(
          at: .3,
          child: Text(
              hours >= 1 ? 'HEURES DEVANT L\'ÉCRAN' : 'MINUTES DEVANT L\'ÉCRAN',
              style: _text(28).copyWith(letterSpacing: 28 * .5)),
        ),
      ]),
      for (var m = 0; m < 12; m++)
        Positioned(
          left: _chartLeft + column * m,
          width: column,
          top: 775,
          child: WrappedRise(
            at: .4 + m * .03,
            child: Text(
                DateFormat('MMMMM', _locale)
                    .format(DateTime(data.year, m + 1))
                    .toUpperCase(),
                textAlign: TextAlign.center,
                style:
                    _text(16, alpha: m == peak ? 1 : AppWrappedCanvas.faint)),
          ),
        ),
    ]);
  }
}

/// Les notes : la moyenne en très grand, l'histogramme que forment les
/// tiges des mois.
class _RatingsScene extends StatelessWidget {
  const _RatingsScene({required this.inputs});
  final WrappedInputs inputs;

  @override
  Widget build(BuildContext context) {
    final stats = inputs.data.stats;
    final ratings = stats.ratings;
    final top = ratings.fold(0, math.max);
    final mode = ratings.indexOf(top);
    final rated = ratings.fold(0, (a, b) => a + b);
    const labels = ['½', '1', '', '2', '', '3', '', '4', '', '5'];
    return _Scene(children: [
      Positioned(
        left: _chartLeft,
        top: 110,
        child: WrappedRise(
          at: 0,
          child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            WrappedCount(
                value: stats.average!,
                at: .25,
                format: (v) => NumberFormat('0.0', _locale).format(v),
                style: _display(AppWrappedCanvas.large * 1.05)),
            const SizedBox(width: AppWrappedCanvas.gutter),
            Padding(
              padding: const EdgeInsets.only(bottom: 22),
              child: Text.rich(
                  TextSpan(children: [
                    TextSpan(
                        text:
                            'note moyenne · ${_plural(rated, 'film noté', 'films notés')}\n'),
                    if (mode >= 0 && top > 0)
                      TextSpan(
                          text: _starGlyphs(mode + 1),
                          style: _text(AppWrappedCanvas.lead, alpha: 1)),
                    if (mode >= 0 && top > 0)
                      const TextSpan(text: '  la plus donnée'),
                  ]),
                  style: _text(AppWrappedCanvas.lead)),
            ),
          ]),
        ),
      ),
      for (var i = 0; i < 10; i++) ...[
        if (ratings.length == 10 && ratings[i] > 0)
          Positioned(
            left: _chartLeft + i * (_ratingWidth + _ratingGap),
            width: _ratingWidth,
            top: _ratingBase - ratings[i] / top * _ratingHeight - 40,
            child: WrappedRise(
              at: .9 + i * .03,
              child: Text('${ratings[i]}',
                  textAlign: TextAlign.center,
                  style: _text(20, alpha: 1, weight: FontWeight.w600)),
            ),
          ),
        Positioned(
          left: _chartLeft + i * (_ratingWidth + _ratingGap),
          width: _ratingWidth,
          top: _ratingBase + 16,
          child: Text(labels[i],
              textAlign: TextAlign.center,
              style: _text(20, alpha: i == mode ? 1 : AppWrappedCanvas.dim)),
        ),
      ],
    ]);
  }
}

/// Quand vous regardez : l'heure la plus regardée, sur les vingt-quatre
/// heures de la journée.
class _WhenScene extends StatelessWidget {
  const _WhenScene({required this.hours});
  final WrappedHours hours;

  @override
  Widget build(BuildContext context) {
    final peak = peakHour(hours);
    final day = _weekdays[peakWeekday(hours)];
    final weekend = (weekendShare(hours) * 100).round();
    final column = _chartSpan / 24;
    return _Scene(children: [
      Positioned(
        left: _chartLeft,
        top: 100,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const _Eyebrow('Quand vous regardez'),
          const SizedBox(height: AppWrappedCanvas.gutter / 2),
          WrappedRise(
              at: .15,
              child: Text('$peak h', style: _display(AppWrappedCanvas.large))),
          const SizedBox(height: AppWrappedCanvas.gutter),
          WrappedRise(
            at: .4,
            child: Text(
                'Votre heure, le plus souvent le $day · '
                '$weekend % de vos séances le week-end',
                style: _text(AppWrappedCanvas.lead)),
          ),
        ]),
      ),
      for (final h in [0, 6, 12, 18, 23])
        Positioned(
          left: _chartLeft + column * h,
          width: column,
          top: 746,
          child: Text('$h h',
              textAlign: TextAlign.center,
              style: _text(16, alpha: h == peak ? 1 : AppWrappedCanvas.faint)),
        ),
    ]);
  }
}

/// Le rythme : la plus longue série de jours d'affilée, posée sur le
/// calendrier de son mois ; à défaut, la journée la plus chargée.
class _RhythmScene extends StatelessWidget {
  const _RhythmScene({required this.inputs});
  final WrappedInputs inputs;

  @override
  Widget build(BuildContext context) {
    final stats = inputs.data.stats;
    final streak = stats.streak;
    final busy = stats.busiestDay;
    final day = DateFormat('d MMMM', _locale);
    final watched = {
      for (final d in stats.days.keys) DateUtils.dateOnly(d),
    };
    final from = streak?.start;
    final to = streak == null
        ? null
        : DateTime(from!.year, from.month, from.day + streak.days - 1);
    final month = DateUtils.dateOnly(from ?? busy!.day);
    final first = DateTime(month.year, month.month);
    final lead = first.weekday - 1;
    final length = DateUtils.getDaysInMonth(month.year, month.month);
    bool inStreak(DateTime d) =>
        from != null &&
        !d.isBefore(DateUtils.dateOnly(from)) &&
        !d.isAfter(to!);
    // Les films de la série de jours (ou de la journée record).
    final films = {
      for (final e in inputs.data.timeline)
        if (e.knowsDay &&
            (from != null
                ? inStreak(DateUtils.dateOnly(e.at))
                : DateUtils.isSameDay(e.at, busy!.day)))
          e.identity: e
    }.values.take(5).toList();
    const cell = 58.0, gap = 10.0;
    return _Scene(children: [
      Positioned(
        left: AppWrappedCanvas.inset,
        top: 0,
        bottom: 0,
        width: 640,
        child: _Block(
            width: 640,
            alignment: Alignment.centerLeft,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _Eyebrow(streak != null
                    ? 'Votre plus longue série'
                    : 'Votre journée la plus chargée'),
                const SizedBox(height: AppWrappedCanvas.gutter / 2),
                WrappedRise(
                  at: .15,
                  child: Text(
                      streak != null
                          ? '${streak.days} jours'
                          : day.format(busy!.day),
                      style: _display(AppWrappedCanvas.large)),
                ),
                // Le jambage du « j » de « jours » descend sous la ligne.
                const SizedBox(height: AppWrappedCanvas.gutter * 2.4),
                WrappedRise(
                  at: .4,
                  child: Text(
                      [
                        if (streak != null)
                          'd\'affilée, du ${day.format(from!)} au ${day.format(to!)}',
                        if (busy != null)
                          'Journée record : ${day.format(busy.day)}, '
                              '${_plural(busy.titles, 'titre', 'titres')}, '
                              '${formatHours(busy.seconds)}',
                      ].join('\n'),
                      style: _text(AppWrappedCanvas.lead)),
                ),
                if (films.isNotEmpty) ...[
                  const SizedBox(height: 44),
                  _PosterStrip(films: films, inputs: inputs, at: .9, width: 96),
                ],
              ],
            )),
      ),
      Positioned(
        right: AppWrappedCanvas.inset,
        top: 0,
        bottom: 0,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            WrappedRise(
              at: .3,
              child: Text(
                  toBeginningOfSentenceCase(
                      DateFormat('MMMM y', _locale).format(first)),
                  style: _text(AppWrappedCanvas.body, alpha: 1)),
            ),
            const SizedBox(height: AppWrappedCanvas.gutter),
            SizedBox(
              width: 7 * cell + 6 * gap,
              child: Wrap(spacing: gap, runSpacing: gap, children: [
                for (var i = 0; i < lead; i++)
                  const SizedBox.square(dimension: cell),
                for (var d = 1; d <= length; d++)
                  Builder(builder: (context) {
                    final date = DateTime(month.year, month.month, d);
                    final lit = inStreak(date) ||
                        (streak == null &&
                            busy != null &&
                            DateUtils.isSameDay(date, busy.day));
                    final seen = watched.contains(date);
                    // Toutes les cases montent ensemble, en cascade ; puis
                    // les jours de la série s'allument un à un.
                    final p = wrappedRise(context, .4 + (lead + d) * .012);
                    final order = from == null
                        ? 0
                        : date.difference(DateUtils.dateOnly(from)).inDays;
                    final light = lit
                        ? WrappedClock.at(context, 1 + order * .07,
                            length: .35, curve: Curves.easeOut)
                        : 0.0;
                    final rest =
                        _inkAt(seen ? .22 : AppWrappedCanvas.ghost / 2);
                    return Opacity(
                      opacity: p,
                      child: Transform.translate(
                        offset: Offset(0, 12 * (1 - p)),
                        child: Container(
                          width: cell,
                          height: cell,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(cell * .22),
                            color: Color.lerp(rest, _ink, light),
                          ),
                          child: Text('$d',
                              style: _text(18,
                                      alpha: AppWrappedCanvas.dim,
                                      weight: FontWeight.w600)
                                  .copyWith(
                                      color: Color.lerp(
                                          _inkAt(AppWrappedCanvas.dim),
                                          AppColors.background,
                                          light))),
                        ),
                      ),
                    );
                  }),
              ]),
            ),
          ],
        ),
      ),
    ]);
  }
}

/// Cette année face à l'an dernier : deux barres, la plus longue gagne.
class _VersusScene extends StatelessWidget {
  const _VersusScene({required this.year, required this.versus});
  final int year;
  final WrappedVersus versus;

  @override
  Widget build(BuildContext context) {
    final v = versus;
    final top = math.max(v.seconds, v.lastSeconds);
    final delta = v.lastSeconds == 0
        ? null
        : ((v.seconds - v.lastSeconds) / v.lastSeconds * 100).round();
    Widget bar(int y, int seconds, int films, double at, bool now) {
      final grow = WrappedClock.at(context, at,
          length: 1.1, curve: AppWrappedCanvas.riseCurve);
      return Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
        SizedBox(
          width: 150,
          child: Text('$y',
              style: _display(AppWrappedCanvas.stat,
                  color: _inkAt(now ? 1 : AppWrappedCanvas.dim))),
        ),
        Container(
          width: math.max(8, 900 * (top == 0 ? 0 : seconds / top) * grow),
          height: 56,
          decoration: BoxDecoration(
              color: _inkAt(now ? .95 : .22),
              borderRadius: BorderRadius.circular(12)),
        ),
        const SizedBox(width: AppWrappedCanvas.gutter),
        Opacity(
          opacity: grow,
          child: Text('${_number(_hours(seconds))} h · ${_films(films)}',
              style: _text(AppWrappedCanvas.body,
                  alpha: now ? 1 : AppWrappedCanvas.dim)),
        ),
      ]);
    }

    return _Scene(children: [
      Positioned(
        left: AppWrappedCanvas.inset,
        top: 100,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _Eyebrow('$year face à ${year - 1}'),
          const SizedBox(height: AppWrappedCanvas.gutter / 2),
          if (delta != null)
            WrappedRise(
                at: .15,
                child: Text('${delta >= 0 ? '+' : '−'}${delta.abs()} %',
                    style: _display(AppWrappedCanvas.large))),
          const SizedBox(height: AppWrappedCanvas.gutter),
          WrappedRise(
            at: .4,
            child: Text(
                [
                  delta == null
                      ? 'de temps devant l\'écran'
                      : 'de temps devant l\'écran par rapport à ${year - 1}',
                  if (v.genre != null &&
                      v.lastGenre != null &&
                      v.genre != v.lastGenre)
                    'Le ${v.lastGenre!.toLowerCase()} a laissé place au ${v.genre!.toLowerCase()}',
                  if (v.newDirectors > 0)
                    _plural(v.newDirectors, 'réalisateur découvert',
                        'réalisateurs découverts'),
                ].join(' · '),
                style: _text(AppWrappedCanvas.lead)),
          ),
        ]),
      ),
      Positioned(
        left: AppWrappedCanvas.inset,
        bottom: 170,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          bar(year - 1, v.lastSeconds, v.lastFilms, .6, false),
          const SizedBox(height: AppWrappedCanvas.gutter * 1.5),
          bar(year, v.seconds, v.films, .9, true),
        ]),
      ),
    ]);
  }
}
