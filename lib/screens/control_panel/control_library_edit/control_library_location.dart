import 'package:kinos/screens/settings/rows/setting_row.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/widgets/shared/glass_panel.dart';
import 'package:kinos/widgets/shared/kinos_window.dart';
import 'package:flutter/material.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/jellyfin/jellyfin_open_api.swagger.dart';
import 'package:kinos/providers/directory_browser_provider.dart';
import 'package:kinos/util/localization_helper.dart';
import 'package:kinos/widgets/shared/pull_to_refresh.dart';

class ControlLibraryLocationEditor extends StatelessWidget {
  final VirtualFolderInfo library;
  final List<String> locations;
  final Function(String folder)? onAdd;
  final Function(String folder)? onRemove;
  const ControlLibraryLocationEditor({
    required this.library,
    required this.onAdd,
    this.locations = const [],
    this.onRemove,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final locations = library.locations ?? [];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final folder in locations)
          SettingRow(
            label: folder,
            onTap: onRemove == null
                ? null
                : () async {
                    final yes = await confirmInPanel(context,
                        title: context.localized.delete,
                        body: folder,
                        accept: context.localized.delete,
                        danger: true);
                    if (yes) onRemove!(folder);
                  },
            trailing: onRemove == null ? null : const Icon(Icons.close_rounded),
          ),
        SettingRow(
          label: context.localized.selectFolderToAdd,
          trailing: const Icon(Icons.add_rounded),
          onTap: () => showKinosWindow<void>(
            context,
            builder: (context) =>
                DirectorySelectionDialog(onSelect: (path) => onAdd?.call(path)),
          ),
        ),
      ],
    );
  }
}

class DirectorySelectionDialog extends ConsumerWidget {
  final String? startDirectory;
  final Function(String path)? onSelect;
  const DirectorySelectionDialog({
    this.startDirectory,
    this.onSelect,
    super.key,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final browserState = ref.watch(directoryBrowserProvider);
    final parentFolder = browserState.parentFolder;
    final currentPath = browserState.currentPath;
    final paths = browserState.paths;
    final isLoading = browserState.loading;
    final hasParentDirectory =
        parentFolder != null && parentFolder.isNotEmpty == true && paths.contains(parentFolder) == false;
    final browser = ref.read(directoryBrowserProvider.notifier);
    return KinosWindow(
      title: context.localized.selectFolderToAdd,
      kind: currentPath,
      actions: [
        OutlinedButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(context.localized.cancel),
        ),
        FilledButton(
          onPressed: !isLoading && onSelect != null && currentPath != null
              ? () {
                  onSelect?.call(currentPath);
                  Navigator.of(context).pop();
                }
              : null,
          child: Text(context.localized.select),
        ),
      ],
      child: SizedBox(
        height: AppPanel.listHeight,
        child: PullToRefresh(
          onRefresh: () async => browser.fetchFolders(startDirectory),
          child: (context) => isLoading
              ? const Center(child: CircularProgressIndicator())
              : ListView(
                  padding: AppWindow.bodyPadding,
                  children: [
                    if (hasParentDirectory) ...[
                      SettingRow(
                        label: context.localized.systemRootFolder,
                        trailing: const Icon(Icons.home_rounded),
                        onTap: browser.moveToRoot,
                      ),
                      SettingRow(
                        label: parentFolder,
                        trailing: const Icon(Icons.arrow_upward_rounded),
                        onTap: () => browser.fetchFolders(parentFolder),
                      ),
                    ],
                    for (final path in paths)
                      SettingRow(
                          label: path, onTap: () => browser.fetchFolders(path)),
                  ],
                ),
        ),
      ),
    );
  }
}
