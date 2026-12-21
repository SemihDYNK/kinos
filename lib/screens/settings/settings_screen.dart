import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/theme/app_icons.dart';
import 'package:kinos/widgets/shared/frosted_surface.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:auto_route/auto_route.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:iconsax_plus/iconsax_plus.dart';

import 'package:kinos/providers/arguments_provider.dart';
import 'package:kinos/profiles/servers/profile_providers.dart';
import 'package:kinos/profiles/servers/server_linker.dart';
import 'package:kinos/providers/update_provider.dart';
import 'package:kinos/providers/user_provider.dart';
import 'package:kinos/routes/auto_router.gr.dart';
import 'package:kinos/screens/settings/quick_connect_window.dart';
import 'package:kinos/screens/settings/search/settings_search_field.dart';
import 'package:kinos/screens/settings/search/settings_search_index.dart';
import 'package:kinos/screens/settings/search/settings_search_spot.dart';
import 'package:kinos/screens/settings/settings_list_tile.dart';
import 'package:kinos/screens/settings/settings_scaffold.dart';
import 'package:kinos/screens/shared/default_alert_dialog.dart';
import 'package:kinos/screens/shared/kinos_icon.dart';
import 'package:kinos/util/adaptive_layout/adaptive_layout.dart';
import 'package:kinos/util/localization_helper.dart';
import 'package:kinos/util/window_actions.dart';

@RoutePage()
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<ConsumerStatefulWidget> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  final scrollController = ScrollController();
  final searchController = TextEditingController();
  bool split(BuildContext context) =>
      AdaptiveLayout.layoutModeOf(context) == LayoutMode.dual ||
      (AdaptiveLayout.isDesktop(context) &&
          MediaQuery.sizeOf(context).width -
                  AdaptiveLayout.of(context).sideBarWidth >=
              AppManagementLayout.settingsSplitWidth);

  @override
  void dispose() {
    scrollController.dispose();
    searchController.dispose();
    super.dispose();
  }

  late LayoutMode lastAdaptiveLayout = AdaptiveLayout.layoutModeOf(context);

  @override
  Widget build(BuildContext context) {
    return AutoTabsRouter(
      builder: (context, content) {
        checkForNullIndex(context);
        return PopScope(
          canPop: context.tabsRouter.activeIndex == 0 || split(context),
          onPopInvokedWithResult: (didPop, result) {
            if (!didPop) {
              context.tabsRouter.setActiveIndex(0);
            }
          },
          child: !split(context)
              ? ColoredBox(
                  color: AppColors.background,
                  child: Stack(
                    children: [
                      _leftPane(context),
                      content,
                    ],
                  ),
                )
              : Row(
                  mainAxisSize: MainAxisSize.max,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                        width: AdaptiveLayout.of(context).sideBarWidth +
                            AppManagementLayout.settingsNavigationWidth +
                            AppSpacing.lg,
                        child: _leftPane(context)),
                    Expanded(
                      child: Padding(
                        padding: EdgeInsets.only(
                          left: MediaQuery.paddingOf(context).left,
                        ),
                        child: AdaptiveLayout(
                            data: AdaptiveLayout.of(context)
                                .copyWith(layoutMode: LayoutMode.dual),
                            child: content),
                      ),
                    ),
                  ],
                ),
        );
      },
    );
  }

  //We have to navigate to the first screen after switching layouts && index == 0 otherwise the dual-layout is empty
  void checkForNullIndex(BuildContext context) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final currentIndex = context.tabsRouter.activeIndex;
      if (mounted && split(context) && currentIndex == 0) {
        context.tabsRouter.setActiveIndex(1);
      }
    });
  }

  IconData get deviceIcon {
    if (AdaptiveLayout.of(context).isDesktop) {
      return IconsaxPlusLinear.monitor;
    }
    switch (AdaptiveLayout.viewSizeOf(context)) {
      case ViewSize.phone:
        return IconsaxPlusLinear.mobile;
      case ViewSize.tablet:
        return IconsaxPlusLinear.monitor;
      case ViewSize.desktop:
        return IconsaxPlusLinear.monitor;
      case ViewSize.television:
        return IconsaxPlusLinear.mirroring_screen;
    }
  }

  Widget _leftPane(BuildContext context) {
    void navigateTo(PageRouteInfo route) => context.tabsRouter.navigate(route);

    bool containsRoute(PageRouteInfo route) =>
        split(context) && context.tabsRouter.current.name == route.routeName;

    final quickConnectAvailable = ref.watch(userProvider.select(
        (value) => value?.serverConfiguration?.quickConnectAvailable ?? false));

    final newRelease =
        ref.watch(updateProvider.select((value) => value.latestRelease));

    final hasNewUpdate = ref.watch(hasNewUpdateProvider);

    final isAdmin = ref.watch(userProvider
        .select((value) => value?.policy?.isAdministrator ?? false));

    final searching = searchController.text.trim().isNotEmpty;
    final results = searching
        ? searchSettings(
            settingsSearchEntries(context, ref), searchController.text)
        : const <SettingsSearchEntry>[];

    void openResult(SettingsSearchEntry entry) {
      navigateTo(entry.route);
      ref.read(settingsSearchTargetProvider.notifier).state =
          SettingsSearchTarget(page: entry.page, label: entry.label);
    }

    return Padding(
      padding: EdgeInsetsDirectional.only(
          start: AdaptiveLayout.of(context).sideBarWidth),
      child: Container(
        color: AppColors.background,
        child: SettingsScaffold(
          label: context.localized.settings,
          scrollController: scrollController,
          showBackButtonNested:
              AdaptiveLayout.inputDeviceOf(context) != InputDevice.dPad,
          showUserIcon: false,
          navigation: true,
          items: [
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.xs),
              child: SettingsSearchField(
                controller: searchController,
                onChanged: (_) => setState(() {}),
                onSubmitted: () {
                  if (results.isNotEmpty) openResult(results.first);
                },
              ),
            ),
            if (searching) ...[
              if (results.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(AppSpacing.sm),
                  child:
                      Text('Aucun réglage trouvé', style: AppTypography.meta),
                ),
              for (final entry in results)
                SettingsListTile(
                  label: Text(entry.label),
                  subLabel: Text(entry.page),
                  onTap: () => openResult(entry),
                ),
            ] else ...[
              if (hasNewUpdate && newRelease != null) ...[
                SettingsListTile(
                  navigation: true,
                  selected: true,
                  label: Text(context.localized
                      .newReleaseFoundTitle(newRelease.version)),
                  subLabel: Text(context.localized.newUpdateFoundOnGithub),
                  icon: IconsaxPlusLinear.information,
                  onTap: () => navigateTo(const AboutSettingsRoute()),
                ),
                const SizedBox(height: AppSpacing.xs),
              ],
              SettingsListTile(
                navigation: true,
                label: Text(context.localized.managementApplication),
                subLabel: Text(context.localized.settingsClientDesc),
                autoFocus: true,
                selected: containsRoute(const ClientSettingsRoute()),
                icon: AppIcons.series,
                onTap: () => navigateTo(const ClientSettingsRoute()),
              ),
              if (isAdmin)
                SettingsListTile(
                  navigation: true,
                  label: Text(context.localized.controlPanel),
                  subLabel: Text(context.localized.controlPanelDesc),
                  selected: containsRoute(const ControlPanelSelectionRoute()),
                  icon: AppIcons.activity,
                  onTap: () =>
                      const ControlPanelSelectionRoute().navigate(context),
                ),
              SettingsListTile(
                navigation: true,
                label: Text(context.localized.settingsProfileTitle),
                subLabel: const Text('Profil Kinos et compte du serveur'),
                selected: containsRoute(const ProfileSettingsRoute()),
                icon: IconsaxPlusLinear.security_user,
                onTap: () => navigateTo(const ProfileSettingsRoute()),
              ),
              SettingsListTile(
                navigation: true,
                label: Text(context.localized.settingsPlayerTitle),
                subLabel: Text(context.localized.settingsPlayerDesc),
                selected: containsRoute(const PlayerSettingsRoute()),
                icon: AppIcons.play,
                onTap: () => navigateTo(const PlayerSettingsRoute()),
              ),
              SettingsListTile(
                navigation: true,
                label: const Text('Radarr et Sonarr'),
                subLabel: const Text('URL, clé API et test de connexion'),
                selected: containsRoute(const ArrSettingsRoute()),
                icon: IconsaxPlusLinear.cloud,
                onTap: () => navigateTo(const ArrSettingsRoute()),
              ),
              SettingsListTile(
                navigation: true,
                label: Text(context.localized.about),
                subLabel: Text("Kinos, ${context.localized.latestReleases}"),
                selected: containsRoute(const AboutSettingsRoute()),
                leading: const KinosIconOutlined(
                  size: AppNavigation.iconSize,
                  color: AppColors.textPrimary,
                ),
                onTap: () => navigateTo(const AboutSettingsRoute()),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(vertical: AppSpacing.xs),
                child: Divider(height: 1, color: AppColors.border),
              ),
              if (quickConnectAvailable)
                SettingsListTile(
                  navigation: true,
                  label: Text(context.localized.settingsQuickConnectTitle),
                  icon: IconsaxPlusLinear.password_check,
                  onTap: () => openQuickConnectDialog(context),
                ),
              if (ref.watch(
                  argumentsStateProvider.select((value) => value.htpcMode)))
                SettingsListTile(
                  navigation: true,
                  label: Text(context.localized.exitKinosTitle),
                  icon: IconsaxPlusLinear.close_square,
                  onTap: () async {
                    showDefaultAlertDialog(
                      context,
                      context.localized.exitKinosTitle,
                      context.localized.exitKinosDesc,
                      (context) async {
                        if (AdaptiveLayout.of(context).isDesktop) {
                          await quitApplication(context);
                        } else {
                          SystemNavigator.pop();
                        }
                      },
                      context.localized.close,
                      (context) => context.pop(),
                      context.localized.cancel,
                    );
                  },
                ),
              SettingsListTile(
                navigation: true,
                label: Text(context.localized.switchUser),
                icon: IconsaxPlusLinear.arrow_swap_horizontal,
                contentColor: AppColors.textPrimary,
                onTap: () async {
                  await ref.read(userProvider.notifier).logoutUser();
                  context.router.replaceAll([LoginRoute()]);
                },
              ),
              SettingsListTile(
                navigation: true,
                label: Text(context.localized.logout),
                icon: IconsaxPlusLinear.logout,
                contentColor: AppColors.error,
                onTap: () {
                  final user = ref.read(profileUserProvider);
                  final servers =
                      ref.read(currentProfileProvider)?.servers.length ?? 1;
                  showDialog(
                    context: context,
                    builder: (context) => GlassAlertDialog(
                      title: Text(context.localized
                          .logoutUserPopupTitle(user?.name ?? "")),
                      scrollable: true,
                      content: Text(
                        servers > 1
                            ? 'Kinos oublie ce profil et ses $servers '
                                'serveurs sur cet appareil. Le journal reste '
                                'et revient à la prochaine connexion.'
                            : context.localized.logoutUserPopupContent(
                                user?.name ?? "", user?.credentials.url ?? ""),
                      ),
                      actions: [
                        OutlinedButton(
                          onPressed: () => Navigator.pop(context),
                          child: Text(context.localized.cancel),
                        ),
                        FilledButton(
                          style: FilledButton.styleFrom(
                            foregroundColor: AppColors.textPrimary,
                            backgroundColor: AppColors.error,
                          ),
                          onPressed: () async {
                            await ref.read(serverLinkerProvider).signOutProfile();
                            if (context.mounted) {
                              context.router.replaceAll([LoginRoute()]);
                            }
                          },
                          child: Text(context.localized.logout),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ],
          ],
        ),
      ),
    );
  }
}
