import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kinos/screens/shared/chips/filter_button.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/theme/palette_service.dart';
import 'package:kinos/widgets/shared/frosted_surface.dart';
import 'package:kinos/widgets/shared/glass_button.dart';
import 'package:kinos/widgets/shared/pill_face.dart';

const _light = Color(0xFFE6B98A);

Future<void> _pump(WidgetTester tester, Widget child,
    {bool tinted = false}) async {
  final base = buildAppTheme();
  final theme = tinted
      ? base.copyWith(extensions: [
          base.extension<AppTokens>()!.copyWith(heroLight: _light)
        ])
      : base;
  await tester.pumpWidget(MaterialApp(
      theme: theme,
      home: Scaffold(
          body: Center(child: tinted ? GlassTint(child: child) : child))));
  await tester.pumpAndSettle();
}

BoxDecoration _decoration(WidgetTester tester, [Finder? face]) => tester
    .widget<AnimatedContainer>(find
        .descendant(
            of: face ?? find.byType(PillFace),
            matching: find.byType(AnimatedContainer))
        .first)
    .decoration! as BoxDecoration;

Color _iconColor(WidgetTester tester) => tester
    .widget<RichText>(
        find.descendant(of: find.byType(Icon), matching: find.byType(RichText)))
    .text
    .style!
    .color!;

void main() {
  _deepTests();
  const icon = Icon(Icons.favorite);

  testWidgets('focus et survol ensemble : le focus gagne, en noir sur blanc',
      (tester) async {
    await _pump(
        tester, const PillFace(hovered: true, focused: true, child: icon));
    expect(_decoration(tester).color, AppColors.focus);
    expect(_iconColor(tester), AppColors.background);
  });

  testWidgets('sur une fiche, l’icône teintée devient noire au focus',
      (tester) async {
    await _pump(tester, const PillFace(child: GlassInk(child: icon)),
        tinted: true);
    expect(_iconColor(tester), _light);
    await _pump(
        tester, const PillFace(focused: true, child: GlassInk(child: icon)),
        tinted: true);
    expect(_iconColor(tester), AppColors.background);
  });

  testWidgets('un bouton exclu du focus prend celui de son anneau',
      (tester) async {
    await _pump(
        tester,
        FocusRing(
            borderRadius: AppMaterial.pill,
            onActivate: () {},
            child: ExcludeFocus(
                child: IconButton.outlined(
                    style: glassIconButtonStyle,
                    onPressed: () {},
                    icon: const GlassInk(child: icon)))),
        tinted: true);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    expect(_decoration(tester).color, AppColors.focus);
    expect(_iconColor(tester), AppColors.background);
  });

  testWidgets('aucun état n’a de contour ni de reflet', (tester) async {
    for (final face in const [
      PillFace(child: icon),
      PillFace(hovered: true, child: icon),
      PillFace(pressed: true, child: icon),
      PillFace(selected: true, child: icon),
      PillFace(primary: true, child: icon),
      PillFace(focused: true, child: icon),
    ]) {
      await _pump(tester, face);
      expect(_decoration(tester).border, isNull);
      expect(
          tester
              .widgetList<CustomPaint>(find.descendant(
                  of: find.byType(PillFace),
                  matching: find.byType(CustomPaint)))
              .where((paint) => paint.painter is MaterialLight),
          isEmpty);
    }
  });

  testWidgets(
      'dans un groupe, seul le choix actif a une forme ; au clavier, '
      'Entrée en choisit un autre', (tester) async {
    var chosen = 0;
    await _pump(
        tester,
        StatefulBuilder(
            builder: (context, setState) => Row(children: [
                  for (final (i, label) in ['Tout', 'Films', 'Séries'].indexed)
                    FilterButton(
                        choice: true,
                        isSelected: chosen == i,
                        label: Text(label),
                        onPressed: () => setState(() => chosen = i)),
                ])));
    List<double> fills() => [
          for (var i = 0; i < 3; i++)
            _decoration(tester, find.byType(PillFace).at(i)).color!.a
        ];
    expect(fills(), [greaterThan(0), 0, 0]);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(chosen, 1);
    expect(fills(), [0, 1, 0]);
  });
}

/// Un verre teinté garde son texte blanc lisible, quelle que soit la teinte.
void _deepTests() => test('le verre de Lire garde un texte blanc lisible', () {
      for (var hue = 0.0; hue < 360; hue += 15) {
        final light = HSLColor.fromAHSL(1, hue, .75, .8).toColor();
        expect(contrastRatio(AppColors.textPrimary, deepOf(light)),
            greaterThanOrEqualTo(4.5));
      }
    });
