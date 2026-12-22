import 'package:flutter/material.dart';

import 'package:auto_route/auto_route.dart';

import 'package:kinos/routes/auto_router.gr.dart';
import 'package:kinos/screens/settings/rows/settings_body.dart';
import 'package:kinos/screens/settings/rows/settings_navigation.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/util/adaptive_layout/adaptive_layout.dart';
import 'package:kinos/util/localization_helper.dart';
import 'package:kinos/util/router_extension.dart';
import 'package:kinos/widgets/shared/anchored_popover.dart';
import 'package:kinos/widgets/shared/frosted_surface.dart';

/// L'administration du serveur, dans la même disposition que les réglages :
/// la liste des pages à gauche, ou dans un bouton en fenêtre étroite.
@RoutePage()
class ControlPanelScreen extends StatefulWidget {
  const ControlPanelScreen({super.key});

  @override
  State<ControlPanelScreen> createState() => _ControlPanelScreenState();
}

class _ControlPanelScreenState extends State<ControlPanelScreen> {
  /// La première page du routeur est vide : le tableau de bord la remplace.
  void _leaveEmptyPage(TabsRouter tabs) {
    if (tabs.activeIndex != 0) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && tabs.activeIndex == 0) {
        tabs.navigate(const ControlDashboardRoute());
      }
    });
  }

  @override
  Widget build(BuildContext context) => AutoTabsRouter(
        builder: (context, content) {
          final tabs = context.tabsRouter;
          _leaveEmptyPage(tabs);
          final l10n = context.localized;
          final pages = <(String, PageRouteInfo)>[
            (l10n.dashboard, const ControlDashboardRoute()),
            (l10n.server, const ControlServerRoute()),
            (l10n.users, const ControlUsersRoute()),
            (l10n.library(2), const ControlLibrariesRoute()),
            (l10n.liveTV, const ControlLiveTvRoute()),
            (l10n.plannedTasks, const ControlActiveTasksRoute()),
          ];
          // La fiche d'un compte reste sous « Utilisateurs ».
          final open = tabs.current.name == ControlUserEditRoute.name
              ? ControlUsersRoute.name
              : tabs.current.name;
          final current =
              pages.where((page) => page.$2.routeName == open).firstOrNull ??
                  pages.first;
          final wide = settingsSplit(context);
          final top = MediaQuery.paddingOf(context).top +
              AdaptiveLayout.of(context).topBarHeight;
          final back = context.router.backButton();
          return PlainGround(
            child: ColoredBox(
              color: AppColors.background,
              child: Padding(
                padding: EdgeInsetsDirectional.only(
                    start: AdaptiveLayout.of(context).sideBarWidth),
                child: wide
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SizedBox(
                            width: AppSettings.navigationWidth + AppSpacing.md,
                            child: FocusTraversalGroup(
                              child: SingleChildScrollView(
                                padding: EdgeInsets.fromLTRB(
                                    AppSpacing.xs,
                                    top + AppSpacing.lg,
                                    AppSpacing.xs,
                                    AppSpacing.xl),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    SizedBox(
                                      height: AppSettings.searchHeight,
                                      child: Row(children: [
                                        if (back != null)
                                          back
                                        else
                                          const SizedBox(width: AppSpacing.md),
                                        const SizedBox(width: AppSpacing.xxs),
                                        Expanded(
                                          child: Text(l10n.controlPanel,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: AppSettings.section),
                                        ),
                                      ]),
                                    ),
                                    const SizedBox(height: AppSpacing.sm),
                                    for (final page in pages)
                                      SettingsNavigationRow(
                                        title: page.$1,
                                        active: page == current,
                                        onOpen: () => tabs.navigate(page.$2),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          Expanded(child: content),
                        ],
                      )
                    : Stack(fit: StackFit.expand, children: [
                        content,
                        Positioned(
                          left: 0,
                          right: AppSpacing.lg,
                          top: top,
                          child: Row(children: [
                            if (back != null) ...[
                              back,
                              const SizedBox(width: AppSpacing.xs),
                            ],
                            SettingsJump(title: current.$1, pages: [
                              for (final page in pages)
                                PopoverOption(
                                  content: Text(page.$1),
                                  selected: page == current,
                                  onSelect: () => tabs.navigate(page.$2),
                                ),
                            ]),
                          ]),
                        ),
                      ]),
              ),
            ),
          );
        },
      );
}
