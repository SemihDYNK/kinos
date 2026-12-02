part of 'wrapped_slides.dart';

// ---------------------------------------------------------------------------
// Acte III : les séries. Un trait par épisode, partout dans l'acte.
// ---------------------------------------------------------------------------

/// Une rangée de la diapo des séries : son nom, ses épisodes, sa hauteur
/// sur la toile et le pas entre deux traits.
typedef _SeriesRow = ({
  String name,
  List<ViewingEvent> episodes,
  double y,
  double step,
});

const _rowLeft = 470.0;
const _rowWidth = 900.0;
const _rowTop = 420.0;
const _rowGap = 82.0;
const _tickLength = 44.0;

/// Les cinq séries de l'année en rangées ; le pas est le même pour toutes,
/// réglé sur la plus longue.
List<_SeriesRow> _seriesRows(
    List<({String name, List<ViewingEvent> episodes})> series) {
  final shown = series.take(5).toList();
  if (shown.isEmpty) return const [];
  final most = shown.map((s) => s.episodes.length).fold(1, math.max);
  final step = math.min(40.0, _rowWidth / most);
  return [
    for (final (r, s) in shown.indexed)
      (
        name: s.name,
        episodes: [...s.episodes]..sort((a, b) => a.at.compareTo(b.at)),
        y: _rowTop + r * _rowGap,
        step: step,
      ),
  ];
}

/// Les épisodes des séries en traits : la première rangée en blanc plein.
List<WrappedMark> _seriesMarks(List<_SeriesRow> rows) => [
      for (final (r, row) in rows.indexed)
        for (var k = 0; k < row.episodes.length; k++)
          WrappedMark(
              base: Offset(_rowLeft + k * row.step, row.y + _tickLength / 2),
              length: _tickLength,
              width: (row.step / 2).clamp(2.0, 16.0),
              opacity: r == 0 ? 1 : .55),
    ];

/// L'horloge du marathon : son centre, son rayon, et l'arc de 270° qui va
/// du premier épisode au dernier.
const _clockCenter = Offset(1110, 460);
const _clockRadius = 270.0;
const _clockFrom = -225 * math.pi / 180;
const _clockSweep = 270 * math.pi / 180;

/// Les heures de début des épisodes du marathon.
List<DateTime> _marathonTimes(WrappedData data, WrappedMarathon m) {
  final series = data.allSeries.where((s) => s.name == m.series).firstOrNull;
  final times = [
    for (final e in series?.episodes ?? const <ViewingEvent>[])
      if (!e.at.isBefore(m.start) && !e.at.isAfter(m.end)) e.at
  ]..sort();
  return times.isEmpty ? [m.start, m.end] : times;
}

double _clockAngle(DateTime t, DateTime from, DateTime to) {
  final span = to.difference(from).inSeconds;
  final share = span <= 0 ? 0.0 : t.difference(from).inSeconds / span;
  return _clockFrom + share * _clockSweep;
}

/// Les traits du marathon : les épisodes de la série quittent leur rangée
/// (les derniers, autant que d'épisodes enchaînés) et se posent sur
/// l'horloge, chacun à son heure ; les autres s'effacent sur place.
List<WrappedMark> _marathonMarks(List<_SeriesRow> rows, List<DateTime> times) {
  final from = times.first, to = times.last;
  WrappedMark onClock(DateTime t) {
    final a = _clockAngle(t, from, to);
    final direction = Offset(math.cos(a), math.sin(a));
    return WrappedMark(
        base: _clockCenter + direction * (_clockRadius - 32),
        length: 64,
        width: 6,
        angle: a + math.pi / 2);
  }

  final row = rows.indexWhere((r) =>
      r.episodes.isNotEmpty &&
      times.every((t) => r.episodes.any((e) => e.at == t)));
  final marks = [
    for (final m in _seriesMarks(rows))
      WrappedMark(base: m.base, length: m.length, width: m.width, opacity: 0),
  ];
  if (row < 0) return [...marks, for (final t in times) onClock(t)];
  final start = rows.take(row).fold(0, (n, r) => n + r.episodes.length);
  for (final (k, e) in rows[row].episodes.indexed) {
    final i = times.indexOf(e.at);
    if (i >= 0) marks[start + k] = onClock(times[i]);
  }
  return marks;
}

/// Vos séries : le total d'épisodes en très grand, les cinq premières
/// séries en rangées de traits (dessinés par le calque partagé).
class _SeriesScene extends StatelessWidget {
  const _SeriesScene({required this.inputs, required this.rows});
  final WrappedInputs inputs;
  final List<_SeriesRow> rows;

  @override
  Widget build(BuildContext context) {
    final stats = inputs.data.stats;
    String seasons(List<ViewingEvent> episodes) {
      final s = {for (final e in episodes) e.season}.nonNulls.toList()..sort();
      if (s.isEmpty) return '';
      if (s.length == 1) return 'saison ${s.first}';
      return s.length == s.last - s.first + 1
          ? 'saisons ${s.first} à ${s.last}'
          : '${s.length} saisons';
    }

    return _Scene(children: [
      Positioned(
        left: AppWrappedCanvas.inset,
        top: 92,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const _Eyebrow('Vos séries'),
          const SizedBox(height: AppWrappedCanvas.gutter / 2),
          WrappedRise(
            at: .1,
            child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              WrappedCount(
                  value: stats.episodes,
                  at: .2,
                  style: _display(AppWrappedCanvas.large)),
              const SizedBox(width: AppWrappedCanvas.gutter),
              Padding(
                padding: const EdgeInsets.only(bottom: 20),
                child: Text(
                    '${stats.episodes > 1 ? 'épisodes' : 'épisode'} · '
                    '${_plural(stats.series, 'série', 'séries')}',
                    style: _text(AppWrappedCanvas.lead)),
              ),
            ]),
          ),
        ]),
      ),
      for (final (r, row) in rows.indexed) ...[
        Positioned(
          left: _rowLeft - 64,
          top: row.y - 33,
          child: WrappedRise(
            at: .2 + r * .08,
            child: _Poster(
                image: inputs.seriesPoster(row.name),
                width: 44,
                title: row.name),
          ),
        ),
        Positioned(
          left: _rowLeft - 400,
          width: 310,
          top: row.y - 26,
          child: WrappedRise(
            at: .2 + r * .08,
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              _Fit(row.name,
                  width: 310,
                  align: Alignment.centerRight,
                  style: _text(AppWrappedCanvas.lead - 2,
                      alpha: 1, weight: FontWeight.w600)),
              Text(seasons(row.episodes), style: _text(15)),
            ]),
          ),
        ),
        Positioned(
          left: _rowLeft + row.episodes.length * row.step + 12,
          top: row.y - 20,
          child: WrappedRise(
            at: .9 + r * .12,
            child: Text('${row.episodes.length}',
                style: _display(34,
                    color: _inkAt(r == 0 ? 1 : AppWrappedCanvas.dim))),
          ),
        ),
      ],
    ]);
  }
}

/// Le marathon : le nombre d'épisodes enchaînés, et l'horloge où les
/// épisodes se posent à leur heure.
class _MarathonScene extends StatelessWidget {
  const _MarathonScene({required this.marathon, required this.times});
  final WrappedMarathon marathon;
  final List<DateTime> times;

  @override
  Widget build(BuildContext context) {
    final m = marathon;
    final from = times.first, to = times.last;
    final oneDay = to.difference(from).inHours < 20;
    final day = DateFormat('d MMMM', _locale);
    String clock(DateTime t) => t.minute == 0
        ? '${t.hour} h'
        : '${t.hour} h ${t.minute.toString().padLeft(2, '0')}';
    String label(DateTime t) =>
        oneDay ? clock(t) : DateFormat('d MMM', _locale).format(t);
    final when = oneDay
        ? 'le ${day.format(from)}, de ${clock(from)} à ${clock(to)}'
        : 'du ${day.format(from)} au ${day.format(to)}';
    Offset at(DateTime t, double r) {
      final a = _clockAngle(t, from, to);
      return _clockCenter + Offset(math.cos(a), math.sin(a)) * r;
    }

    final shown = wrappedRise(context, .5);
    return _Scene(children: [
      Positioned.fill(
        child: Opacity(
          opacity: shown,
          child: CustomPaint(
            painter: _ClockFace(labels: [
              (at(from, _clockRadius + 56), label(from)),
              (at(to, _clockRadius + 56), label(to)),
            ], style: _text(18)),
          ),
        ),
      ),
      Positioned(
        left: AppWrappedCanvas.inset,
        top: 0,
        bottom: 0,
        width: 600,
        child: _Block(
            width: 600,
            alignment: Alignment.centerLeft,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const _Eyebrow('Votre plus long marathon'),
                WrappedRise(
                  at: .1,
                  child: WrappedCount(
                      value: m.episodes,
                      at: .2,
                      style: _display(AppWrappedCanvas.huge * 1.1)),
                ),
                WrappedRise(
                  at: .2,
                  child:
                      Text('épisodes d\'affilée', style: _text(34, alpha: 1)),
                ),
                const SizedBox(height: AppWrappedCanvas.gutter),
                WrappedRise(
                  at: .9,
                  child: Text.rich(
                      TextSpan(children: [
                        TextSpan(
                            text: m.series,
                            style: _text(AppWrappedCanvas.body,
                                alpha: 1, weight: FontWeight.w600)),
                        TextSpan(text: '\n$when'),
                        if (m.seconds > 0)
                          TextSpan(
                              text:
                                  ' · ${formatHours(m.seconds)} sans décrocher'),
                      ]),
                      style: _text(AppWrappedCanvas.body)),
                ),
              ],
            )),
      ),
    ]);
  }
}

/// Le cadran : un cercle discret et l'heure du premier et du dernier
/// épisode.
class _ClockFace extends CustomPainter {
  _ClockFace({required this.labels, required this.style});
  final List<(Offset, String)> labels;
  final TextStyle style;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawCircle(
        _clockCenter,
        _clockRadius,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = _inkAt(AppWrappedCanvas.ghost));
    for (final (point, text) in labels) {
      final painter = TextPainter(
          text: TextSpan(text: text, style: style),
          textDirection: ui.TextDirection.ltr)
        ..layout();
      painter.paint(
          canvas, point - Offset(painter.width / 2, painter.height / 2));
      painter.dispose();
    }
  }

  @override
  bool shouldRepaint(_ClockFace old) => old.labels != labels;
}

/// La saison la plus rapide : le nombre de jours, et les épisodes de
/// chaque jour en points empilés.
class _PaceScene extends StatelessWidget {
  const _PaceScene({required this.inputs, required this.pace});
  final WrappedInputs inputs;
  final WrappedPace pace;

  @override
  Widget build(BuildContext context) {
    final p = pace;
    final series =
        inputs.data.allSeries.where((s) => s.name == p.series).firstOrNull;
    final episodes = [
      for (final e in series?.episodes ?? const <ViewingEvent>[])
        if (e.season == p.season) e
    ]..sort((a, b) => a.at.compareTo(b.at));
    final perDay = <DateTime, int>{};
    for (final e in episodes) {
      final d = DateUtils.dateOnly(e.at);
      perDay[d] = (perDay[d] ?? 0) + 1;
    }
    final start = episodes.isEmpty
        ? DateTime.now()
        : DateUtils.dateOnly(episodes.first.at);
    // Une saison courte : chaque jour du calendrier. Une saison étalée :
    // seulement les jours où l'on a regardé, et l'écart entre eux.
    final watched = perDay.keys.toList()..sort();
    final entries = <({int count, String label, int gap})>[];
    if (p.days <= 14) {
      final weekday = DateFormat('E', _locale);
      for (var d = 0; d < p.days; d++) {
        final day = DateTime(start.year, start.month, start.day + d);
        entries
            .add((count: perDay[day] ?? 0, label: weekday.format(day), gap: 0));
      }
    } else {
      final date = DateFormat('d MMM', _locale);
      for (final (i, day) in watched.indexed) {
        final gap = i == 0 ? 0 : day.difference(watched[i - 1]).inDays - 1;
        entries.add((count: perDay[day]!, label: date.format(day), gap: gap));
      }
    }
    final most = entries.fold(1, (m, e) => math.max(m, e.count));
    final dot = math.min(44.0, 320 / most - 10);
    return _Scene(children: [
      Positioned(
        left: AppWrappedCanvas.inset,
        top: 100,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const _Eyebrow('Votre saison la plus rapide'),
          const SizedBox(height: AppWrappedCanvas.gutter / 2),
          WrappedRise(
            at: .1,
            child: Text(p.days == 1 ? '1 journée' : '${p.days} jours',
                style: _display(AppWrappedCanvas.large * 1.1)),
          ),
          const SizedBox(height: 56),
          WrappedRise(
            at: .3,
            child: Text.rich(
                TextSpan(children: [
                  TextSpan(
                      text: p.series,
                      style: _text(AppWrappedCanvas.lead,
                          alpha: 1, weight: FontWeight.w600)),
                  TextSpan(
                      text: ', saison ${p.season} · '
                          '${_plural(p.episodes, 'épisode', 'épisodes')}'),
                ]),
                style: _text(AppWrappedCanvas.lead)),
          ),
        ]),
      ),
      Positioned(
        left: AppWrappedCanvas.inset,
        right: AppWrappedCanvas.inset,
        bottom: 120,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (final (d, e) in entries.indexed) ...[
              if (e.gap > 0)
                SizedBox(
                  width: 64,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 44),
                    child: Text('+${e.gap} j',
                        textAlign: TextAlign.center,
                        style: _text(16, alpha: AppWrappedCanvas.faint)),
                  ),
                ),
              Expanded(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  for (var i = e.count - 1; i >= 0; i--)
                    Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Opacity(
                        opacity: wrappedRise(context, .5 + d * .12 + i * .07),
                        child: Container(
                          width: dot,
                          height: dot,
                          decoration: const BoxDecoration(
                              color: _ink, shape: BoxShape.circle),
                        ),
                      ),
                    ),
                  const SizedBox(height: 16),
                  Text(e.count == 0 ? '·' : '${e.count}', style: _display(30)),
                  const SizedBox(height: 6),
                  Text(e.label, maxLines: 1, style: _text(18)),
                ]),
              ),
            ],
          ],
        ),
      ),
    ]);
  }
}

/// Le fil de l'année : les séries finies, lâchées, et celles qui
/// reviennent. Une ligne par série, sa longueur dit où l'on en est.
class _ThreadsScene extends StatelessWidget {
  const _ThreadsScene({required this.inputs});
  final WrappedInputs inputs;

  @override
  Widget build(BuildContext context) {
    final finished = inputs.finished.take(3).toList();
    final abandoned = inputs.abandoned.take(2).toList();
    final returning = inputs.returning.take(2).toList();
    final day = DateFormat('d MMM y', _locale);
    var row = 0;
    Widget line(String name, Widget track, String value) {
      final at = .4 + row++ * .14;
      return SizedBox(
        height: 76,
        child: Row(children: [
          WrappedRise(
            at: at,
            child: _Poster(
                image: inputs.seriesPoster(name), width: 44, title: name),
          ),
          const SizedBox(width: AppWrappedCanvas.gutter),
          SizedBox(
            width: 240,
            child: WrappedRise(
              at: at,
              child: _Fit(name,
                  width: 240,
                  align: Alignment.centerRight,
                  style: _text(AppWrappedCanvas.body,
                      alpha: 1, weight: FontWeight.w600)),
            ),
          ),
          const SizedBox(width: AppWrappedCanvas.gutter),
          Expanded(child: track),
          const SizedBox(width: AppWrappedCanvas.gutter),
          SizedBox(
            width: 280,
            child:
                WrappedRise(at: at + .7, child: Text(value, style: _text(19))),
          ),
        ]),
      );
    }

    Widget track(
        List<(double from, double to, double alpha, bool dashed)> parts,
        double at,
        {double? stop}) {
      final grow = WrappedClock.at(context, at,
          length: 1, curve: AppWrappedCanvas.riseCurve);
      return LayoutBuilder(builder: (context, box) {
        final w = box.maxWidth;
        return SizedBox(
          height: 18,
          child: Stack(clipBehavior: Clip.none, children: [
            for (final (from, to, alpha, dashed) in parts)
              Positioned(
                left: w * from,
                top: 7,
                width: w * (to - from) * grow,
                height: 4,
                child: dashed
                    ? CustomPaint(painter: _Dashes(_inkAt(alpha)))
                    : DecoratedBox(
                        decoration: BoxDecoration(
                            color: _inkAt(alpha),
                            borderRadius: BorderRadius.circular(2))),
              ),
            if (stop != null)
              Positioned(
                left: w * stop - 9,
                top: 0,
                child: Opacity(
                  opacity: grow,
                  child: Container(
                    width: 18,
                    height: 18,
                    decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: _ink, width: 3)),
                  ),
                ),
              ),
          ]),
        );
      });
    }

    Widget group(String title, List<Widget> lines) => Padding(
          padding: const EdgeInsets.only(bottom: 26),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            WrappedRise(
                at: .2, child: Text(title.toUpperCase(), style: _eyebrowStyle)),
            const SizedBox(height: 10),
            ...lines,
          ]),
        );

    return _Scene(children: [
      Positioned(
        left: AppWrappedCanvas.inset,
        top: 92,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const _Eyebrow('Le fil de l\'année'),
          const SizedBox(height: AppWrappedCanvas.gutter / 2),
          WrappedRise(
            at: .1,
            child: Text(
                [
                  if (finished.isNotEmpty) 'Finies',
                  if (abandoned.isNotEmpty) 'lâchées',
                  if (returning.isNotEmpty) 'à suivre',
                ].join(', ').replaceFirstMapped(
                    RegExp(r'^.'), (m) => m[0]!.toUpperCase()),
                style: _display(AppWrappedCanvas.mid * 1.15)),
          ),
        ]),
      ),
      Positioned(
        left: AppWrappedCanvas.inset,
        right: AppWrappedCanvas.inset,
        top: 280,
        bottom: 90,
        child: _Block(
            width: _canvas.width - 2 * AppWrappedCanvas.inset,
            alignment: Alignment.topLeft,
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (finished.isNotEmpty)
                group('Finies · ${inputs.finished.length}', [
                  for (final f in finished)
                    line(f.name, track([(0, 1, 1, false)], .4 + row * .14),
                        'terminée · ${f.episodes} épisodes'),
                ]),
              if (abandoned.isNotEmpty)
                group('Lâchées · ${inputs.abandoned.length}', [
                  for (final a in abandoned)
                    Builder(builder: (context) {
                      final share = a.total == 0
                          ? 0.0
                          : (a.played / a.total).clamp(0.0, 1.0);
                      return line(
                          a.name,
                          track([
                            (0, share, 1, false),
                            (share, 1, .3, true),
                          ], .4 + row * .14, stop: share),
                          'arrêtée à ${a.played} sur ${a.total}');
                    }),
                ]),
              if (returning.isNotEmpty)
                group('À suivre · ${inputs.returning.length}', [
                  for (final r in returning)
                    line(
                        r.title,
                        track([
                          (0, .7, 1, false),
                          (.7, 1, .4, true),
                        ], .4 + row * .14, stop: 1),
                        '${r.season == null ? 'de retour' : 'saison ${r.season}'} · '
                        '${day.format(r.date)}'),
                ]),
            ])),
      ),
    ]);
  }
}

/// Un trait en pointillés : la suite pas vue, ou à venir.
class _Dashes extends CustomPainter {
  _Dashes(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    for (var x = 0.0; x < size.width; x += 14) {
      canvas.drawRRect(
          RRect.fromRectAndRadius(
              Rect.fromLTWH(x, 0, math.min(6, size.width - x), size.height),
              const Radius.circular(2)),
          paint);
    }
  }

  @override
  bool shouldRepaint(_Dashes old) => old.color != color;
}

/// La part des anime : cent carrés, autant d'allumés que de pour cent.
class _AnimeScene extends StatelessWidget {
  const _AnimeScene(
      {required this.inputs,
      required this.names,
      required this.share,
      required this.top,
      required this.episodes});
  final WrappedInputs inputs;
  final List<String> names;
  final double share;
  final String top;
  final int episodes;

  @override
  Widget build(BuildContext context) {
    final lit = (share * 100).round();
    final seconds = WrappedClock.seconds(context);
    final motion = WrappedClock.motionOf(context);
    return _Scene(children: [
      Positioned(
        left: AppWrappedCanvas.inset,
        top: 0,
        bottom: 0,
        width: 680,
        child: _Block(
            width: 680,
            alignment: Alignment.centerLeft,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const _Eyebrow('Côté anime'),
                WrappedRise(
                  at: .1,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: WrappedCount(
                        value: lit,
                        at: .2,
                        format: (v) => '$v %',
                        style: _display(AppWrappedCanvas.huge)),
                  ),
                ),
                const SizedBox(height: AppWrappedCanvas.gutter / 2),
                WrappedRise(
                  at: .3,
                  child: Text.rich(
                      TextSpan(children: [
                        const TextSpan(
                            text: 'de vos épisodes venaient du Japon\n'),
                        TextSpan(
                            text: top,
                            style: _text(AppWrappedCanvas.lead,
                                alpha: 1, weight: FontWeight.w600)),
                        TextSpan(
                            text: ' en tête · '
                                '${_plural(episodes, 'épisode', 'épisodes')}'),
                      ]),
                      style: _text(AppWrappedCanvas.lead)),
                ),
                const SizedBox(height: 40),
                Row(mainAxisSize: MainAxisSize.min, children: [
                  for (final (i, name) in names.take(4).indexed) ...[
                    if (i > 0)
                      const SizedBox(width: AppWrappedCanvas.gutter * .75),
                    WrappedRise(
                      at: .8 + i * .08,
                      child: _Poster(
                          image: inputs.seriesPoster(name),
                          width: 104,
                          title: name),
                    ),
                  ],
                ]),
              ],
            )),
      ),
      Positioned(
        right: 150,
        top: 0,
        bottom: 0,
        child: Center(
          child: SizedBox(
            width: 10 * 42 + 9 * 12,
            height: 10 * 42 + 9 * 12,
            child: Stack(children: [
              for (var k = 0; k < 100; k++)
                Positioned(
                  left: (k % 10) * 54.0,
                  bottom: (k ~/ 10) * 54.0,
                  child: Builder(builder: (context) {
                    final p = motion
                        ? ((seconds - .3 - k * .012) / .35).clamp(0.0, 1.0)
                        : 1.0;
                    return Opacity(
                      opacity: p,
                      child: Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                            color: k < lit
                                ? _ink
                                : _inkAt(AppWrappedCanvas.ghost * 1.2),
                            borderRadius: BorderRadius.circular(8)),
                      ),
                    );
                  }),
                ),
            ]),
          ),
        ),
      ),
    ]);
  }
}

/// La chaîne de l'année : son nom en très grand, ses séries en affiches.
class _ChannelScene extends StatelessWidget {
  const _ChannelScene({required this.inputs, required this.channel});
  final WrappedInputs inputs;
  final WrappedChannel channel;

  @override
  Widget build(BuildContext context) {
    final c = channel;
    return _Scene(children: [
      _Centered(children: [
        const _Eyebrow('Votre chaîne'),
        const SizedBox(height: AppWrappedCanvas.gutter / 2),
        WrappedRise(
          at: .1,
          child: _Fit(c.name.toUpperCase(),
              width: 1300,
              align: Alignment.center,
              style: _display(AppWrappedCanvas.hero)),
        ),
        const SizedBox(height: AppWrappedCanvas.gutter / 2),
        WrappedRise(
          at: .3,
          child: Text(
              '${_plural(c.series.length, 'série', 'séries')} · '
              '${_plural(c.episodes, 'épisode', 'épisodes')}',
              style: _text(AppWrappedCanvas.lead)),
        ),
        const SizedBox(height: 46),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          for (final (i, s) in c.series.take(6).indexed) ...[
            if (i > 0) const SizedBox(width: AppWrappedCanvas.gutter),
            WrappedRise(
                at: .5 + i * .08,
                child: _Poster(
                    image: inputs.seriesPoster(s), width: 120, title: s)),
          ],
        ]),
      ]),
    ]);
  }
}

/// La série de l'année : son affiche, et ses saisons en segments à la
/// longueur de leurs épisodes vus.
class _SeriesOfYearScene extends StatelessWidget {
  const _SeriesOfYearScene({required this.inputs, required this.series});
  final WrappedInputs inputs;
  final ({String name, List<ViewingEvent> episodes}) series;

  @override
  Widget build(BuildContext context) {
    final episodes = [...series.episodes]..sort((a, b) => a.at.compareTo(b.at));
    final seconds = episodes.fold(0, (sum, e) => sum + e.seconds);
    final bySeason = <int, int>{};
    for (final e in episodes) {
      bySeason[e.season ?? 1] = (bySeason[e.season ?? 1] ?? 0) + 1;
    }
    final seasons = bySeason.keys.toList()..sort();
    final month = DateFormat('MMMM', _locale);
    final first = episodes.first.at, last = episodes.last.at;
    final span = first.month == last.month
        ? 'en ${month.format(first)}'
        : 'de ${month.format(first)} à ${month.format(last)}';
    return _Scene(children: [
      Positioned(
        left: AppWrappedCanvas.inset,
        top: 0,
        bottom: 0,
        child: Center(
          child: WrappedRise(
            at: 0,
            child: _Poster(
                image: inputs.seriesPoster(series.name),
                width: 400,
                title: series.name),
          ),
        ),
      ),
      Positioned(
        left: AppWrappedCanvas.inset + 400 + 90,
        right: AppWrappedCanvas.inset,
        top: 0,
        bottom: 0,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const _Eyebrow('Votre série de l\'année', at: .15),
            const SizedBox(height: 14),
            WrappedRise(
              at: .25,
              child: _Fit(series.name,
                  width: 870, style: _display(AppWrappedCanvas.title)),
            ),
            const SizedBox(height: 18),
            WrappedRise(
              at: .35,
              child: Text(
                  [
                    _plural(episodes.length, 'épisode', 'épisodes'),
                    if (seasons.length > 1) '${seasons.length} saisons',
                    if (seconds > 0) formatHours(seconds),
                    span,
                  ].join(' · '),
                  style: _text(AppWrappedCanvas.lead)),
            ),
            const SizedBox(height: 50),
            WrappedRise(
              at: .45,
              child: Row(children: [
                for (final (k, s) in seasons.indexed) ...[
                  if (k > 0) const SizedBox(width: 10),
                  Expanded(
                    flex: bySeason[s]!,
                    child: Builder(builder: (context) {
                      final grow = WrappedClock.at(context, .7 + k * .15,
                          length: .7, curve: AppWrappedCanvas.riseCurve);
                      return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            FractionallySizedBox(
                              alignment: Alignment.centerLeft,
                              widthFactor: grow,
                              child: Container(
                                height: 14,
                                decoration: BoxDecoration(
                                    color: _ink,
                                    borderRadius: BorderRadius.circular(4)),
                              ),
                            ),
                            const SizedBox(height: 10),
                            Text('S$s · ${bySeason[s]}',
                                maxLines: 1,
                                overflow: TextOverflow.clip,
                                style: _text(AppWrappedCanvas.caption)),
                          ]);
                    }),
                  ),
                ],
              ]),
            ),
          ],
        ),
      ),
    ]);
  }
}
