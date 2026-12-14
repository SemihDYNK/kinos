import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:kinos/jellyfin/jellyfin_open_api.swagger.dart';
import 'package:kinos/models/items/movie_model.dart';
import 'package:kinos/models/syncing/database_item.dart';
import 'package:kinos/playback/subtitle_delay.dart';
import 'package:kinos/providers/database_provider.dart';
import 'package:kinos/providers/user_provider.dart';

import '../widgets/seerr_discovery_section_test.dart' show TestUser;
import 'series_track_preferences_test.dart' show sub;

MovieModel _movie(String id) =>
    MovieModel.fromBaseDto(BaseItemDto(id: id, name: id), null);

void main() {
  test('a delay is kept per title and per track', () async {
    final container = ProviderContainer(overrides: [
      userProvider.overrideWith(TestUser.new),
      appDatabaseProvider
          .overrideWith((ref) => AppDatabase(ref, NativeDatabase.memory())),
    ]);
    addTearDown(container.dispose);
    final delay = container.read(subtitleDelayProvider.notifier);
    const zero = subtitleTimingZero;
    const late = (delay: Duration(milliseconds: -1250), speed: 1.0);

    expect(await delay.restore(_movie('a'), sub(3, 'fre')), zero);
    await delay.set(late.delay);
    expect(container.read(subtitleDelayProvider), late);

    // Une autre piste et un autre titre ne sont pas décalés.
    expect(await delay.restore(_movie('a'), sub(4, 'eng')), zero);
    expect(await delay.restore(_movie('b'), sub(3, 'fre')), zero);
    // Le même titre, plus tard, même si le rang de la piste a changé.
    expect(await delay.restore(_movie('a'), sub(5, 'fre')), late);

    await delay.set(Duration.zero);
    expect(await delay.restore(_movie('a'), sub(3, 'fre')), zero);

    // La vitesse se retient avec le décalage, et survit à un réglage manuel.
    await delay.set(Duration.zero, speed: 25 / 24);
    expect(await delay.restore(_movie('b'), sub(3, 'fre')), zero);
    expect(await delay.restore(_movie('a'), sub(3, 'fre')),
        (delay: Duration.zero, speed: 25 / 24));
    await delay.set(const Duration(milliseconds: 50));
    expect(await delay.restore(_movie('a'), sub(3, 'fre')),
        (delay: const Duration(milliseconds: 50), speed: 25 / 24));
    await delay.set(Duration.zero, speed: 1);
    expect(await delay.restore(_movie('a'), sub(3, 'fre')), zero);
  });

  test('the two marks line up in either order', () {
    // Lue 2 s après avoir été entendue : il faut avancer de 2 s de plus.
    expect(
        alignedSubtitleDelay(
            current: const Duration(milliseconds: -500),
            heard: const Duration(seconds: 10),
            read: const Duration(seconds: 12)),
        const Duration(milliseconds: -2500));
    expect(
        alignedSubtitleDelay(
            current: Duration.zero,
            heard: const Duration(seconds: 12),
            read: const Duration(seconds: 10)),
        const Duration(seconds: 2));
  });
}
