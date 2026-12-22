import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:kinos/jellyfin/enum_models.dart';
import 'package:kinos/l10n/generated/app_localizations.dart';
import 'package:kinos/localization_delegates.dart';
import 'package:kinos/models/items/episode_model.dart';
import 'package:kinos/models/items/item_shared_models.dart';
import 'package:kinos/models/items/media_streams_model.dart';
import 'package:kinos/models/items/overview_model.dart';
import 'package:kinos/models/items/season_model.dart';
import 'package:kinos/screens/details_screens/series_detail_screen.dart';
import 'package:kinos/screens/shared/media/episode_row.dart';
import 'package:kinos/screens/shared/media/season_episode_section.dart';
import 'package:kinos/screens/shared/media/series_episodes.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/widgets/shared/glass_tabs.dart';
import 'package:kinos/widgets/shared/media_progress_bar.dart';

EpisodeModel _episode(int season, int number,
        {bool played = false, double progress = 0}) =>
    EpisodeModel(
      seriesName: 'Série',
      season: season,
      episode: number,
      episodeEnd: null,
      name: 'Titre $number',
      id: 's$season-e$number',
      // Disponible, pas « manquant ».
      location: ItemLocation.filesystem,
      dateAired: DateTime(2022, 3, number),
      overview: OverviewModel(
          runTime: const Duration(minutes: 40),
          summary: 'Résumé S$season É$number.'),
      parentId: 'series-1',
      playlistId: null,
      images: null,
      childCount: null,
      primaryRatio: null,
      userData: UserData(played: played, progress: progress),
      parentImages: null,
      mediaStreams: MediaStreamsModel(versionStreams: const []),
    );

SeasonModel _season(int number, List<EpisodeModel> episodes) => SeasonModel(
      parentImages: null,
      seasonName: 'Saison $number',
      episodes: episodes,
      episodeCount: episodes.length,
      seriesId: 'series-1',
      season: number,
      seriesName: 'Série',
      name: 'Saison $number',
      id: 's$number',
      overview: const OverviewModel(),
      parentId: 'series-1',
      playlistId: null,
      images: null,
      childCount: episodes.length,
      primaryRatio: null,
      userData: const UserData(),
      canDelete: false,
      canDownload: false,
    );

/// Neuf épisodes, quatre vus, le cinquième entamé.
final _first = _season(1, [
  for (var i = 1; i <= 9; i++)
    _episode(1, i, played: i < 5, progress: i == 5 ? 50 : 0)
]);
final _second = _season(2, [for (var i = 1; i <= 3; i++) _episode(2, i)]);

final _above = FocusNode(debugLabel: 'above');
final _below = FocusNode(debugLabel: 'below');

Future<void> _pump(WidgetTester tester, List<SeasonModel> seasons) async {
  await initializeDateFormatting('fr');
  tester.view.physicalSize = const Size(1700, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ProviderScope(
      child: MaterialApp(
    theme: buildAppTheme(),
    localizationsDelegates: KinosLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(
      body: SingleChildScrollView(
        child: Column(children: [
          // À droite, loin de l'onglet ouvert.
          Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                  focusNode: _above,
                  onPressed: () {},
                  child: const Text('Au-dessus'))),
          SeasonEpisodeSection(
              seriesPresentation: true,
              seasons: seasons,
              contentPadding: const EdgeInsets.symmetric(horizontal: 100)),
          Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                  focusNode: _below,
                  onPressed: () {},
                  child: const Text('En dessous'))),
        ]),
      ),
    ),
  )));
  await tester.pumpAndSettle();
}

/// Le texte de l'élément qui a le focus.
bool _focusOn(WidgetTester tester, String text) {
  final node = FocusManager.instance.primaryFocus?.context;
  if (node == null) return false;
  return find
      .descendant(
          of: find.byElementPredicate((e) => e == node),
          matching: find.text(text))
      .evaluate()
      .isNotEmpty;
}

void main() {
  test('l’avancée d’une saison', () {
    expect(seasonProgress(_first.episodes), '4 vus sur 9, reste 3 h');
    expect(seasonProgress(_second.episodes), '3 épisodes, 2 h');
    expect(
        seasonProgress(
            [for (var i = 1; i <= 7; i++) _episode(1, i, played: true)]),
        '7 épisodes, tous vus');
    expect(seasonProgress([_episode(1, 1, progress: 50), _episode(1, 2)]),
        '0 vu sur 2, reste 1 h');
  });

  testWidgets('le bouton Lire', (tester) async {
    await _pump(tester, [_first]);
    final l10n = AppLocalizations.of(tester.element(find.byType(EpisodeRow)));
    String label(EpisodeModel e, {bool seen = false}) =>
        seriesPlayLabel(l10n, e, allSeen: seen);
    expect(label(_episode(1, 1, played: true), seen: true), 'Revoir');
    expect(label(_episode(1, 5, progress: 10)), contains('S1 E5'));
    expect(label(_episode(2, 8)), contains('S2 E8'));
  });

  testWidgets('la rangée s’ouvre sur l’épisode en cours, en deuxième place',
      (tester) async {
    await _pump(tester, [_first, _second]);
    const step =
        AppDetailLayout.seriesEpisodeWidth + AppDetailLayout.seriesEpisodeGap;
    double left(int n) =>
        tester.getTopLeft(find.text('$n. Titre $n', skipOffstage: false)).dx;
    final edge = tester.getTopLeft(find.byType(EpisodeRow)).dx;
    expect(left(4) - edge, inInclusiveRange(0, 8));
    expect(left(5) - left(4), step);
    // L'épisode sorti à gauche est effacé.
    double opacity(int n) => tester
        .widget<Opacity>(find
            .ancestor(
                of: find.text('$n. Titre $n', skipOffstage: false),
                matching: find.byType(Opacity, skipOffstage: false))
            .last)
        .opacity;
    expect(opacity(3), 0);
    expect(opacity(4), 1);
    // Une barre pour l'épisode entamé seulement, jamais pour un vu.
    expect(
        tester
            .widgetList<MediaProgressBar>(
                find.byType(MediaProgressBar, skipOffstage: false))
            .where((b) => b.progress > 0),
        hasLength(1));
    expect(find.text('reste 20 min'), findsOneWidget);
    expect(find.text('Résumé S1 É5.'), findsOneWidget);
    // Jusqu'au bout : la rangée s'arrête encore sur un épisode entier.
    final row = tester.getRect(find.byType(EpisodeRow));
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(row.center);
    await tester.pumpAndSettle();
    while (left(9) > row.right) {
      await tester.tap(find.byTooltip('Épisodes suivants'));
      await tester.pumpAndSettle();
    }
    expect((left(9) - edge) % step, inInclusiveRange(0, 8));
    expect(tester.getRect(find.text('9. Titre 9')).right,
        lessThanOrEqualTo(row.right));
  });

  testWidgets('le résumé suit la souris, puis reste', (tester) async {
    await _pump(tester, [_first]);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(tester.getCenter(find.text('6. Titre 6')));
    await tester.pumpAndSettle();
    expect(find.text('Résumé S1 É6.'), findsOneWidget);
    expect(find.text('Résumé S1 É5.'), findsNothing);
    await mouse.moveTo(Offset.zero);
    await tester.pumpAndSettle();
    expect(find.text('Résumé S1 É6.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('au clavier : saisons, épisodes, et retour', (tester) async {
    await _pump(tester, [_first, _second]);
    Future<void> press(LogicalKeyboardKey key) async {
      await tester.sendKeyDownEvent(key);
      await tester.pumpAndSettle();
      await tester.sendKeyUpEvent(key);
      await tester.pumpAndSettle();
    }

    _above.requestFocus();
    await tester.pump();
    await press(LogicalKeyboardKey.arrowDown);
    expect(_focusOn(tester, 'Saison 1'), isTrue);
    await press(LogicalKeyboardKey.arrowDown);
    expect(_focusOn(tester, '5. Titre 5'), isTrue);
    // ← atteint les épisodes sortis de la rangée, jusqu'au premier.
    for (var i = 4; i >= 1; i--) {
      await press(LogicalKeyboardKey.arrowLeft);
      expect(_focusOn(tester, '$i. Titre $i'), isTrue, reason: '$i');
    }
    for (var i = 2; i <= 9; i++) {
      await press(LogicalKeyboardKey.arrowRight);
      expect(_focusOn(tester, '$i. Titre $i'), isTrue, reason: '$i');
    }
    expect(find.text('Résumé S1 É9.'), findsOneWidget);
    await press(LogicalKeyboardKey.arrowUp);
    expect(_focusOn(tester, 'Saison 1'), isTrue);
    await press(LogicalKeyboardKey.arrowDown);
    expect(_focusOn(tester, '9. Titre 9'), isTrue);
    await press(LogicalKeyboardKey.arrowDown);
    expect(_below.hasFocus, isTrue);
    await press(LogicalKeyboardKey.arrowUp);
    expect(_focusOn(tester, '9. Titre 9'), isTrue);
    await press(LogicalKeyboardKey.arrowUp);
    await press(LogicalKeyboardKey.arrowUp);
    expect(_above.hasFocus, isTrue);
  });

  testWidgets('« Tout voir » déplie la saison, sauf une courte',
      (tester) async {
    await _pump(tester, [_first, _second]);
    await tester.tap(find.text('Tout voir'));
    await tester.pumpAndSettle();
    expect(find.byType(GridView), findsOneWidget);
    for (var i = 1; i <= 9; i++) {
      expect(find.text('$i. Titre $i'), findsOneWidget);
    }
    await tester.tap(find.text('Replier'));
    await tester.pumpAndSettle();
    expect(find.byType(GridView), findsNothing);
    await tester.tap(
        find.byWidgetPredicate((w) => w is GlassTab && w.label == 'Saison 2'));
    await tester.pumpAndSettle();
    expect(find.text('Tout voir'), findsNothing);
    expect(find.text('Résumé S2 É1.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
