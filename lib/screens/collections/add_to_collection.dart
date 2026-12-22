import 'package:flutter/material.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/models/boxset_model.dart';
import 'package:kinos/models/item_base_model.dart';
import 'package:kinos/providers/collections_provider.dart';
import 'package:kinos/screens/shared/kinos_notification_overlay.dart';
import 'package:kinos/util/localization_helper.dart';
import 'package:kinos/widgets/shared/kinos_window.dart';
import 'package:kinos/screens/shared/add_to_panel.dart';
import 'package:kinos/widgets/shared/glass_panel.dart';

Future<void> addItemToCollection(BuildContext context, List<ItemBaseModel> item) {
  return showGlassPanel<void>(context, builder: (_) => AddToCollection(items: item));
}

class AddToCollection extends ConsumerStatefulWidget {
  final List<ItemBaseModel> items;
  const AddToCollection({required this.items, super.key});

  @override
  ConsumerState<ConsumerStatefulWidget> createState() => _AddToCollectionState();
}

class _AddToCollectionState extends ConsumerState<AddToCollection> {
  late final provider = collectionsProvider;

  @override
  void initState() {
    super.initState();
    Future.microtask(() => ref.read(provider.notifier).setItems(widget.items));
  }

  Future<void> _create(String name) async {
    await ref.read(provider.notifier).addToNewCollection(name: name);
  }

  @override
  Widget build(BuildContext context) {
    final collectionProvider = ref.watch(provider);
    final single = widget.items.length == 1 ? widget.items.first : null;
    final entries = collectionProvider.collections.entries.toList();
    return AddToPanel(
      title: single != null
          ? context.localized.addToCollection
          : context.localized.addItemsToCollection(widget.items.length),
      subtitle: single?.title ?? '${widget.items.length} titres',
      image: KinosWindow.imageOf(single),
      newLabel: context.localized.addToNewCollection,
      loading: collectionProvider.isLoading,
      onCreate: _create,
      entries: [
        for (final entry in entries)
          (
            name: entry.key.name,
            count: entry.key.childCount,
            value: entry.value,
            onTap: () => toggleCollection(entry.key, entry.value == true),
          ),
      ],
    );
  }

  Future<void> toggleCollection(BoxSetModel boxSet, bool value) async {
    if (value == true) {
      final response = await ref.read(provider.notifier).addToCollection(boxSet: boxSet, add: false);
      if (context.mounted) {
        KinosSnack.show(
            response.isSuccessful
                ? context.localized.removedFromCollection(boxSet.name)
                : '${context.localized.somethingWentWrong} - (${response.statusCode}) - ${response.base.reasonPhrase}',
            context: context);
      }
    } else {
      final response = await ref.read(provider.notifier).addToCollection(boxSet: boxSet, add: true);
      if (context.mounted) {
        KinosSnack.show(
            response.isSuccessful
                ? context.localized.addedToCollection(boxSet.name)
                : '${context.localized.somethingWentWrong} - (${response.statusCode}) - ${response.base.reasonPhrase}',
            context: context);
      }
    }
  }
}
