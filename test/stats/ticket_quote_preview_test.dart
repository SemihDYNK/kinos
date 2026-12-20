import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:kinos/stats/history/history_model.dart';
import 'package:kinos/stats/history/history_section.dart' show SeanceVisual;
import 'package:kinos/stats/history/history_share.dart';
import 'package:kinos/stats/history/history_ticket.dart';
import 'package:kinos/stats/viewing_log.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/theme/palette_service.dart' show MeshZone;

/// Rend les matières des tickets sur de vraies images (pour les regarder) :
/// QUOTE_PNG=chemin.png.
void main() {
  setUpAll(() async {
    await initializeDateFormatting('fr');
    final inter = FontLoader('Inter')
      ..addFont(File('assets/fonts/inter/Inter-VariableFont_opsz_wght.ttf')
          .readAsBytes()
          .then((b) => ByteData.view(b.buffer)));
    await inter.load();
    for (final (family, file) in [
      ('BarlowCondensed', 'barlow_condensed/BarlowCondensed-Bold.ttf'),
      ('Rubik', 'rubik/Rubik-VariableFont_wght.ttf'),
      ('OpenSans', 'opensans/OpenSans.ttf'),
    ]) {
      final loader = FontLoader(family)
        ..addFont(File('assets/fonts/$file')
            .readAsBytes()
            .then((b) => ByteData.view(b.buffer)));
      await loader.load();
    }
  });

  testWidgets('la citation et le format se dessinent', (tester) async {
    final out = Platform.environment['QUOTE_PNG'];
    tester.view.physicalSize = const Size(2200, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const size =
        Size(AppHistoryLayout.ticketWidth, AppHistoryLayout.ticketHeight);
    final poster = FileImage(File('assets/marketing/banner.png'));
    final logo = FileImage(File('assets/marketing/play_store_icon.png'));
    final other =
        FileImage(File('assets/macos-dmg/Fladder-DMG-Background.jpg'));
    Seance seance(SeanceSpecial? special, SeanceVenue venue,
            {bool episode = false,
            double y = .5,
            double x = 0,
            double size = 1,
            QuoteFont font = QuoteFont.inter}) =>
        Seance(
          event: ViewingEvent(
              identity: 'tmdb:movie:1',
              kind: episode ? 'episode' : 'movie',
              title: episode ? 'Felina' : 'Dune : Troisième partie',
              seriesTitle: episode ? 'Breaking Bad' : null,
              season: episode ? 5 : null,
              episode: episode ? 16 : null,
              at: DateTime(2026, 12, 16, 21, 4),
              year: 2019,
              sources: {
                venue == SeanceVenue.home
                    ? ViewingSource.kinos
                    : ViewingSource.letterboxd
              }),
          venue: venue,
          number: 1,
          special: special,
          specialDetail:
              special == SeanceSpecial.oscar ? 'Meilleur film · 2020' : null,
          rating: 8,
          format: venue == SeanceVenue.cinema ? SeanceFormat.imax70 : null,
          quote: SeanceQuote(
              text: 'Rien ne se passe,\ntout est là.',
              y: y,
              x: x,
              size: size,
              font: font),
        );
    Widget ticket(Seance s,
            {TicketLayout layout = TicketLayout.recto,
            String serial = 'N° 2026-0042'}) =>
        SizedBox.fromSize(
          size: size,
          child: SeanceTicket(
            seance: s,
            tint: const Color(0xFF7A3418),
            image: poster,
            logo: logo,
            seasonPosters: s.special == SeanceSpecial.seasonFinale
                ? [other]
                : [poster, other, poster, other, poster],
            seasonEnd: s.special == SeanceSpecial.seriesFinale ||
                    s.special == SeanceSpecial.seasonFinale
                ? SeasonEndInfo(
                    season: s.special == SeanceSpecial.seriesFinale ? 5 : 3,
                    seasons: 5,
                    episodes: 13,
                    totalEpisodes: 62,
                    span: '2008 – 2013',
                    studios: const ['AMC', 'Sony Pictures Television'],
                    cast: const ['Bryan Cranston', 'Aaron Paul', 'Anna Gunn'])
                : null,
            layout: layout,
            size: size,
            serial: serial,
          ),
        );
    final key = GlobalKey();
    await tester.runAsync(() async {
      for (final image in [poster, logo, other]) {
        final stream = image.resolve(ImageConfiguration.empty);
        final done = Future<void>(() async {
          final c = Completer();
          stream.addListener(ImageStreamListener((_, __) => c.complete()));
          await c.future;
        });
        await done;
      }
    });
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        backgroundColor: AppColors.background,
        body: RepaintBoundary(
          key: key,
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Wrap(spacing: 24, runSpacing: 24, children: [
              ticket(seance(null, SeanceVenue.home, y: .15, x: .5, size: 1.6)),
              ticket(seance(null, SeanceVenue.home,
                  y: .85, x: 1, size: 1.2, font: QuoteFont.condensed)),
              ticket(seance(SeanceSpecial.preview, SeanceVenue.cinema,
                  y: .5, x: .5, font: QuoteFont.italic)),
              ticket(
                  seance(SeanceSpecial.openingDay, SeanceVenue.cinema, y: 1)),
              ticket(seance(SeanceSpecial.oscar, SeanceVenue.home, y: 1)),
              ticket(seance(SeanceSpecial.rerelease, SeanceVenue.cinema, y: 1)),
              ticket(seance(SeanceSpecial.seasonFinale, SeanceVenue.home,
                  episode: true, y: 1)),
              ticket(seance(SeanceSpecial.openingDay, SeanceVenue.cinema),
                  layout: TicketLayout.verso),
              ticket(seance(null, SeanceVenue.cinema),
                  layout: TicketLayout.verso),
            ]),
          ),
        ),
      ),
    ));
    await tester.pump();
    expect(tester.takeException(), isNull);
    if (out == null) return;
    await tester.runAsync(() async {
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage();
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      await File(out).writeAsBytes(bytes!.buffer.asUint8List());
    });
  });

  testWidgets('le partage pose les faces', (tester) async {
    final out = Platform.environment['SHARE_PNG'];
    tester.view.physicalSize = const Size(2300, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final poster = FileImage(File('assets/marketing/banner.png'));
    await tester.runAsync(() async {
      final c = Completer<void>();
      poster
          .resolve(ImageConfiguration.empty)
          .addListener(ImageStreamListener((_, __) => c.complete()));
      await c.future;
    });
    Seance seance(int day) => Seance(
          event: ViewingEvent(
              identity: 'tmdb:movie:1',
              kind: 'movie',
              title: 'Dune : Troisième partie',
              at: DateTime(2026, 12, day, 21, 4),
              year: 2026,
              runtimeSeconds: 9960,
              directors: const ['Denis Villeneuve'],
              sources: {ViewingSource.kinos}),
          venue: SeanceVenue.home,
          number: 1,
          rating: 8,
        );
    SeanceVisual visual(int day) => SeanceVisual(
        seance: seance(day), tint: const Color(0xFF7A3418), image: poster);
    Widget story(ShareLayout layout, {bool versoFront = false}) => SizedBox(
          width: 400,
          height: 400 * 16 / 9,
          child: FittedBox(
            child: SizedBox.fromSize(
              size: AppHistoryLayout.storyDesign,
              child: SeanceStory(
                visual: visual(16),
                layout: layout,
                show: ShareShow.both,
                review: 'Une critique courte, pour voir.',
                serial: 'N° 2026-0100',
                versoFront: versoFront,
                background: ShareBackground.tint,
                others: [
                  for (final d in [2, 9, 16]) (visual(d), 'N° 2026-0$d'),
                ],
              ),
            ),
          ),
        );
    final key = GlobalKey();
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        backgroundColor: AppColors.background,
        body: RepaintBoundary(
          key: key,
          child: Wrap(spacing: 24, children: [
            story(ShareLayout.faces),
            story(ShareLayout.faces, versoFront: true),
            story(ShareLayout.verso),
            story(ShareLayout.all),
          ]),
        ),
      ),
    ));
    await tester.pump();
    expect(tester.takeException(), isNull);
    if (out == null) return;
    await tester.runAsync(() async {
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage();
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      await File(out).writeAsBytes(bytes!.buffer.asUint8List());
    });
  });

  testWidgets('les 5 étoiles, modificateur des matières', (tester) async {
    final out = Platform.environment['FIVE_PNG'];
    tester.view.physicalSize = const Size(2400, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const size =
        Size(AppHistoryLayout.ticketWidth, AppHistoryLayout.ticketHeight);
    final poster = FileImage(File('assets/marketing/banner.png'));
    final logo = FileImage(File('assets/marketing/play_store_icon.png'));
    final other =
        FileImage(File('assets/macos-dmg/Fladder-DMG-Background.jpg'));
    Seance seance(SeanceSpecial? special, SeanceVenue venue, int rating,
            {bool episode = false}) =>
        Seance(
          event: ViewingEvent(
              identity: 'tmdb:movie:1',
              kind: episode ? 'episode' : 'movie',
              title: episode ? 'Felina' : 'Dune : Troisième partie',
              seriesTitle: episode ? 'Breaking Bad' : null,
              season: episode ? 5 : null,
              episode: episode ? 16 : null,
              at: DateTime(2026, 12, 16, 21, 4),
              year: 2019,
              directors: const [
                'Denis Villeneuve'
              ],
              sources: {
                venue == SeanceVenue.home
                    ? ViewingSource.kinos
                    : ViewingSource.letterboxd
              }),
          venue: venue,
          number: 1,
          special: special,
          specialDetail:
              special == SeanceSpecial.oscar ? 'Meilleur film · 2020' : null,
          rating: rating,
        );
    Widget ticket(Seance s, TicketLayout layout, {bool exported = false}) =>
        SizedBox.fromSize(
          size: size,
          child: SeanceTicket(
            seance: s,
            tint: const Color(0xFF3A5A48),
            zones: const [
              MeshZone(Color(0xFF2FA37A), .3, .5, 1),
              MeshZone(Color(0xFF8A4A2A), .7, .5, 1),
            ],
            image: poster,
            logo: logo,
            seasonPosters: s.special == SeanceSpecial.seasonFinale
                ? [other]
                : [poster, other, poster, other, poster],
            seasonEnd: s.special == SeanceSpecial.seriesFinale ||
                    s.special == SeanceSpecial.seasonFinale
                ? SeasonEndInfo(
                    season: s.special == SeanceSpecial.seriesFinale ? 5 : 3,
                    seasons: 5,
                    episodes: 13,
                    totalEpisodes: 62,
                    span: '2008 – 2013',
                    studios: const ['AMC', 'Sony Pictures Television'],
                    cast: const ['Bryan Cranston', 'Aaron Paul', 'Anna Gunn'])
                : null,
            layout: layout,
            size: size,
            serial: 'N° 2026-0042',
            exported: exported,
          ),
        );
    await tester.runAsync(() async {
      for (final image in [poster, logo, other]) {
        final c = Completer<void>();
        image
            .resolve(ImageConfiguration.empty)
            .addListener(ImageStreamListener((_, __) => c.complete()));
        await c.future;
      }
    });
    final cases = [
      (null, SeanceVenue.home, false),
      (SeanceSpecial.preview, SeanceVenue.cinema, false),
      (SeanceSpecial.openingDay, SeanceVenue.cinema, false),
      (SeanceSpecial.oscar, SeanceVenue.home, false),
      (SeanceSpecial.rerelease, SeanceVenue.cinema, false),
      (SeanceSpecial.classic, SeanceVenue.home, false),
      (SeanceSpecial.seriesFinale, SeanceVenue.home, true),
      (SeanceSpecial.seasonFinale, SeanceVenue.home, true),
    ];
    final key = GlobalKey();
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        backgroundColor: AppColors.background,
        body: RepaintBoundary(
          key: key,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Wrap(spacing: 16, runSpacing: 16, children: [
              for (final (special, venue, episode) in cases) ...[
                ticket(seance(special, venue, 8, episode: episode),
                    TicketLayout.recto),
                ticket(seance(special, venue, 10, episode: episode),
                    TicketLayout.recto),
                ticket(seance(special, venue, 10, episode: episode),
                    TicketLayout.verso),
              ],
              ticket(seance(SeanceSpecial.oscar, SeanceVenue.home, 10),
                  TicketLayout.recto,
                  exported: true),
            ]),
          ),
        ),
      ),
    ));
    await tester.pump();
    expect(tester.takeException(), isNull);
    if (out == null) return;
    await tester.runAsync(() async {
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage();
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      await File(out).writeAsBytes(bytes!.buffer.asUint8List());
    });
  });
}
