import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/widgets/shared/frosted_surface.dart';
import 'package:flutter/material.dart';

import 'package:auto_route/auto_route.dart';
import 'package:collection/collection.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:iconsax_plus/iconsax_plus.dart';

import 'package:kinos/models/account_model.dart';
import 'package:kinos/providers/control_panel/control_users_provider.dart';
import 'package:kinos/providers/user_provider.dart';
import 'package:kinos/routes/auto_router.gr.dart';
import 'package:kinos/screens/control_panel/widgets/auth_link_dialog.dart';
import 'package:kinos/screens/control_panel/widgets/control_users_create.dart';
import 'package:kinos/screens/settings/settings_scaffold.dart';
import 'package:kinos/screens/shared/default_alert_dialog.dart';
import 'package:kinos/screens/shared/user_icon.dart';
import 'package:kinos/util/adaptive_layout/adaptive_layout.dart';
import 'package:kinos/util/focus_provider.dart';
import 'package:kinos/util/humanize_duration.dart';
import 'package:kinos/util/localization_helper.dart';
import 'package:kinos/util/refresh_state.dart';
import 'package:kinos/widgets/shared/item_actions.dart';
import 'package:kinos/widgets/shared/modal_bottom_sheet.dart';
import 'package:kinos/widgets/shared/pull_to_refresh.dart';

@RoutePage()
class ControlUsersPage extends ConsumerWidget {
  const ControlUsersPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currentUser = ref.watch(userProvider);
    final users = ref.watch(controlUsersProvider.select((value) => value.users));
    final provider = ref.read(controlUsersProvider.notifier);
    return PullToRefresh(
      child: (context) => SettingsScaffold(
        label: context.localized.users,
        itemSpacing: 12,
        items: [
          Padding(
            padding: EdgeInsets.zero,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: users.mapIndexed(
                (index, user) {
                  final userActions = [
                    ItemActionButton(
                      action: () {
                        final server = currentUser?.credentials.url;
                        final seerr = currentUser?.seerrCredentials?.serverUrl;
                        openAuthLinkDialog(
                          context,
                          serverUrl: server ?? "",
                          seerrUrl: seerr,
                          user: user,
                        );
                      },
                      label: Text(context.localized.generateLoginLink(user.name)),
                      icon: const Icon(Icons.qr_code),
                    ),
                    ItemActionButton(
                      action: user.id == ref.read(userProvider)?.id
                          ? null
                          : () {
                              showDefaultAlertDialog(
                                context,
                                context.localized.deleteUserTitle(user.name),
                                context.localized.deleteUserDesc(user.name),
                                (context) async {
                                  provider.deleteUser(user.id);
                                  Navigator.of(context).pop();
                                },
                                context.localized.delete,
                                (context) => context.pop(),
                                context.localized.cancel,
                              );
                            },
                      label: Text(context.localized.delete),
                      icon: const Icon(IconsaxPlusBold.profile_delete),
                    ),
                  ];
                  return FocusButton(
                    autoFocus: AdaptiveLayout.inputDeviceOf(context) == InputDevice.dPad && index == 0,
                    onTap: () => context.tabsRouter.navigate(ControlUserEditRoute(userId: user.id)),
                    onLongPress: () {
                      showBottomSheetPill(
                        context: context,
                        content: (context, controller) {
                          return ListView(
                            controller: controller,
                            shrinkWrap: true,
                            children: userActions.listTileItems(
                              context,
                              useIcons: true,
                            ),
                          );
                        },
                      );
                    },
                    onSecondaryTapDown: (globalPos) =>
                        _showContextMenu(context, ref, globalPos.globalPosition, userActions),
                    borderRadius: AppSettings.rowRadius,
                    child: _UserListItem(user: user),
                  );
                },
              ).toList(),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(AppSpacing.md, AppSpacing.md, AppSpacing.md, 0),
            child: Builder(builder: (context) {
              return Align(alignment: AlignmentDirectional.centerStart, child: FilledButton.icon(
                onPressed: () async {
                  await openUserCreateDialog(context);
                  context.refreshData();
                },
                icon: const Icon(Icons.add),
                label: Text(context.localized.createNewUser),
              ));
            }),
          )
        ],
      ),
      onRefresh: () => provider.fetchUsers(),
    );
  }

  Future<void> _showContextMenu(
      BuildContext context, WidgetRef ref, Offset globalPos, List<ItemAction> otherActions) async {
    final position = RelativeRect.fromLTRB(globalPos.dx, globalPos.dy, globalPos.dx, globalPos.dy);
    await showGlassMenu(
      context: context,
      position: position,
      items: otherActions.popupMenuItems(useIcons: true),
    );
  }
}

class _UserListItem extends StatelessWidget {
  final AccountModel user;
  const _UserListItem({required this.user});

  @override
  Widget build(BuildContext context) => Padding(
        padding: AppSettings.rowPadding,
        child: Row(children: [
          SizedBox.square(
              dimension: AppSpacing.xxl, child: UserIcon(user: user)),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(user.name, style: AppSettings.label),
                Text(
                  '${context.localized.lastActivity} ${user.lastUsed.timeAgo(context) ?? ''}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppSettings.hint.copyWith(color: AppSettings.softer),
                ),
              ],
            ),
          ),
          Icon(Icons.chevron_right_rounded, color: AppSettings.soft),
        ]),
      );
}
