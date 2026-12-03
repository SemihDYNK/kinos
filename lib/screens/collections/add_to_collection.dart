import 'package:flutter/material.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:iconsax_plus/iconsax_plus.dart';

import 'package:kinos/models/boxset_model.dart';
import 'package:kinos/models/item_base_model.dart';
import 'package:kinos/providers/collections_provider.dart';
import 'package:kinos/screens/shared/adaptive_dialog.dart';
import 'package:kinos/screens/shared/kinos_notification_overlay.dart';
import 'package:kinos/screens/shared/outlined_text_field.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/util/localization_helper.dart';
import 'package:kinos/widgets/shared/glass_button.dart' show glassIconButtonStyle;
import 'package:kinos/widgets/shared/kinos_window.dart';

Future<void> addItemToCollection(BuildContext context, List<ItemBaseModel> item) {
  return showDialogAdaptive(
    context: context,
    builder: (context) => AddToCollection(
      items: item,
    ),
  );
}

class AddToCollection extends ConsumerStatefulWidget {
  final List<ItemBaseModel> items;
  const AddToCollection({required this.items, super.key});

  @override
  ConsumerState<ConsumerStatefulWidget> createState() => _AddToCollectionState();
}

class _AddToCollectionState extends ConsumerState<AddToCollection> {
  final TextEditingController controller = TextEditingController();
  late final provider = collectionsProvider;

  @override
  void initState() {
    super.initState();
    Future.microtask(() => ref.read(provider.notifier).setItems(widget.items));
  }

  Future<void> _create() async {
    final name = controller.text.trim();
    if (name.isEmpty) return;
    await ref.read(provider.notifier).addToNewCollection(name: name);
    if (mounted) setState(() => controller.text = '');
  }

  @override
  Widget build(BuildContext context) {
    final collectionProvider = ref.watch(provider);
    final single = widget.items.length == 1 ? widget.items.first : null;
    final entries = collectionProvider.collections.entries.toList();
    return KinosWindow(
      kind: single != null
          ? context.localized.addToCollection
          : context.localized.addItemsToCollection(widget.items.length),
      title: single?.title ?? '${widget.items.length} titres',
      image: KinosWindow.imageOf(single),
      headerAction: IconButton(
        style: glassIconButtonStyle,
        tooltip: context.localized.refresh,
        onPressed: () => ref.read(provider.notifier).setItems(widget.items),
        icon: const Icon(IconsaxPlusLinear.refresh),
      ),
      hints: const [
        KeyHint('↑ ↓', 'choisir'),
        KeyHint('Entrée', 'cocher'),
        KeyHint('Échap', 'fermer'),
      ],
      actions: [
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(context.localized.close),
        )
      ],
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg, AppSpacing.md, AppSpacing.lg, 0),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedTextField(
                    label: context.localized.addToNewCollection,
                    controller: controller,
                    onChanged: (value) => setState(() {}),
                    onSubmitted: (value) => _create(),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                OutlinedButton(
                  onPressed: controller.text.trim().isEmpty ? null : _create,
                  child: const Text('Créer'),
                ),
              ],
            ),
          ),
          if (collectionProvider.isLoading && entries.isEmpty)
            const Padding(
              padding: EdgeInsets.all(AppSpacing.lg),
              child: CircularProgressIndicator(),
            ),
          Flexible(
            child: ListView.builder(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(
                  AppSpacing.md, AppSpacing.sm, AppSpacing.md, 0),
              itemCount: entries.length,
              itemBuilder: (context, index) {
                final entry = entries[index];
                final count = entry.key.childCount;
                return KinosCheckRow(
                  autofocus: index == 0,
                  label: entry.key.name,
                  detail: count == null || count == 0
                      ? null
                      : '$count ${count > 1 ? 'titres' : 'titre'}',
                  value: entry.value,
                  loading: collectionProvider.isLoading,
                  onTap: () => toggleCollection(entry.key, entry.value == true),
                );
              },
            ),
          ),
        ],
      ),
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
