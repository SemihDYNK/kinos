import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kinos/l10n/generated/app_localizations.dart';
import 'package:kinos/screens/seerr/widgets/seerr_filter_dialogs.dart';
import 'package:kinos/theme/app_theme.dart';

void main() {
  testWidgets('range filter: clear bounds, one request after the last step',
      (tester) async {
    final sent = <(double?, double?)>[];
    await tester.pumpWidget(ProviderScope(
      child: MaterialApp(
        theme: buildAppTheme(),
        locale: const Locale('fr'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => openRangeFilter(context,
                  title: 'Note',
                  range: SeerrRange.rating,
                  start: null,
                  end: null,
                  onChanged: (start, end) => sent.add((start, end))),
              child: const Text('Ouvrir'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('Ouvrir'));
    await tester.pumpAndSettle();
    expect(find.text('Sans limite'), findsNWidgets(2));

    await tester.tap(find.byIcon(Icons.add_rounded).first);
    await tester.pump();
    await tester.tap(find.byIcon(Icons.add_rounded).first);
    await tester.pump();
    expect(find.text('7,5'), findsOneWidget);
    expect(sent, isEmpty);
    await tester.pump(AppDurations.filterSettle);
    expect(sent, [(7.5, null)]);

    // Fermé avant le délai : le dernier choix n'est pas perdu.
    await tester.tap(find.byIcon(Icons.remove_rounded).first);
    await tester.pump();
    Navigator.of(tester.element(find.text('Note'))).pop();
    await tester.pumpAndSettle();
    expect(sent.last, (7.0, null));
    expect(sent, hasLength(2));
  });
}
