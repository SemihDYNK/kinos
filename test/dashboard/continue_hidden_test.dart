import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:kinos/jellyfin/jellyfin_open_api.swagger.dart';
import 'package:kinos/models/item_base_model.dart';
import 'package:kinos/models/items/episode_model.dart';
import 'package:kinos/models/items/movie_model.dart';
import 'package:kinos/providers/dashboard/continue_hidden.dart';
import 'package:kinos/providers/shared_provider.dart';
import 'package:kinos/providers/user_provider.dart';

import '../profiles/kinos_profile_test.dart' show TestUser, a, b;

ItemBaseModel episode(String id, String series, {int ticks = 0}) =>
    EpisodeModel.fromBaseDto(
        BaseItemDto(
            id: id,
            name: id,
            seriesId: series,
            parentId: series,
            userData: UserItemDataDto(playbackPositionTicks: ticks)),
        null);

void main() {
  test('a removed title comes back once it moves on, per account', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final user = TestUser(a);
    final container = ProviderContainer(overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      userProvider.overrideWith(() => user),
    ]);
    addTearDown(container.dispose);
    final film = MovieModel.fromBaseDto(
        const BaseItemDto(id: 'film', name: 'Film'), null);
    final row = [
      episode('e7', 'office', ticks: 50),
      episode('e8', 'office'),
      film
    ];
    List<String> shown(List<ItemBaseModel> items) => [
          for (final i
              in withoutHidden(items, container.read(continueHiddenProvider)))
            i.id
        ];

    final undo =
        container.read(continueHiddenProvider.notifier).hide(row.first, row);
    expect(shown(row), ['film']);
    expect(shown([episode('e7', 'office', ticks: 90)]), ['e7']);
    expect(shown([episode('e9', 'office')]), ['e9']);

    user.become(b);
    expect(shown(row), ['e7', 'e8', 'film']);
    user.become(a);
    expect(shown(row), ['film']);

    await undo();
    expect(shown(row), ['e7', 'e8', 'film']);
  });
}
