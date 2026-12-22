import 'package:flutter/material.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/providers/control_panel/control_users_provider.dart';
import 'package:kinos/screens/settings/settings_list_tile.dart';
import 'package:kinos/screens/settings/widgets/settings_label_divider.dart';
import 'package:kinos/screens/settings/widgets/settings_list_group.dart';
import 'package:kinos/screens/shared/kinos_notification_overlay.dart';
import 'package:kinos/screens/shared/outlined_text_field.dart';
import 'package:kinos/util/localization_helper.dart';
import 'package:kinos/util/refresh_state.dart';
import 'package:kinos/widgets/shared/filled_button_await.dart';

class ControlUserEditPassword extends ConsumerStatefulWidget {
  const ControlUserEditPassword({super.key});

  @override
  ConsumerState<ConsumerStatefulWidget> createState() => _ControlUserEditPasswordState();
}

class _ControlUserEditPasswordState extends ConsumerState<ControlUserEditPassword> {
  final currentPasswordController = TextEditingController();
  final newPasswordController = TextEditingController();
  final confirmPasswordController = TextEditingController();

  @override
  Widget build(BuildContext context) {
    final hasConfiguredPassword =
        ref.watch(controlUsersProvider.select((value) => value.selectedUser?.hasConfiguredPassword ?? false));

    final currentUser = ref.watch(controlUsersProvider.select((value) => value.selectedUser));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ...settingsListGroup(
          context,
          SettingsLabelDivider(label: context.localized.password),
          [
            if (hasConfiguredPassword)
              SettingsListTile(
                label: Text(context.localized.currentPassword),
                trailing: OutlinedTextField(
                  controller: currentPasswordController,
                  keyboardType: TextInputType.visiblePassword,
                  autocorrect: false,
                ),
              ),
            SettingsListTile(
              label: Text(context.localized.newPassword),
              trailing: OutlinedTextField(
                controller: newPasswordController,
                  keyboardType: TextInputType.visiblePassword,
                  autocorrect: false,
              ),
            ),
            SettingsListTile(
              label: Text(context.localized.confirmPassword),
              trailing: OutlinedTextField(
                controller: confirmPasswordController,
                  keyboardType: TextInputType.visiblePassword,
                  autocorrect: false,
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Builder(builder: (context) {
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
            child: Wrap(
              alignment: WrapAlignment.end,
              spacing: AppSpacing.xs,
              runSpacing: AppSpacing.xs,
              children: [
                FilledButtonAwait.tonal(
                  onPressed: () async {
                    final success = await ref.read(controlUsersProvider.notifier).resetUserPassword();
                    if (success) {
                      KinosSnack.show(
                        context.localized.passwordResetSuccess,
                        context: context,
                      );
                    } else {
                      KinosSnack.show(
                        context.localized.passwordResetFailed,
                        context: context,
                      );
                    }
                    await context.refreshData();
                  },
                  child: Text(context.localized.resetPassword),
                ),
                FilledButtonAwait(
                  onPressed: () async {
                    if (newPasswordController.text != confirmPasswordController.text) {
                      KinosSnack.show(
                        context.localized.passwordMismatch,
                        context: context,
                      );
                      return;
                    }
                    final responseMessage = await ref.read(controlUsersProvider.notifier).setUserPassword(
                          currentUser?.id,
                          current: currentPasswordController.text,
                          newPassword: newPasswordController.text,
                          confirmPassword: confirmPasswordController.text,
                        );
                    if (responseMessage == null) {
                      KinosSnack.show(
                        context.localized.passwordChangeSuccess,
                        context: context,
                      );
                      currentPasswordController.clear();
                      newPasswordController.clear();
                      confirmPasswordController.clear();
                    } else {
                      KinosSnack.show(
                        responseMessage,
                        context: context,
                      );
                    }
                    await context.refreshData();
                  },
                  child: Text(context.localized.savePassword),
                ),
              ],
            ),
          );
        })
      ],
    );
  }
}
