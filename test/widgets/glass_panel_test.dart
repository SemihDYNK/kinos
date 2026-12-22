import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kinos/l10n/generated/app_localizations.dart';
import 'package:kinos/screens/shared/add_to_panel.dart';
import 'package:kinos/screens/shared/default_alert_dialog.dart';
import 'package:kinos/util/motion_input.dart';
import 'package:kinos/widgets/shared/frosted_surface.dart';
import 'package:kinos/widgets/shared/glass_panel.dart';

void main() {
  late BuildContext page;

  Future<void> mount(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1000, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
        locale: const Locale('fr'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: MotionInputBoundary(
            child: Material(child: Builder(builder: (context) {
          page = context;
          return Center(
              child: TextButton(
                  autofocus: true,
                  onPressed: () {},
                  child: const Text('page')));
        })))));
    await tester.pumpAndSettle();
  }

  const at = RelativeRect.fromLTRB(900, 650, 100, 50);

  /// Un menu dont « Supprimer » ouvre une confirmation.
  Future<List<bool>> openMenu(WidgetTester tester) async {
    final answers = <bool>[];
    showGlassMenu<void>(context: page, position: at, items: [
      const PopupMenuItem(child: Text('Lire')),
      PanelMenuItem(
          opensPage: true,
          onTap: () async => answers.add(await confirmInPanel(page,
              title: 'Supprimer Alien ?',
              body: 'Le fichier est effacé.',
              accept: 'Supprimer',
              danger: true)),
          child: const Text('Supprimer…')),
    ]);
    await tester.pumpAndSettle();
    return answers;
  }

  bool focusOn(String label) =>
      FocusManager.instance.primaryFocus?.context != null &&
      find
          .descendant(
              of: find.byWidget(
                  FocusManager.instance.primaryFocus!.context!.widget),
              matching: find.text(label))
          .evaluate()
          .isNotEmpty;

  testWidgets('la confirmation remplace le menu, dans la même surface',
      (tester) async {
    await mount(tester);
    final answers = await openMenu(tester);
    await tester.tap(find.text('Supprimer…'));
    await tester.pumpAndSettle();
    expect(find.byType(FrostedSurface), findsOneWidget);
    expect(find.text('Lire'), findsNothing);
    expect(find.text('Supprimer Alien ?'), findsOneWidget);
    expect(focusOn('Annuler'), isTrue, reason: 'le refus a le focus');

    // Refuser revient au menu, sur la ligne quittée.
    await tester.tap(find.text('Annuler'));
    await tester.pumpAndSettle();
    expect(answers, [false]);
    expect(find.text('Lire'), findsOneWidget);
    expect(focusOn('Supprimer…'), isTrue);

    await tester.tap(find.text('Supprimer…'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Supprimer'));
    await tester.pumpAndSettle();
    expect(answers, [false, true]);
    expect(find.byType(FrostedSurface), findsNothing);
    expect(focusOn('page'), isTrue, reason: 'le focus revient à la page');
    expect(tester.takeException(), isNull);
  });

  testWidgets('au clavier : gauche revient, Échap ferme tout', (tester) async {
    await mount(tester);
    final answers = await openMenu(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(focusOn('Supprimer…'), isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.text('Supprimer Alien ?'), findsOneWidget);
    for (var i = 0; i < 3 && find.text('Lire').evaluate().isEmpty; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pumpAndSettle();
    }
    expect(find.text('Lire'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.text('Supprimer Alien ?'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(FrostedSurface), findsNothing);
    expect(answers, [false, false]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('le panneau reste dans la fenêtre à chaque page', (tester) async {
    await mount(tester);
    await openMenu(tester);
    void inside() {
      final rect = tester.getRect(find.byType(FrostedSurface));
      expect(rect.left, greaterThanOrEqualTo(0));
      expect(rect.right, lessThanOrEqualTo(1000));
      expect(rect.bottom, lessThanOrEqualTo(700));
    }

    inside();
    await tester.tap(find.text('Supprimer…'));
    await tester.pumpAndSettle();
    inside();
  });

  testWidgets('accepter une confirmation commune ferme aussi le menu',
      (tester) async {
    await mount(tester);
    var accepted = 0;
    showGlassMenu<void>(context: page, position: at, items: [
      PanelMenuItem(
          opensPage: true,
          onTap: () => showDefaultAlertDialog(page, 'Vider ?', null, (context) {
                accepted++;
                Navigator.of(context).pop();
              }, 'Vider', (context) => Navigator.of(context).pop(), 'Annuler'),
          child: const Text('Vider…')),
    ]);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Vider…'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Vider'));
    await tester.pumpAndSettle();
    expect(accepted, 1);
    expect(find.byType(FrostedSurface), findsNothing);
  });

  testWidgets('nouvelle collection : une page, puis retour à la liste',
      (tester) async {
    await mount(tester);
    final created = <String>[];
    var toggled = 0;
    showGlassPanel<void>(page,
        anchor: at,
        builder: (_) => AddToPanel(
              title: 'Ajouter à une collection',
              subtitle: 'Alien',
              image: null,
              newLabel: 'Nouvelle collection',
              loading: false,
              onCreate: created.add,
              entries: [
                (name: 'Espace', count: 3, value: true, onTap: () => toggled++),
              ],
            ));
    await tester.pumpAndSettle();
    expect(find.text('3 titres'), findsOneWidget);
    await tester.tap(find.text('Espace'));
    await tester.pumpAndSettle();
    expect(toggled, 1);
    await tester.tap(find.text('Nouvelle collection…'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Horreur');
    await tester.pump();
    // Un clic à côté ne perd pas ce qui est écrit.
    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(created, ['Horreur']);
    expect(find.text('Espace'), findsOneWidget);
    await tester.tap(find.text('Terminé'));
    await tester.pumpAndSettle();
    expect(find.byType(FrostedSurface), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
