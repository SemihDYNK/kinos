import 'package:kinos/screens/settings/rows/setting_row.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/widgets/shared/kinos_window.dart';
import 'package:flutter/material.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/models/view_model.dart';
import 'package:kinos/providers/user_provider.dart';
import 'package:kinos/providers/views_provider.dart';
import 'package:kinos/screens/shared/outlined_text_field.dart';
import 'package:kinos/util/localization_helper.dart';
import 'package:kinos/widgets/shared/filled_button_await.dart';

Future<void> openUserCreateDialog(BuildContext context) {
  return showKinosWindow(context,builder: (context) => const ControlUserCreate(),
  );
}

class ControlUserCreate extends ConsumerStatefulWidget {
  const ControlUserCreate({super.key});

  @override
  ConsumerState<ControlUserCreate> createState() => _ControlUserCreateState();
}

class _ControlUserCreateState extends ConsumerState<ControlUserCreate> {
  TextEditingController nameController = TextEditingController();
  TextEditingController password = TextEditingController();

  List<ViewModel> selectedLibraries = [];

  bool enableAllLibraries = false;

  @override
  void dispose() {
    nameController.dispose();
    password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final viewModels = ref.watch(viewsProvider.select((value) => value.views));
    return KinosWindow(
      title: context.localized.createNewUser,
      width: AppPanel.width,
      scrolls: true,
      actions: [
        OutlinedButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(context.localized.cancel),
        ),
        FilledButtonAwait(
                onPressed: () async {
                  await ref.read(userProvider.notifier).createNewUser(
                        nameController.text,
                        password.text,
                        enableAllFolders: enableAllLibraries,
                        enabledFolders: enableAllLibraries ? [] : selectedLibraries.map((e) => e.id).toList(),
                      );
                  if (context.mounted) Navigator.of(context).pop();
                },
                child: Text(context.localized.createUser),
              ),
      ],
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.xs,
        children: [
          AutofillGroup(
                      child: Column(
                        spacing: 8,
                        children: [
                          OutlinedTextField(
                            controller: nameController,
                            autoFillHints: const [AutofillHints.username],
                            textInputAction: TextInputAction.next,
                            autocorrect: false,
                            label: context.localized.userName,
                          ),
                          OutlinedTextField(
                            controller: password,
                            autoFillHints: const [AutofillHints.password],
                            keyboardType: TextInputType.visiblePassword,
                            autocorrect: false,
                            textInputAction: TextInputAction.send,
                            label: context.localized.password,
                          ),
                        ],
                      ),
                    ),
          const SizedBox(height: AppSpacing.xs),
          Builder(builder: (context) { final on = enableAllLibraries; return KinosCheckRow(label: context.localized.enableAccessAllLibraries, value: on, mark: SettingSwitch(on: on), onTap: () => ((value) {
                        setState(() {
                          enableAllLibraries = value;
                        });
                      })(!on)); }),
          if (!enableAllLibraries) ...[
            WindowLabel(context.localized.assignLibraries),
            ...viewModels.map(
                        (library) => Builder(builder: (context) { final on = selectedLibraries.any((element) => element.id == library.id); return KinosCheckRow(label: library.name, value: on, mark: SettingSwitch(on: on), onTap: () => ((value) {
                            setState(() {
                              if (value == true) {
                                selectedLibraries.add(library);
                              } else {
                                selectedLibraries.removeWhere((element) => element.id == library.id);
                              }
                            });
                          })(!on)); }),
                      ),
          ],
        ],
      ),
    );
  }
}
