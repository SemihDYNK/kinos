import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kinos/providers/dashboard/home_freshness.dart';
import 'package:kinos/util/refresh_state.dart';
import 'package:kinos/widgets/shared/pull_to_refresh.dart';

void main() {
  final start = DateTime(2026, 12, 14, 20);
  HomeRefresh after(HomeFreshness f, Duration d,
          {bool idle = false, String user = 'a'}) =>
      f.due(user, start.add(d), idle: idle);

  test('les listes toutes les deux minutes, le reste toutes les dix', () {
    final f = HomeFreshness()..noteFull('a', start);
    expect(after(f, const Duration(seconds: 119)), HomeRefresh.none);
    expect(after(f, const Duration(minutes: 2)), HomeRefresh.lists);
    f.noteLists('a', start.add(const Duration(minutes: 9)));
    expect(after(f, const Duration(minutes: 10)), HomeRefresh.full);
  });

  test('rien pendant une lecture, rattrapé au retour', () {
    final f = HomeFreshness()..noteFull('a', start);
    expect(after(f, const Duration(hours: 2), idle: true), HomeRefresh.none);
    expect(after(f, const Duration(hours: 2)), HomeRefresh.full);
  });

  test('un échec est réessayé après deux minutes, pas en boucle', () {
    final f = HomeFreshness()..noteFull('a', start, complete: false);
    expect(after(f, const Duration(seconds: 15)), HomeRefresh.none);
    expect(after(f, const Duration(minutes: 2)), HomeRefresh.full);
  });

  test('un autre profil relit tout', () {
    final f = HomeFreshness()..noteFull('a', start);
    expect(after(f, Duration.zero, user: 'b'), HomeRefresh.full);
    f.noteLists('b', start);
    expect(f.full, isNull);
  });

  testWidgets('une action ne lance pas l\'actualisation complète',
      (tester) async {
    var full = 0, light = 0;
    late BuildContext inner;
    await tester.pumpWidget(ProviderScope(
        child: MaterialApp(
            home: Scaffold(
                body: PullToRefresh(
                    refreshOnStart: false,
                    onRefresh: () async => full++,
                    onAction: () async => light++,
                    child: (context) {
                      inner = context;
                      return ListView();
                    })))));
    final done = RefreshState.of(inner).refresh();
    await tester.pumpAndSettle();
    await done;
    expect((full, light), (0, 1));
  });
}
