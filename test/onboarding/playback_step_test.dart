import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kinos/jellyfin/jellyfin_open_api.enums.swagger.dart' as enums;
import 'package:kinos/jellyfin/jellyfin_open_api.swagger.dart';
import 'package:kinos/l10n/generated/app_localizations.dart';
import 'package:kinos/models/account_model.dart';
import 'package:kinos/onboarding/steps/playback_step.dart';
import 'package:kinos/providers/cultures_provider.dart';
import 'package:kinos/providers/settings/video_player_settings_provider.dart';
import 'package:kinos/providers/user_provider.dart';
import 'package:kinos/util/bitrate_helper.dart';

import '../widgets/seerr_discovery_section_test.dart' show account;
import 'step_harness.dart';

class _Cultures extends Cultures {
  @override
  List<CultureDto> build() => const [
        CultureDto(displayName: 'Japonais', threeLetterISOLanguageName: 'JPN'),
      ];
}

class _User extends User {
  _User({this.ready = true});
  final bool ready;
  final calls = <String>[];

  @override
  AccountModel? build() => account('a')
      .copyWith(userConfiguration: ready ? const UserConfiguration() : null);

  @override
  void updateAudioLanguagePreference(String? language) =>
      calls.add('audio $language');
  @override
  void updateSubtitleLanguagePreference(String? language) =>
      calls.add('subtitle $language');
  @override
  void updateSubtitleMode(enums.SubtitlePlaybackMode? mode) =>
      calls.add('mode ${mode?.name}');
}

void main() {
  /// Ouvre le menu de la valeur affichée [current] et choisit [option].
  Future<void> choose(
      WidgetTester tester, Finder current, String option) async {
    await tapOn(tester, current);
    await tester.tap(find.text(option).last);
    await tester.pumpAndSettle();
  }

  testWidgets('language rows save on the server', (tester) async {
    final user = _User();
    await mountStep(tester, const PlaybackStep(), overrides: [
      userProvider.overrideWith(() => user),
      culturesProvider.overrideWith(_Cultures.new),
    ]);
    final any = lookupAppLocalizations(const Locale('fr')).anyLanguage;
    await choose(tester, find.text(any).first, 'Japonais');
    await choose(tester, find.text(any).last, 'Japonais');
    expect(user.calls, ['audio jpn', 'subtitle jpn']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('remote quality updates the player settings', (tester) async {
    final container = await mountStep(tester, const PlaybackStep(), overrides: [
      userProvider.overrideWith(_User.new),
      culturesProvider.overrideWith(_Cultures.new),
    ]);
    final before = container.read(videoPlayerSettingsProvider);
    final context = tester.element(find.byType(PlaybackStep));
    final other = Bitrate.values.firstWhere((b) =>
        b != before.maxInternetBitrate &&
        b.label(context) != before.maxInternetBitrate.label(context));
    await choose(
        tester,
        find.text(before.maxInternetBitrate.label(context)).last,
        other.label(context));
    expect(
        container.read(videoPlayerSettingsProvider).maxInternetBitrate, other);
    expect(tester.takeException(), isNull);
  });

  testWidgets('without a server configuration the server rows are inert',
      (tester) async {
    final user = _User(ready: false);
    await mountStep(tester, const PlaybackStep(), overrides: [
      userProvider.overrideWith(() => user),
      culturesProvider.overrideWith(_Cultures.new),
    ]);
    expect(find.text('Indisponible'), findsNWidgets(3));
    await tester.tap(find.text('Indisponible').first);
    await tester.pumpAndSettle();
    expect(find.text('Japonais'), findsNothing);
    expect(user.calls, isEmpty);
    expect(tester.takeException(), isNull);
  });
}
