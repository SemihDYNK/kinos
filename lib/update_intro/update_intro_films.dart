import 'dart:async';
import 'dart:convert';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';

import 'package:kinos/jellyfin/jellyfin_open_api.swagger.dart';
import 'package:kinos/models/item_base_model.dart';
import 'package:kinos/profiles/servers/profile_providers.dart';
import 'package:kinos/providers/database_provider.dart';
import 'package:kinos/providers/user_provider.dart';
import 'package:kinos/ratings/kinos_ratings.dart';
import 'package:kinos/recommendations/library_index/library_index.dart';
import 'package:kinos/recommendations/seerr/discovery_cache.dart';
import 'package:kinos/stats/viewing_log.dart';
import 'package:kinos/stats/viewing_recorder.dart';
import 'package:kinos/theme/app_theme.dart';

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
}

/// L'image d'un film qui s'ouvre, et l'abscisse (0 à 1) de ce qu'elle a
/// d'intéressant.
class IntroImage {
  const IntroImage(this.image, this.focus);
  final ui.Image image;
  final double focus;
}

class UpdateIntroFilms {
  const UpdateIntroFilms(
      {this.films = const [], this.images = const [], this.library = false});
  final List<IntroFilm> films;

  /// Les images arrivées à temps.
  final List<IntroImage> images;

  /// Rien dans le journal : ce sont les films de la bibliothèque.
  final bool library;

  static const none = UpdateIntroFilms();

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
  List<LibraryJson> picks,
  bool library
});

/// Croise les titres vus avec l'index de la bibliothèque ([index], le texte
/// gardé sur le disque) : la couleur de chacun, et les fiches de ceux dont
/// l'image s'ouvrira. [palettes] : couleurs déjà extraites, par identifiant.
IntroPlan planIntro(
    List<SeenTitle> seen, String? index, Map<String, int> palettes) {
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
      picks: spread(shown.where(wide).toList(), AppUpdateIntro.maxFilms ~/ 2),
      library: shown.isNotEmpty,
    );
  }

  final kept = sampled(seen, AppUpdateIntro.maxLines);
  LibraryJson? find(SeenTitle title) =>
      byTmdb[(title.movie, title.tmdb ?? -1)] ?? byId[title.localId];
  final open = <({LibraryJson item, int rating, int order})>[];
  for (final (order, title) in seen.indexed) {
    final item = find(title);
    if (item != null && wide(item)) {
      open.add((item: item, rating: title.rating, order: order));
    }
  }
  // Les 5/5 d'abord, bien répartis dans le temps ; les autres complètent.
  final best = [
    for (final film in open)
      if (film.rating == 10) film
  ];
  final others = [
    for (final film in open)
      if (film.rating < 10) film
  ]..sort((a, b) => b.rating != a.rating
      ? b.rating.compareTo(a.rating)
      : b.order.compareTo(a.order));
  final picks = [
    ...spread(best, AppUpdateIntro.maxFilms),
    ...others,
  ].take(AppUpdateIntro.maxFilms).toList()
    ..sort((a, b) => a.order.compareTo(b.order));
  return (
    films: [
      for (final title in kept)
        // Le titre de la bibliothèque : celui de Letterboxd est en anglais.
        IntroFilm('${find(title)?['Name'] ?? title.title}',
            at: title.at == null
                ? null
                : DateTime.fromMillisecondsSinceEpoch(title.at!),
            precision: title.precision,
            color: colorOf(find(title))),
    ],
    picks: [for (final film in picks) film.item],
    library: false,
  );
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
/// neutres.
final updateIntroFilmsProvider = FutureProvider<UpdateIntroFilms>((ref) async {
  try {
    final user = ref.read(userProvider);
    if (user == null) return UpdateIntroFilms.none;
    final db = ref.read(appDatabaseProvider);
    final events = await ref.read(viewingLogStoreProvider)?.all() ??
        const <ViewingEvent>[];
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
    final plan = await _plan(seen, payload, palettes);
    final images = await Future.wait([
      for (final json in plan.picks) _image(ref, json),
    ]);
    return UpdateIntroFilms(
        films: plan.films,
        images: images.nonNulls.toList(),
        library: plan.library);
  } catch (error, stack) {
    _log.warning('Films de l\'intro 1.0 indisponibles', error, stack);
    return UpdateIntroFilms.none;
  }
});

// À part : la fermeture envoyée à l'isolate ne capture que ces données.
Future<IntroPlan> _plan(
        List<SeenTitle> seen, String? index, Map<String, int> palettes) =>
    Isolate.run(() => planIntro(seen, index, palettes));

const _imageBudget = Duration(seconds: 5);

Future<IntroImage?> _image(Ref ref, LibraryJson json) async {
  try {
    final item = ItemBaseModel.fromBaseDto(
        BaseItemDto.fromJson(jsonDecode(jsonEncode(json)) as LibraryJson), ref);
    final backdrop = item.getPosters?.backDrop?.firstOrNull;
    if (backdrop == null || backdrop.path.isEmpty) return null;
    final image = await _resolve(ResizeImage(backdrop.imageProvider,
            height: AppUpdateIntro.filmImageHeight,
            policy: ResizeImagePolicy.fit))
        .timeout(_imageBudget);
    return IntroImage(image, await _focus(image));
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

/// L'abscisse la plus détaillée de l'image : une bande étroite n'en montre
/// qu'un quart, autant que ce soit le bon.
Future<double> _focus(ui.Image image) async {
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
  return data == null
      ? .5
      : busiestColumn(data.buffer.asUint8List(), _focusWidth, _focusHeight, 12);
}

/// Le centre (0 à 1) de la fenêtre de [window] colonnes au plus fort
/// contraste, dans une image RGBA.
double busiestColumn(List<int> rgba, int width, int height, int window) {
  double light(int x, int y) {
    final i = (y * width + x) * 4;
    return .3 * rgba[i] + .59 * rgba[i + 1] + .11 * rgba[i + 2];
  }

  final columns = List.filled(width, 0.0);
  for (var x = 1; x < width; x++) {
    for (var y = 1; y < height; y++) {
      columns[x] += (light(x, y) - light(x - 1, y)).abs() +
          (light(x, y) - light(x, y - 1)).abs();
    }
  }
  var best = -1.0, at = width / 2;
  for (var x = 0; x + window <= width; x++) {
    var sum = 0.0;
    for (var k = 0; k < window; k++) {
      // Le milieu de la fenêtre compte plus que ses bords.
      sum += columns[x + k] * math.sin(math.pi * (k + .5) / window);
    }
    if (sum > best) {
      best = sum;
      at = x + window / 2;
    }
  }
  return at / width;
}
