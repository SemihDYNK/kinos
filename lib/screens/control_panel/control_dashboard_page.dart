import 'package:flutter/material.dart';

import 'package:auto_route/auto_route.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/widgets/shared/glass_panel.dart';
import 'package:kinos/screens/settings/rows/setting_row.dart';
import 'package:kinos/jellyfin/jellyfin_open_api.swagger.dart';
import 'package:kinos/models/item_base_model.dart';
import 'package:kinos/providers/control_panel/control_active_tasks_provider.dart';
import 'package:kinos/providers/control_panel/control_activity_provider.dart';
import 'package:kinos/providers/control_panel/control_dashboard_provider.dart';
import 'package:kinos/routes/auto_router.gr.dart';
import 'package:kinos/screens/control_panel/widgets/control_panel_activity_card.dart';
import 'package:kinos/screens/control_panel/widgets/control_panel_card.dart';
import 'package:kinos/screens/control_panel/widgets/control_panel_info_item.dart';
import 'package:kinos/screens/settings/settings_scaffold.dart';
import 'package:kinos/util/localization_helper.dart';
import 'package:kinos/widgets/shared/pull_to_refresh.dart';

@RoutePage()
class ControlDashboardPage extends ConsumerStatefulWidget {
  const ControlDashboardPage({super.key});

  @override
  ConsumerState<ControlDashboardPage> createState() => _ControlDashboardPageState();
}

class _ControlDashboardPageState extends ConsumerState<ControlDashboardPage> {
  @override
  Widget build(BuildContext context) {
    final controlDashboard = ref.watch(controlDashboardProvider);
    final dashboardProvider = ref.read(controlDashboardProvider.notifier);
    final itemCounts = controlDashboard.itemCounts;

    final storagePaths = controlDashboard.storagePaths;

    final activity = ref.watch(controlActivityProvider);
    final activeTasks = ref.watch(controlActiveTasksProvider).where(
          (element) => element.state == TaskState.running,
        );
    return PullToRefresh(
      onRefresh: () => ref.read(controlDashboardProvider.notifier).refreshDashboard(),
      child: (context) => SettingsScaffold(
        label: context.localized.controlDashboard,
        itemSpacing: 12.0,
        items: [
          ControlPanelCard(
            title: context.localized.server,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 4,
              children: [
                ControlPanelInfoItem(label: context.localized.serverName, info: controlDashboard.serverName ?? "--"),
                ControlPanelInfoItem(
                    label: context.localized.serverVersion, info: controlDashboard.serverVersion ?? "--"),
                ControlPanelInfoItem(label: context.localized.webVersion, info: controlDashboard.webVersion ?? "--"),
              ],
            ),
          ),
          _SystemButtons(dashboardProvider: dashboardProvider),
          if (itemCounts != null) ...[
            _ItemCount(itemCounts: itemCounts),
          ],
          if (activeTasks.isNotEmpty)
            ControlPanelCard(
              title: context.localized.activeTasks,
                onTapTitle: () => const ControlActiveTasksRoute().navigate(context),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 4,
                children: activeTasks
                    .map(
                      (e) => Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            e.name ?? "",
                            style: AppSettings.label,
                          ),
                          Row(
                            spacing: 12,
                            children: [
                              Flexible(
                                child: ControlMeter(value: (e.currentProgressPercentage != null)
                                      ? (e.currentProgressPercentage! / 100)
                                      : null),
                              ),
                              Text("${e.currentProgressPercentage?.toStringAsFixed(2) ?? "0"}%"),
                            ],
                          ),
                        ],
                      ),
                    )
                    .toList(),
              ),
            ),
          if (activity.isNotEmpty)
            ControlPanelCard(
              title: context.localized.devices,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  return Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.start,
                    runAlignment: WrapAlignment.spaceBetween,
                    alignment: WrapAlignment.spaceBetween,
                    children: activity.map(
                      (activity) {
                        final fullWidth = constraints.maxWidth < 600;
                        return ConstrainedBox(
                          constraints: BoxConstraints(
                            maxWidth: fullWidth
                                ? constraints.maxWidth
                                : (constraints.maxWidth / 2).clamp(250, double.infinity) - 5,
                          ),
                          child: ControlPanelActivityCard(activity: activity),
                        );
                      },
                    ).toList(),
                  );
                },
              ),
            ),
          if (storagePaths != null) _StoragePaths(storage: storagePaths),
        ],
      ),
    );
  }
}

class _StoragePaths extends StatelessWidget {
  final SystemStorageDto storage;
  const _StoragePaths({
    required this.storage,
  });

  @override
  Widget build(BuildContext context) {
    Widget infoBuilder(String name, FolderStorageDto storage) {
      final freeSpace = (storage.freeSpace ?? 0) / (1024 * 1024 * 1024);
      final usedSpace = (storage.usedSpace ?? 0) / (1024 * 1024 * 1024);
      final totalSpace = freeSpace + usedSpace;
      return Row(
          spacing: 12,
          children: [
            Flexible(
              child: Column(
                spacing: 2,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    style: AppSettings.label,
                  ),
                  Text(storage.path ?? "--"),
                  ControlMeter(value: totalSpace == 0 ? 0 : usedSpace / totalSpace),
                  Align(
                      alignment: Alignment.centerRight,
                      child: Text(
                          "${context.localized.used}: ${usedSpace.toStringAsFixed(2)} GB / ${totalSpace.toStringAsFixed(2)} GB")),
                ],
              ),
            ),
          ],
        );
    }

    return ControlPanelCard(
      title: context.localized.storagePaths,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 4,
        children: [
          if (storage.programDataFolder != null)
            infoBuilder(
              context.localized.programData,
              storage.programDataFolder!,
            ),
          if (storage.webFolder != null)
            infoBuilder(
              context.localized.web,
              storage.webFolder!,
            ),
          if (storage.cacheFolder != null)
            infoBuilder(
              context.localized.cache,
              storage.cacheFolder!,
            ),
          if (storage.logFolder != null)
            infoBuilder(
              context.localized.logs,
              storage.logFolder!,
            ),
          if (storage.transcodingTempFolder != null)
            infoBuilder(
              context.localized.transcodingTemp,
              storage.transcodingTempFolder!,
            ),
        ],
      ),
    );
  }
}

class _ItemCount extends StatelessWidget {
  final ItemCounts itemCounts;
  const _ItemCount({
    required this.itemCounts,
  });

  @override
  Widget build(BuildContext context) {
    return ControlPanelCard(
      title: context.localized.count,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 4,
        children: [
          if (itemCounts.movieCount != 0)
            ControlPanelInfoItem(
              label: KinosItemType.movie.label(context.localized, count: itemCounts.movieCount ?? 1),
              info: itemCounts.movieCount.toString(),
            ),
          if (itemCounts.seriesCount != 0) ...[
            Row(
              spacing: AppSpacing.xxl,
              children: [
                Expanded(
                  child: ControlPanelInfoItem(
                    label: KinosItemType.series.label(context.localized, count: itemCounts.seriesCount ?? 1),
                    info: itemCounts.seriesCount.toString(),
                  ),
                ),
                Expanded(
                  child: ControlPanelInfoItem(
                    label: KinosItemType.episode.label(context.localized, count: itemCounts.episodeCount ?? 1),
                    info: itemCounts.episodeCount.toString(),
                  ),
                )
              ],
            ),
          ],
          if (itemCounts.albumCount != 0)
            Row(
              spacing: AppSpacing.xxl,
              children: [
                Expanded(
                  child: ControlPanelInfoItem(
                    label: KinosItemType.musicAlbum.label(context.localized, count: itemCounts.albumCount ?? 1),
                    info: itemCounts.albumCount.toString(),
                  ),
                ),
                Expanded(
                  child: ControlPanelInfoItem(
                    label: KinosItemType.audio.label(context.localized, count: itemCounts.songCount ?? 1),
                    info: itemCounts.songCount.toString(),
                  ),
                )
              ],
            ),
          if (itemCounts.bookCount != 0)
            ControlPanelInfoItem(
              label: KinosItemType.book.label(context.localized, count: itemCounts.bookCount ?? 1),
              info: itemCounts.bookCount.toString(),
            ),
          if (itemCounts.boxSetCount != 0)
            ControlPanelInfoItem(
              label: KinosItemType.boxset.label(context.localized, count: itemCounts.boxSetCount ?? 1),
              info: itemCounts.boxSetCount.toString(),
            ),
        ],
      ),
    );
  }
}

class _SystemButtons extends StatelessWidget {
  const _SystemButtons({
    required this.dashboardProvider,
  });

  final ControlDashboard dashboardProvider;

  @override
  Widget build(BuildContext context) {
    Widget action(String label, VoidCallback run, {bool danger = false}) =>
        SettingRow(
          label: label,
          danger: danger,
          onTap: () async {
            final yes = await confirmInPanel(context,
                title: label, accept: context.localized.accept, danger: danger);
            if (yes) run();
          },
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        action(context.localized.scanAllLibraries,
            dashboardProvider.refreshLibrary),
        action(context.localized.restartServer, dashboardProvider.restartServer,
            danger: true),
        action(
            context.localized.shutDownServer, dashboardProvider.shutdownServer,
            danger: true),
      ],
    );
  }
}
