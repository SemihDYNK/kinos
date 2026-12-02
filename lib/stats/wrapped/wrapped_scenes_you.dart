part of 'wrapped_slides.dart';

// ---------------------------------------------------------------------------
// Acte IV : vous. Puis depuis toujours, et le récap.
// ---------------------------------------------------------------------------

/// Votre profil de spectateur, en carte à collectionner : son emblème,
/// son titre, sa phrase et ses faits, sur le verre des cartes des fidèles ;
/// vos genres en nuage à côté.
class _ProfileScene extends StatelessWidget {
  const _ProfileScene(
      {required this.profile, required this.genres, required this.year});
  final WrappedProfile profile;
  final int year;

  /// Les genres de l'année, en nuage autour de la carte.
  final List<Ranked> genres;

  static IconData emblem(String id) => switch (id) {
        'night' => Icons.nightlight_round,
        'weekend' => Icons.weekend_rounded,
        'binge' => Icons.bolt_rounded,
        'series' => Icons.live_tv_rounded,
        'explorer' => Icons.explore_rounded,
        'world' => Icons.public_rounded,
        'classic' => Icons.history_rounded,
        'faithful' => Icons.repeat_rounded,
        _ => Icons.local_movies_rounded,
      };

  @override
  Widget build(BuildContext context) {
    final shown = genres.take(19).toList();
    final top = shown.isEmpty ? 1 : shown.first.count;
    return _Scene(children: [
      const Positioned(
        left: AppWrappedCanvas.inset,
        top: 92,
        child: _Eyebrow('Votre profil de spectateur'),
      ),
      Positioned(
        left: AppWrappedCanvas.inset + 20,
        top: 150,
        child: _Dealt(
          at: .2,
          angle: -3,
          lifted: false,
          child: _CardFrame(
            width: 420,
            height: 620,
            rank: 'PROFIL',
            year: year,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AspectRatio(
                  aspectRatio: 1.3,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(18),
                      gradient: RadialGradient(
                        center: const Alignment(-.3, -.4),
                        radius: 1.1,
                        colors: [_inkAt(.16), _inkAt(.03)],
                      ),
                    ),
                    child: Center(
                      child: WrappedRise(
                        at: .7,
                        child: Icon(emblem(profile.id),
                            size: 140, color: _inkAt(.9)),
                      ),
                    ),
                  ),
                ),
                const Spacer(),
                _Fit(profile.title, width: 330, style: _display(68)),
                const SizedBox(height: 10),
                Text(profile.line,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: _text(AppWrappedCanvas.body, alpha: 1)),
                Container(
                    height: 1,
                    margin: const EdgeInsets.symmetric(vertical: 14),
                    color: _inkAt(.16)),
                for (final fact in profile.facts.take(2))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text(fact,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: _text(AppWrappedCanvas.caption)),
                  ),
              ],
            ),
          ),
        ),
      ),
      if (shown.isNotEmpty)
        Positioned(
          right: AppWrappedCanvas.inset,
          top: 150,
          bottom: 110,
          width: 760,
          child: Center(
            child: Wrap(
              alignment: WrapAlignment.end,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 22,
              runSpacing: 6,
              children: [
                for (final (i, g) in shown.indexed)
                  WrappedRise(
                    at: .9 + i * .05,
                    child: Text(g.name.toUpperCase(),
                        style: _display(30 + 62 * g.count / top,
                            color: _inkAt(
                                i == 0 ? .9 : .18 + .4 * g.count / top))),
                  ),
              ],
            ),
          ),
        ),
    ]);
  }
}

/// Le cadre d'une carte à collectionner : verre graphite, liseré clair,
/// lueur de la teinte en bas, et sa tranche verticale.
class _CardFrame extends StatelessWidget {
  const _CardFrame(
      {required this.width,
      required this.height,
      required this.rank,
      required this.year,
      required this.child});
  final double width;
  final double height;
  final String rank;
  final int year;
  final Widget child;

  @override
  Widget build(BuildContext context) {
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
        painter: const MaterialLight(radius),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 22, 14, 20),
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(child: child),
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
                        child: Text(rank, style: _display(22))),
                    RotatedBox(
                        quarterTurns: 1,
                        child: Text('KINOS · WRAPPED $year',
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

/// L'âme sœur : un film commun à la fois, vos deux notes en très grand de
/// part et d'autre de son affiche, jusqu'au plus gros désaccord.
class _SoulmateScene extends ConsumerWidget {
  const _SoulmateScene({required this.inputs, required this.soulmate});
  final WrappedInputs inputs;
  final WrappedSoulmate soulmate;

  /// Les films du face-à-face : les plus proches d'abord, le plus grand
  /// écart en dernier.
  static List<SharedRating> sequence(WrappedSoulmate s) {
    final sorted = [...s.shared]..sort((a, b) =>
        (a.mine - a.theirs).abs().compareTo((b.mine - b.theirs).abs()));
    if (sorted.length <= 5) return sorted;
    return [...sorted.take(4), sorted.last];
  }

  /// La part des films communs notés à une demi-étoile près.
  static int agreement(WrappedSoulmate s) => s.shared.isEmpty
      ? 0
      : (s.shared.where((r) => (r.mine - r.theirs).abs() <= 1).length /
              s.shared.length *
              100)
          .round();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(letterboxdFriendsAccountProvider).valueOrNull;
    final s = soulmate;
    final films = sequence(s);
    if (films.isEmpty) return const _Scene(children: []);
    const start = 1.2, step = 1.7;
    final motion = WrappedClock.motionOf(context);
    final seconds = WrappedClock.seconds(context);
    final index = motion
        ? ((seconds - start) / step).floor().clamp(0, films.length - 1)
        : films.length - 1;
    final shown = films[index];
    final last = index == films.length - 1;
    final gap = (shown.mine - shown.theirs).abs();
    final verdict = gap == 0
        ? 'Pile la même note'
        : last && films.length > 1
            ? 'Le plus gros désaccord · ${_stars(gap)} ${gap >= 4 ? 'étoiles' : 'étoile'} d\'écart'
            : 'À ${_stars(gap)} étoile près';
    final swapDuration = motion
        ? AppWrappedCanvas.exit + const Duration(milliseconds: 240)
        : Duration.zero;
    Widget fade(Widget child) => AnimatedSwitcher(
          duration: swapDuration,
          switchInCurve: AppMotion.swapIn,
          switchOutCurve: AppMotion.swapOut,
          child: KeyedSubtree(key: ValueKey(index), child: child),
        );
    return _Scene(children: [
      Positioned(
        left: 0,
        right: 0,
        top: 76,
        child: Column(children: [
          const _Eyebrow('Votre âme sœur cinéphile'),
          const SizedBox(height: 10),
          WrappedRise(
            at: .1,
            child: Text.rich(
                TextSpan(children: [
                  TextSpan(
                      text: s.friend.name,
                      style: _text(AppWrappedCanvas.lead + 4,
                          alpha: 1, weight: FontWeight.w600)),
                  TextSpan(
                      text: ' · ${agreement(s)} % d\'accord sur '
                          '${_plural(s.shared.length, 'film commun', 'films communs')}'),
                ]),
                style: _text(AppWrappedCanvas.lead)),
          ),
        ]),
      ),
      Positioned(
        left: 60,
        top: 230,
        child: WrappedRise(
          at: .3,
          child: (_FaceSide(
              label: 'Vous',
              value: _stars(shown.mine),
              rolling: shown.mine,
              glyphs: _starGlyphs(shown.mine),
              avatar: _Avatar(
                  name: me?.username ?? 'V', url: me?.avatarUrl, size: 64))),
        ),
      ),
      Positioned(
        right: 60,
        top: 230,
        child: WrappedRise(
          at: .45,
          child: (_FaceSide(
              label: s.friend.name,
              value: _stars(shown.theirs),
              rolling: shown.theirs,
              glyphs: _starGlyphs(shown.theirs),
              avatar: _Avatar(
                  name: s.friend.name, url: s.friend.avatarUrl, size: 64))),
        ),
      ),
      Positioned(
        left: 0,
        right: 0,
        top: 200,
        child: WrappedRise(
          at: .1,
          // Un carrousel : les affiches défilent de droite à gauche, la
          // courante au centre, ses voisines plus petites et éteintes.
          child: Column(children: [
            SizedBox(
              height: 390,
              child: TweenAnimationBuilder<double>(
                tween: Tween(end: index.toDouble()),
                duration:
                    motion ? const Duration(milliseconds: 650) : Duration.zero,
                curve: AppWrappedCanvas.riseCurve,
                builder: (context, at, _) => Stack(
                  clipBehavior: Clip.none,
                  alignment: Alignment.topCenter,
                  children: [
                    for (final (k, r) in films.indexed)
                      if ((k - at).abs() < 1.6)
                        Transform.translate(
                          offset: Offset((k - at) * 215, 0),
                          child: Transform.scale(
                            alignment: Alignment.topCenter,
                            scale: 1 - .42 * math.min(1, (k - at).abs()),
                            child: Opacity(
                              opacity: 1 -
                                  .7 * math.min(1.0, (k - at).abs()) -
                                  .3 * math.max(0.0, (k - at).abs() - 1) / .6,
                              child: _Poster(
                                  image: inputs.poster(r.film),
                                  width: 260,
                                  title: r.film.title),
                            ),
                          ),
                        ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 18),
            fade(_Fit(shown.film.title,
                width: 420,
                align: Alignment.center,
                style: _text(AppWrappedCanvas.body,
                    alpha: 1, weight: FontWeight.w600))),
          ]),
        ),
      ),
      Positioned(
        left: 0,
        right: 0,
        bottom: 150,
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          for (var i = 0; i < films.length; i++)
            AnimatedContainer(
              duration:
                  motion ? const Duration(milliseconds: 300) : Duration.zero,
              margin: const EdgeInsets.symmetric(horizontal: 4),
              width: i == index ? 24 : 8,
              height: 8,
              decoration: BoxDecoration(
                  color: _inkAt(i == index ? 1 : .25),
                  borderRadius: BorderRadius.circular(4)),
            ),
        ]),
      ),
      Positioned(
        left: 0,
        right: 0,
        bottom: 96,
        child: fade(Text(verdict,
            textAlign: TextAlign.center,
            style: _text(AppWrappedCanvas.body,
                alpha: last ? 1 : AppWrappedCanvas.dim))),
      ),
    ]);
  }
}

/// Pour l'an prochain : trois films de la bibliothèque à voir.
class _NextYearScene extends StatelessWidget {
  const _NextYearScene({required this.inputs});
  final WrappedInputs inputs;

  @override
  Widget build(BuildContext context) => _Scene(children: [
        _Centered(children: [
          _Eyebrow('Pour ${inputs.data.year + 1}'),
          const SizedBox(height: 10),
          WrappedRise(
              at: .1,
              child: Text('Par où commencer',
                  style: _display(AppWrappedCanvas.mid))),
          const SizedBox(height: 44),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            for (final (i, pick) in inputs.nextYear.take(3).indexed) ...[
              if (i > 0) const SizedBox(width: 60),
              WrappedRise(
                at: .4 + i * .15,
                child: SizedBox(
                  width: 230,
                  child: Column(children: [
                    _Poster(image: pick.poster, width: 230, title: pick.title),
                    const SizedBox(height: 16),
                    _Fit(pick.title,
                        width: 230,
                        align: Alignment.center,
                        style: _text(AppWrappedCanvas.body,
                            alpha: 1, weight: FontWeight.w600)),
                    if (pick.year != null)
                      Text('${pick.year}',
                          style: _text(AppWrappedCanvas.caption)),
                  ]),
                ),
              ),
            ],
          ]),
          const SizedBox(height: 34),
          WrappedRise(
            at: 1,
            child: Text(
                'Pas encore vus, dans votre bibliothèque, choisis d\'après vos goûts.',
                style: _text(AppWrappedCanvas.body)),
          ),
        ]),
      ]);
}

/// Le film de l'année, à deviner : trois affiches floutées, un clic sur
/// l'une révèle la bonne (seule au bout de quelques secondes, pour la
/// lecture automatique et le clavier).
class _FilmOfYearScene extends StatefulWidget {
  const _FilmOfYearScene({required this.inputs, required this.best});
  final WrappedInputs inputs;
  final ({ViewingEvent event, int rating}) best;

  @override
  State<_FilmOfYearScene> createState() => _FilmOfYearSceneState();
}

class _FilmOfYearSceneState extends State<_FilmOfYearScene> {
  bool _revealed = false;

  static const _autoReveal = 4.5;

  @override
  Widget build(BuildContext context) {
    final w = widget.inputs;
    final best = widget.best.event;
    // Les deux suivants, affiche ou non : floutés, ils se valent.
    final others = [for (final r in w.data.runnersUp) r.event].take(2).toList();
    // Le gagnant n'est pas toujours au milieu : sa place dépend de l'année.
    final candidates = [...others]
      ..insert(w.data.year % (others.length + 1), best);
    final motion = WrappedClock.motionOf(context);
    final seconds = WrappedClock.seconds(context);
    final revealed = _revealed || !motion || seconds >= _autoReveal;
    final rated = w.data.stats.ratings.fold(0, (a, b) => a + b);
    return _Scene(children: [
      _Centered(children: [
        const _Eyebrow('Votre film de l\'année'),
        const SizedBox(height: 14),
        WrappedRise(
          at: .15,
          child: AnimatedSwitcher(
            duration: motion
                ? AppWrappedCanvas.exit + const Duration(milliseconds: 240)
                : Duration.zero,
            switchInCurve: AppMotion.swapIn,
            switchOutCurve: AppMotion.swapOut,
            child: revealed
                ? _Fit(best.title,
                    key: const ValueKey('title'),
                    width: 1300,
                    align: Alignment.center,
                    style: _display(AppWrappedCanvas.mid))
                : Text('Lequel ?',
                    key: const ValueKey('ask'),
                    style: _display(AppWrappedCanvas.mid)),
          ),
        ),
        const SizedBox(height: 40),
        WrappedRise(
          at: .3,
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            for (final (i, e) in candidates.indexed) ...[
              if (i > 0) const SizedBox(width: 40),
              _Guess(
                image: w.poster(e),
                title: e.title,
                winner: e == best,
                revealed: revealed,
                bob: motion
                    ? math.sin(seconds * 2 * math.pi / 3.2 + i * 1.1)
                    : 0,
                onTap: () => setState(() => _revealed = true),
              ),
            ],
          ]),
        ),
        const SizedBox(height: 34),
        AnimatedOpacity(
          opacity: revealed ? 1 : 0,
          duration: motion ? const Duration(milliseconds: 500) : Duration.zero,
          child: Text(
              '${_starGlyphs(widget.best.rating)} · parmi ${_plural(rated, 'film noté', 'films notés')}',
              style: _text(AppWrappedCanvas.lead, alpha: 1)),
        ),
      ]),
    ]);
  }
}

/// Une affiche à deviner : floutée, puis nette pour la bonne, éteinte
/// pour les autres.
class _Guess extends StatelessWidget {
  const _Guess(
      {required this.image,
      required this.title,
      required this.winner,
      required this.revealed,
      required this.bob,
      required this.onTap});
  final ImageData? image;
  final String title;
  final bool winner;
  final bool revealed;
  final double bob;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    const width = 250.0;
    final motion = WrappedClock.motionOf(context);
    final duration = motion ? const Duration(milliseconds: 700) : Duration.zero;
    return Transform.translate(
      offset: Offset(0, revealed ? 0 : bob * AppWrappedCanvas.fanBob),
      child: AnimatedScale(
        scale: !revealed
            ? 1
            : winner
                ? 1.12
                : .9,
        duration: duration,
        curve: AppWrappedCanvas.riseCurve,
        child: AnimatedOpacity(
          opacity: !revealed || winner ? 1 : .25,
          duration: duration,
          child: Semantics(
            button: !revealed,
            label: revealed ? title : 'Révéler cette affiche',
            child: MouseRegion(
              cursor: revealed ? MouseCursor.defer : SystemMouseCursors.click,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: revealed ? null : onTap,
                child: TweenAnimationBuilder<double>(
                  tween: Tween(end: !revealed || !winner ? 22 : 0),
                  duration: duration,
                  curve: AppWrappedCanvas.riseCurve,
                  builder: (context, blur, child) => ClipRRect(
                    borderRadius:
                        BorderRadius.circular(AppWrappedCanvas.posterRadius),
                    child: ImageFiltered(
                      enabled: blur > .5,
                      imageFilter: ui.ImageFilter.blur(
                          sigmaX: blur, sigmaY: blur, tileMode: TileMode.decal),
                      child: ColorFiltered(
                        colorFilter: ColorFilter.matrix(
                            revealed && !winner ? _gray : _identity),
                        child: child,
                      ),
                    ),
                  ),
                  child: _Poster(image: image, width: width, title: title),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  static const _identity = <double>[
    1, 0, 0, 0, 0, //
    0, 1, 0, 0, 0, //
    0, 0, 1, 0, 0, //
    0, 0, 0, 1, 0,
  ];
  static const _gray = <double>[
    .33, .33, .33, 0, 0, //
    .33, .33, .33, 0, 0, //
    .33, .33, .33, 0, 0, //
    0, 0, 0, 1, 0,
  ];
}

/// Depuis toujours : une colonne par année, un carré par film ; l'année
/// du Wrapped en blanc, l'année record mise en avant.
class _EverScene extends StatelessWidget {
  const _EverScene({required this.year, required this.ever});
  final int year;
  final WrappedEver ever;

  @override
  Widget build(BuildContext context) {
    final years = ever.years;
    final record = years.fold(years.first, (a, b) => b.films > a.films ? b : a);
    final column = math.min(180.0, 1300 / years.length);
    final square =
        _Squares.sizeFor(years.fold(1, (m, y) => math.max(m, y.films)));
    final perRow = _Squares.perRowIn(column - 12, square);
    final few = years.length <= 6;
    final spanYears = year - years.first.year + 1;
    final first = ever.first;
    return _Scene(children: [
      Positioned(
        left: AppWrappedCanvas.inset,
        top: 92,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const _Eyebrow('Depuis toujours'),
          const SizedBox(height: 12),
          WrappedRise(
            at: .1,
            child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              WrappedCount(
                  value: ever.films,
                  at: .2,
                  format: (v) => _number(v),
                  style: _display(AppWrappedCanvas.mid * 1.15)),
              const SizedBox(width: 16),
              Text('films', style: _display(AppWrappedCanvas.mid * 1.15)),
            ]),
          ),
          if (ever.episodes > 0) ...[
            const SizedBox(height: 14),
            WrappedRise(
              at: .3,
              child: Text(
                  'et ${_plural(ever.episodes, 'épisode', 'épisodes')} de '
                  '${_plural(ever.series, 'série', 'séries')}',
                  style: _text(AppWrappedCanvas.lead)),
            ),
          ],
        ]),
      ),
      Positioned(
        right: AppWrappedCanvas.inset,
        top: 120,
        child: WrappedRise(
          at: .2,
          child: Row(children: [
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text('${_number(_hours(ever.seconds))} h',
                  style: _display(AppWrappedCanvas.stat)),
              Text('à l\'écran', style: _text(AppWrappedCanvas.caption)),
            ]),
            const SizedBox(width: 70),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text(_plural(spanYears, 'an', 'ans'),
                  style: _display(AppWrappedCanvas.stat)),
              Text('de journal', style: _text(AppWrappedCanvas.caption)),
            ]),
          ]),
        ),
      ),
      Positioned(
        left: 150,
        right: 150,
        bottom: 120,
        child: Row(
          mainAxisAlignment:
              few ? MainAxisAlignment.center : MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (final (k, y) in years.indexed) ...[
              if (few && k > 0) const SizedBox(width: 70),
              SizedBox(
                width: column,
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  if (y.year == record.year ||
                      y.year == year ||
                      (k == 0 && first != null))
                    WrappedRise(
                      at: 1 + k * .22,
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Text.rich(
                            TextSpan(children: [
                              TextSpan(
                                  text: y.year == year
                                      ? 'Cette année'
                                      : y.year == record.year
                                          ? 'Votre année record'
                                          : 'Premier film noté',
                                  style: _text(16, alpha: 1)),
                              if (y.year != year &&
                                  y.year != record.year &&
                                  first != null)
                                TextSpan(
                                    text:
                                        '\n${first.title} · ${DateFormat('d MMM', _locale).format(first.at)}'),
                            ]),
                            textAlign: TextAlign.center,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: _text(14)),
                      ),
                    ),
                  _Squares(
                      count: y.films,
                      at: .4 + k * .22,
                      perRow: perRow,
                      square: square,
                      alpha: y.year == year
                          ? 1
                          : y.year == record.year
                              ? .5
                              : .28),
                  const SizedBox(height: 14),
                  Text('${y.films}', style: _text(18)),
                  if (y.episodes > 0)
                    Text('+ ${y.episodes} ép.',
                        style: _text(14, alpha: AppWrappedCanvas.faint)),
                  Text('${y.year}',
                      style: _display(30,
                          color: _inkAt(
                              y.year == year ? 1 : AppWrappedCanvas.dim))),
                ]),
              ),
            ],
          ],
        ),
      ),
    ]);
  }
}

/// Le récap, page finale : le film et la série de l'année en vedette,
/// en grandes affiches ; à côté, les heures, quatre chiffres et la suite
/// du top.
class _RecapScene extends StatelessWidget {
  const _RecapScene({required this.inputs});
  final WrappedInputs inputs;

  @override
  Widget build(BuildContext context) {
    final data = inputs.data;
    final stats = data.stats;
    final best = data.filmOfYear;
    final show = data.series.firstOrNull;
    final cells = _recapCells(inputs);
    Widget feature(String label, ImageData? image, String title, String detail,
            double width, double at) =>
        WrappedRise(
          at: at,
          child: SizedBox(
            width: width,
            child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _Poster(image: image, width: width, title: title),
                  const SizedBox(height: 18),
                  Text(label.toUpperCase(),
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.fade,
                      style: _eyebrowStyle.copyWith(
                          fontSize: 14, letterSpacing: 14 * .28)),
                  const SizedBox(height: 6),
                  _Fit(title, width: width, style: _display(44)),
                  Text(detail, style: _text(AppWrappedCanvas.body)),
                ]),
          ),
        );
    return _Scene(children: [
      Positioned(
        left: AppWrappedCanvas.inset,
        top: 0,
        bottom: 0,
        child: Center(
          child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            if (best != null)
              feature('Film de l\'année', inputs.poster(best.event),
                  best.event.title, _starGlyphs(best.rating), 280, .1),
            if (best != null && show != null) const SizedBox(width: 34),
            if (show != null)
              feature(
                  'Série de l\'année',
                  inputs.seriesPoster(show.name),
                  show.name,
                  _plural(show.episodes.length, 'épisode', 'épisodes'),
                  best == null ? 280 : 200,
                  .25),
          ]),
        ),
      ),
      Positioned(
        right: AppWrappedCanvas.inset,
        top: 0,
        bottom: 0,
        width: 640,
        child: _Block(
          width: 640,
          alignment: Alignment.centerRight,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _Eyebrow('Votre année ${data.year}', at: .3),
              const SizedBox(height: 10),
              WrappedRise(
                at: .4,
                child:
                    Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Text(_number(_hours(stats.seconds)),
                      style: _display(AppWrappedCanvas.large)),
                  Text('h', style: _display(AppWrappedCanvas.mid)),
                ]),
              ),
              const SizedBox(height: 8),
              WrappedRise(
                at: .5,
                child: Text(
                    [
                      'devant l\'écran',
                      _films(stats.films),
                      if (stats.series > 0)
                        _plural(stats.series, 'série', 'séries'),
                    ].join(' · '),
                    style: _text(AppWrappedCanvas.lead)),
              ),
              const SizedBox(height: 44),
              Wrap(spacing: 40, runSpacing: 26, children: [
                for (final (i, c) in cells.indexed)
                  WrappedRise(
                    at: .8 + i * .1,
                    child: SizedBox(
                      width: 280,
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(c.label.toUpperCase(), style: _eyebrowStyle),
                            const SizedBox(height: 6),
                            _Fit(c.value,
                                width: 280,
                                style: _display(AppWrappedCanvas.stat)),
                            Text(c.detail,
                                style: _text(AppWrappedCanvas.caption)),
                          ]),
                    ),
                  ),
              ]),
              if (data.runnersUp.isNotEmpty) ...[
                const SizedBox(height: 40),
                WrappedRise(
                  at: 1.3,
                  child: Text.rich(
                      TextSpan(children: [
                        TextSpan(text: 'ET AUSSI  ', style: _eyebrowStyle),
                        for (final (i, r) in data.runnersUp.take(4).indexed)
                          TextSpan(
                              text: '${i > 0 ? ' · ' : ''}${r.event.title}'),
                      ]),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: _text(AppWrappedCanvas.body, alpha: 1)),
                ),
              ],
            ],
          ),
        ),
      ),
    ]);
  }
}

/// Les quatre chiffres du récap : genre, réalisateur, acteur, et l'âme
/// sœur (ou la série de l'année).
List<({String label, String value, String detail})> _recapCells(
    WrappedInputs w) {
  final data = w.data;
  final stats = data.stats;
  String last(String name) => name.split(' ').last.toUpperCase();
  return [
    if (stats.genres.firstOrNull case final g?)
      (label: 'Genre', value: g.name.toUpperCase(), detail: _films(g.count)),
    if (stats.directors.firstOrNull case final d?)
      (label: 'Réalisateur', value: last(d.name), detail: _films(d.count)),
    if (stats.actors.firstOrNull case final a?)
      (label: 'Acteur', value: last(a.name), detail: _films(a.count)),
    if (data.soulmate case final s?)
      (
        label: 'Âme sœur',
        value: s.friend.name.toUpperCase(),
        detail: '${_SoulmateScene.agreement(s)} % d\'accord'
      )
    else if (data.series.firstOrNull case final s?)
      (
        label: 'Série',
        value: s.name.toUpperCase(),
        detail: _plural(s.episodes.length, 'épisode', 'épisodes')
      ),
  ];
}
