import 'dart:async';
import 'dart:convert';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart' show DateUtils;
import 'package:flutter/painting.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';

import 'package:kinos/util/bounded_image.dart';
import 'package:kinos/providers/shared_provider.dart';
import 'package:kinos/jellyfin/jellyfin_open_api.swagger.dart';
import 'package:kinos/models/item_base_model.dart';
import 'package:kinos/profiles/servers/profile_providers.dart';
import 'package:kinos/providers/database_provider.dart';
import 'package:kinos/providers/user_provider.dart';
import 'package:kinos/ratings/kinos_ratings.dart';
import 'package:kinos/recommendations/library_index/library_index.dart';
import 'package:kinos/recommendations/seerr/discovery_cache.dart';
import 'package:kinos/services/startup_session.dart';
import 'package:kinos/stats/viewing_log.dart';
import 'package:kinos/stats/viewing_recorder.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/theme/light_mode.dart';

final _log = Logger('UpdateIntro');

/// Un film (ou une série) du profil, tel que l'intro le montre.
class IntroFilm {
  const IntroFilm(this.title,
      {this.at, this.precision = DatePrecision.day, this.color});
  final String title;

  /// La première fois qu'il a été vu ; null s'il ne vient que de la
  /// bibliothèque.
  final DateTime? at;
  final DatePrecision precision;

  /// La couleur moyenne de son affiche ; null si elle est inconnue.
  final Color? color;

  /// Avec [other] si sa couleur est inconnue.
  IntroFilm coloured(Color? other) => color != null || other == null
      ? this
      : IntroFilm(title, at: at, precision: precision, color: other);
}

/// L'image d'un film qui s'ouvre, et l'abscisse (0 à 1) de ce qu'elle a
/// d'intéressant.
class IntroImage {
  const IntroImage(this.image, this.focus, {this.line = 0, this.color});
  final ui.Image image;
  final double focus;

  /// Sa place parmi les films : la ligne dont elle sort.
  final int line;

  /// Sa couleur la plus présente ; null en noir et blanc.
  final Color? color;
}

class UpdateIntroFilms {
  const UpdateIntroFilms(
      {this.films = const [],
      this.images = const [],
      this.named = 4,
      this.library = false});
  final List<IntroFilm> films;

  /// Combien des premiers ont leur titre à côté de leur ligne.
  final int named;

  /// Les images arrivées à temps.
  final List<IntroImage> images;

  /// Rien dans le journal : ce sont les films de la bibliothèque.
  final bool library;

  static const none = UpdateIntroFilms();

  /// Le film de la première ligne s'ouvre toujours : si son image n'est pas
  /// arrivée, un autre prend sa place.
  UpdateIntroFilms openingFirst() {
    if (images.isEmpty || images.first.line == 0) return this;
    final IntroImage(:image, :focus, :line, :color) = images.first;
    return UpdateIntroFilms(
        films: [...films]
          ..[0] = films[line]
          ..[line] = films[0],
        images: [
          IntroImage(image, focus, line: 0, color: color),
          ...images.skip(1)
        ],
        named: named,
        library: library);
  }

  void dispose() {
    for (final image in images) {
      image.image.dispose();
    }
  }
}

/// La couleur moyenne portée par un blurhash (ses caractères 2 à 6).
int? blurHashAverage(String? hash) {
  const digits =
      '0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz'
      r'#$%*+,-.:;=?@[]^_{|}~';
  if (hash == null || hash.length < 6) return null;
  var value = 0;
  for (var i = 2; i < 6; i++) {
    final digit = digits.indexOf(hash[i]);
    if (digit < 0) return null;
    value = value * 83 + digit;
  }
  return value > 0xFFFFFF ? null : 0xFF000000 | value;
}

/// Un titre du journal, réduit à ce qui traverse vers l'isolate.
typedef SeenTitle = ({
  String title,
  int? at,
  DatePrecision precision,
  int? tmdb,
  String? localId,
  bool movie,
  int rating,
  List<String> colorKeys,
});

/// Les titres du journal, chacun une fois, du premier vu au dernier : les
/// films, et les séries si les films sont trop peu nombreux. [ratings] :
/// identité → note sur 10. [serverKey] : le serveur ouvert, le seul dont un
/// identifiant vaut ici.
List<SeenTitle> firstViewings(
    List<ViewingEvent> events, Map<String, int> ratings, String serverKey) {
  final first = <String, ViewingEvent>{};
  void keep(String key, ViewingEvent event) {
    final known = first[key];
    if (known == null || event.at.isBefore(known.at)) first[key] = event;
  }

  for (final event in events) {
    if (event.isMovie) keep(event.identity, event);
  }
  if (first.length < AppUpdateIntro.nearOffsets.length) {
    for (final event in events) {
      final series = event.seriesTitle;
      if (!event.isMovie && series != null) keep('series:$series', event);
    }
  }
  // Une séance sans date sûre ne peut pas être « votre premier film ».
  final titles = first.values.toList()
    ..sort((a, b) => a.knowsYear == b.knowsYear
        ? a.at.compareTo(b.at)
        : (a.knowsYear ? -1 : 1));
  return [
    for (final event in titles)
      (
        title: event.isMovie ? event.title : event.seriesTitle!,
        at: event.knowsYear ? event.at.millisecondsSinceEpoch : null,
        precision: event.precision,
        tmdb: event.isMovie ? event.tmdbId : event.seriesTmdbId,
        localId: event.isMovie && event.jellyfinServer == serverKey
            ? event.jellyfinId
            : null,
        movie: event.isMovie,
        rating: ratings[event.identity] ?? 0,
        // Les noms sous lesquels son ticket a pu garder sa couleur.
        colorKeys: [
          if (event.jellyfinId case final id?)
            event.jellyfinServer.isEmpty
                ? 'seance:$id'
                : 'seance:${event.jellyfinServer}:$id',
          if (event.tmdbId case final id?) 'seance:$id',
          'seance:${event.identity}',
        ],
      ),
  ];
}

/// Garde les premiers et répartit le reste quand le journal dépasse [max].
List<T> sampled<T>(List<T> items, int max) {
  if (items.length <= max) return items;
  const head = 4;
  final step = (items.length - head) / (max - head);
  return [
    ...items.take(head),
    for (var i = 0; i < max - head; i++) items[head + (i * step).floor()],
  ];
}

typedef IntroPlan = ({
  List<IntroFilm> films,

  /// Les fiches de ceux qui s'ouvrent, et leur place dans [films].
  List<({LibraryJson item, int line})> picks,

  /// Combien des premiers ont leur titre à côté de leur ligne.
  int named,
  bool library
});

/// Croise les titres vus avec l'index de la bibliothèque ([index], le texte
/// gardé sur le disque) : la couleur de chacun, et les fiches de ceux dont
/// l'image s'ouvrira. [palettes] : couleurs déjà extraites, par identifiant.
///
/// [seed] tire au hasard les films qui s'ouvrent, différents à chaque
/// démarrage : parmi les 5/5 d'abord, après le tout premier film vu ; parmi
/// tous, le premier compris, pour la version courte ([brief]).
IntroPlan planIntro(
    List<SeenTitle> seen, String? index, Map<String, int> palettes,
    {bool brief = false, int seed = 0}) {
  final maxFilms = brief ? AppUpdateIntro.briefFilms : AppUpdateIntro.maxFilms;
  var items = const <LibraryJson>[];
  try {
    if (index != null) items = decodeLibraryIndex(index);
  } on FormatException {
    // Index illisible : les lignes se passent de lui.
  } on TypeError {
    // Idem.
  }
  final byId = <String, LibraryJson>{};
  final byTmdb = <(bool, int), LibraryJson>{};
  for (final item in items) {
    byId['${item['Id']}'] = item;
    final ids = item['ProviderIds'];
    if (ids is! Map) continue;
    for (final entry in ids.entries) {
      if ('${entry.key}'.toLowerCase() != 'tmdb') continue;
      if (int.tryParse('${entry.value}') case final tmdb?) {
        byTmdb[(item['Type'] == 'Movie', tmdb)] ??= item;
      }
    }
  }

  Color? colorOf(LibraryJson? item) {
    if (item == null) return null;
    int? argb;
    final hashes = item['ImageBlurHashes'];
    final posters = hashes is Map ? hashes['Primary'] : null;
    if (posters is Map && posters.isNotEmpty) {
      argb = blurHashAverage('${posters.values.first}');
    }
    argb ??= palettes['${item['Id']}'];
    return argb == null ? null : Color(argb);
  }

  bool wide(LibraryJson item) =>
      item['BackdropImageTags'] is List &&
      (item['BackdropImageTags'] as List).isNotEmpty;

  if (seen.isEmpty) {
    final movies = [
      for (final item in items)
        if (item['Type'] == 'Movie') item
    ];
    final shown = sampled(movies, AppUpdateIntro.crowd - 1);
    return (
      films: [
        for (final item in shown)
          IntroFilm('${item['Name'] ?? ''}', color: colorOf(item))
      ],
      picks: spread([
        for (final (line, item) in shown.indexed)
          if (wide(item)) (item: item, line: line)
      ], math.min(maxFilms, AppUpdateIntro.maxFilms ~/ 2)),
      named: brief ? 1 : AppUpdateIntro.titleHeights.length,
      library: shown.isNotEmpty,
    );
  }

  LibraryJson? find(SeenTitle title) =>
      byTmdb[(title.movie, title.tmdb ?? -1)] ?? byId[title.localId];
  final open = <SeenTitle>[
    for (final title in seen)
      if (find(title) case final item? when wide(item)) title
  ];
  open.shuffle(math.Random(seed));
  final first = brief ? open.firstOrNull ?? seen.last : seen.first;
  final others = open.where((title) => title != first).toList();
  final opensFirst = open.contains(first);
  final room = maxFilms - (opensFirst ? 1 : 0);
  final order = {for (final (i, title) in seen.indexed) title: i};
  // Les mieux notés d'abord ; à note égale, le hasard. La courte ne regarde pas
  // les notes.
  final ranked = [for (final (i, title) in others.indexed) (i, title)];
  if (!brief) {
    ranked.sort((a, b) => a.$2.rating != b.$2.rating
        ? b.$2.rating.compareTo(a.$2.rating)
        : a.$1.compareTo(b.$1));
  }
  final picks = [for (final (_, title) in ranked.take(room)) title]
    ..sort((a, b) => order[a]!.compareTo(order[b]!));

  // Le premier film, ceux qui portent un titre, ceux qui s'ouvrent, les autres.
  final chosen = {first, ...picks};
  final named = milestones(
      first,
      [
        for (final title in seen)
          if (!chosen.contains(title)) title
      ],
      brief ? 0 : AppUpdateIntro.titleHeights.length - 1);
  chosen.addAll(named);
  final shown = [
    first,
    ...named,
    ...picks,
    ...sampled([
      for (final title in seen)
        if (!chosen.contains(title)) title
    ], AppUpdateIntro.maxLines - chosen.length),
  ];
  Color? color(SeenTitle title) {
    if (colorOf(find(title)) case final known?) return known;
    for (final key in title.colorKeys) {
      if (palettes[key] case final argb?) return Color(argb);
    }
    return null;
  }

  return (
    films: [
      for (final title in shown)
        // Le titre de la bibliothèque : celui de Letterboxd est en anglais.
        IntroFilm('${find(title)?['Name'] ?? title.title}',
            at: title.at == null
                ? null
                : DateTime.fromMillisecondsSinceEpoch(title.at!),
            precision: title.precision,
            color: color(title)),
    ],
    picks: [
      if (opensFirst) (item: find(first)!, line: 0),
      for (final (i, title) in picks.indexed)
        (item: find(title)!, line: 1 + named.length + i),
    ],
    named: 1 + named.length,
    library: false,
  );
}

/// [count] films qui font passer le temps après [first] : d'une année à
/// l'autre quand c'est possible, jamais deux du même jour ni deux d'une même
/// saga (même premier mot) à la suite.
List<SeenTitle> milestones(SeenTitle first, List<SeenTitle> titles, int count) {
  final dated = [
    for (final title in titles)
      if (title.at != null) title
  ];
  String word(SeenTitle title) => title.title
      .toLowerCase()
      .split(RegExp(r'[^\p{L}\p{N}]+', unicode: true))
      .firstWhere((w) => w.length > 3, orElse: () => title.title);
  DateTime at(SeenTitle title) =>
      DateTime.fromMillisecondsSinceEpoch(title.at!);
  final kept = <SeenTitle>[];
  bool fits(SeenTitle title, {required bool years}) {
    final before = [first, ...kept];
    if (before.any((other) => word(other) == word(title))) return false;
    return before.where((other) => other.at != null).every((other) => years
        ? at(other).year != at(title).year
        : !DateUtils.isSameDay(at(other), at(title)));
  }

  for (final years in [true, false]) {
    for (final title in dated) {
      if (kept.length >= count) break;
      if (!kept.contains(title) && fits(title, years: years)) kept.add(title);
    }
  }
  for (final title in titles) {
    if (kept.length >= count) break;
    if (!kept.contains(title)) kept.add(title);
  }
  return kept
    ..sort((a, b) => a.at == null || b.at == null
        ? (a.at == null ? 1 : 0) - (b.at == null ? 1 : 0)
        : a.at!.compareTo(b.at!));
}

/// [count] éléments pris à intervalles réguliers.
List<T> spread<T>(List<T> items, int count) => items.length <= count
    ? items
    : [
        for (var i = 0; i < count; i++)
          items[(i * (items.length - 1) / (count - 1)).round()]
      ];

/// Ce que l'intro montrera du profil ouvert. Tout vient du disque, sauf les
/// images des films qui s'ouvrent. N'échoue jamais : sans rien, des lignes
/// neutres. Vrai : pour la version courte.
final updateIntroFilmsProvider =
    FutureProvider.family<UpdateIntroFilms, bool>((ref, brief) async {
  try {
    final draw = await _drawing(ref, brief);
    if (draw == null) return UpdateIntroFilms.none;
    final plan = await draw(ref
            .read(sharedPreferencesProvider)
            .getInt(introSeedKey(brief: brief)) ??
        0);
    final images = await Future.wait([
      for (final pick in plan.picks)
        _image(
            ref,
            pick.item,
            pick.line,
            brief
                ? AppUpdateIntro.briefImageBudget
                : AppUpdateIntro.imageBudget),
    ]);
    final arrived = images.nonNulls.toList();
    // Une affiche sans couleur connue prend celle de l'image qui s'ouvre.
    final films = [...plan.films];
    for (final image in arrived) {
      films[image.line] = films[image.line].coloured(image.color);
    }
    final shown = UpdateIntroFilms(
        films: films,
        images: arrived,
        named: plan.named,
        library: plan.library);
    return brief ? shown.openingFirst() : shown;
  } catch (error, stack) {
    _log.warning('Films de l\'intro 1.0 indisponibles', error, stack);
    return UpdateIntroFilms.none;
  }
});

/// Le tirage du prochain démarrage, une fois ses images gardées : un par
/// longueur.
String introSeedKey({required bool brief}) =>
    brief ? 'introFilmsSeed' : 'introFilmsSeedLong';

/// Prépare les films du prochain démarrage pendant qu'on se sert de Kinos :
/// tirés au hasard, leurs images arriveraient trop tard au lancement. Une à la
/// fois, bien après l'ouverture. Kinos fermé avant la fin : le tirage d'avant
/// resservira, ses images sont déjà là.
final nextIntroFilmsProvider = FutureProvider<void>((ref) async {
  final ahead = filmsAhead(
      ref.watch(startupIntroStyleProvider),
      lightIntroMode(
          ref.watch(startupIntroModeProvider), ref.watch(lightModeProvider)));
  if (ahead.isEmpty) return;
  var gone = false;
  ref.onDispose(() => gone = true);
  await Future<void>.delayed(AppUpdateIntro.nextFilmsDelay);
  for (final brief in ahead) {
    if (gone) return;
    try {
      final draw = await _drawing(ref, brief);
      if (draw == null || gone) return;
      final seed = DateTime.now().millisecondsSinceEpoch;
      for (final pick in (await draw(seed)).picks) {
        if (gone) return;
        final image = await _image(ref, pick.item, pick.line, _imageBudget);
        image?.image.dispose();
      }
      if (gone) return;
      await ref
          .read(sharedPreferencesProvider)
          .setInt(introSeedKey(brief: brief), seed);
    } catch (error) {
      _log.fine('Films du prochain démarrage non préparés : $error');
    }
  }
});

/// Lit le journal et l'index une fois ; rend de quoi tirer des films. Null sans
/// compte.
Future<Future<IntroPlan> Function(int seed)?> _drawing(
    Ref ref, bool brief) async {
  final user = ref.read(userProvider);
  if (user == null) return null;
  final db = ref.read(appDatabaseProvider);
  final events =
      await ref.read(viewingLogStoreProvider)?.all() ?? const <ViewingEvent>[];
  final ratings = await readKinosRatings(ref);
  final index = await DiscoveryCache(
          db,
          'library:${user.credentials.serverId}:${user.id}',
          const Duration(days: 365))
      .readRaw(libraryIndexKey);
  final palettes = {
    for (final row in await db.select(db.paletteCache).get())
      row.itemId: row.argb
  };
  final seen = firstViewings(
      events,
      {for (final e in ratings.entries) e.key: e.value.value},
      ref.read(activeServerKeyProvider));
  final payload = index?.payload;
  return (seed) => _plan(seen, payload, palettes, brief, seed);
}

// À part : la fermeture envoyée à l'isolate ne capture que ces données.
Future<IntroPlan> _plan(List<SeenTitle> seen, String? index,
        Map<String, int> palettes, bool brief, int seed) =>
    Isolate.run(
        () => planIntro(seen, index, palettes, brief: brief, seed: seed));

const _imageBudget = Duration(seconds: 5);

Future<IntroImage?> _image(
    Ref ref, LibraryJson json, int line, Duration budget) async {
  try {
    final item = ItemBaseModel.fromBaseDto(
        BaseItemDto.fromJson(jsonDecode(jsonEncode(json)) as LibraryJson), ref);
    final backdrop = item.getPosters?.backDrop?.firstOrNull;
    if (backdrop == null || backdrop.path.isEmpty) return null;
    final image = await _resolve(BoundedImage.resized(
            backdrop.imageProvider,
            height: AppUpdateIntro.filmImageHeight))
        .timeout(budget);
    final (:focus, :color) = await _look(image);
    return IntroImage(image, focus, line: line, color: color);
  } catch (_) {
    // Une image qui manque laisse la place aux lignes.
    return null;
  }
}

Future<ui.Image> _resolve(ImageProvider provider) {
  final done = Completer<ui.Image>();
  final stream = provider.resolve(ImageConfiguration.empty);
  late final ImageStreamListener listener;
  listener = ImageStreamListener((info, _) {
    if (!done.isCompleted) done.complete(info.image.clone());
    info.dispose();
    stream.removeListener(listener);
  }, onError: (error, stack) {
    if (!done.isCompleted) done.completeError(error, stack);
    stream.removeListener(listener);
  });
  stream.addListener(listener);
  return done.future;
}

const _focusWidth = 48, _focusHeight = 27;

/// L'abscisse la plus détaillée de l'image (une bande étroite n'en montre
/// qu'un quart, autant que ce soit le bon) et sa couleur.
Future<({double focus, Color? color})> _look(ui.Image image) async {
  final recorder = ui.PictureRecorder();
  Canvas(recorder).drawImageRect(
      image,
      Offset.zero & Size(image.width.toDouble(), image.height.toDouble()),
      Offset.zero & Size(_focusWidth.toDouble(), _focusHeight.toDouble()),
      Paint()..filterQuality = FilterQuality.medium);
  final picture = recorder.endRecording();
  final small = await picture.toImage(_focusWidth, _focusHeight);
  picture.dispose();
  final data = await small.toByteData();
  small.dispose();
  if (data == null) return (focus: .5, color: null);
  final rgba = data.buffer.asUint8List();
  return (
    focus: busiestColumn(rgba, _focusWidth, _focusHeight, 12),
    color: imageColour(rgba),
  );
}

/// La couleur qu'on retient d'une image RGBA : la teinte la plus présente, les
/// pixels vifs comptant plus que les ternes. Null si l'image est en noir et
/// blanc, même virée ou à peine teintée.
Color? imageColour(List<int> rgba) {
  const bins = 24;
  final weights = List.filled(bins, 0.0);
  final sums = [
    for (var i = 0; i < bins; i++) [0.0, 0.0, 0.0]
  ];
  var chroma = 0.0;
  for (var i = 0; i + 3 < rgba.length; i += 4) {
    final r = rgba[i], g = rgba[i + 1], b = rgba[i + 2];
    final spread = (math.max(r, math.max(g, b)) - math.min(r, math.min(g, b)));
    chroma += spread;
    if (spread < 20) continue;
    final hue = HSLColor.fromColor(Color.fromARGB(255, r, g, b)).hue;
    final bin = (hue * bins / 360).floor() % bins;
    final weight = spread / 255;
    weights[bin] += weight;
    for (final (k, v) in [r, g, b].indexed) {
      sums[bin][k] += v * weight;
    }
  }
  if (chroma / (rgba.length / 4) < 14) return null;
  // Une teinte tombe souvent entre deux cases : avec ses voisines.
  Iterable<int> around(int bin) =>
      [bin + bins - 1, bin, bin + 1].map((b) => b % bins);
  double total(int bin) => around(bin).fold(0.0, (a, b) => a + weights[b]);
  var best = 0;
  for (var bin = 1; bin < bins; bin++) {
    if (total(bin) > total(best)) best = bin;
  }
  final weight = total(best);
  if (weight <= 0) return null;
  final [r, g, b] = [
    for (var k = 0; k < 3; k++)
      (around(best).fold(0.0, (a, b) => a + sums[b][k]) / weight).round()
  ];
  return Color.fromARGB(255, r, g, b);
}

/// Le centre (0 à 1) de la fenêtre de [window] colonnes qui en dit le plus,
/// dans une image RGBA : le détail, les teintes de peau (un visage), et le
/// milieu de l'image plutôt que ses bords.
double busiestColumn(List<int> rgba, int width, int height, int window) {
  double light(int x, int y) {
    final i = (y * width + x) * 4;
    return .3 * rgba[i] + .59 * rgba[i + 1] + .11 * rgba[i + 2];
  }

  bool skin(int x, int y) {
    final i = (y * width + x) * 4;
    final r = rgba[i], g = rgba[i + 1], b = rgba[i + 2];
    final l = light(x, y);
    final blue = 128 + (b - l) * .564, red = 128 + (r - l) * .713;
    return l > 45 &&
        r > g &&
        g > b &&
        blue > 82 &&
        blue < 124 &&
        red > 136 &&
        red < 168;
  }

  final detail = List.filled(width, 0.0), faces = List.filled(width, 0.0);
  for (var x = 1; x < width; x++) {
    for (var y = 1; y < height; y++) {
      // Un visage est rarement tout en bas.
      final weight = y < height * .62 ? 1.0 : .3;
      detail[x] += weight *
          ((light(x, y) - light(x - 1, y)).abs() +
              (light(x, y) - light(x, y - 1)).abs());
      if (skin(x, y)) faces[x] += weight;
    }
  }
  double sum(List<double> values) => values.fold(0.0, (a, b) => a + b);
  final details = sum(detail), skins = sum(faces);
  // Une image entière dans ces teintes (un désert) n'est pas un visage.
  final share = skins / (width * height);
  final trust = share > .015 && share < .4 ? 1.4 : 0.0;
  var best = -1.0, at = width / 2;
  for (var x = 0; x + window <= width; x++) {
    var score = 0.0;
    for (var k = 0; k < window; k++) {
      // Le milieu de la fenêtre compte plus que ses bords.
      score += ((details == 0 ? 0 : detail[x + k] / details) +
              (trust == 0 ? 0 : trust * faces[x + k] / skins)) *
          math.sin(math.pi * (k + .5) / window);
    }
    final centre = (x + window / 2) / width;
    score *= 1 - .5 * (centre - .5).abs();
    if (score > best) {
      best = score;
      at = x + window / 2;
    }
  }
  return at / width;
}

/// Les lignes de la version courte : l'écran en est plein dès le début, de
/// toutes les couleurs. Celles des films d'abord ; s'il en manque, ou s'ils
/// n'arrivent pas à temps, d'autres complètent.
List<IntroFilm> fullCrowd(List<IntroFilm> films) {
  const colours = AppUpdateIntro.briefColours;
  final random = math.Random(11);
  Color colour() => colours[random.nextInt(colours.length)];
  // Une affiche moyenne tire sur le brun : sa teinte reste, plus franche. Une
  // affiche grise n'en a pas.
  Color vivid(Color? color) {
    if (color == null) return colour();
    final hsl = HSLColor.fromColor(color);
    return hsl.saturation < AppUpdateIntro.briefGrey
        ? colour()
        : hsl
            .withSaturation(
                math.max(hsl.saturation, AppUpdateIntro.briefSaturation))
            .toColor();
  }

  return [
    for (final film in films)
      IntroFilm(film.title,
          at: film.at, precision: film.precision, color: vivid(film.color)),
    for (var i = films.length; i < AppUpdateIntro.briefLines; i++)
      IntroFilm('', color: colour()),
  ];
}
