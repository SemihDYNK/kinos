part of 'wrapped_slides.dart';

// ---------------------------------------------------------------------------
// Acte II : les goûts
// ---------------------------------------------------------------------------

/// « 2 h 21 », « 48 min » : une durée de film.
String _runtime(int seconds) {
  final h = seconds ~/ 3600, m = (seconds % 3600) ~/ 60;
  return h == 0 ? '$m min' : '$h h ${m.toString().padLeft(2, '0')}';
}

/// Vos genres, en bandeaux qui défilent en sens alternés : la taille dit
/// leur part.
class _GenreScene extends StatelessWidget {
  const _GenreScene({required this.inputs});
  final WrappedInputs inputs;

  @override
  Widget build(BuildContext context) {
    final stats = inputs.data.stats;
    final genres = stats.genres.take(5).toList();
    final top = genres.first;
    const sizes = [240.0, 112.0, 92.0, 74.0, 60.0];
    const alphas = [1.0, .7, .55, .42, .32];
    const speeds = [34.0, 26.0, 30.0, 22.0, 28.0];
    return _Scene(children: [
      Positioned(
        left: AppWrappedCanvas.inset,
        top: 92,
        child: _Eyebrow(
            'Vos genres · ${top.name}, ${top.count} films sur ${stats.films}'),
      ),
      Positioned(
        left: 0,
        right: 0,
        top: 150,
        child: Column(children: [
          for (final (i, g) in genres.indexed)
            WrappedRise(
              at: i * .1,
              child: _Marquee(
                  text: g.name.toUpperCase(),
                  speed: speeds[i],
                  reverse: i.isOdd,
                  style: _display(sizes[i], color: _inkAt(alphas[i]))),
            ),
        ]),
      ),
    ]);
  }
}

/// Vos fidèles : le réalisateur et l'acteur de l'année, chacun avec son
/// éventail d'affiches, qui suit la souris en relief et dérive seul sans
/// elle (clavier, mode salon).
class _PeopleScene extends StatefulWidget {
  const _PeopleScene({required this.inputs});
  final WrappedInputs inputs;

  @override
  State<_PeopleScene> createState() => _PeopleSceneState();
}

class _PeopleSceneState extends State<_PeopleScene> {
  var _pointer = Offset.zero;

  @override
  Widget build(BuildContext context) {
    final data = widget.inputs.data;
    final stats = data.stats;
    final director = stats.directors.firstOrNull;
    final actor = stats.actors.firstOrNull;
    final motion = WrappedClock.motionOf(context);
    final seconds = WrappedClock.seconds(context);
    final phase = seconds * 2 * math.pi / AppWrappedCanvas.parallaxDriftPeriod;
    final drift = motion
        ? Offset(math.sin(phase) * .6, math.cos(phase) * .4)
        : Offset.zero;

    Widget person(Ranked who, String role, List<ViewingEvent> films, double at,
        bool right) {
      // Faute d'affiche, l'aplat titré : l'éventail est toujours là.
      final posters = [for (final e in films) (e, widget.inputs.poster(e))]
          .take(6)
          .toList();
      return WrappedRise(
        at: at,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment:
              right ? CrossAxisAlignment.end : CrossAxisAlignment.start,
          children: [
            Text(role, style: _text(AppWrappedCanvas.body)),
            const SizedBox(height: 6),
            _Fit(who.name.split(' ').last.toUpperCase(),
                width: 640,
                align: right ? Alignment.centerRight : Alignment.centerLeft,
                style: _display(AppWrappedCanvas.title)),
            const SizedBox(height: 6),
            Text('${_films(who.count)} cette année',
                style: _text(AppWrappedCanvas.body)),
            const SizedBox(height: 40),
            if (posters.isNotEmpty)
              TweenAnimationBuilder<Offset>(
                tween: Tween(end: _pointer),
                duration: const Duration(milliseconds: 300),
                curve: Curves.easeOut,
                builder: (context, pointer, _) {
                  final p = pointer + drift;
                  final bob = motion
                      ? math.sin(seconds * 2 * math.pi / 4 + (right ? 2 : 0)) *
                          AppWrappedCanvas.fanBob
                      : 0.0;
                  const width = 92.0, step = 70.0;
                  return SizedBox(
                    width: width + step * (posters.length - 1) + 40,
                    height: width * 1.5 + 40,
                    child: Stack(clipBehavior: Clip.none, children: [
                      for (final (i, (e, image)) in posters.indexed)
                        Positioned(
                          left: (right ? 40 : 0) + i * step,
                          top: 20 + bob,
                          child: Transform.translate(
                            offset: p *
                                (AppWrappedCanvas.parallaxDepth +
                                    i * AppWrappedCanvas.parallaxStep),
                            child: Transform.rotate(
                              angle: (i - (posters.length - 1) / 2) *
                                  5 *
                                  math.pi /
                                  180,
                              child: _Poster(
                                  image: image, width: width, title: e.title),
                            ),
                          ),
                        ),
                    ]),
                  );
                },
              ),
          ],
        ),
      );
    }

    return MouseRegion(
      onHover: (event) => setState(() => _pointer = Offset(
          event.localPosition.dx / _canvas.width * 2 - 1,
          event.localPosition.dy / _canvas.height * 2 - 1)),
      onExit: (_) => setState(() => _pointer = Offset.zero),
      child: _Scene(children: [
        Positioned(
          left: AppWrappedCanvas.inset,
          right: AppWrappedCanvas.inset,
          top: 130,
          bottom: 120,
          child: Row(children: [
            Expanded(
              child: director == null
                  ? const SizedBox()
                  : Align(
                      alignment: Alignment.centerLeft,
                      child: person(director, 'Votre réalisateur',
                          data.directorFilms, 0, false)),
            ),
            Expanded(
              child: actor == null
                  ? const SizedBox()
                  : Align(
                      alignment: director == null
                          ? Alignment.centerLeft
                          : Alignment.centerRight,
                      child: person(actor, 'Votre acteur', data.actorFilms, .25,
                          director != null)),
            ),
          ]),
        ),
      ]),
    );
  }
}

/// Vous face à vos amis Letterboxd, sur un même film.
class _FriendsScene extends ConsumerWidget {
  const _FriendsScene(
      {required this.inputs, required this.take, required this.disagree});
  final WrappedInputs inputs;
  final FriendTake take;
  final bool disagree;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(letterboxdFriendsAccountProvider).valueOrNull;
    final friends = [...take.ratings]..sort((a, b) => b.rating - a.rating);
    return _FaceOff(
      eyebrow: disagree
          ? 'Vos amis ne sont pas d\'accord'
          : 'Pour une fois, d\'accord',
      poster: inputs.poster(take.film),
      title: take.film.title,
      left: _FaceSide(
          label: 'Vous',
          value: _stars(take.mine),
          glyphs: _starGlyphs(take.mine),
          avatar:
              _Avatar(name: me?.username ?? 'V', url: me?.avatarUrl, size: 44)),
      right: _FaceSide(
          label: friends.length > 1 ? 'Vos amis' : friends.first.friend.name,
          value: _publicNumber(take.friends),
          glyphs: friends.length > 1 ? 'en moyenne' : null),
      caption: Row(mainAxisSize: MainAxisSize.min, children: [
        for (final f in friends.take(6))
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child:
                _Avatar(name: f.friend.name, url: f.friend.avatarUrl, size: 40),
          ),
        const SizedBox(width: AppWrappedCanvas.gutter / 2),
        Text(
            friends.length > 1
                ? '${_plural(friends.length, 'ami', 'amis')} l\'ont noté'
                : '',
            style: _text(AppWrappedCanvas.body)),
      ]),
    );
  }
}

/// Vous face au public, sur le film où vous vous écartez le plus.
class _HotTakeScene extends StatelessWidget {
  const _HotTakeScene(
      {required this.inputs, required this.take, required this.youLove});
  final WrappedInputs inputs;
  final HotTake take;
  final bool youLove;

  @override
  Widget build(BuildContext context) {
    final gap = (take.mine - take.public).abs() / 2;
    return _FaceOff(
      eyebrow: youLove ? 'Votre coup de cœur incompris' : 'À contre-courant',
      poster: inputs.poster(take.film),
      title: take.film.title,
      left: _FaceSide(
          label: 'Vous',
          value: _stars(take.mine),
          glyphs: _starGlyphs(take.mine)),
      right: _FaceSide(
          label: 'Le public',
          value: _publicNumber(take.public),
          glyphs: 'sur TMDB'),
      caption: Text(
          'L\'écart le plus grand de votre année · '
          '${NumberFormat('0.#', _locale).format(gap)} '
          '${gap >= 2 ? 'étoiles' : 'étoile'}',
          style: _text(AppWrappedCanvas.body)),
    );
  }
}

/// Vous et le public : l'écart moyen, en très grand.
class _AgreementScene extends StatelessWidget {
  const _AgreementScene({required this.gap});
  final double gap;

  @override
  Widget build(BuildContext context) => _Scene(children: [
        _Centered(children: [
          const _Eyebrow('Vous et le public'),
          const SizedBox(height: AppWrappedCanvas.gutter),
          WrappedRise(
            at: .15,
            child: WrappedCount(
                value: gap,
                at: .3,
                format: (v) => NumberFormat('0.0', _locale).format(v),
                style: _display(AppWrappedCanvas.hero)),
          ),
          WrappedRise(
            at: .4,
            child: Text(
                '${gap >= 2 ? 'étoiles' : 'étoile'} d\'écart en moyenne',
                style: _text(AppWrappedCanvas.mid * .4, alpha: 1)),
          ),
          const SizedBox(height: AppWrappedCanvas.gutter),
          WrappedRise(
            at: .7,
            child: Text('Votre goût rejoint celui du plus grand nombre.',
                style: _text(AppWrappedCanvas.lead)),
          ),
        ]),
      ]);
}

/// Le voyage dans le temps : les films de l'année rangés par décennie de
/// sortie, un carré par film ; la décennie du film moyen en blanc.
class _VoyageScene extends StatelessWidget {
  const _VoyageScene({required this.inputs});
  final WrappedInputs inputs;

  @override
  Widget build(BuildContext context) {
    final data = inputs.data;
    int? release(ViewingEvent e) =>
        e.year ?? (e.tmdbId == null ? null : data.facts[e.tmdbId]?.year);
    final byDecade = <int, int>{};
    for (final e in data.voyage) {
      if (release(e) case final y?) {
        byDecade[y ~/ 10 * 10] = (byDecade[y ~/ 10 * 10] ?? 0) + 1;
      }
    }
    final decades = byDecade.keys.toList()..sort();
    final first = decades.first, last = decades.last;
    final all = [for (var d = first; d <= last; d += 10) d];
    final median = data.medianYear;
    final oldest = data.voyage.last;
    final column = math.min(220.0, 1300 / all.length);
    final square = _Squares.sizeFor(byDecade.values.fold(1, math.max));
    final perRow = _Squares.perRowIn(column - 20, square);
    return _Scene(children: [
      Positioned(
        left: AppWrappedCanvas.inset,
        top: 92,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const _Eyebrow('Votre voyage dans le temps'),
          const SizedBox(height: AppWrappedCanvas.gutter / 2),
          WrappedRise(
              at: .15,
              child: Text('${median ?? release(oldest) ?? ''}',
                  style: _display(AppWrappedCanvas.large))),
          const SizedBox(height: AppWrappedCanvas.gutter / 2),
          WrappedRise(
            at: .4,
            child: Text(
                [
                  if (median != null) 'votre film moyen',
                  'le plus ancien : ${oldest.title} (${release(oldest)})',
                ].join(' · '),
                style: _text(AppWrappedCanvas.lead)),
          ),
        ]),
      ),
      Positioned(
        left: 150,
        right: 150,
        bottom: 120,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (final (k, d) in all.indexed)
              SizedBox(
                width: column,
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  if ((byDecade[d] ?? 0) > 0)
                    WrappedRise(
                      at: .6 + k * .15,
                      child: Text('${byDecade[d]}',
                          style: _text(18, alpha: AppWrappedCanvas.dim)),
                    ),
                  const SizedBox(height: 10),
                  _Squares(
                      count: byDecade[d] ?? 0,
                      at: .5 + k * .15,
                      perRow: perRow,
                      square: square,
                      alpha:
                          median != null && median ~/ 10 * 10 == d ? .95 : .3),
                  const SizedBox(height: 14),
                  Text('$d',
                      style: _display(30,
                          color: _inkAt(median != null && median ~/ 10 * 10 == d
                              ? 1
                              : AppWrappedCanvas.dim))),
                ]),
              ),
          ],
        ),
      ),
    ]);
  }
}

/// Le tour du monde : le nombre de pays, puis les cinq premiers en barres.
class _WorldScene extends StatelessWidget {
  const _WorldScene({required this.world});
  final WrappedWorld world;

  @override
  Widget build(BuildContext context) {
    final countries = world.countries;
    final shown = countries.take(AppWrapped.worldCountries).toList();
    final top = shown.first.films;
    return _Scene(children: [
      Positioned(
        left: AppWrappedCanvas.inset,
        top: 0,
        bottom: 0,
        width: 560,
        child: _Block(
            width: 560,
            alignment: Alignment.centerLeft,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const _Eyebrow('Votre tour du monde'),
                WrappedRise(
                  at: .15,
                  child: WrappedCount(
                      value: countries.length,
                      at: .3,
                      style: _display(AppWrappedCanvas.huge)),
                ),
                WrappedRise(
                  at: .4,
                  child: Text(countries.length > 1 ? 'pays' : 'pays',
                      style: _text(AppWrappedCanvas.mid * .4, alpha: 1)),
                ),
                const SizedBox(height: AppWrappedCanvas.gutter),
                WrappedRise(
                  at: .6,
                  child: Text('jusqu\'à ${countryName(countries.last.code)}',
                      style: _text(AppWrappedCanvas.lead)),
                ),
              ],
            )),
      ),
      Positioned(
        right: AppWrappedCanvas.inset,
        top: 0,
        bottom: 0,
        width: 720,
        child: _Block(
            width: 720,
            alignment: Alignment.centerRight,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final (i, c) in shown.indexed) ...[
                  Builder(builder: (context) {
                    final grow = WrappedClock.at(context, .6 + i * .12,
                        length: 1, curve: AppWrappedCanvas.riseCurve);
                    return Opacity(
                      opacity: math.min(1, grow * 2),
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(children: [
                              Expanded(
                                  child: Text(countryName(c.code),
                                      style: _text(AppWrappedCanvas.lead,
                                          alpha: 1, weight: FontWeight.w600))),
                              Text(_films(c.films),
                                  style: _text(AppWrappedCanvas.body)),
                            ]),
                            const SizedBox(height: 10),
                            Container(
                              width: 720 * c.films / top * grow,
                              height: 14,
                              decoration: BoxDecoration(
                                  color: _inkAt(i == 0 ? .95 : .3),
                                  borderRadius: BorderRadius.circular(7)),
                            ),
                          ]),
                    );
                  }),
                  const SizedBox(height: AppWrappedCanvas.gutter * 1.3),
                ],
              ],
            )),
      ),
    ]);
  }
}

/// Hors de chez vous : les films vus ailleurs.
class _ElsewhereScene extends StatelessWidget {
  const _ElsewhereScene({required this.count});
  final int count;

  @override
  Widget build(BuildContext context) => _Scene(children: [
        _Centered(children: [
          const _Eyebrow('Hors de chez vous'),
          WrappedRise(
            at: .15,
            child: WrappedCount(
                value: count, at: .3, style: _display(AppWrappedCanvas.hero)),
          ),
          WrappedRise(
            at: .4,
            child: Text(count > 1 ? 'films vus ailleurs' : 'film vu ailleurs',
                style: _text(AppWrappedCanvas.mid * .4, alpha: 1)),
          ),
          const SizedBox(height: AppWrappedCanvas.gutter),
          WrappedRise(
            at: .7,
            child: Text('En salle, chez des amis, en voyage.',
                style: _text(AppWrappedCanvas.lead)),
          ),
        ]),
      ]);
}

/// Les records : le plus long, le plus court, le plus revu, chacun sous
/// son affiche.
class _RecordsScene extends StatelessWidget {
  const _RecordsScene({required this.inputs, required this.records});
  final WrappedInputs inputs;
  final WrappedRecords records;

  @override
  Widget build(BuildContext context) {
    final r = records;
    final items = [
      (r.longest, 'Le plus long', _runtime(r.longest.runtimeSeconds ?? 0)),
      (r.shortest, 'Le plus court', _runtime(r.shortest.runtimeSeconds ?? 0)),
      if (r.mostSeen case final e?) (e, 'Le plus revu', '×${r.times}'),
    ];
    return _Scene(children: [
      const Positioned(
          left: 0,
          right: 0,
          top: 80,
          child: _Eyebrow('Vos records', textAlign: TextAlign.center)),
      Positioned(
        left: 0,
        right: 0,
        top: 150,
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          for (final (i, (e, label, value)) in items.indexed) ...[
            if (i > 0) const SizedBox(width: 110),
            WrappedRise(
              at: .2 + i * .2,
              child: SizedBox(
                width: 300,
                child: Column(children: [
                  _Poster(image: inputs.poster(e), width: 230, title: e.title),
                  const SizedBox(height: AppWrappedCanvas.gutter * 2),
                  Text(label.toUpperCase(), style: _eyebrowStyle),
                  const SizedBox(height: 8),
                  Text(value, style: _display(AppWrappedCanvas.stat * 1.2)),
                  const SizedBox(height: 6),
                  _Fit(e.title,
                      width: 300,
                      align: Alignment.center,
                      style: _text(AppWrappedCanvas.body)),
                ]),
              ),
            ),
          ],
        ]),
      ),
    ]);
  }
}
