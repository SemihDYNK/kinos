import 'package:flutter/material.dart';

import 'package:collection/collection.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/providers/home_preferences_provider.dart';
import 'package:kinos/providers/views_provider.dart';
import 'package:kinos/screens/settings/rows/setting_row.dart';
import 'package:kinos/screens/shared/kinos_notification_overlay.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/util/localization_helper.dart';
import 'package:kinos/widgets/shared/filled_button_await.dart';
import 'package:kinos/widgets/shared/kinos_window.dart';
import 'package:kinos/widgets/shared/sortable_item_list.dart';

/// L'ordre des bibliothèques, celles des ajouts récents et les dossiers
/// regroupés. Rien ne change sur le serveur avant « Enregistrer ».
Future<void> showLibraryOrder(BuildContext context) async {
  final preferences = ProviderScope.containerOf(context, listen: false)
      .read(homePreferencesProvider.notifier);
  await showKinosWindow<void>(context,
      builder: (_) => const LibraryOrderEditor());
  if (preferences.mounted && preferences.hasChanges) preferences.revert();
}

class LibraryOrderEditor extends ConsumerWidget {
  const LibraryOrderEditor({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.localized;
    final preferences = ref.watch(homePreferencesProvider);
    final notifier = ref.read(homePreferencesProvider.notifier);
    final views = ref.watch(viewsProvider).views;
    final ids = preferences.orderedLibraryIds;
    final changed = notifier.hasChanges;

    return KinosWindow(
      title: l10n.libraryOrderTitle,
      scrolls: true,
      kind: l10n.libraryOrderDescription,
      actions: [
        OutlinedButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
        FilledButtonAwait(
          onPressed: changed
              ? () async {
                  final navigator = Navigator.of(context);
                  await KinosSnack.showResponse(notifier.save(),
                      successTitle: l10n.saved);
                  if (navigator.mounted && !notifier.hasChanges) {
                    navigator.pop();
                  }
                }
              : null,
          child: Text(l10n.save),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SortableItemList<String>(
            items: ids,
            included: [
              for (final id in ids)
                if (!preferences.latestItemsExcludes.contains(id)) id
            ],
            itemBuilder: (id) =>
                Text(views.firstWhereOrNull((v) => v.id == id)?.name ?? id),
            onReorder: notifier.setOrderedLibraryIds,
            onIncludeChange: (included) => notifier.setLatestItemsExcludes([
              for (final id in ids)
                if (!included.contains(id)) id
            ]),
          ),
          if (preferences.availableFolders.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.md),
            WindowLabel(l10n.groupedFoldersDescription),
            for (final folder in preferences.availableFolders)
              SettingRow.toggle(
                label: folder.name,
                on: preferences.groupedFolders.contains(folder.id),
                onChanged: (value) => notifier.setGroupedFolders([
                  for (final id in preferences.groupedFolders)
                    if (id != folder.id) id,
                  if (value) folder.id,
                ]),
              ),
          ],
        ],
      ),
    );
  }
}
