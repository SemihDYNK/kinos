// ignore: depend_on_referenced_packages
import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kinos/providers/settings/client_settings_provider.dart';
import 'package:kinos/providers/update_provider.dart';
import 'package:kinos/util/update_checker.dart';

class _Releases extends UpdateChecker {
  var asked = 0;
  @override
  Future<List<ReleaseInfo>> fetchRecentReleases({int count = 5}) async {
    asked++;
    return const [];
  }
}

class _Update extends Update {
  _Update(this.releases);
  final UpdateChecker releases;
  @override
  UpdateChecker get updateChecker => releases;
}

class _Settings extends ClientSettingsNotifier {
  _Settings(super.ref, {required bool check}) {
    turn(check);
  }

  void turn(bool check) => state = state.copyWith(checkForUpdates: check);
}

void main() {
  late _Releases releases;

  ProviderContainer kinos({required bool check}) {
    releases = _Releases();
    final container = ProviderContainer(overrides: [
      clientSettingsProvider
          .overrideWith((ref) => _Settings(ref, check: check)),
      updateProvider.overrideWith(() => _Update(releases)),
    ]);
    return container;
  }

  test('new versions are looked for once, when Kinos opens', () {
    fakeAsync((time) {
      final container = kinos(check: true);
      container.read(updateProvider);
      time.elapse(Duration.zero);
      expect(releases.asked, 1);
      time.elapse(const Duration(milliseconds: 900));
      expect(time.periodicTimerCount, 0);
      expect(releases.asked, 1);
      container.dispose();
    });
  });

  test('turned off, nothing is asked; turned on, it waits for the next start',
      () {
    fakeAsync((time) {
      final container = kinos(check: false);
      container.read(updateProvider);
      (container.read(clientSettingsProvider.notifier) as _Settings).turn(true);
      time.elapse(const Duration(milliseconds: 900));
      expect(releases.asked, 0);
      container.dispose();
    });
  });
}
