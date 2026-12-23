import 'package:flutter/foundation.dart';

import 'package:collection/collection.dart';
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import 'package:kinos/providers/settings/client_settings_provider.dart';
import 'package:kinos/util/update_checker.dart';

part 'update_provider.freezed.dart';
part 'update_provider.g.dart';

final hasNewUpdateProvider = Provider<bool>((ref) {
  final latestRelease = ref.watch(updateProvider).latestRelease;
  final lastViewedVersion = ref.watch(clientSettingsProvider.select((value) => value.lastViewedUpdate));

  final latestVersion = latestRelease?.version;

  if (latestVersion == null || lastViewedVersion == null) {
    return false;
  }

  return latestVersion != lastViewedVersion;
});

/// Les versions publiées, demandées une seule fois, à l'ouverture de Kinos :
/// une version sortie pendant qu'on s'en sert attend le prochain lancement.
@Riverpod(keepAlive: true)
class Update extends _$Update {
  final updateChecker = UpdateChecker();

  @override
  UpdatesModel build() {
    if (ref.read(clientSettingsProvider).checkForUpdates) _fetchLatest();
    return UpdatesModel();
  }

  Future<List<ReleaseInfo>> _fetchLatest() async {
    final latest = await updateChecker.fetchRecentReleases();
    state = UpdatesModel(
      lastRelease: latest,
    );
    return latest;
  }
}

@Freezed(toJson: false, fromJson: false)
abstract class UpdatesModel with _$UpdatesModel {
  const UpdatesModel._();

  factory UpdatesModel({
    @Default([]) List<ReleaseInfo> lastRelease,
  }) = _UpdatesModel;

  ReleaseInfo? get latestRelease => lastRelease.firstWhereOrNull((value) => value.isNewerThanCurrent);
}
