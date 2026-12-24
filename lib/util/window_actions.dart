import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:desktop_multi_window/desktop_multi_window.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:window_manager/window_manager.dart';

import 'package:kinos/bootstrap/close_playback.dart';
import 'package:kinos/screens/shared/default_alert_dialog.dart';
import 'package:kinos/screens/shared/kinos_notification_overlay.dart';
import 'package:kinos/util/localization_helper.dart';

Future<bool> closeCurrentWindow() async {
  final manager = WindowManager.instance;

  if (!await manager.isClosable()) {
    return false;
  }

  await manager.close();
  return true;
}

Future<void> quitApplication(BuildContext context) async {
  if (kIsWeb) {
    return;
  }

  final windows = await WindowController.getAll();
  if (!context.mounted) {
    return;
  }

  if (windows.length > 1) {
    final closePlayback = ProviderScope.containerOf(context, listen: false).read(closePlaybackProvider);
    await showDefaultAlertDialog(
      context,
      context.localized.exitKinosTitle,
      context.localized.quitMultipleWindowsDesc(windows.length),
      (context) async {
        await closePlayback();
        await SystemNavigator.pop();
      },
      context.localized.exit,
      (context) => Navigator.of(context).pop(),
      context.localized.cancel,
      centered: true,
    );
    return;
  }

  final closed = await closeCurrentWindow();
  if (!closed && context.mounted) {
    KinosSnack.show(context.localized.somethingWentWrong, context: context);
  }
}
