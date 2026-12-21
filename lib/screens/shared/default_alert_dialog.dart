import 'package:kinos/widgets/shared/frosted_surface.dart';
import 'dart:async';

import 'package:flutter/material.dart';

import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/util/localization_helper.dart';

Future<void> showDefaultAlertDialog(
  BuildContext context,
  String title,
  String? content,
  FutureOr Function(BuildContext context)? accept,
  String? acceptTitle,
  FutureOr Function(BuildContext context)? decline,
  String declineTitle,
) {
  return showDialog(
    context: context,
    builder: (context) => GlassAlertDialog(
      title: Text(title),
      content: content != null ? Text(content) : null,
      actions: [
        if (decline != null)
          TextButton(
            autofocus: true,
            onPressed: () => decline.call(context),
            child: Text(declineTitle),
          ),
        if (accept != null)
          // Le bouton plein est blanc quel que soit son style : un libellé
          // clair y disparaissait.
          OutlinedButton(
            style: const ButtonStyle(
              foregroundColor: WidgetStatePropertyAll(AppColors.error),
              iconColor: WidgetStatePropertyAll(AppColors.error),
            ),
            onPressed: () => accept.call(context),
            child: Text(acceptTitle ?? context.localized.accept),
          ),
      ],
    ),
  );
}

Future<void> showDefaultActionDialog(
  BuildContext context,
  String title,
  String? content,
  FutureOr Function(BuildContext context)? accept,
  String? acceptTitle,
  FutureOr Function(BuildContext context)? decline,
  String declineTitle,
) {
  return showDialog(
    context: context,
    builder: (context) => GlassAlertDialog(
      title: Text(title),
      content: content != null ? Text(content) : null,
      actions: [
        if (decline != null)
          TextButton(
            autofocus: true,
            onPressed: () => decline.call(context),
            child: Text(declineTitle),
          ),
        if (accept != null)
          FilledButton(
            onPressed: () => accept.call(context),
            child: Text(acceptTitle ?? context.localized.accept),
          ),
      ],
    ),
  );
}
