import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:kinos/l10n/generated/app_localizations.dart';
import 'package:kinos/models/items/media_streams_model.dart';
import 'package:kinos/models/items/movie_model.dart';
import 'package:kinos/models/items/overview_model.dart';
import 'package:kinos/models/items/item_shared_models.dart';
import 'package:kinos/profiles/servers/profile_providers.dart';
import 'package:kinos/ratings/end_rating.dart';
import 'package:kinos/ratings/kinos_ratings.dart';
import 'package:kinos/screens/video_player/components/player_end_rating.dart';
import 'package:kinos/screens/video_player/components/video_player_next_wrapper.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/util/motion_input.dart';

final _film = MovieModel(
    name: 'Le dormeur',
    id: 'film',
    originalTitle: '',
    premiereDate: DateTime(2020),
    sortName: '',
    status: '',
    overview: const OverviewModel(genres: [], summary: ''),
    parentId: null,
    playlistId: null,
    images: null,
    parentImages: null,
    mediaStreams: MediaStreamsModel(versionStreams: []),
    childCount: null,
    primaryRatio: null,
    userData: const UserData(),
    canDownload: null,
    canDelete: null);

void main() {
  late ProviderContainer container;
  final held = <bool>[];
  var quits = 0, stays = 0;

  Future<void> pump(WidgetTester tester, Widget child) async {
    held.clear();
    quits = stays = 0;
    container = ProviderContainer(overrides: [
      activeServerKeyProvider.overrideWithValue('a'),
      kinosRatingStoreProvider.overrideWithValue(null),
    ]);
    addTearDown(container.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
            theme: buildAppTheme(),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: MotionInputBoundary(
                child: Scaffold(body: Center(child: child))))));
    await tester.pump();
  }

  int? rating() => container
      .read(kinosRatingsProvider)[playedRatingIdentity(_film, 'a')]
      ?.value;

  testWidgets('un clic sur la moitié d’une étoile note le titre',
      (tester) async {
    await pump(
        tester,
        SizedBox(
            width: 420, child: PlayerEndRating(item: _film, onHold: held.add)));
    await tester.tap(find.byKey(const ValueKey('star-7')));
    await tester.pump();
    expect(rating(), 7);
    expect(find.text('Noté, et marqué vu'), findsOneWidget);
    expect(held.last, false);
  });

  testWidgets('au clavier, la note se choisit puis se valide ; partir l’oublie',
      (tester) async {
    await pump(
        tester,
        EndTile(
            item: _film,
            active: true,
            onQuit: () => quits++,
            onStay: () => stays++));
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump(const Duration(milliseconds: 300));
    expect(rating(), isNull);
    // La ligne de la note montre qu'elle est choisie.
    final ring = tester.widget<AnimatedContainer>(find
        .descendant(
            of: find.byType(PlayerEndRating),
            matching: find.byType(AnimatedContainer))
        .first);
    expect(((ring.decoration! as BoxDecoration).border! as Border).top.color,
        AppColors.focus);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(rating(), 7);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(rating(), 7);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect((quits, stays), (1, 0));
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect((quits, stays), (1, 1));
    expect(tester.takeException(), isNull);
  });
}
