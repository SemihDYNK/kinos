import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/models/item_base_model.dart';
import 'package:kinos/models/items/episode_model.dart';
import 'package:kinos/providers/shared_provider.dart';
import 'package:kinos/providers/user_provider.dart';

/// Ce que la personne a retiré de « Continuer à regarder ». Le serveur n'en
/// sait rien : ni l'état « vu » ni la position de lecture ne bougent.
///
/// Un titre est retiré tel qu'il est (épisode et position). Dès qu'on avance
/// dedans, il n'est plus le même et revient de lui-même.
class ContinueHidden extends Notifier<List<String>> {
  static const _limit = 200;
  String? _key;

  @override
  List<String> build() {
    final account =
        ref.watch(userProvider.select((u) => (u?.credentials.serverId, u?.id)));
    if (account.$2 == null) {
      _key = null;
      return const [];
    }
    _key = 'continueHidden:${account.$1}:${account.$2}';
    try {
      return ref.watch(sharedPreferencesProvider).getStringList(_key!) ??
          const [];
    } on UnimplementedError {
      // Aucune préférence branchée (tests d'un écran isolé).
      return const [];
    }
  }

  static String _signature(ItemBaseModel item) =>
      '${item.id}|${item.userData.playbackPositionTicks}';

  static String? _title(ItemBaseModel item) =>
      item is EpisodeModel ? item.parentId ?? item.id : item.id;

  /// Retire le titre de [item] : pour une série, tous ses épisodes de [shown].
  /// Rend de quoi l'y remettre.
  Future<void> Function() hide(
      ItemBaseModel item, Iterable<ItemBaseModel> shown) {
    final added = {
      _signature(item),
      for (final other in shown)
        if (_title(other) == _title(item)) _signature(other),
    };
    final next = [...state.where((s) => !added.contains(s)), ...added];
    _save(next.length > _limit ? next.sublist(next.length - _limit) : next);
    return () => _save([...state.where((s) => !added.contains(s))]);
  }

  Future<void> _save(List<String> next) async {
    state = next;
    if (_key case final key?) {
      await ref.read(sharedPreferencesProvider).setStringList(key, next);
    }
  }
}

final continueHiddenProvider =
    NotifierProvider<ContinueHidden, List<String>>(ContinueHidden.new);

/// [items] sans ce qui a été retiré.
List<ItemBaseModel> withoutHidden(
    List<ItemBaseModel> items, List<String> hidden) {
  if (hidden.isEmpty) return items;
  final signatures = hidden.toSet();
  return [
    for (final item in items)
      if (!signatures.contains(ContinueHidden._signature(item))) item
  ];
}
