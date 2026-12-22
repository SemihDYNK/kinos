import 'dart:async';

import 'package:flutter/material.dart';

import 'package:kinos/util/localization_helper.dart';
import 'package:kinos/widgets/shared/glass_panel.dart';

/// Une confirmation qui supprime ou arrête quelque chose : une page du panneau
/// de verre, bouton rouge, focus sur le refus.
Future<void> showDefaultAlertDialog(
  BuildContext context,
  String title,
  String? content,
  FutureOr Function(BuildContext context)? accept,
  String? acceptTitle,
  FutureOr Function(BuildContext context)? decline,
  String declineTitle, {
  bool centered = false,
}) =>
    _show(context, title, content, accept, acceptTitle, decline, declineTitle,
        danger: true, centered: centered);

/// La même, pour une action sans danger.
Future<void> showDefaultActionDialog(
  BuildContext context,
  String title,
  String? content,
  FutureOr Function(BuildContext context)? accept,
  String? acceptTitle,
  FutureOr Function(BuildContext context)? decline,
  String declineTitle,
) =>
    _show(context, title, content, accept, acceptTitle, decline, declineTitle,
        danger: false);

Future<void> _show(
  BuildContext context,
  String title,
  String? content,
  FutureOr Function(BuildContext context)? accept,
  String? acceptTitle,
  FutureOr Function(BuildContext context)? decline,
  String declineTitle, {
  required bool danger,
  bool centered = false,
}) =>
    showGlassPanel<void>(
      context,
      centered: centered,
      builder: (context) {
        // Accepter ferme tout le panneau, menu compris.
        void onAccept() {
          GlassPanel.finish(context);
          accept!(context);
        }

        final label = Text(acceptTitle ?? context.localized.accept);
        return PanelPage(
          title: title,
          body: content,
          actions: [
            if (decline != null)
              OutlinedButton(
                autofocus: true,
                onPressed: () => decline(context),
                child: Text(declineTitle),
              ),
            if (accept != null)
              danger
                  ? OutlinedButton(
                      style: PanelPage.dangerStyle,
                      onPressed: onAccept,
                      child: label)
                  : FilledButton(onPressed: onAccept, child: label),
          ],
        );
      },
    );
