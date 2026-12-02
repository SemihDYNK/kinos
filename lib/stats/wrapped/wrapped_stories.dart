part of 'wrapped_slides.dart';

// ---------------------------------------------------------------------------
// Les stories de partage (9:16) : l'image finale d'une diapo, recomposée
// en vertical. Une série : aura de l'acte figée, chiffre géant en haut,
// un objet dessous, Kinos et l'année en pied. À la première personne :
// c'est vous qui les postez.
// ---------------------------------------------------------------------------

const _story = AppWrappedCanvas.story;
const _storyWidth = 1080 - 2 * AppWrappedCanvas.storyInset;

/// Le cadre d'une story : l'aura figée de [tint], les marges, le pied.
class _StoryFrame extends StatelessWidget {
  const _StoryFrame(
      {required this.tint,
      required this.eyebrow,
      required this.children,
      required this.year,
      this.name});
  final Color tint;
  final String eyebrow;
  final List<Widget> children;
  final int year;
  final String? name;

  @override
  Widget build(BuildContext context) => Stack(fit: StackFit.expand, children: [
        WrappedAura(tint: tint, animate: false, seed: eyebrow.hashCode),
        WrappedCanvas(
          size: _story,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
                AppWrappedCanvas.storyInset,
                AppWrappedCanvas.storyTop,
                AppWrappedCanvas.storyInset,
                AppWrappedCanvas.storyBottom),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(eyebrow.toUpperCase(),
                  style: _eyebrowStyle.copyWith(
                      fontSize: 30, letterSpacing: 30 * .3)),
              ...children,
              Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
                const KinosIcon(size: 64),
                const Spacer(),
                Text(
                    [
                      if (name != null && name!.isNotEmpty) name!,
                      'Kinos · Wrapped $year',
                    ].join(' · '),
                    style: _text(26)),
              ]),
            ]),
          ),
        ),
      ]);
}

/// Un espace qui prend sa part de la hauteur libre : le contenu se
/// répartit sur toute la story au lieu de se tasser en haut.
class _Gap extends StatelessWidget {
  const _Gap([this.flex = 2]);
  final int flex;

  @override
  Widget build(BuildContext context) => Expanded(
      flex: flex, child: const SizedBox(height: 40, width: double.infinity));
}

TextStyle _storyLabel() =>
    _eyebrowStyle.copyWith(fontSize: 24, letterSpacing: 24 * .24);

/// Le récap, la story phare : les heures, le top 5, quatre chiffres.
class _RecapStory extends StatelessWidget {
  const _RecapStory({required this.inputs, required this.tint});
  final WrappedInputs inputs;
  final Color tint;

  @override
  Widget build(BuildContext context) {
    final data = inputs.data;
    final stats = data.stats;
    final top = [
      if (data.filmOfYear case final best?) best,
      ...data.runnersUp,
    ].take(5).toList();
    final cells = _recapCells(inputs);
    return _StoryFrame(
      tint: tint,
      year: data.year,
      name: inputs.userName,
      eyebrow: 'Mon année ${data.year}',
      children: [
        const SizedBox(height: 40),
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text(_number(_hours(stats.seconds)), style: _display(330)),
          Text('h', style: _display(120)),
        ]),
        const SizedBox(height: 18),
        Text(
            [
              'devant l\'écran',
              _films(stats.films),
              if (stats.series > 0) _plural(stats.series, 'série', 'séries'),
            ].join(' · '),
            style: _text(36)),
        const _Gap(),
        // Le n° 1 en grand, les quatre suivants en carré à côté.
        if (top.isNotEmpty)
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(
              width: 400,
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _Poster(
                        image: inputs.poster(top.first.event),
                        width: 400,
                        title: top.first.event.title),
                    const SizedBox(height: 16),
                    Row(children: [
                      Text('1', style: _display(64)),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(top.first.event.title,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: _text(28,
                                      alpha: 1, weight: FontWeight.w600)),
                              Text(_starGlyphs(top.first.rating),
                                  style: _text(26)),
                            ]),
                      ),
                    ]),
                  ]),
            ),
            const SizedBox(width: 40),
            Expanded(
              child: Wrap(spacing: 24, runSpacing: 24, children: [
                for (final (i, r) in top.skip(1).indexed)
                  SizedBox(
                    width: 168,
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _Poster(
                              image: inputs.poster(r.event),
                              width: 168,
                              title: r.event.title),
                          const SizedBox(height: 10),
                          Text('${i + 2}  ${r.event.title}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: _text(20, alpha: 1)),
                        ]),
                  ),
              ]),
            ),
          ]),
        const _Gap(),
        Wrap(runSpacing: 60, children: [
          for (final c in cells)
            SizedBox(
              width: _storyWidth / 2,
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(c.label.toUpperCase(), style: _storyLabel()),
                    const SizedBox(height: 10),
                    _Fit(c.value,
                        width: _storyWidth / 2 - 30, style: _display(92)),
                    const SizedBox(height: 6),
                    Text(c.detail, style: _text(26)),
                  ]),
            ),
        ]),
        const _Gap(1),
      ],
    );
  }
}

/// Le temps : les heures en très grand, les tiges des mois.
class _TimeStory extends StatelessWidget {
  const _TimeStory({required this.inputs, required this.tint});
  final WrappedInputs inputs;
  final Color tint;

  @override
  Widget build(BuildContext context) {
    final data = inputs.data;
    final stats = data.stats;
    final peak = stats.busiestBucket;
    final top = stats.buckets.fold(0, math.max);
    return _StoryFrame(
      tint: tint,
      year: data.year,
      name: inputs.userName,
      eyebrow: 'Acte I · Le temps',
      children: [
        const SizedBox(height: 60),
        Text(_number(_hours(stats.seconds)), style: _display(500)),
        const SizedBox(height: 10),
        Text('HEURES DEVANT L\'ÉCRAN',
            style: _text(40).copyWith(letterSpacing: 40 * .4)),
        const _Gap(),
        SizedBox(
          height: 420,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (final (m, v) in stats.buckets.indexed)
                Column(mainAxisSize: MainAxisSize.min, children: [
                  Container(
                    width: m == peak ? 18 : 12,
                    height: top == 0 ? 10 : math.max(10, v / top * 360),
                    decoration: BoxDecoration(
                      color: _inkAt(m == peak ? 1 : .82),
                      borderRadius: BorderRadius.circular(9),
                      boxShadow: [
                        BoxShadow(
                            color: _inkAt(m == peak ? .6 : .25),
                            blurRadius: m == peak ? 40 : 20),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  Text(
                      DateFormat('MMMMM', _locale)
                          .format(DateTime(data.year, m + 1))
                          .toUpperCase(),
                      style: _text(26,
                          alpha: m == peak ? 1 : AppWrappedCanvas.faint)),
                ]),
            ],
          ),
        ),
        const _Gap(),
        FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (peak != null && stats.buckets[peak] > 0)
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(
                      toBeginningOfSentenceCase(DateFormat('MMMM', _locale)
                          .format(DateTime(data.year, peak + 1))),
                      style: _display(84)),
                  Text('mon mois · ${formatHours(stats.buckets[peak])}',
                      style: _text(26)),
                ]),
              if (stats.streak case final streak?) ...[
                const SizedBox(width: 80),
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${streak.days} jours', style: _display(84)),
                  Text('d\'affilée', style: _text(26)),
                ]),
              ],
            ])),
        const _Gap(1),
      ],
    );
  }
}

/// Le film de l'année : son affiche, son titre, sa note.
class _FilmStory extends StatelessWidget {
  const _FilmStory(
      {required this.inputs, required this.best, required this.tint});
  final WrappedInputs inputs;
  final ({ViewingEvent event, int rating}) best;
  final Color tint;

  @override
  Widget build(BuildContext context) {
    final data = inputs.data;
    final rewatched = data.records?.mostSeen?.identity == best.event.identity
        ? data.records!.times
        : null;
    return _StoryFrame(
      tint: tint,
      year: data.year,
      name: inputs.userName,
      eyebrow: 'Mon film de l\'année',
      children: [
        const _Gap(),
        Center(
          child: _Poster(
              image: inputs.poster(best.event),
              width: 660,
              title: best.event.title),
        ),
        const _Gap(),
        Center(
          child: _Fit(best.event.title,
              width: _storyWidth,
              align: Alignment.center,
              style: _display(130)),
        ),
        const SizedBox(height: 18),
        Center(
          child: Text(
              [
                _starGlyphs(best.rating),
                if (rewatched != null) 'revu ${rewatched - 1} fois',
              ].join(' · '),
              style: _text(38)),
        ),
        const _Gap(1),
      ],
    );
  }
}

/// Mon top 5 en tickets : les deux premiers en grand, les trois suivants
/// dessous.
class _CardsStory extends StatelessWidget {
  const _CardsStory(
      {required this.inputs, required this.directing, required this.tint});
  final WrappedInputs inputs;
  final bool directing;
  final Color tint;

  static const _slots = [
    (Offset(20, 0), -2.0, 420.0),
    (Offset(490, 81), 2.0, 380.0),
    (Offset(0, 895), -2.0, 276.0),
    (Offset(312, 895), 1.5, 276.0),
    (Offset(624, 895), -1.5, 276.0),
  ];

  @override
  Widget build(BuildContext context) {
    final data = inputs.data;
    final people =
        (directing ? data.stats.directors : data.stats.actors).take(5).toList();
    return _StoryFrame(
      tint: tint,
      year: data.year,
      name: inputs.userName,
      eyebrow: 'Mon top 5 · ${data.year}',
      children: [
        const SizedBox(height: 14),
        Text(directing ? 'Mes réalisateurs' : 'Mes acteurs',
            style: _display(120)),
        const SizedBox(height: 40),
        Expanded(
          child: Stack(clipBehavior: Clip.none, children: [
            for (final (i, p) in people.indexed)
              Positioned(
                left: _slots[i].$1.dx,
                top: _slots[i].$1.dy,
                child: Transform.rotate(
                  angle: _slots[i].$2 * math.pi / 180,
                  child: _PersonTicket(
                      inputs: inputs,
                      person: p,
                      rank: i + 1,
                      directing: directing,
                      width: _slots[i].$3),
                ),
              ),
          ]),
        ),
        const SizedBox(height: 30),
      ],
    );
  }
}

/// Mon âme sœur : le face-à-face sur le film le plus proche, et le plus
/// gros désaccord en pied.
class _SoulmateStory extends ConsumerWidget {
  const _SoulmateStory(
      {required this.inputs, required this.soulmate, required this.tint});
  final WrappedInputs inputs;
  final WrappedSoulmate soulmate;
  final Color tint;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(letterboxdFriendsAccountProvider).valueOrNull;
    final s = soulmate;
    final films = _SoulmateScene.sequence(s);
    final close = films.first;
    final far = films.length > 1 && films.last.mine != films.last.theirs
        ? films.last
        : null;
    Widget side(String name, String? url, int value) => Column(children: [
          _Avatar(name: name, url: url, size: 120),
          const SizedBox(height: 24),
          Text(_stars(value), style: _display(210)),
          Text(_starGlyphs(value), style: _text(30)),
        ]);
    return _StoryFrame(
      tint: tint,
      year: inputs.data.year,
      name: inputs.userName,
      eyebrow: 'Mon âme sœur cinéphile',
      children: [
        const SizedBox(height: 40),
        _Fit(s.friend.name.toUpperCase(),
            width: _storyWidth, style: _display(200)),
        const SizedBox(height: 20),
        Text.rich(
            TextSpan(children: [
              TextSpan(
                  text: '${_SoulmateScene.agreement(s)} %',
                  style: _display(64)),
              TextSpan(
                  text: ' d\'accord sur '
                      '${_plural(s.shared.length, 'film commun', 'films communs')}'),
            ]),
            style: _text(38)),
        const _Gap(),
        Row(children: [
          Expanded(
              child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child:
                      side(me?.username ?? 'Moi', me?.avatarUrl, close.mine))),
          _Poster(
              image: inputs.poster(close.film),
              width: 400,
              title: close.film.title),
          Expanded(
              child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child:
                      side(s.friend.name, s.friend.avatarUrl, close.theirs))),
        ]),
        const SizedBox(height: 34),
        Center(
          child: Text.rich(
              TextSpan(children: [
                TextSpan(text: '${close.film.title} · '),
                TextSpan(
                    text: close.mine == close.theirs
                        ? 'pile la même note'
                        : 'à ${_stars((close.mine - close.theirs).abs())} étoile près',
                    style: _text(32, alpha: 1, weight: FontWeight.w600)),
              ]),
              style: _text(32)),
        ),
        const _Gap(),
        if (far != null) ...[
          Container(height: 2, color: _inkAt(.14)),
          const SizedBox(height: 50),
          Row(children: [
            _Poster(
                image: inputs.poster(far.film),
                width: 110,
                title: far.film.title),
            const SizedBox(width: 30),
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('LE SEUL DÉSACCORD', style: _storyLabel()),
                    const SizedBox(height: 8),
                    _Fit(far.film.title, width: 700, style: _display(64)),
                    const SizedBox(height: 8),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text.rich(TextSpan(children: [
                        TextSpan(text: _stars(far.mine), style: _display(80)),
                        TextSpan(text: '  contre  ', style: _text(40)),
                        TextSpan(text: _stars(far.theirs), style: _display(80)),
                      ])),
                    ),
                  ]),
            ),
          ]),
        ],
        const _Gap(1),
      ],
    );
  }
}

/// Mes séries : la série de l'année en grande affiche, auréolée de sa
/// teinte ; mes épisodes et mes séries en deux chiffres ; puis les
/// suivantes, chacune avec son affiche et ses épisodes en pastilles de sa
/// couleur.
class _SeriesStory extends StatelessWidget {
  const _SeriesStory({required this.inputs, required this.tint});
  final WrappedInputs inputs;
  final Color tint;

  /// La teinte d'une série, éclaircie pour ses pastilles.
  Color _pill(String name) {
    final hsl = HSLColor.fromColor(inputs.seriesTint(name));
    return hsl
        .withSaturation(math.min(.7, hsl.saturation + .2))
        .withLightness(.66)
        .toColor();
  }

  @override
  Widget build(BuildContext context) {
    final data = inputs.data;
    final stats = data.stats;
    final show = data.series.first;
    final rest = data.series.skip(1).take(4).toList();
    final most = rest.map((s) => s.episodes.length).fold(1, math.max);
    final marathon = data.marathon;
    final glow = _pill(show.name);
    return _StoryFrame(
      tint: tint,
      year: data.year,
      name: inputs.userName,
      eyebrow: 'Mes séries ${data.year}',
      children: [
        const _Gap(1),
        Center(
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius:
                  BorderRadius.circular(AppWrappedCanvas.posterRadius),
              boxShadow: [
                BoxShadow(
                    color: glow.withValues(alpha: .45),
                    blurRadius: 120,
                    spreadRadius: 10),
              ],
            ),
            child: _Poster(
                image: inputs.seriesPoster(show.name),
                width: rest.isEmpty ? 460 : 360,
                title: show.name),
          ),
        ),
        const SizedBox(height: 36),
        Center(child: Text('SÉRIE DE L\'ANNÉE', style: _storyLabel())),
        const SizedBox(height: 8),
        Center(
          child: _Fit(show.name,
              width: _storyWidth,
              align: Alignment.center,
              style: _display(104)),
        ),
        const SizedBox(height: 8),
        Center(
          child: Text(
              [
                _plural(show.episodes.length, 'épisode', 'épisodes'),
                if (marathon != null && marathon.series == show.name)
                  '${marathon.episodes} d\'affilée',
              ].join(' · '),
              style: _text(32, alpha: 1)),
        ),
        const _Gap(1),
        Row(children: [
          for (final (value, label) in [
            (stats.episodes, stats.episodes > 1 ? 'épisodes' : 'épisode'),
            (stats.series, stats.series > 1 ? 'séries' : 'série'),
          ])
            Expanded(
              child: Column(children: [
                Text(_number(value), style: _display(170)),
                Text(label.toUpperCase(), style: _storyLabel()),
              ]),
            ),
        ]),
        if (rest.isNotEmpty) ...[
          const _Gap(1),
          for (final (r, s) in rest.indexed) ...[
            if (r > 0) const SizedBox(height: 22),
            Row(children: [
              _Poster(
                  image: inputs.seriesPoster(s.name), width: 76, title: s.name),
              const SizedBox(width: 28),
              Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        Expanded(
                          child: Text(s.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style:
                                  _text(32, alpha: 1, weight: FontWeight.w600)),
                        ),
                        const SizedBox(width: 16),
                        Text('${s.episodes.length}', style: _display(44)),
                      ]),
                      const SizedBox(height: 12),
                      SizedBox(
                        height: 30,
                        width: double.infinity,
                        child: CustomPaint(
                            painter: _PillsPainter(
                                count: s.episodes.length,
                                most: most,
                                color: _pill(s.name))),
                      ),
                    ]),
              ),
            ]),
          ],
        ],
        const SizedBox(height: 40),
      ],
    );
  }
}

/// Des épisodes en pastilles : [count] sur une ligne calibrée pour [most].
class _PillsPainter extends CustomPainter {
  const _PillsPainter(
      {required this.count, required this.most, required this.color});
  final int count;
  final int most;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final step = math.min(44.0, size.width / most);
    final width = (step * .62).clamp(2.0, 26.0);
    final paint = Paint()..color = color;
    for (var k = 0; k < count; k++) {
      canvas.drawRRect(
          RRect.fromRectAndRadius(
              Rect.fromLTWH(k * step, 0, width, size.height),
              Radius.circular(width / 2)),
          paint);
    }
  }

  @override
  bool shouldRepaint(_PillsPainter old) =>
      old.count != count || old.most != most || old.color != color;
}

/// Mon profil de spectateur : son ticket en grand, l'affiche en haut, et
/// mes trois genres dessous.
class _ProfileStory extends StatelessWidget {
  const _ProfileStory({required this.inputs, required this.tint});
  final WrappedInputs inputs;
  final Color tint;

  @override
  Widget build(BuildContext context) {
    final data = inputs.data;
    final genres = data.stats.genres.take(3).map((g) => g.name).toList();
    return _StoryFrame(
      tint: tint,
      year: data.year,
      name: inputs.userName,
      eyebrow: 'Mon profil de spectateur · ${data.year}',
      children: [
        const _Gap(1),
        Center(
          child: Transform.rotate(
            angle: -1.5 * math.pi / 180,
            child: _ProfileTicket(
                inputs: inputs, profile: data.profile, width: 620),
          ),
        ),
        const _Gap(1),
        if (genres.isNotEmpty)
          Center(
            child: _Fit(genres.join(' · ').toUpperCase(),
                width: _storyWidth,
                align: Alignment.center,
                style: _display(56, color: _inkAt(.8))),
          ),
        const SizedBox(height: 40),
      ],
    );
  }
}

/// Les stories d'une année, dans l'ordre : le récap d'abord.
List<WrappedPage> wrappedStoryPages(WrappedInputs w) {
  final data = w.data;
  final stats = data.stats;
  final films = {for (final e in data.timeline) e.identity: e}.values;
  final best = data.filmOfYear;
  final youTint = w.tint(best?.event ?? films.firstOrNull);
  final timeTint = w.tint(data.timeline
          .where((e) => e.knowsMonth && e.at.month - 1 == stats.busiestBucket)
          .firstOrNull ??
      films.firstOrNull);
  final tasteTint = w.tint(data.genreFilms.firstOrNull ?? films.firstOrNull);
  WrappedPage page(String file, Widget Function(BuildContext) builder) =>
      WrappedPage(
          file: file, seconds: AppWrapped.recap, story: true, builder: builder);
  return [
    page('story-1-recap', (_) => _RecapStory(inputs: w, tint: youTint)),
    if (stats.seconds > 0)
      page('story-2-le-temps', (_) => _TimeStory(inputs: w, tint: timeTint)),
    if (best != null)
      page('story-3-film-de-l-annee',
          (_) => _FilmStory(inputs: w, best: best, tint: w.tint(best.event))),
    if (stats.directors.isNotEmpty)
      page('story-4-mes-realisateurs',
          (_) => _CardsStory(inputs: w, directing: true, tint: tasteTint)),
    if (stats.actors.isNotEmpty)
      page('story-5-mes-acteurs',
          (_) => _CardsStory(inputs: w, directing: false, tint: tasteTint)),
    if (data.soulmate case final s? when s.shared.isNotEmpty)
      page('story-6-ame-soeur',
          (_) => _SoulmateStory(inputs: w, soulmate: s, tint: youTint)),
    if (data.series.isNotEmpty)
      page(
          'story-7-mes-series',
          (_) => _SeriesStory(
              inputs: w, tint: w.seriesTint(data.series.first.name))),
    if (stats.films + stats.episodes > 0)
      page(
          'story-8-mon-profil', (_) => _ProfileStory(inputs: w, tint: youTint)),
  ];
}

/// Les pages d'un export : les stories (9:16) et les diapos (16:9).
List<WrappedPage> wrappedExportPages(
  WrappedInputs w,
  List<WrappedSlide> slides, {
  required bool stories,
  required bool screens,
}) =>
    [
      if (stories) ...wrappedStoryPages(w),
      if (screens)
        for (final (i, slide) in slides.indexed)
          WrappedPage(
              file: 'diapo-${(i + 1).toString().padLeft(2, '0')}-${slide.id}',
              seconds: slide.seconds,
              builder: (_) => WrappedSlideStill(slide)),
    ];
