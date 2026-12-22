import 'package:flutter_test/flutter_test.dart';
import 'package:kinos/services/startup_session.dart';
import 'package:kinos/update_intro/update_intro_session.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  Future<SharedPreferences> prefs([Map<String, Object> values = const {}]) {
    SharedPreferences.setMockInitialValues(values);
    return SharedPreferences.getInstance();
  }

  bool due(SharedPreferences p,
          {String version = '1.0.0',
          bool account = false,
          Map<String, String> env = const {}}) =>
      updateIntroDue(p,
          version: version, hasAccount: account, environment: env);

  test('plays once for someone coming from an older version', () async {
    final p = await prefs({startupLastLaunchKey: 1});
    expect(due(p, account: true), isTrue);
    await markUpdateIntroPlayed(p, environment: const {});
    expect(due(p, account: true), isFalse);
    expect(due(p, version: '1.1.0', account: true), isFalse);
  });

  test('plays again once after 1.0.0, seen or not', () async {
    for (final before in ['done', 'due']) {
      final p =
          await prefs({startupLastLaunchKey: 1, 'updateIntro:1.0': before});
      expect(due(p, version: '1.0.1', account: true), isTrue);
      await markUpdateIntroPlayed(p, environment: const {});
      expect(due(p, version: '1.0.1', account: true), isFalse);
    }
  });

  test('a new install gets it once signed in, not before', () async {
    final p = await prefs();
    expect(due(p, version: '1.0.1'), isFalse);
    resolveStartupIntro(p, environment: const {});
    expect(due(p, version: '1.0.1'), isFalse);
    expect(due(p, version: '1.0.1', account: true), isTrue);
  });

  test('a new install of a later version never gets it', () async {
    final p = await prefs();
    expect(due(p, version: '1.2.0'), isFalse);
    expect(due(p, version: '1.2.0', account: true), isFalse);
  });

  test('stays due until it has started', () async {
    final p = await prefs({startupLastLaunchKey: 1});
    expect(due(p, account: true), isTrue);
    expect(due(p, account: true), isTrue);
  });

  test('says and stores nothing before 1.0', () async {
    final p = await prefs({startupLastLaunchKey: 1});
    expect(due(p, version: '0.25.3', account: true), isFalse);
    expect(due(p, version: ''), isFalse);
    expect(p.getString(updateIntroKey), isNull);
    expect(due(p, account: true), isTrue);
  });

  test('can be forced without leaving a trace', () async {
    final p = await prefs();
    const env = {'KINOS_UPDATE_INTRO': '1'};
    expect(due(p, version: '0.25.3', env: env), isTrue);
    await markUpdateIntroPlayed(p, environment: env);
    expect(p.getString(updateIntroKey), isNull);
  });
}
