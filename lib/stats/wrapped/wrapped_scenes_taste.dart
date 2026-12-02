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
/// portrait et son éventail d'affiches, qui suit la souris en relief et
/// dérive seul sans elle (clavier, mode salon).
class _PeopleScene extends ConsumerStatefulWidget {
  const _PeopleScene({required this.inputs});
  final WrappedInputs inputs;

  @override
  ConsumerState<_PeopleScene> createState() => _PeopleSceneState();
}

class _PeopleSceneState extends ConsumerState<_PeopleScene> {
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
      final portrait = ref.watch(statsPortraitProvider(who.name)).valueOrNull;
      final words = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment:
            right ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: [
          Text(role, style: _text(AppWrappedCanvas.body)),
          const SizedBox(height: 6),
          _Fit(who.name.split(' ').last.toUpperCase(),
              width: portrait == null ? 620 : 380,
              align: right ? Alignment.centerRight : Alignment.centerLeft,
              style: _display(AppWrappedCanvas.title)),
          const SizedBox(height: 6),
          Text('${_films(who.count)} cette année',
              style: _text(AppWrappedCanvas.body)),
        ],
      );
      final face =
          portrait == null ? null : _Portrait(url: portrait, width: 210);
      return WrappedRise(
        at: at,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment:
              right ? CrossAxisAlignment.end : CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                if (face != null && !right) ...[
                  face,
                  const SizedBox(width: AppWrappedCanvas.gutter * 1.3),
                ],
                words,
                if (face != null && right) ...[
                  const SizedBox(width: AppWrappedCanvas.gutter * 1.3),
                  face,
                ],
              ],
            ),
            const SizedBox(height: 34),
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
                  const width = 104.0, step = 78.0;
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
          top: 100,
          bottom: 90,
          child: Row(children: [
            Expanded(
              child: director == null
                  ? const SizedBox()
                  : _Block(
                      width: 660,
                      child: person(director, 'Votre réalisateur',
                          data.directorFilms, 0, false)),
            ),
            Expanded(
              child: actor == null
                  ? const SizedBox()
                  : _Block(
                      width: 660,
                      alignment: director == null
                          ? Alignment.centerLeft
                          : Alignment.centerRight,
                      child: Align(
                        alignment: director == null
                            ? Alignment.centerLeft
                            : Alignment.centerRight,
                        child: person(actor, 'Votre acteur', data.actorFilms,
                            .25, director != null),
                      )),
            ),
          ]),
        ),
      ]),
    );
  }
}

/// Un portrait (réalisateur, acteur) : une photo debout aux coins
/// arrondis, qui se fond dans l'aura par le bas.
class _Portrait extends StatelessWidget {
  const _Portrait({required this.url, required this.width});
  final String url;
  final double width;

  @override
  Widget build(BuildContext context) => Container(
        width: width,
        height: width * 1.35,
        decoration: BoxDecoration(
          borderRadius:
              BorderRadius.circular(AppWrappedCanvas.posterRadius * 2),
          boxShadow: [
            BoxShadow(
                color: AppColors.scrim.withValues(alpha: .5),
                blurRadius: AppWrappedCanvas.posterShadow),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: ShaderMask(
          blendMode: BlendMode.dstIn,
          shaderCallback: (rect) => const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              AppColors.textPrimary,
              AppColors.textPrimary,
              Colors.transparent
            ],
            stops: [0, .7, 1],
          ).createShader(rect),
          child: KinosImage(
              image: ImageData(path: url, key: 'portrait:$url'),
              alignment: Alignment.topCenter,
              disableBlur: true),
        ),
      );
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
  const _AgreementScene({required this.inputs, required this.gap});
  final WrappedInputs inputs;
  final double gap;

  /// Vos mieux notés : là où vous et le public vous retrouvez.
  List<ViewingEvent> get films =>
      [for (final r in inputs.data.stats.topRated) r.event].take(6).toList();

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
          if (films.isNotEmpty) ...[
            const SizedBox(height: 46),
            _PosterStrip(films: films, inputs: inputs, at: 1, tilt: true),
          ],
        ]),
      ]);
}

/// Le voyage dans le temps, raconté : l'année défile à rebours, du film le
/// plus récent au plus ancien, et chaque décennie traversée s'allume — sa
/// colonne de carrés (un par film) et l'affiche d'un de ses films, qui
/// prend du grain à mesure qu'on remonte. À l'arrivée, le film moyen.
class _VoyageScene extends StatelessWidget {
  const _VoyageScene({required this.inputs});
  final WrappedInputs inputs;

  @override
  Widget build(BuildContext context) {
    final data = inputs.data;
    int? release(ViewingEvent e) =>
        e.year ?? (e.tmdbId == null ? null : data.facts[e.tmdbId]?.year);
    final byDecade = <int, List<ViewingEvent>>{};
    for (final e in data.voyage) {
      if (release(e) case final y?) (byDecade[y ~/ 10 * 10] ??= []).add(e);
    }
    final decades = byDecade.keys.toList()..sort();
    final all = [for (var d = decades.first; d <= decades.last; d += 10) d];
    final newest = release(data.voyage.first) ?? decades.last;
    final oldest = data.voyage.last;
    final oldestYear = release(oldest) ?? decades.first;
    final median = data.medianYear;
    final column = math.min(220.0, 1300 / all.length);
    final square = _Squares.sizeFor(
        byDecade.values.map((l) => l.length).fold(1, math.max));
    final perRow = _Squares.perRowIn(column - 20, square);

    // Le défilement : de [newest] à [oldestYear] en [span] secondes.
    const start = .6, span = 4.5;
    final motion = WrappedClock.motionOf(context);
    final travel = motion
        ? Curves.easeInOutCubic.transform(
            ((WrappedClock.seconds(context) - start) / span).clamp(0.0, 1.0))
        : 1.0;
    final year = (newest - (newest - oldestYear) * travel).round();
    // Une décennie s'allume quand l'année défilante la traverse.
    double reached(int decade) =>
        ((decade + 9 - year) / 6).clamp(0.0, 1.0).toDouble();
    final arrived = travel >= 1;
    return _Scene(children: [
      Positioned(
        left: AppWrappedCanvas.inset,
        top: 92,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const _Eyebrow('Votre voyage dans le temps'),
          const SizedBox(height: AppWrappedCanvas.gutter / 2),
          Text('${arrived ? median ?? oldestYear : year}',
              style: _display(AppWrappedCanvas.large).copyWith(
                  fontFeatures: const [FontFeature.tabularFigures()])),
          const SizedBox(height: AppWrappedCanvas.gutter / 2),
          AnimatedSwitcher(
            duration: motion
                ? AppWrappedCanvas.exit + const Duration(milliseconds: 240)
                : Duration.zero,
            switchInCurve: AppMotion.swapIn,
            switchOutCurve: AppMotion.swapOut,
            child: Text(
                key: ValueKey(arrived),
                arrived
                    ? [
                        if (median != null) 'votre film moyen',
                        'le plus ancien : ${oldest.title} ($oldestYear)',
                      ].join(' · ')
                    : 'à rebours, de $newest à $oldestYear',
                style: _text(AppWrappedCanvas.lead)),
          ),
        ]),
      ),
      Positioned(
        left: 150,
        right: 150,
        bottom: 110,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (final d in all)
              Builder(builder: (context) {
                final films = byDecade[d] ?? const <ViewingEvent>[];
                final lit = reached(d);
                final isMedian = median != null && median ~/ 10 * 10 == d;
                final cover = films.firstWhere((e) => inputs.poster(e) != null,
                    orElse: () => films.isEmpty ? oldest : films.first);
                // Le grain monte avec l'âge : les décennies anciennes
                // perdent leur couleur.
                final age = ((newest - d) / math.max(1, newest - oldestYear))
                    .clamp(0.0, 1.0);
                return SizedBox(
                  width: column,
                  child: Opacity(
                    opacity: .25 + .75 * lit,
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      if (films.isNotEmpty)
                        Transform.translate(
                          offset: Offset(0, 16 * (1 - lit)),
                          child: ColorFiltered(
                            colorFilter:
                                ColorFilter.matrix(_desaturate(age * .8)),
                            child: _Poster(
                                image: inputs.poster(cover),
                                width: math.min(110, column - 20),
                                title: cover.title),
                          ),
                        ),
                      const SizedBox(height: 14),
                      if (films.isNotEmpty)
                        Text('${films.length}',
                            style: _text(18, alpha: AppWrappedCanvas.dim)),
                      const SizedBox(height: 8),
                      _Squares(
                          count: (films.length * lit).round(),
                          at: 0,
                          perRow: perRow,
                          square: square,
                          alpha: isMedian && arrived ? .95 : .3),
                      const SizedBox(height: 14),
                      Text('$d',
                          style: _display(30,
                              color: _inkAt(isMedian && arrived
                                  ? 1
                                  : AppWrappedCanvas.dim))),
                    ]),
                  ),
                );
              }),
          ],
        ),
      ),
    ]);
  }
}

/// La matrice d'une désaturation de [amount] (0 : couleurs d'origine).
List<double> _desaturate(double amount) {
  final k = 1 - amount;
  const r = .2126, g = .7152, b = .0722;
  return [
    r + k * (1 - r), g - k * g, b - k * b, 0, 0, //
    r - k * r, g + k * (1 - g), b - k * b, 0, 0, //
    r - k * r, g - k * g, b + k * (1 - b), 0, 0, //
    0, 0, 0, 1, 0,
  ];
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

/// Hors de chez vous : les films vus ailleurs, en très grand, entre deux
/// colonnes de leurs affiches.
class _ElsewhereScene extends StatelessWidget {
  const _ElsewhereScene({required this.inputs, required this.count});
  final WrappedInputs inputs;
  final int count;

  @override
  Widget build(BuildContext context) {
    final films = [
      for (final e
          in {for (final e in inputs.data.timeline) e.identity: e}.values)
        if (e.sources.length == 1 &&
            e.sources.contains(ViewingSource.letterboxd) &&
            e.jellyfinId == null)
          e
    ];
    final withArt = [
      ...films.where((e) => inputs.poster(e) != null),
      ...films.where((e) => inputs.poster(e) == null),
    ].take(6).toList();
    final left = [for (var i = 0; i < withArt.length; i += 2) withArt[i]];
    final right = [for (var i = 1; i < withArt.length; i += 2) withArt[i]];
    return _Scene(children: [
      if (left.isNotEmpty)
        Positioned(
            left: 150,
            top: 170,
            child: _PosterColumn(films: left, inputs: inputs, at: .5)),
      if (right.isNotEmpty)
        Positioned(
            right: 200,
            top: 200,
            child: _PosterColumn(films: right, inputs: inputs, at: .6)),
      _Centered(children: [
        const _Eyebrow('Hors de chez vous'),
        WrappedRise(
          at: .15,
          child: WrappedCount(
              value: count, at: .3, style: _display(AppWrappedCanvas.hero)),
        ),
        const SizedBox(height: AppWrappedCanvas.gutter / 2),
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
