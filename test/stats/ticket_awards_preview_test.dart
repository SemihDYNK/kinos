import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'package:kinos/stats/history/awards.dart';
import 'package:kinos/stats/history/history_model.dart';
import 'package:kinos/stats/history/history_ticket.dart';
import 'package:kinos/stats/viewing_log.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/theme/palette_service.dart';

/// Les tickets primés. Pour les regarder : AWARDS_PNG=chemin.png, et
/// AWARDS_POSTERS=dossier d'affiches 1.jpg, 2.jpg…
void main() {
  setUpAll(() async {
    await initializeDateFormatting('fr');
    await (FontLoader('Inter')
          ..addFont(File('assets/fonts/inter/Inter-VariableFont_opsz_wght.ttf')
              .readAsBytes()
              .then((b) => ByteData.view(b.buffer))))
        .load();
  });

  const size =
      Size(AppHistoryLayout.ticketWidth, AppHistoryLayout.ticketHeight);

  Seance film(String title, int year, {int? rating, bool cinema = false}) {
    final awards = filmAwards(titles: [title], year: year);
    final special = prizeOf(awards)!;
    return Seance(
      event: ViewingEvent(
          identity: 'tmdb:movie:$title',
          kind: 'movie',
          title: title,
          at: DateTime(2026, 12, 12, 20, 40),
          year: year,
          sources: {cinema ? ViewingSource.letterboxd : ViewingSource.kinos}),
      venue: cinema ? SeanceVenue.cinema : SeanceVenue.home,
      number: 1,
      special: special.$1,
      specialDetail: special.$2,
      rating: rating,
      prizes: [for (final a in awards) a.prize],
      awards: awardLine(awards),
    );
  }

  (Seance, SeasonEndInfo) end(String series, int tmdb, int season, int seasons,
      {int? rating}) {
    final all = emmyAwards(tmdbId: tmdb, title: series, since: null);
    final finale = season == seasons;
    final awards = [
      for (final a in all)
        if (finale || a.season == season) a
    ];
    return (
      Seance(
        event: ViewingEvent(
            identity: 'tmdb:episode:$series',
            kind: 'episode',
            title: 'Dernier épisode',
            seriesTitle: series,
            season: season,
            episode: 10,
            at: DateTime(2026, 12, 12, 20, 40),
            year: 2013,
            sources: {ViewingSource.kinos}),
        venue: SeanceVenue.home,
        number: 1,
        special:
            finale ? SeanceSpecial.seriesFinale : SeanceSpecial.seasonFinale,
        rating: rating,
        prizes: {for (final a in awards) a.prize}.toList(),
        awards: awardLine(awards),
      ),
      SeasonEndInfo(
          season: season,
          seasons: seasons,
          episodes: 10,
          totalEpisodes: 62,
          span: '2008 – 2013',
          studios: const ['AMC'],
          cast: const ['Bryan Cranston'],
          awarded: all.map((a) => a.season).nonNulls.toSet())
    );
  }

  testWidgets('les prix se dessinent', (tester) async {
    final out = Platform.environment['AWARDS_PNG'];
    final folder = Platform.environment['AWARDS_POSTERS'];
    tester.view.physicalSize = const Size(2360, 1530);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final posters = [
      for (var i = 1; i <= 9; i++)
        FileImage(File(
            folder == null ? 'assets/marketing/banner.png' : '$folder/$i.jpg'))
    ];
    final zones = <List<MeshZone>>[];
    await tester.runAsync(() async {
      for (final poster in posters) {
        final done = Completer<ui.Image>();
        poster
            .resolve(ImageConfiguration.empty)
            .addListener(ImageStreamListener((info, _) {
          if (!done.isCompleted) done.complete(info.image.clone());
        }));
        final image = await done.future;
        final bytes = await image.toByteData();
        zones.add(pageMeshZones(
            bytes!.buffer.asUint8List(), image.width, image.height));
      }
    });
    Widget ticket(int poster, Seance s,
            {SeasonEndInfo? end,
            TicketLayout layout = TicketLayout.recto,
            bool exported = false}) =>
        SizedBox.fromSize(
          size: size,
          child: SeanceTicket(
            seance: s,
            tint: const Color(0xFF3A2A20),
            zones: zones[poster],
            image: posters[poster],
            seasonPosters: end == null
                ? const []
                : end.season == end.seasons
                    ? [for (var i = 0; i < end.seasons; i++) posters[i % 9]]
                    : [posters[poster]],
            seasonEnd: end,
            layout: layout,
            exported: exported,
            followMouse: !exported,
            size: size,
            serial: 'N° 2026-0042',
          ),
        );
    final crown = end('The Crown', 65494, 4, 6, rating: 10);
    final frasier = end('Frasier', 3452, 11, 11, rating: 10);
    final breaking = end('Breaking Bad', 1396, 5, 5, rating: 10);
    final key = GlobalKey();
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        backgroundColor: AppColors.background,
        body: RepaintBoundary(
          key: key,
          child: ColoredBox(
            color: AppColors.background,
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Wrap(spacing: 24, runSpacing: 24, children: [
                ticket(0, film('Oppenheimer', 2023, rating: 10)),
                ticket(1, film('Apocalypse Now', 1979, rating: 10)),
                ticket(2, film('Titane', 2021, rating: 10, cinema: true)),
                ticket(3, film('La Nuit du 12', 2022, rating: 10)),
                ticket(4, film('Parasite', 2019, rating: 10)),
                ticket(5, film('Amour', 2012, rating: 10)),
                ticket(7, crown.$1, end: crown.$2),
                ticket(8, breaking.$1, end: breaking.$2),
                ticket(8, frasier.$1, end: frasier.$2),
                ticket(6, film('Anora', 2024, rating: 8)),
                ticket(6, film('Dheepan', 2015, rating: 8)),
                ticket(4, film('Elle', 2016, rating: 8, cinema: true)),
                ticket(1, film('Apocalypse Now', 1979, rating: 10),
                    exported: true),
                ticket(3, film('La Nuit du 12', 2022, rating: 10),
                    exported: true),
                ticket(1, film('Apocalypse Now', 1979, rating: 10),
                    layout: TicketLayout.verso),
                ticket(3, film('La Nuit du 12', 2022, rating: 10),
                    layout: TicketLayout.verso),
                ticket(7, crown.$1, end: crown.$2, layout: TicketLayout.verso),
                ticket(4, film('Parasite', 2019, rating: 8),
                    layout: TicketLayout.verso),
              ]),
            ),
          ),
        ),
      ),
    ));
    await tester.pump();
    expect(tester.takeException(), isNull);

    // La souris éclaire le dessin, sans rien casser.
    final mouse = await tester.createGesture(kind: ui.PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(tester.getCenter(find.byType(SeanceTicket).first));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    if (out == null) return;
    await tester.runAsync(() async {
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 1.5);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      await File(out).writeAsBytes(bytes!.buffer.asUint8List());
    });
  });
}
