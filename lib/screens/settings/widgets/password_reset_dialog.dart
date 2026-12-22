import 'package:kinos/widgets/shared/kinos_window.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:flutter/material.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/providers/control_panel/control_users_provider.dart';
import 'package:kinos/providers/user_provider.dart';
import 'package:kinos/screens/shared/kinos_notification_overlay.dart';
import 'package:kinos/screens/shared/outlined_text_field.dart';
import 'package:kinos/util/localization_helper.dart';
import 'package:kinos/widgets/shared/filled_button_await.dart';

Future<void> openPasswordResetDialog(BuildContext context) {
  return showKinosWindow<void>(context,
    builder: (context) => const PasswordResetDialog(),
  );
}

class PasswordResetDialog extends ConsumerStatefulWidget {
  const PasswordResetDialog({super.key});

  @override
  ConsumerState<ConsumerStatefulWidget> createState() => _PasswordResetDialogState();
}

class _PasswordResetDialogState extends ConsumerState<PasswordResetDialog> {
  final currentPasswordController = TextEditingController();
  final newPasswordController = TextEditingController();
  final confirmPasswordController = TextEditingController();
  @override
  Widget build(BuildContext context) {
    final controlUserProvider = ref.read(controlUsersProvider.notifier);
    final currentUser = ref.watch(userProvider);
    final hasConfiguredPassword = currentUser?.hasConfiguredPassword ?? false;
    return KinosWindow(
      title: context.localized.resetPassword,
      scrolls: true,
      actions: [
                  OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: Text(context.localized.cancel),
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
                      final responseMessage = await controlUserProvider.setUserPassword(
                        ref.read(userProvider)?.id,
                        current: currentPasswordController.text,
                        newPassword: newPasswordController.text,
                        confirmPassword: confirmPasswordController.text,
                      );
                      if (responseMessage == null) {
                        KinosSnack.show(
                          context.localized.passwordChangeSuccess,
                          context: context,
                        );
                        Navigator.of(context).pop();
                      } else {
                        KinosSnack.show(
                          responseMessage,
                          context: context,
                        );
                      }
                    },
                    child: Text(context.localized.savePassword),
                  )],
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: AppSpacing.md,
        children: [
          if (hasConfiguredPassword) OutlinedTextField(label: context.localized.currentPassword, controller: currentPasswordController, keyboardType: TextInputType.visiblePassword),OutlinedTextField(label: context.localized.newPassword, controller: newPasswordController, keyboardType: TextInputType.visiblePassword),OutlinedTextField(label: context.localized.confirmPassword, controller: confirmPasswordController, keyboardType: TextInputType.visiblePassword),
        ],
      ),
    );
  }
}
