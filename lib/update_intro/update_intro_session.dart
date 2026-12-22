import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:kinos/services/startup_session.dart';

/// Où en est l'intro de la 1.0 pour cette installation : `due` (à jouer) ou
/// `done` (jouée, ou installation neuve). Absent avant le premier lancement
/// de la 1.0.
const updateIntroKey = 'updateIntro:1.0';
const _due = 'due';
const _done = 'done';

/// Ce lancement doit-il jouer l'intro de la 1.0 ?
///
/// Une seule fois, pour qui utilisait déjà Kinos : un lancement noté par une
/// version d'avant ([startupLastLaunchKey]) ou un compte enregistré
/// ([hasAccount]). La réponse est gardée dès le premier lancement. À appeler
/// avant [resolveStartupIntro], qui note le lancement en cours.
///
/// `KINOS_UPDATE_INTRO=1` la joue à chaque lancement sans rien noter (mise au
/// point).
bool updateIntroDue(SharedPreferences preferences,
    {required String version,
    required bool hasAccount,
    Map<String, String>? environment}) {
  if (updateIntroForced(environment)) return true;
  if ((int.tryParse(version.split('.').first) ?? 0) < 1) return false;
  final known = preferences.getString(updateIntroKey);
  if (known != null) return known == _due;
  final updated =
      hasAccount || preferences.getInt(startupLastLaunchKey) != null;
  preferences.setString(updateIntroKey, updated ? _due : _done);
  return updated;
}

bool updateIntroForced([Map<String, String>? environment]) =>
    (environment ??
        (kIsWeb
            ? const <String, String>{}
            : Platform.environment))['KINOS_UPDATE_INTRO'] ==
    '1';

/// L'intro part : elle ne se jouera plus, même si la suite échoue.
Future<void> markUpdateIntroPlayed(SharedPreferences preferences,
        {Map<String, String>? environment}) async =>
    updateIntroForced(environment)
        ? null
        : await preferences.setString(updateIntroKey, _done);
