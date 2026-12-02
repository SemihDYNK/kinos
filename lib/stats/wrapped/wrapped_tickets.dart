part of 'wrapped_slides.dart';

// ---------------------------------------------------------------------------
// Les tickets : vos fidèles et votre profil, en billets verticaux de verre
// teinté. Une seule plaque : le haut montre l'image, une perforation entre
// deux encoches, puis le talon. Tout est composé à une taille de dessin fixe,
// puis mis à l'échelle.
// ---------------------------------------------------------------------------

/// Le contour d'un ticket : coins arrondis et une encoche de chaque côté, à
/// la hauteur [cut] de la perforation.
Path _ticketPath(Size size, double cut,
    {double radius = 16, double notch = 12}) {
  final body = Path()
    ..addRRect(
        RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radius)));
  final notches = Path()
    ..addOval(Rect.fromCircle(center: Offset(0, cut), radius: notch))
    ..addOval(Rect.fromCircle(center: Offset(size.width, cut), radius: notch));
  return Path.combine(PathOperation.difference, body, notches);
}

class _TicketClip extends CustomClipper<Path> {
  const _TicketClip(this.cut);
  final double cut;

  @override
  Path getClip(Size size) => _ticketPath(size, cut);

  @override
  bool shouldReclip(_TicketClip old) => old.cut != cut;
}

/// L'ombre portée du ticket, sous sa découpe.
class _TicketShadow extends CustomPainter {
  const _TicketShadow(this.cut);
  final double cut;

  @override
  void paint(Canvas canvas, Size size) => canvas.drawPath(
      _ticketPath(size, cut).shift(const Offset(0, 24)),
      Paint()
        ..color = AppColors.scrim.withValues(alpha: .55)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 24));

  @override
  bool shouldRepaint(_TicketShadow old) => old.cut != cut;
}

/// Le liseré du verre (clair en haut, éteint en bas) et la perforation en
/// pointillés entre les deux encoches.
class _TicketLines extends CustomPainter {
  const _TicketLines(this.cut);
  final double cut;

  @override
  void paint(Canvas canvas, Size size) {
    final rim = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [_inkAt(.45), _inkAt(.12), _inkAt(.06)],
        stops: const [0, .3, 1],
      ).createShader(Offset.zero & size);
    canvas.drawPath(
        _ticketPath(Size(size.width - 1.2, size.height - 1.2), cut - .6)
            .shift(const Offset(.6, .6)),
        rim);
    final dash = Paint()
      ..color = _inkAt(.5)
      ..strokeWidth = 2;
    for (var x = 18.0; x < size.width - 18; x += 9) {
      canvas.drawLine(
          Offset(x, cut), Offset(math.min(x + 5, size.width - 18), cut), dash);
    }
  }

  @override
  bool shouldRepaint(_TicketLines old) => old.cut != cut;
}

/// Un code-barres : des traits de largeurs variées (tirées de [seed]) ;
/// les [fill] premiers pour cent sont pleins, le reste éteint.
class _Barcode extends StatelessWidget {
  const _Barcode({required this.seed, this.fill = 1, this.height = 22});
  final int seed;
  final double fill;
  final double height;

  @override
  Widget build(BuildContext context) => SizedBox(
      height: height,
      width: double.infinity,
      child: CustomPaint(painter: _BarcodePainter(seed, fill)));
}

class _BarcodePainter extends CustomPainter {
  const _BarcodePainter(this.seed, this.fill);
  final int seed;
  final double fill;

  @override
  void paint(Canvas canvas, Size size) {
    final on = Paint()..color = _inkAt(.92);
    final off = Paint()..color = _inkAt(.25);
    var x = 0.0;
    for (var i = 0; x < size.width; i++) {
      final w = 1.0 + (seed * 7 + i * 13) % 4;
      canvas.drawRect(
          Rect.fromLTWH(x, 0, math.min(w, size.width - x), size.height),
          x / size.width < fill ? on : off);
      x += w + 2;
    }
  }

  @override
  bool shouldRepaint(_BarcodePainter old) =>
      old.seed != seed || old.fill != fill;
}

/// Un ticket de verre. [image] couvre toute la plaque. Encadré
/// ([framed]), le verre dépoli teinté de [hue] fait le cadre et le talon,
/// et l'image nette s'y découpe en fenêtre ([window] s'y pose). Sinon,
/// l'image reste nette sur tout le haut, et seul le talon devient verre.
class _GlassTicket extends StatelessWidget {
  const _GlassTicket({
    required this.width,
    required this.height,
    required this.cut,
    required this.hue,
    required this.image,
    required this.window,
    required this.stub,
    this.framed = true,
  });
  final double width;
  final double height;
  final double cut;
  final double hue;
  final Widget image;
  final Widget window;
  final Widget stub;
  final bool framed;

  /// Le cadre de verre autour de la fenêtre.
  static const frame = 10.0;

  Color _hsl(double s, double l, double a, [double shift = 0]) =>
      HSLColor.fromAHSL(a, (hue + shift) % 360, s, l).toColor();

  @override
  Widget build(BuildContext context) {
    final frosted = ImageFiltered(
        imageFilter: ui.ImageFilter.blur(
            sigmaX: 18, sigmaY: 18, tileMode: TileMode.mirror),
        child: image);
    final glass = DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: framed
              ? [
                  _hsl(.6, .32, .55),
                  _hsl(.55, .24, .62),
                  _hsl(.55, .14, .9),
                ]
              : [_hsl(.45, .12, .55), _hsl(.5, .08, .94)],
          stops: framed ? const [0, .6, 1] : const [0, .4],
        ),
      ),
    );
    final stubHeight = height - cut;
    return SizedBox(
      width: width,
      height: height,
      child: Stack(clipBehavior: Clip.none, children: [
        Positioned.fill(child: CustomPaint(painter: _TicketShadow(cut))),
        Positioned.fill(
          child: ClipPath(
            clipper: _TicketClip(cut),
            child: Stack(fit: StackFit.expand, children: [
              if (framed) ...[
                frosted,
                glass,
                Positioned(
                  left: frame,
                  top: frame,
                  right: frame,
                  height: cut - frame - 12,
                  child: Container(
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(10),
                      boxShadow: [
                        BoxShadow(
                            color: AppColors.scrim.withValues(alpha: .35),
                            blurRadius: 24,
                            offset: const Offset(0, 8)),
                      ],
                    ),
                    foregroundDecoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: _inkAt(.28))),
                    child: Stack(fit: StackFit.expand, children: [
                      image,
                      window,
                    ]),
                  ),
                ),
              ] else ...[
                image,
                Positioned(
                    left: 0, right: 0, top: 0, height: cut, child: window),
                // Le talon : la même image, dépolie et assombrie de sa
                // teinte.
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  height: stubHeight,
                  child: ClipRect(
                    child: OverflowBox(
                      alignment: Alignment.bottomCenter,
                      minHeight: height,
                      maxHeight: height,
                      child: frosted,
                    ),
                  ),
                ),
                Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    height: stubHeight,
                    child: glass),
              ],
              // Le liseré holographique, seul rappel de couleur vive.
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                height: 3,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                      gradient: LinearGradient(colors: [
                    _hsl(.8, .65, 1, -40),
                    _hsl(.8, .65, 1, 50),
                  ])),
                ),
              ),
              CustomPaint(painter: _TicketLines(cut)),
              Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  height: stubHeight,
                  child: stub),
            ]),
          ),
        ),
      ]),
    );
  }
}

/// Une petite étiquette de talon (« SÉANCE », « ADMIT ONE · KINOS »).
TextStyle _ticketLabel(double size, {double alpha = .85}) => _eyebrowStyle
    .copyWith(fontSize: size, letterSpacing: size * .26, color: _inkAt(alpha));

/// Trois cases de talon, séparées du reste par un filet.
class _TicketFields extends StatelessWidget {
  const _TicketFields(this.fields, {this.value = 22});
  final List<(String, String)> fields;
  final double value;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.only(top: 9),
        decoration:
            BoxDecoration(border: Border(top: BorderSide(color: _inkAt(.4)))),
        child: Row(children: [
          for (final (label, v) in fields)
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label.toUpperCase(),
                        maxLines: 1,
                        overflow: TextOverflow.clip,
                        softWrap: false,
                        style: _ticketLabel(8.5)),
                    const SizedBox(height: 3),
                    _Fit(v, width: 70, style: _display(value)),
                  ]),
            ),
        ]),
      );
}

/// Le ticket d'un fidèle : son portrait en fenêtre, son rang et son nom ;
/// au talon, la part de sa filmographie vue (le code-barres se remplit
/// d'autant), l'année d'entrée dans le journal, le rang et les films de
/// l'année. Le verre prend une teinte par rang, pour que les cinq tickets
/// ne se ressemblent jamais.
class _PersonTicket extends ConsumerWidget {
  const _PersonTicket(
      {required this.inputs,
      required this.person,
      required this.rank,
      required this.directing,
      required this.width});
  final WrappedInputs inputs;
  final Ranked person;
  final int rank;
  final bool directing;
  final double width;

  static const _design = 260.0;
  static const _cut = 340.0;
  static const _height = 524.0;

  /// Le rapport hauteur sur largeur d'un ticket.
  static const ratio = _height / _design;

  /// La teinte d'un ticket : celle de l'acte, décalée selon le rang.
  static double hueOf(BuildContext context, int rank) {
    final base = HSLColor.fromColor(
        GlassTint.lightOf(context) ?? AppColors.heroFallback);
    return (base.hue + (rank - 1) * 72) % 360;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hue = hueOf(context, rank);
    final photo = ref.watch(statsPortraitProvider(person.name)).valueOrNull;
    final films = ref
        .watch(wrappedFilmographyProvider(
            (name: person.name, directing: directing)))
        .valueOrNull;
    final fidelity = inputs.data.fidelity[person.name];
    final seen = films?.where(inputs.data.seenTmdb.contains).length;
    final share = films == null || films.isEmpty
        ? null
        : (seen! / films.length).clamp(0.0, 1.0);
    final meter = WrappedClock.at(context, 1.2,
        length: 1.1, curve: AppWrappedCanvas.riseCurve);
    final initials = person.name
        .split(' ')
        .where((w) => w.isNotEmpty)
        .take(2)
        .map((w) => w[0])
        .join();
    final image = photo == null
        ? DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  HSLColor.fromAHSL(1, hue, .35, .36).toColor(),
                  HSLColor.fromAHSL(1, hue, .4, .12).toColor(),
                ],
              ),
            ),
            child: Align(
              alignment: const Alignment(0, -.35),
              child: Text(initials, style: _display(110, color: _inkAt(.8))),
            ),
          )
        : KinosImage(
            image: ImageData(
                path: tmdbImage(photo, size: 'w342'),
                key: 'wrapped:person:$photo'),
            alignment: AppStatsLayout.portraitAlignment,
            disableBlur: true);
    return SizedBox(
      width: width,
      height: width * ratio,
      child: FittedBox(
        child: _GlassTicket(
          width: _design,
          height: _height,
          cut: _cut,
          hue: hue,
          image: image,
          window: Stack(fit: StackFit.expand, children: [
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    AppColors.scrim.withValues(alpha: .4),
                    Colors.transparent,
                    Colors.transparent,
                    AppColors.scrim.withValues(alpha: .88),
                  ],
                  stops: const [0, .22, .48, 1],
                ),
              ),
            ),
            Positioned(
              left: 14,
              right: 14,
              top: 10,
              child: Row(children: [
                Text('N°$rank', style: _display(30)),
                const Spacer(),
                Text('${inputs.data.year}', style: _ticketLabel(10)),
              ]),
            ),
            Positioned(
              left: 14,
              right: 14,
              bottom: 14,
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _Fit(person.name.split(' ').last.toUpperCase(),
                        width: _design - 2 * 10 - 28, style: _display(46)),
                    const SizedBox(height: 4),
                    Text(directing ? 'RÉALISATION' : 'INTERPRÉTATION',
                        style: _ticketLabel(10)),
                  ]),
            ),
          ]),
          stub: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(children: [
                  Expanded(
                    child: Text('ADMIT ONE · KINOS',
                        maxLines: 1,
                        softWrap: false,
                        overflow: TextOverflow.clip,
                        style: _ticketLabel(9)),
                  ),
                  Text('N°$rank', style: _ticketLabel(9)),
                ]),
                Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Text(
                      share == null
                          ? '${person.count}'
                          : '${(share * 100).round()} %',
                      style: _display(46)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 3),
                      child: Text(
                          share == null
                              ? '${person.count > 1 ? 'films' : 'film'}\ncette année'
                              : 'de sa filmographie\n$seen / ${films!.length} films',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: _text(10.5, alpha: .9).copyWith(height: 1.3)),
                    ),
                  ),
                ]),
                _TicketFields([
                  ('Séance', '${fidelity?.since ?? inputs.data.year}'),
                  ('Rang', 'N°$rank'),
                  ('Entrées', '${person.count}'),
                ]),
                _Barcode(seed: rank + 2, fill: (share ?? 1) * meter),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Le profil : son affiche en haut du ticket, faite de vos vrais films.
// ---------------------------------------------------------------------------

/// La teinte du verre de chaque profil.
const _profileHues = {
  'night': 225.0,
  'weekend': 28.0,
  'binge': 340.0,
  'series': 160.0,
  'explorer': 30.0,
  'world': 195.0,
  'classic': 35.0,
  'faithful': 345.0,
  'cinephile': 40.0,
  'eclectic': 270.0,
};

/// Les affiches qui font l'image d'un profil : les films d'après 23 h du
/// noctambule, ceux du week-end, les plus anciens du nostalgique, le plus
/// revu du fidèle, les séries du sériephile… À défaut, les films de
/// l'année.
List<ImageData> _profilePosters(WrappedInputs w, String id) {
  final films = w.data.timeline;
  List<ImageData> posters(Iterable<ViewingEvent> events) {
    final seen = <String>{};
    return [
      for (final e in events)
        if (seen.add(e.identity))
          if (w.poster(e) case final p?) p,
    ];
  }

  bool timed(ViewingEvent e) => e.sources.contains(ViewingSource.kinos);
  final picked = switch (id) {
    'night' => posters(
        films.where((e) => timed(e) && (e.at.hour >= 23 || e.at.hour < 4))),
    'weekend' => posters(films.where((e) => timed(e) && e.at.weekday >= 6)),
    'classic' => posters(w.data.voyage.reversed),
    'faithful' => posters(_mostRewatched(films)),
    'series' || 'binge' => [
        for (final s in w.data.series)
          if (w.seriesPoster(s.name) case final p?) p,
      ],
    _ => posters(films.reversed),
  };
  return picked.length >= 3 ? picked : posters(films.reversed);
}

/// Les films de l'année, du plus revu au moins revu.
List<ViewingEvent> _mostRewatched(List<ViewingEvent> films) {
  final count = <String, int>{};
  for (final e in films) {
    count[e.identity] = (count[e.identity] ?? 0) + 1;
  }
  return [...films]..sort((a, b) => count[b.identity]! - count[a.identity]!);
}

/// La séance la plus revue : combien de fois.
int _rewatchCount(List<ViewingEvent> films) {
  final count = <String, int>{};
  for (final e in films) {
    count[e.identity] = (count[e.identity] ?? 0) + 1;
  }
  return count.values.fold(0, math.max);
}

/// Une matrice de couleur : noir et blanc, puis teinté de [tint] à
/// [amount], éclairci de [light].
ColorFilter _toned(
    {double saturation = 1, Color? tint, double amount = 0, double light = 1}) {
  const r = .2126, g = .7152, b = .0722;
  final s = saturation;
  final tr = tint == null ? 0.0 : tint.r * 255 * amount;
  final tg = tint == null ? 0.0 : tint.g * 255 * amount;
  final tb = tint == null ? 0.0 : tint.b * 255 * amount;
  final k = light * (1 - amount);
  return ColorFilter.matrix([
    k * ((1 - s) * r + s), k * (1 - s) * g, k * (1 - s) * b, 0, tr, //
    k * (1 - s) * r, k * ((1 - s) * g + s), k * (1 - s) * b, 0, tg,
    k * (1 - s) * r, k * (1 - s) * g, k * ((1 - s) * b + s), 0, tb,
    0, 0, 0, 1, 0,
  ]);
}

/// Les affiches en mosaïque inclinée de [tilt] degrés, sur [columns]
/// colonnes, qui débordent le cadre.
class _Mosaic extends StatelessWidget {
  const _Mosaic(
      {required this.posters,
      required this.size,
      required this.hue,
      this.columns = 4,
      this.tilt = -8,
      this.filter});
  final List<ImageData> posters;
  final Size size;
  final double hue;
  final int columns;
  final double tilt;
  final ColorFilter? filter;

  @override
  Widget build(BuildContext context) {
    const gap = 6.0;
    final span = size.width + 80;
    final tile = (span - gap * (columns - 1)) / columns;
    final tileHeight = tile / AppMedia.posterAspectRatio;
    final rows = ((size.height + 120) / (tileHeight + gap)).ceil();
    Widget grid = SizedBox(
      width: span,
      height: rows * (tileHeight + gap),
      child: Wrap(spacing: gap, runSpacing: gap, children: [
        for (var i = 0; i < rows * columns; i++)
          SizedBox(
            width: tile,
            height: tileHeight,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: posters.isEmpty
                  ? ColoredBox(
                      color: HSLColor.fromAHSL(
                              1, (hue + i * 37) % 360, .35, .18 + (i % 3) * .06)
                          .toColor())
                  : KinosImage(
                      image: posters[i % posters.length], disableBlur: true),
            ),
          ),
      ]),
    );
    if (filter != null) grid = ColorFiltered(colorFilter: filter!, child: grid);
    return ClipRect(
      child: OverflowBox(
        maxWidth: span,
        maxHeight: rows * (tileHeight + gap),
        child: Transform.rotate(
            angle: tilt * math.pi / 180,
            child: Transform.scale(scale: 1.1, child: grid)),
      ),
    );
  }
}

/// L'image d'un profil, propre à chacun mais faite de la même matière :
/// vos affiches.
class _ProfileArt extends StatelessWidget {
  const _ProfileArt(
      {required this.inputs,
      required this.id,
      required this.size,
      required this.cut,
      required this.hue});
  final WrappedInputs inputs;
  final String id;
  final Size size;
  final double cut;
  final double hue;

  @override
  Widget build(BuildContext context) {
    final posters = _profilePosters(inputs, id);
    Widget mosaic({int columns = 4, double tilt = -8, ColorFilter? filter}) =>
        _Mosaic(
            posters: posters,
            size: size,
            hue: hue,
            columns: columns,
            tilt: tilt,
            filter: filter);
    final deep =
        ColoredBox(color: HSLColor.fromAHSL(1, hue, .35, .05).toColor());
    return Stack(fit: StackFit.expand, children: [
      deep,
      ...switch (id) {
        'night' => [
            mosaic(
                filter: _toned(
                    saturation: .3,
                    tint: AppWrappedTicket.night,
                    amount: .35,
                    light: .45)),
            Positioned(
              left: size.width * .72 - 60,
              top: cut * .22 - 60,
              width: 120,
              height: 120,
              child: const DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(colors: [
                    AppWrappedTicket.moon,
                    AppWrappedTicket.moon,
                    AppWrappedTicket.moonGlow,
                    Colors.transparent,
                  ], stops: [
                    0,
                    .36,
                    .4,
                    1
                  ]),
                ),
              ),
            ),
          ],
        'weekend' => [
            mosaic(filter: _toned(saturation: .5, light: .5)),
            Positioned(
              left: 18,
              right: 18,
              top: cut * .3,
              height: cut * .3,
              child: Row(children: [
                for (final (i, d) in 'LMMJVSD'.split('').indexed) ...[
                  if (i > 0) const SizedBox(width: 4),
                  Expanded(
                    child: Container(
                      alignment: Alignment.bottomCenter,
                      padding: const EdgeInsets.only(bottom: 6),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(4),
                        color: i >= 5
                            ? HSLColor.fromAHSL(.85, hue, .7, .5).toColor()
                            : _inkAt(.08),
                      ),
                      child: Text(d,
                          style:
                              _display(16, color: _inkAt(i >= 5 ? .95 : .4))),
                    ),
                  ),
                ],
              ]),
            ),
          ],
        'binge' => [
            Positioned(
              left: 24,
              right: 24,
              top: 40,
              height: cut - 150,
              child: Column(children: [
                for (var i = 0; i < 8; i++) ...[
                  if (i > 0) const SizedBox(height: 5),
                  Expanded(
                    child: Transform.translate(
                      offset: Offset(i * 6.0, 0),
                      child: Opacity(
                        opacity: 1 - i * .09,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(3),
                          child: posters.isEmpty
                              ? ColoredBox(
                                  color: HSLColor.fromAHSL(
                                          1, (hue + i * 20) % 360, .5, .35)
                                      .toColor())
                              : KinosImage(
                                  image: posters[i % posters.length],
                                  disableBlur: true),
                        ),
                      ),
                    ),
                  ),
                ],
              ]),
            ),
          ],
        'series' => [
            Positioned(
              left: 18,
              right: 18,
              top: 44,
              height: cut - 140,
              child: GridView.count(
                crossAxisCount: 3,
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
                childAspectRatio: AppMedia.posterAspectRatio,
                physics: const NeverScrollableScrollPhysics(),
                padding: EdgeInsets.zero,
                children: [
                  for (final p in posters.take(6))
                    ClipRRect(
                        borderRadius: BorderRadius.circular(5),
                        child: KinosImage(image: p, disableBlur: true)),
                ],
              ),
            ),
          ],
        'world' => [
            mosaic(
                filter: _toned(
                    saturation: .2,
                    tint: AppWrappedTicket.world,
                    amount: .3,
                    light: .4)),
            Positioned(
              left: size.width * .5 - 110,
              top: cut * .36 - 110,
              width: 220,
              height: 220,
              child: const CustomPaint(painter: _GlobePainter()),
            ),
          ],
        'classic' => [
            mosaic(
                tilt: 0,
                filter: _toned(
                    saturation: 0,
                    tint: AppWrappedTicket.sepia,
                    amount: .3,
                    light: .75)),
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              height: cut,
              child: DecoratedBox(
                decoration: BoxDecoration(
                    border: Border.all(
                        color: AppWrappedTicket.classicFrame, width: 10)),
              ),
            ),
          ],
        'faithful' => [
            for (var i = 0; i < 3; i++)
              Positioned(
                left: size.width * (.18 + i * .14),
                top: cut * (.08 + i * .06),
                width: size.width * .46,
                child: Transform.rotate(
                  angle: (i - 1) * 6 * math.pi / 180,
                  child: Opacity(
                    opacity: .45 + i * .27,
                    child: _Poster(
                        image: posters.firstOrNull, width: size.width * .46),
                  ),
                ),
              ),
            Positioned(
              right: 16,
              top: cut * .42,
              child: Text(
                  '×${math.max(2, _rewatchCount(inputs.data.timeline))}',
                  style: _display(54, color: _inkAt(.9))),
            ),
          ],
        'cinephile' => [mosaic(columns: 5, tilt: 0)],
        'eclectic' => [
            for (var i = 0; i < math.min(9, posters.length); i++)
              Positioned(
                left: size.width * ((i * 29) % 70) / 100,
                top: cut * ((i * 17) % 52) / 100,
                child: Transform.rotate(
                  angle: (i.isOdd ? 1 : -1) * (4 + i * 2) * math.pi / 180,
                  child: _Poster(
                      image: posters[i],
                      width: size.width * (.3 + (i % 3) * .08)),
                ),
              ),
          ],
        _ => [mosaic()],
      },
      // Le voile qui fait lire l'accroche et le titre.
      Positioned(
        left: 0,
        right: 0,
        top: 0,
        height: cut,
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                AppColors.scrim.withValues(alpha: .45),
                AppColors.scrim.withValues(alpha: .05),
                AppColors.scrim.withValues(alpha: .5),
                AppColors.scrim.withValues(alpha: .85),
              ],
              stops: const [0, .22, .5, .8],
            ),
          ),
        ),
      ),
    ]);
  }
}

/// Un globe en pointillés : le voyageur.
class _GlobePainter extends CustomPainter {
  const _GlobePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide / 2;
    final dot = Paint()..color = _inkAt(.35);
    for (var y = -radius; y <= radius; y += 10) {
      for (var x = -radius; x <= radius; x += 10) {
        if (x * x + y * y <= radius * radius) {
          canvas.drawCircle(center + Offset(x, y), 1.2, dot);
        }
      }
    }
    canvas.drawCircle(
        center,
        radius,
        Paint()
          ..style = PaintingStyle.stroke
          ..color = AppWrappedTicket.stamp
          ..strokeWidth = 1.5);
  }

  @override
  bool shouldRepaint(_GlobePainter old) => false;
}

/// Votre profil en ticket : l'affiche du profil en haut, faite de vos
/// films ; sous la perforation, la même image dépolie et teintée porte le
/// talon : le fait marquant, vos films, épisodes et heures.
class _ProfileTicket extends StatelessWidget {
  const _ProfileTicket(
      {required this.inputs, required this.profile, required this.width});
  final WrappedInputs inputs;
  final WrappedProfile profile;
  final double width;

  static const _design = 300.0;
  static const _cut = 446.0;
  static const _height = 640.0;
  static const ratio = _height / _design;

  @override
  Widget build(BuildContext context) {
    final hue = _profileHues[profile.id] ?? 230;
    final stats = inputs.data.stats;
    final title = profile.title;
    final article = RegExp('^[AEIOUÉÈ]').hasMatch(title) ? 'L\'' : 'LE';
    final number = (inputs.data.year * 7 + title.length * 131) % 10000;
    return SizedBox(
      width: width,
      height: width * ratio,
      child: FittedBox(
        child: _GlassTicket(
          width: _design,
          height: _height,
          cut: _cut,
          hue: hue,
          framed: false,
          image: _ProfileArt(
              inputs: inputs,
              id: profile.id,
              size: const Size(_design, _height),
              cut: _cut,
              hue: hue),
          window: Stack(children: [
            Positioned(
              left: 18,
              right: 18,
              top: 18,
              child: Text('« ${profile.line} »'.toUpperCase(),
                  textAlign: TextAlign.center,
                  maxLines: 3,
                  style: _display(15, color: _inkAt(.9))
                      .copyWith(letterSpacing: 1.5, height: 1.2)),
            ),
            Positioned(
              left: 12,
              right: 12,
              bottom: 20,
              child: WrappedRise(
                at: .6,
                child: Column(children: [
                  Text(article,
                      style: _display(15).copyWith(letterSpacing: 4.5)),
                  const SizedBox(height: 4),
                  _Fit(title.toUpperCase(),
                      width: _design - 24,
                      align: Alignment.center,
                      style: _display(60)),
                ]),
              ),
            ),
          ]),
          stub: Padding(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(children: [
                  Expanded(
                    child: Text('ADMIT ONE · KINOS',
                        maxLines: 1,
                        softWrap: false,
                        overflow: TextOverflow.clip,
                        style: _ticketLabel(9)),
                  ),
                  Text(
                      'N° ${inputs.data.year}-${number.toString().padLeft(4, '0')}',
                      style: _ticketLabel(9)),
                ]),
                if (profile.facts.isNotEmpty)
                  Text(profile.facts.first,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: _text(13, alpha: .95, weight: FontWeight.w500)
                          .copyWith(height: 1.3)),
                _TicketFields([
                  ('Films', '${stats.films}'),
                  if (stats.episodes > 0)
                    ('Épisodes', '${stats.episodes}')
                  else
                    (
                      'Genres',
                      '${{
                        for (final e in inputs.data.timeline) ...e.genres
                      }.length}'
                    ),
                  ('Heures', formatHours(stats.seconds)),
                ], value: 24),
                _Barcode(seed: profile.id.length, height: 24),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
