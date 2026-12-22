import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:kinos/services/startup_session.dart';

/// Où en est l'intro de la 1.0 pour cette installation : `due` (à jouer) ou
/// `done` (jouée, ou installation neuve d'une version plus récente). La
/// v1.0.0 notait `updateIntro:1.0` : la 1.0.1 repart de zéro, l'intro se
/// rejoue une fois pour tous.
const updateIntroKey = 'updateIntro:1.0.1';
const _due = 'due';
const _done = 'done';

/// Ce lancement doit-il jouer l'intro de la 1.0 ?
///
/// Une seule fois, au premier lancement avec un compte enregistré
/// ([hasAccount]) : sans compte, il n'y a aucun film à montrer, elle attend.
/// Une installation neuve n'y a droit que sous une version 1.0.x. À appeler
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
  if (hasAccount) {
    preferences.setString(updateIntroKey, _due);
    return true;
  }
  final fresh = preferences.getInt(startupLastLaunchKey) == null;
  if (fresh && !version.startsWith('1.0.')) {
    preferences.setString(updateIntroKey, _done);
  }
  return false;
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
