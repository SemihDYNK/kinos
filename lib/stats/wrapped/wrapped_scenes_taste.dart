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

/// Vos fidèles en cartes de collection : le top 5 des réalisateurs (ou
/// des acteurs), avec des chiffres vrais — la part de la filmographie vue
/// (TMDB, par Seerr), les films de l'année, l'année d'entrée dans le
/// journal. Les cartes sont distribuées une à une ; celle qu'on survole se
/// redresse et passe devant.
class _CardsScene extends StatefulWidget {
  const _CardsScene({required this.inputs, required this.directing});
  final WrappedInputs inputs;
  final bool directing;

  @override
  State<_CardsScene> createState() => _CardsSceneState();
}

class _CardsSceneState extends State<_CardsScene> {
  int? _hovered;

  /// Place, rotation et taille de chaque carte, la première en grand.
  static const _slots = [
    (Offset(140, 210), -4.0, true),
    (Offset(560, 410), 3.0, false),
    (Offset(810, 430), -2.0, false),
    (Offset(1060, 414), 4.0, false),
    (Offset(1310, 434), -3.0, false),
  ];

  @override
  Widget build(BuildContext context) {
    final stats = widget.inputs.data.stats;
    final people =
        (widget.directing ? stats.directors : stats.actors).take(5).toList();
    final order = [
      for (var i = people.length - 1; i >= 0; i--)
        if (i != _hovered) i,
      if (_hovered != null) _hovered!,
    ];
    return _Scene(children: [
      Positioned(
        left: AppWrappedCanvas.inset,
        top: 92,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const _Eyebrow('Acte II · Vos fidèles'),
          const SizedBox(height: 12),
          WrappedRise(
            at: .1,
            child: Text(widget.directing ? 'Vos réalisateurs' : 'Vos acteurs',
                style: _display(AppWrappedCanvas.mid)),
          ),
        ]),
      ),
      Positioned(
        right: AppWrappedCanvas.inset,
        top: 110,
        child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          for (final (i, p) in people.indexed)
            WrappedRise(
              at: 1.4 + i * .09,
              child: Text.rich(
                  TextSpan(children: [
                    TextSpan(text: '${i + 1}   '),
                    TextSpan(
                        text: p.name,
                        style: _text(AppWrappedCanvas.body,
                            alpha: 1, weight: FontWeight.w600)),
                  ]),
                  style: _text(AppWrappedCanvas.body)),
            ),
        ]),
      ),
      for (final i in order)
        Positioned(
          left: _slots[i].$1.dx,
          top: _slots[i].$1.dy,
          child: MouseRegion(
            // La place de la carte au repos : soulevée, elle ne quitte pas
            // le survol (pas de va-et-vient).
            hitTestBehavior: HitTestBehavior.opaque,
            onEnter: (_) => setState(() => _hovered = i),
            onExit: (_) => setState(() => _hovered = null),
            child: _Dealt(
              at: .25 + i * .18,
              angle: _slots[i].$2,
              lifted: _hovered == i,
              child: _PersonCard(
                  inputs: widget.inputs,
                  person: people[i],
                  rank: i + 1,
                  directing: widget.directing,
                  large: _slots[i].$3),
            ),
          ),
        ),
    ]);
  }
}

/// Une carte distribuée : elle monte en place à [at] secondes, inclinée de
/// [angle] degrés ; soulevée, elle se redresse.
class _Dealt extends StatelessWidget {
  const _Dealt(
      {required this.at,
      required this.angle,
      required this.lifted,
      required this.child});
  final double at;
  final double angle;
  final bool lifted;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final p = WrappedClock.at(context, at,
        length: .7, curve: AppWrappedCanvas.riseCurve);
    final motion = WrappedClock.motionOf(context);
    return Opacity(
      opacity: p.clamp(0.0, 1.0),
      child: Transform.translate(
        offset: Offset(0, 60 * (1 - p)),
        child: TweenAnimationBuilder<double>(
          tween: Tween(end: lifted ? 1 : 0),
          duration: motion ? AppDurations.hover * 2 : Duration.zero,
          curve: AppWrappedCanvas.riseCurve,
          builder: (context, lift, child) => Transform(
            alignment: Alignment.bottomCenter,
            transform: Matrix4.identity()
              ..translateByDouble(0.0, -14 * lift, 0, 1)
              ..rotateZ(angle * (1 - lift) * math.pi / 180)
              ..scaleByDouble(1 + .03 * lift, 1 + .03 * lift, 1, 1),
            child: child,
          ),
          child: child,
        ),
      ),
    );
  }
}

/// La carte d'une personne : portrait rond, nom, quatre chiffres et une
/// tranche verticale, sur le matériau de verre de Kinos.
class _PersonCard extends ConsumerWidget {
  const _PersonCard(
      {required this.inputs,
      required this.person,
      required this.rank,
      required this.directing,
      required this.large});
  final WrappedInputs inputs;
  final Ranked person;
  final int rank;
  final bool directing;
  final bool large;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final width = large ? 360.0 : 268.0;
    final height = width * 1.47;
    final photo = ref.watch(statsPortraitProvider(person.name)).valueOrNull;
    final films = ref
        .watch(wrappedFilmographyProvider(
            (name: person.name, directing: directing)))
        .valueOrNull;
    final fidelity = inputs.data.fidelity[person.name];
    final seen = films == null
        ? null
        : films.where(inputs.data.seenTmdb.contains).length;
    final share = films == null || films.isEmpty
        ? null
        : (seen! / films.length).clamp(0.0, 1.0);
    final meter = WrappedClock.at(context, 1.2,
        length: 1.1, curve: AppWrappedCanvas.riseCurve);
    final figure = _display(large ? 36 : 30);
    Widget cell(String label, String value) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label.toUpperCase(),
                style: _eyebrowStyle.copyWith(
                    fontSize: 10, letterSpacing: 10 * .22)),
            const SizedBox(height: 2),
            Text(value, maxLines: 1, style: figure),
          ],
        );
    const radius = BorderRadius.vertical(
        top: Radius.circular(26), bottom: Radius.circular(22));
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        borderRadius: radius,
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            _inkAt(.09),
            _inkAt(.03),
            (GlassTint.lightOf(context) ?? _ink).withValues(alpha: .08),
          ],
          stops: const [0, .45, 1],
        ),
        boxShadow: [
          BoxShadow(
              color: AppColors.scrim.withValues(alpha: .55),
              blurRadius: 60,
              offset: const Offset(0, 30)),
        ],
      ),
      child: CustomPaint(
        painter: MaterialLight(radius),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 22, 14, 20),
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AspectRatio(
                      aspectRatio: 1,
                      child: Container(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(color: _inkAt(.14), width: 3),
                          boxShadow: [
                            BoxShadow(
                                color: AppColors.scrim.withValues(alpha: .5),
                                blurRadius: 30,
                                offset: const Offset(0, 14)),
                          ],
                        ),
                        child: ClipOval(
                          child: photo == null
                              ? ColoredBox(
                                  color: AppColors.surface,
                                  child: Center(
                                      child: Text(
                                          person.name
                                              .split(' ')
                                              .where((w) => w.isNotEmpty)
                                              .take(2)
                                              .map((w) => w[0])
                                              .join(),
                                          style: _display(width * .22))))
                              : KinosImage(
                                  image: ImageData(
                                      path: tmdbImage(photo, size: 'w342'),
                                      key: 'wrapped:person:$photo'),
                                  alignment: Alignment.topCenter,
                                  disableBlur: true),
                        ),
                      ),
                    ),
                    const Spacer(),
                    _Fit(person.name.split(' ').last,
                        width: width - 70, style: _display(large ? 70 : 56)),
                    Container(
                        height: 1,
                        margin: const EdgeInsets.symmetric(vertical: 12),
                        color: _inkAt(.16)),
                    Row(children: [
                      Expanded(
                          child: share == null
                              ? cell('Cette année', _films(person.count))
                              : cell('Filmographie',
                                  '${(share * 100).round()} %')),
                      Expanded(
                          child: share == null
                              ? cell('Depuis', '${fidelity?.since ?? '—'}')
                              : cell('Vus', '$seen/${films!.length}')),
                    ]),
                    if (share != null) ...[
                      const SizedBox(height: 8),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(2),
                        child: SizedBox(
                          height: 4,
                          child: Stack(fit: StackFit.expand, children: [
                            ColoredBox(color: _inkAt(.14)),
                            FractionallySizedBox(
                                alignment: Alignment.centerLeft,
                                widthFactor: share * meter,
                                child: const ColoredBox(color: _ink)),
                          ]),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(children: [
                        Expanded(
                            child: cell('Cette année', _films(person.count))),
                        Expanded(
                            child: cell('Depuis', '${fidelity?.since ?? '—'}')),
                      ]),
                    ],
                  ]),
            ),
            Container(
              width: 26,
              margin: const EdgeInsets.only(left: 10),
              decoration: BoxDecoration(
                  border: Border(left: BorderSide(color: _inkAt(.12)))),
              child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    RotatedBox(
                        quarterTurns: 1,
                        child: Text('N°$rank', style: _display(22))),
                    RotatedBox(
                        quarterTurns: 1,
                        child: Text('KINOS · WRAPPED ${inputs.data.year}',
                            style: _eyebrowStyle.copyWith(
                                fontSize: 11, letterSpacing: 11 * .25))),
                  ]),
            ),
          ]),
        ),
      ),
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
          AnimatedSwitcher(
            duration: motion
                ? AppWrappedCanvas.exit + const Duration(milliseconds: 240)
                : Duration.zero,
            switchInCurve: AppMotion.swapIn,
            switchOutCurve: AppMotion.swapOut,
            layoutBuilder: (current, previous) => Stack(
                alignment: Alignment.centerLeft,
                children: [...previous, if (current != null) current]),
            child: Text(
                key: ValueKey(arrived),
                '${arrived ? median ?? oldestYear : year}',
                style: _display(AppWrappedCanvas.large).copyWith(
                    fontFeatures: const [FontFeature.tabularFigures()])),
          ),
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

/// Le tour du monde : le nombre de pays, et les cinq premiers en barres,
/// d'un seul bloc centré.
class _WorldScene extends StatelessWidget {
  const _WorldScene({required this.world});
  final WrappedWorld world;

  @override
  Widget build(BuildContext context) {
    final countries = world.countries;
    final shown = countries.take(AppWrapped.worldCountries).toList();
    final top = shown.first.films;
    return _Scene(children: [
      Positioned.fill(
        child: Center(
          child: _Block(
            width: _canvas.width - 2 * AppWrappedCanvas.inset,
            alignment: Alignment.center,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                SizedBox(
                  width: 460,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const _Eyebrow('Votre tour du monde'),
                      const SizedBox(height: 10),
                      WrappedRise(
                        at: .15,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Row(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                WrappedCount(
                                    value: countries.length,
                                    at: .3,
                                    style: _display(AppWrappedCanvas.huge)),
                                const SizedBox(width: 16),
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 26),
                                  child: Text('pays',
                                      style: _display(AppWrappedCanvas.mid)),
                                ),
                              ]),
                        ),
                      ),
                      const SizedBox(height: AppWrappedCanvas.gutter),
                      WrappedRise(
                        at: .5,
                        child: Text(
                            'Du plus vu, ${countryName(countries.first.code)}, '
                            'jusqu\'au plus rare, '
                            '${countryName(countries.last.code)}.',
                            style: _text(AppWrappedCanvas.lead)),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 90),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (final (i, c) in shown.indexed)
                        Padding(
                          padding: EdgeInsets.only(
                              top: i == 0 ? 0 : AppWrappedCanvas.gutter * 1.1),
                          child: Builder(builder: (context) {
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
                                              style: _text(
                                                  AppWrappedCanvas.lead,
                                                  alpha: 1,
                                                  weight: FontWeight.w600))),
                                      Text(_films(c.films),
                                          style: _text(AppWrappedCanvas.body)),
                                    ]),
                                    const SizedBox(height: 10),
                                    FractionallySizedBox(
                                      alignment: Alignment.centerLeft,
                                      widthFactor: c.films / top * grow,
                                      child: Container(
                                        height: 14,
                                        decoration: BoxDecoration(
                                            color: _inkAt(i == 0 ? .95 : .3),
                                            borderRadius:
                                                BorderRadius.circular(7)),
                                      ),
                                    ),
                                  ]),
                            );
                          }),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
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
