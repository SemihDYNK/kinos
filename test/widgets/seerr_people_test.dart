import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:kinos/models/items/item_shared_models.dart';
import 'package:kinos/models/seerr/seerr_dashboard_model.dart';
import 'package:kinos/models/items/images_models.dart';
import 'package:kinos/providers/seerr/seerr_details_provider.dart';
import 'package:kinos/providers/seerr_user_provider.dart';
import 'package:kinos/providers/user_provider.dart';
import 'package:kinos/routes/auto_router.gr.dart';
import 'package:kinos/screens/seerr/seerr_details_screen.dart';
import 'package:kinos/seerr/seerr_models.dart';
import 'package:kinos/util/focus_provider.dart';

import 'seerr_discovery_section_test.dart'
    show PendingDetailsRouter, TestUser, shell;

final _poster = SeerrDashboardPosterModel(
    id: 'poster',
    type: SeerrMediaType.movie,
    tmdbId: 42,
    title: 'Titre',
    overview: 'Résumé',
    images: ImagesData(),
    jellyfinItemId: null,
    mediaStatus: SeerrMediaStatus.unknown);

class _Details extends SeerrDetails {
  @override
  SeerrDetailsModel build(
          {required int tmdbId,
          required SeerrMediaType mediaType,
          SeerrDashboardPosterModel? poster}) =>
      SeerrDetailsModel(
          tmdbId: tmdbId,
          mediaType: mediaType,
          poster: _poster,
          people: [
            Person(id: '3084', name: 'Marlon Brando', role: 'Vito'),
            Person(id: '', name: 'Sans Fiche', role: 'Figurant'),
          ]);
  @override
  Future<void> fetch() async {}
}

class _SeerrUser extends SeerrUser {
  @override
  SeerrUserModel? build() => null;
}

void main() {
  Future<PendingDetailsRouter> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1400, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final router = PendingDetailsRouter();
    addTearDown(router.dispose);
    await tester.pumpWidget(ProviderScope(
        overrides: [
          userProvider.overrideWith(TestUser.new),
          seerrUserProvider.overrideWith(_SeerrUser.new),
          seerrDetailsProvider(
                  tmdbId: 42, mediaType: SeerrMediaType.movie, poster: _poster)
              .overrideWith(_Details.new),
        ],
        child: StackRouterScope(
            controller: router,
            stateHash: 0,
            child: shell(SliverToBoxAdapter(
                child: SizedBox(
                    height: 2400,
                    child: SeerrDetailsScreen(
                        mediaType: 'movie', tmdbId: 42, poster: _poster)))))));
    await tester.pump(const Duration(seconds: 1));
    return router;
  }

  Finder photo(String name) => find.descendant(
      of: find
          .ancestor(of: find.text(name), matching: find.byType(Column))
          .first,
      matching: find.byType(FocusButton));

  void expectBrando(PendingDetailsRouter router) {
    final route = router.opened as EntityRoute;
    expect(route.args!.kind, 'person');
    expect(route.args!.id, 3084);
    expect(route.args!.name, 'Marlon Brando');
  }

  testWidgets('a photo opens the page of the person', (tester) async {
    final router = await open(tester);
    await tester.tap(photo('Marlon Brando'));
    await tester.pump(const Duration(seconds: 1));
    expectBrando(router);
  });

  testWidgets('the name and the keyboard open it too', (tester) async {
    var router = await open(tester);
    await tester.tap(find.text('Marlon Brando'));
    expectBrando(router);
    await tester.pumpWidget(const SizedBox());
    router = await open(tester);
    tester
        .state<FocusButtonState>(photo('Marlon Brando'))
        .focusNode
        .requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expectBrando(router);
  });

  testWidgets('without a TMDB id, a person does not open', (tester) async {
    final router = await open(tester);
    await tester.tap(photo('Sans Fiche'), warnIfMissed: false);
    await tester.tap(find.text('Sans Fiche'), warnIfMissed: false);
    await tester.pump(const Duration(seconds: 1));
    expect(router.opened, isNull);
  });
}
