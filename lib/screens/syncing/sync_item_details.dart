import 'package:flutter/material.dart';

import 'package:background_downloader/background_downloader.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:iconsax_plus/iconsax_plus.dart';

import 'package:kinos/models/item_base_model.dart';
import 'package:kinos/models/syncing/sync_item.dart';
import 'package:kinos/providers/sync/sync_provider_helpers.dart';
import 'package:kinos/providers/sync_provider.dart';
import 'package:kinos/screens/shared/adaptive_dialog.dart';
import 'package:kinos/screens/shared/default_alert_dialog.dart';
import 'package:kinos/screens/syncing/sync_child_item.dart';
import 'package:kinos/screens/syncing/sync_widgets.dart';
import 'package:kinos/screens/syncing/widgets/sync_file_button.dart';
import 'package:kinos/screens/syncing/widgets/sync_options_button.dart';
import 'package:kinos/screens/syncing/widgets/sync_progress_builder.dart';
import 'package:kinos/screens/syncing/widgets/sync_status_overlay.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/util/localization_helper.dart';
import 'package:kinos/util/refresh_state.dart';
import 'package:kinos/util/size_formatting.dart';
import 'package:kinos/widgets/shared/icon_button_await.dart';
import 'package:kinos/widgets/shared/kinos_window.dart';
import 'package:kinos/widgets/shared/pull_to_refresh.dart';

Future<void> showSyncItemDetails(
  BuildContext context,
  SyncedItem syncItem,
  WidgetRef ref,
) async {
  await showDialogAdaptive(
    context: context,
    builder: (context) => SyncItemDetails(
      syncItem: syncItem,
    ),
  );
  context.refreshData();
}

class SyncItemDetails extends ConsumerStatefulWidget {
  final SyncedItem syncItem;
  const SyncItemDetails({required this.syncItem, super.key});

  @override
  ConsumerState<ConsumerStatefulWidget> createState() => _SyncItemDetailsState();
}

class _SyncItemDetailsState extends ConsumerState<SyncItemDetails> {
  late SyncedItem syncedItem = widget.syncItem;

  @override
  Widget build(BuildContext context) {
    final baseItem = syncedItem.itemModel;
    final hasFile = syncedItem.videoFile.existsSync();
    final downloadTask = ref.watch(downloadTasksProvider(syncedItem.id));
    final syncedChildren = ref.watch(syncedChildrenProvider(syncedItem));
    final nestedChildren = ref.watch(syncedNestedChildrenProvider(syncedItem));
    final canDeleteSyncedItem = syncedItem.parentId == null ||
        baseItem?.type == KinosItemType.musicAlbum ||
        baseItem?.type == KinosItemType.audio;
    return PullToRefresh(
      refreshOnStart: false,
      onRefresh: () async {
        final newItem = await ref.read(syncProvider.notifier).refreshSyncItem(syncedItem);
        setState(() {
          syncedItem = newItem;
        });
      },
      child: (context) => SyncStatusOverlay(
        syncedItem: syncedItem,
        child: switch (syncedChildren) {
          AsyncValue<List<SyncedItem>>(value: final children) => KinosWindow(
                kind: [
                  baseItem?.type.label(context.localized),
                  context.localized.navigationSync,
                ].nonNulls.join(' · '),
                title: baseItem?.detailedName(context.localized) ?? "",
                image: KinosWindow.imageOf(baseItem),
                width: AppWindow.wideWidth,
                hints: const [KeyHint('Échap', 'fermer')],
                child: ListView(
                  shrinkWrap: true,
                  padding: const EdgeInsets.fromLTRB(
                      AppSpacing.lg, AppSpacing.md, AppSpacing.lg, 0),
                  children: [
                    if (baseItem != null) ...{
                      Row(
                        mainAxisSize: MainAxisSize.max,
                        spacing: 16,
                        children: [
                          Expanded(
                            child: switch (nestedChildren) {
                              AsyncValue<List<SyncedItem>>(:final value) => Builder(
                                  builder: (context) {
                                    final nestedChildren = value ?? [];
                                    return SyncProgressBuilder(
                                      item: syncedItem,
                                      children: nestedChildren,
                                      builder: (context, combinedStream) {
                                        return Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          mainAxisSize: MainAxisSize.min,
                                          spacing: 4,
                                          children: [
                                            Flexible(
                                              child: SyncSubtitle(
                                                syncItem: syncedItem,
                                                children: nestedChildren,
                                              ),
                                            ),
                                            Flexible(
                                              child: Consumer(
                                                builder: (context, ref, child) => SyncLabel(
                                                  label: context.localized.totalSize(ref
                                                          .watch(syncSizeProvider(syncedItem, nestedChildren))
                                                          .byteFormat ??
                                                      '--'),
                                                  status: combinedStream?.status ?? TaskStatus.notFound,
                                                ),
                                              ),
                                            ),
                                            if (combinedStream != null && combinedStream.hasDownload == true)
                                              SyncProgressBar(item: syncedItem, task: combinedStream)
                                          ],
                                        );
                                      },
                                    );
                                  },
                                ),
                            },
                          ),
                          if (syncedItem.hasVideoFile && !hasFile && !downloadTask.hasDownload)
                            SyncFileButton(
                              syncedItem: syncedItem,
                            )
                          else if (hasFile)
                            IconButtonAwait(
                              color: Theme.of(context).colorScheme.error,
                              onPressed: () {
                                showDefaultAlertDialog(
                                  context,
                                  context.localized.syncRemoveDataTitle,
                                  context.localized.syncRemoveDataDesc,
                                  (context) {
                                    ref.read(syncProvider.notifier).deleteFullSyncFiles(syncedItem, downloadTask.task);
                                    Navigator.of(context).pop();
                                  },
                                  context.localized.delete,
                                  (context) => Navigator.of(context).pop(),
                                  context.localized.cancel,
                                );
                              },
                              icon: const Icon(IconsaxPlusLinear.trash),
                            ),
                          nestedChildren.when(
                            data: (data) => SyncOptionsButton(
                              syncedItem: syncedItem,
                              children: data,
                            ),
                            error: (error, stackTrace) => const SizedBox.shrink(),
                            loading: () => const SizedBox.shrink(),
                          )
                        ],
                      ),
                    },
                    if (children?.isNotEmpty == true) ...[
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 16),
                        child: Divider(),
                      ),
                      ...children!.map(
                        (e) => ChildSyncWidget(syncedChild: e),
                      ),
                    ],
                  ],
                ),
                actions: [
                  if (canDeleteSyncedItem)
                    OutlinedButton(
                      style: const ButtonStyle(
                          foregroundColor:
                              WidgetStatePropertyAll(AppColors.error)),
                      onPressed: () {
                        showDefaultAlertDialog(
                          context,
                          context.localized.syncDeleteItemTitle,
                          context.localized.syncDeleteItemDesc(baseItem?.detailedName(context.localized) ?? ""),
                          (localContext) async {
                            await ref.read(syncProvider.notifier).removeSync(context, syncedItem);
                            Navigator.pop(localContext);
                            Navigator.pop(context);
                          },
                          context.localized.delete,
                          (context) => Navigator.pop(context),
                          context.localized.cancel,
                        );
                      },
                      child: Text(context.localized.delete),
                    ),
                  if (syncedItem.parentId != null && baseItem?.parentBaseModel != null)
                    OutlinedButton(
                      onPressed: () async {
                        final parentItem =
                            await ref.read(syncProvider.notifier).getSyncedItem(baseItem!.parentBaseModel.id);
                        setState(() {
                          if (parentItem != null) {
                            syncedItem = parentItem;
                          }
                        });
                      },
                      child: Text(context.localized.syncOpenParent),
                    ),
                  FilledButton(
                    autofocus: true,
                    onPressed: () => Navigator.pop(context),
                    child: Text(context.localized.close),
                  ),
                ],
              ),
        },
      ),
    );
  }
}
