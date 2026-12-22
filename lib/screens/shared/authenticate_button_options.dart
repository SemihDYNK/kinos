import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/material.dart';


import 'package:kinos/models/account_model.dart';
import 'package:kinos/screens/shared/kinos_notification_overlay.dart';
import 'package:kinos/screens/shared/passcode_input.dart';
import 'package:kinos/util/auth_service.dart';
import 'package:kinos/util/localization_helper.dart';

/// Les verrous possibles sur cet appareil.
final availableLocksProvider = FutureProvider.autoDispose<Set<Authentication>>(
    (ref) => Authentication.available());

/// Passe [user] au verrou [method], après la vérification qu'il demande.
Future<void> applyLock(BuildContext context, AccountModel user,
    Authentication method, ValueChanged<AccountModel> onChanged) async {
  switch (method) {
    case Authentication.autoLogin || Authentication.none:
      onChanged(user.copyWith(authMethod: method));
    case Authentication.biometrics:
      final ok = await AuthService.authenticateUser(context, user,
          sensitiveTransaction: true);
      if (ok) {
        onChanged(user.copyWith(authMethod: method));
      } else if (context.mounted) {
        KinosSnack.show(context.localized.biometricsFailedCheckAgain,
            context: context);
      }
    case Authentication.passcode:
      showPassCodeDialog(context,
          (pin) => onChanged(user.copyWith(authMethod: method, localPin: pin)));
  }
}
