import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'package:kinos/letterboxd/friends/letterboxd_reviews.dart';
import 'package:kinos/stats/history/history_model.dart';
import 'package:kinos/stats/history/history_section.dart' show SeanceVisual;
import 'package:kinos/stats/history/history_share.dart';
import 'package:kinos/stats/history/history_ticket.dart';
import 'package:kinos/stats/viewing_log.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/theme/palette_service.dart' show MeshZone;

Seance _seance(
        {SeanceVenue venue = SeanceVenue.home,
        SeanceSpecial? special,
        String? review,
        bool episode = false,
        int number = 1}) =>
    Seance(
      event: ViewingEvent(
          identity: 'tmdb:movie:1',
          kind: episode ? 'episode' : 'movie',
          title:
              episode ? 'Le gouffre des malheurs' : 'Dune : Troisième partie',
          seriesTitle: episode ? 'Severance' : null,
          season: episode ? 2 : null,
          episode: episode ? 4 : null,
          at: DateTime(2026, 12, 16, 21, 4),
          year: 2026,
          runtimeSeconds: 9960,
          directors: episode ? const [] : const ['Denis Villeneuve'],
          cast: const [
            'Timothée Chalamet',
            'Zendaya',
            'Robert Pattinson'
          ],
          sources: {
            venue == SeanceVenue.home
                ? ViewingSource.kinos
                : ViewingSource.letterboxd
          }),
      venue: venue,
      number: number,
      special: special,
      specialDetail: special == null ? null : '2 jours avant la sortie',
      rating: episode ? null : 8,
      review: review == null
          ? null
          : LetterboxdReview(id: 'r', slug: 'dune', excerpt: review),
    );

const _long = 'Villeneuve ferme la boucle sans chercher à plaire, et c’est '
    'tout à son honneur. Là où la Deuxième partie empilait les morceaux de '
    'bravoure, celle-ci se resserre sur Paul. Moins de souffle, plus de '
    'silence. La photographie abandonne l’ocre pour un gris de cendre. Il y a '
    'des longueurs au milieu, et je ne suis pas sûr que le montage tienne au '
    'second visionnage. Mais la dernière demi-heure est d’une froideur '
    'magnifique. Je ressors lessivé, et un peu ébloui.';

const _short = "Ya kurosawa et puis le reste avec l'océan atlantique qui "
    'les sépare';

/// Rend les tickets dans une image (pour les regarder), et vérifie
/// qu'aucun ne déborde.
void main() {
  setUpAll(() async {
    await initializeDateFormatting('fr');
    // La vraie police : les débordements mesurés sont ceux de Kinos.
    final inter = FontLoader('Inter')
      ..addFont(File('assets/fonts/inter/Inter-VariableFont_opsz_wght.ttf')
          .readAsBytes()
          .then((b) => ByteData.view(b.buffer)));
    await inter.load();
  });

  testWidgets('les tickets se composent sans déborder', (tester) async {
    tester.view.physicalSize = const Size(2400, 3400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const tint = Color(0xFF7A3418);
    const verso =
        Size(AppHistoryLayout.ticketWidth, AppHistoryLayout.ticketHeight);
    // Une affiche orange en bas, bleu nuit et pourpre en haut.
    const zones = [
      MeshZone(Color(0xFF6A3010), .2, .8, .9),
      MeshZone(Color(0xFF5A2A12), .6, .85, .6),
      MeshZone(Color(0xFF123A52), .85, .7, .7),
      MeshZone(Color(0xFF1A2050), .1, .2, .8),
      MeshZone(Color(0xFF4A1A48), .7, .3, .7),
    ];
    Widget ticket(Seance s,
            {Size size = verso,
            String? originalTitle,
            List<MeshZone> zones = const []}) =>
        SeanceTicket(
            seance: s,
            tint: tint,
            zones: zones,
            layout: TicketLayout.verso,
            size: size,
            originalTitle: originalTitle,
            serial: 'N° 2026-0112',
            review: s.review?.excerpt,
            more: s.review != null);
    final key = GlobalKey();
    SeanceVisual visual(Seance s) => SeanceVisual(seance: s, tint: tint);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        backgroundColor: AppColors.background,
        body: RepaintBoundary(
          key: key,
          child: ColoredBox(
            color: AppColors.background,
            child: Padding(
              padding: const EdgeInsets.all(40),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(spacing: 24, runSpacing: 40, children: [
                      for (final venue in SeanceVenue.values)
                        SeanceTicket(
                            seance: _seance(venue: venue),
                            tint: tint,
                            layout: TicketLayout.recto,
                            size: verso),
                      ticket(_seance()),
                      ticket(_seance(episode: true)),
                      ticket(_seance(venue: SeanceVenue.elsewhere)),
                      ticket(_seance(venue: SeanceVenue.cinema, number: 3)),
                      ticket(_seance(
                          venue: SeanceVenue.cinema,
                          special: SeanceSpecial.preview)),
                      ticket(_seance(
                          venue: SeanceVenue.cinema,
                          special: SeanceSpecial.openingDay)),
                      ticket(_seance(
                          venue: SeanceVenue.cinema,
                          special: SeanceSpecial.rerelease)),
                      ticket(_seance(review: 'Coppola serait fier'),
                          zones: zones),
                      ticket(_seance(special: SeanceSpecial.classic),
                          zones: zones),
                      ticket(
                          _seance(
                              venue: SeanceVenue.cinema,
                              special: SeanceSpecial.preview,
                              review: _long),
                          originalTitle: 'Dune: Part Three'),
                    ]),
                    const SizedBox(height: 40),
                    Wrap(spacing: 24, children: [
                      // Critique courte, auto ; puis affiche réglée à la
                      // main, et le noir.
                      for (final (size, review) in [
                        (null, 'Coppola serait fier'),
                        (null, null),
                        (.2, 'Coppola serait fier'),
                      ])
                        SizedBox(
                          width: 270,
                          height: 480,
                          child: FittedBox(
                            child: SizedBox.fromSize(
                              size: AppHistoryLayout.storyDesign,
                              child: SeanceStory(
                                visual: visual(_seance(review: review)),
                                layout: ShareLayout.ticket,
                                show: ShareShow.both,
                                review: review,
                                posterSize: size,
                                background: size == null
                                    ? ShareBackground.tint
                                    : ShareBackground.black,
                                serial: 'N° 2026-0117',
                              ),
                            ),
                          ),
                        ),
                    ]),
                    const SizedBox(height: 40),
                    Wrap(spacing: 24, children: [
                      for (final show in ShareShow.values)
                        SizedBox(
                          width: 270,
                          height: 480,
                          child: FittedBox(
                            child: SizedBox.fromSize(
                              size: AppHistoryLayout.storyDesign,
                              child: SeanceStory(
                                visual: visual(_seance(
                                    venue: SeanceVenue.cinema,
                                    special: SeanceSpecial.preview,
                                    review: _long)),
                                layout: ShareLayout.ticket,
                                show: show,
                                review: show == ShareShow.both
                                    ? excerptOf(_long)
                                    : _long,
                                reviewCut: show == ShareShow.both,
                                serial: 'N° 2026-0112',
                              ),
                            ),
                          ),
                        ),
                      // Un classique à la maison, affiche réglée à la
                      // main : la critique de deux lignes tient en entier.
                      for (final size in [.5, .8, 1.0])
                        SizedBox(
                          width: 270,
                          height: 480,
                          child: FittedBox(
                            child: SizedBox.fromSize(
                              size: AppHistoryLayout.storyDesign,
                              child: SeanceStory(
                                visual: visual(_seance(
                                    special: SeanceSpecial.classic,
                                    review: _short)),
                                layout: ShareLayout.ticket,
                                show: ShareShow.both,
                                review: _short,
                                posterSize: size,
                                serial: 'N° 2026-0073',
                              ),
                            ),
                          ),
                        ),
                      SizedBox(
                        width: 270,
                        height: 480,
                        child: FittedBox(
                          child: SizedBox.fromSize(
                            size: AppHistoryLayout.storyDesign,
                            child: SeanceStory(
                              visual: visual(_seance(
                                  venue: SeanceVenue.cinema,
                                  special: SeanceSpecial.openingDay,
                                  review: _long)),
                              layout: ShareLayout.poster,
                              show: ShareShow.both,
                              review: excerptOf(_long, max: 150),
                            ),
                          ),
                        ),
                      ),
                    ]),
                  ]),
            ),
          ),
        ),
      ),
    ));
    await tester.pump();
    expect(tester.takeException(), isNull);
    // Aucune critique coupée là où elle avait la place.
    for (final paragraph in tester.renderObjectList<RenderParagraph>(
        find.textContaining(_short.substring(0, 20), findRichText: true))) {
      expect(paragraph.didExceedMaxLines, isFalse);
    }
    final out = Platform.environment['HISTORY_TICKETS_PNG'];
    if (out == null) return;
    await tester.runAsync(() async {
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage();
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      await File(out).writeAsBytes(bytes!.buffer.asUint8List());
    });
  });

  testWidgets('le ticket se retourne : une face sort, puis l\'autre entre',
      (tester) async {
    Widget flip(bool verso) => MaterialApp(
        home: Center(
            child: TicketFlip(
                verso: verso,
                recto: const Text('recto'),
                back: const Text('verso'))));
    await tester.pumpWidget(flip(false));
    expect(find.text('recto'), findsOneWidget);
    await tester.pumpWidget(flip(true));
    // La face montrée sort d'abord, seule.
    await tester.pump(AppHistoryLayout.flipOut ~/ 2);
    expect(find.text('recto'), findsOneWidget);
    expect(find.text('verso'), findsNothing);
    // Puis l'autre entre, seule.
    await tester.pump(AppHistoryLayout.flipOut);
    expect(find.text('recto'), findsNothing);
    expect(find.text('verso'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.text('verso'), findsOneWidget);
    expect(tester.widget<AnimatedBuilder>(find.byType(AnimatedBuilder).last),
        isNotNull);
  });
}
