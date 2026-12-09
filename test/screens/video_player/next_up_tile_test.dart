import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:kinos/jellyfin/jellyfin_open_api.swagger.dart';
import 'package:kinos/l10n/generated/app_localizations.dart';
import 'package:kinos/localization_delegates.dart';
import 'package:kinos/models/items/movie_model.dart';
import 'package:kinos/screens/video_player/components/video_player_next_wrapper.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/widgets/shared/progress_floating_button.dart';

void main() {
  testWidgets('la tuile se lit, Entrée lance la suite, Échap reste',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final controller = RestartableTimerController(
        const Duration(seconds: 30), const Duration(milliseconds: 33));
    addTearDown(controller.dispose);
    var played = 0, stayed = 0;
    await tester.pumpWidget(ProviderScope(
      child: MaterialApp(
        theme: buildAppTheme(),
        localizationsDelegates: KinosLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Align(
            alignment: Alignment.bottomRight,
            child: NextUpTile(
              item: MovieModel.fromBaseDto(
                  const BaseItemDto(id: 'n', name: 'Puzzle'), null),
              controller: controller,
              active: true,
              onPlay: () => played++,
              onStay: () => stayed++,
            ),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Puzzle'), findsOneWidget);
    expect(find.text('dans 30 s'), findsOneWidget);
    expect(find.text('Lire maintenant'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(played, 1);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    expect(stayed, 1);
    expect(tester.takeException(), isNull);
  });
}
