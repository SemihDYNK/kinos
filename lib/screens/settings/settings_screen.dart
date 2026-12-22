import 'package:flutter/material.dart';

import 'package:auto_route/auto_route.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/providers/update_provider.dart';
import 'package:kinos/screens/settings/rows/setting_row.dart';
import 'package:kinos/screens/settings/rows/settings_body.dart';
import 'package:kinos/screens/settings/rows/settings_page.dart';
import 'package:kinos/screens/settings/rows/settings_search.dart';
import 'package:kinos/screens/settings/rows/settings_target.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/util/adaptive_layout/adaptive_layout.dart';
import 'package:kinos/util/localization_helper.dart';
import 'package:kinos/widgets/shared/anchored_popover.dart';
import 'package:kinos/widgets/shared/frosted_surface.dart';

/// Les réglages : la liste des pages à gauche avec sa recherche, la page à
/// côté. En fenêtre étroite, la liste tient dans un bouton.
@RoutePage()
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _setQuery(String value) =>
      ref.read(settingsQueryProvider.notifier).state = value;

  void _open(TabsRouter tabs, SettingsPage page) {
    _search.clear();
    _setQuery('');
    tabs.navigate(page.route);
  }

  void _openHit(TabsRouter tabs, SettingsHit hit) {
    _open(tabs, hit.page);
    ref.read(settingsTargetProvider.notifier).state =
        SettingsTarget(page: hit.page, label: hit.row.label);
  }

  @override
  Widget build(BuildContext context) => AutoTabsRouter(
        builder: (context, content) {
          final tabs = context.tabsRouter;
          final wide = settingsSplit(context);
          final query = ref.watch(settingsQueryProvider);
          final searching = query.trim().isNotEmpty;
          final hits = searching
              ? searchSettings(allSettings(context, ref), query)
              : const <SettingsHit>[];
          final current = SettingsPage.values
                  .where((page) => page.route.routeName == tabs.current.name)
                  .firstOrNull ??
              SettingsPage.appearance;
          final field = SettingsSearchField(
            controller: _search,
            onChanged: _setQuery,
            onSubmitted: () {
              if (hits.isNotEmpty) _openHit(tabs, hits.first);
            },
          );
          final top = MediaQuery.paddingOf(context).top +
              AdaptiveLayout.of(context).topBarHeight;
          final page = Stack(fit: StackFit.expand, children: [
            Offstage(
              offstage: searching,
              child: ExcludeFocus(excluding: searching, child: content),
            ),
            if (searching)
              SettingsResults(hits, onOpen: (hit) => _openHit(tabs, hit)),
          ]);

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
                          child: _Navigation(
                            field: field,
                            current: searching ? null : current,
                            onOpen: (page) => _open(tabs, page),
                          ),
                        ),
                        Expanded(child: page),
                      ],
                    )
                  : Stack(fit: StackFit.expand, children: [
                      page,
                      Positioned(
                        left: 0,
                        right: AppSpacing.lg,
                        top: top,
                        child: Row(children: [
                          _Jump(
                              current: current,
                              onOpen: (page) => _open(tabs, page)),
                          const SizedBox(width: AppSpacing.sm),
                          Expanded(
                            child: Align(
                              alignment: AlignmentDirectional.centerEnd,
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(
                                    maxWidth: AppSettings.navigationWidth),
                                child: field,
                              ),
                            ),
                          ),
                        ]),
                      ),
                    ]),
            ),
          ));
        },
      );
}

class _Navigation extends ConsumerWidget {
  const _Navigation(
      {required this.field, required this.current, required this.onOpen});
  final Widget field;
  final SettingsPage? current;
  final ValueChanged<SettingsPage> onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final release = ref.watch(hasNewUpdateProvider)
        ? ref.watch(updateProvider.select((value) => value.latestRelease))
        : null;
    final pages = SettingsPage.visible(context, ref);
    final top = MediaQuery.paddingOf(context).top +
        AdaptiveLayout.of(context).topBarHeight;
    return FocusTraversalGroup(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
            AppSpacing.xs, top + AppSpacing.lg, AppSpacing.xs, AppSpacing.xl),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            field,
            const SizedBox(height: AppSpacing.sm),
            if (release != null)
              SettingRow(
                label: context.localized.newReleaseFoundTitle(release.version),
                onTap: () => onOpen(SettingsPage.about),
              ),
            for (final (index, page) in pages.indexed) ...[
              if (index == 0 || pages[index - 1].group != page.group)
                Padding(
                  padding: EdgeInsets.fromLTRB(
                      AppSpacing.lg,
                      index == 0 ? AppSpacing.xs : AppSpacing.md,
                      AppSpacing.lg,
                      AppSpacing.xxs),
                  child: page.group.isEmpty
                      ? null
                      : Text(page.group,
                          style: AppTypography.meta
                              .copyWith(color: AppSettings.softer)),
                ),
              _NavigationRow(
                  page: page,
                  active: page == current,
                  onOpen: () => onOpen(page)),
            ],
          ],
        ),
      ),
    );
  }
}

class _NavigationRow extends StatelessWidget {
  const _NavigationRow(
      {required this.page, required this.active, required this.onOpen});
  final SettingsPage page;
  final bool active;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) => Semantics(
        selected: active,
        button: true,
        child: FocusRing(
          borderRadius: AppMaterial.pill,
          autofocus: active,
          onActivate: onOpen,
          child: AnimatedContainer(
            duration: AppMotion.enabled(context)
                ? AppDurations.selection
                : Duration.zero,
            height: AppSettings.navigationRow,
            alignment: AlignmentDirectional.centerStart,
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
            decoration: BoxDecoration(
              borderRadius: AppMaterial.pill,
              color: active
                  ? AppSettings.navActive
                  : AppSettings.navActive.withValues(alpha: 0),
            ),
            child: Text(
              page.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: active
                  ? AppSettings.label.copyWith(
                      fontWeight: FontWeight.w600,
                      fontVariations: const [FontVariation('wght', 600)])
                  : AppSettings.label.copyWith(color: AppSettings.soft),
            ),
          ),
        ),
      );
}

/// Fenêtre étroite : la page ouverte, et les autres dans son menu.
class _Jump extends ConsumerStatefulWidget {
  const _Jump({required this.current, required this.onOpen});
  final SettingsPage current;
  final ValueChanged<SettingsPage> onOpen;

  @override
  ConsumerState<_Jump> createState() => _JumpState();
}

class _JumpState extends ConsumerState<_Jump> {
  final _menu = AnchoredPopoverController();

  @override
  Widget build(BuildContext context) => AnchoredPopover(
        controller: _menu,
        preferredDirection: AxisDirection.down,
        gap: AppSpacing.xxs,
        constraints: const BoxConstraints(
            minWidth: AppSettings.menuWidth,
            maxWidth: AppSettings.menuWidth,
            maxHeight: AppSettings.menuMaxHeight),
        popoverBuilder: (context, close) => PopoverOptionList(
          onSelected: close,
          options: [
            for (final page in SettingsPage.visible(context, ref))
              PopoverOption(
                content: Text(page.title),
                selected: page == widget.current,
                onSelect: () => widget.onOpen(page),
              ),
          ],
        ),
        child: FocusRing(
          borderRadius: AppMaterial.pill,
          autofocus: true,
          onActivate: _menu.toggle,
          child: Container(
            height: AppSettings.navigationRow,
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
            decoration: const BoxDecoration(
                borderRadius: AppMaterial.pill, color: AppSettings.navActive),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Text(widget.current.title, style: AppSettings.label),
              const SizedBox(width: AppSpacing.xs),
              Icon(Icons.keyboard_arrow_down_rounded,
                  size: AppDetailLayout.popoverCheckSize,
                  color: AppSettings.softer),
            ]),
          ),
        ),
      );
}
