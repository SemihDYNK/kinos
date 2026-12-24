import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'package:kinos/update/kinos_updater.dart';

/// Le journal, vide tant que le script le tient.
String _read(File log) {
  try {
    return log.readAsStringSync();
  } on FileSystemException {
    return '';
  }
}

/// Windows refuse d'effacer un fichier encore tenu par un processus qui se
/// termine : quelques essais.
Future<void> _delete(Directory root) async {
  for (var i = 0; i < 25; i++) {
    try {
      await root.delete(recursive: true);
      return;
    } on FileSystemException {
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
  }
}

void main() {
  test('the macOS script replaces the app, stops a lingering Kinos, relaunches',
      () async {
    final root = await Directory.systemTemp.createTemp('kinos-script-');
    addTearDown(() => root.delete(recursive: true));
    final app = Directory(p.join(root.path, 'Kinos.app'))..createSync();
    File(p.join(app.path, 'version')).writeAsStringSync('old');
    final fresh = Directory(p.join(root.path, 'new', 'Kinos.app'))
      ..createSync(recursive: true);
    File(p.join(fresh.path, 'version')).writeAsStringSync('new');
    // `xattr` et `open` de macOS, remplacés par des témoins.
    final bin = Directory(p.join(root.path, 'bin'))..createSync();
    final opened = p.join(root.path, 'opened');
    for (final (name, body) in [
      ('xattr', 'exit 0'),
      ('open', 'echo "\$1" > "$opened"'),
    ]) {
      final tool = File(p.join(bin.path, name))
        ..writeAsStringSync('#!/bin/sh\n$body\n');
      await Process.run('chmod', ['+x', tool.path]);
    }
    final script = File(p.join(root.path, 'update.sh'))
      ..writeAsStringSync(macUpdateScript);
    final log = File(p.join(root.path, 'update.log'))..writeAsStringSync('');
    // Un Kinos qui ne se termine pas de lui-même.
    final lingering = await Process.start('sleep', ['60']);

    final result = await Process.run('/bin/sh',
        [script.path, '${lingering.pid}', app.path, fresh.path, log.path],
        environment: {'PATH': '${bin.path}:${Platform.environment['PATH']}'});

    expect(result.exitCode, 0);
    expect(File(p.join(app.path, 'version')).readAsStringSync(), 'new');
    expect(Directory('${app.path}.kinos-old').existsSync(), isFalse);
    expect(File(opened).readAsStringSync().trim(), app.path);
    final text = log.readAsStringSync();
    expect(text, contains('Remplacement'));
    expect(text, contains('arrêt forcé'));
    expect(text, contains('Nouvelle version en place'));
  }, skip: Platform.isWindows, timeout: const Timeout(Duration(seconds: 60)));

  // Hors de Windows, aucun lancement n'aboutit : le verrou, posé après leurs
  // attentes, joue le script d'une machine lente.
  test('a script slower than every launch still counts as started', () async {
    final root = await Directory.systemTemp.createTemp('kinos-script-');
    addTearDown(() => root.delete(recursive: true));
    final lock = File(p.join(root.path, 'update.lock'));
    final slowScript = Timer(const Duration(seconds: 8), lock.createSync);
    addTearDown(slowScript.cancel);

    final started = await startWindowsUpdater(
      script: p.join(root.path, 'update.ps1'),
      processId: 0,
      source: root.path,
      target: root.path,
      exe: 'kinos.exe',
      log: File(p.join(root.path, 'update.log')),
      lock: lock.path,
    );
    expect(started, isTrue);
  }, skip: Platform.isWindows, timeout: const Timeout(Duration(seconds: 60)));

  test(
      'the Windows script starts detached like in Kinos, copies the app, '
      'stops a lingering Kinos, relaunches', () async {
    final root = await Directory.systemTemp.createTemp('kinos-script-');
    addTearDown(() => _delete(root));
    final target = Directory(p.join(root.path, 'Kinos'))..createSync();
    Directory(p.join(target.path, 'data')).createSync();
    File(p.join(target.path, 'data', 'app.so')).writeAsStringSync('old');
    final source = Directory(p.join(root.path, 'extracted'))..createSync();
    Directory(p.join(source.path, 'data')).createSync();
    File(p.join(source.path, 'data', 'app.so')).writeAsStringSync('new');
    final marker = p.join(root.path, 'relaunched');
    // Le « kinos.exe » relancé : un témoin qui laisse une trace.
    File(p.join(source.path, 'relaunch.cmd'))
        .writeAsStringSync('@echo off\r\necho ok > "$marker"\r\n');
    final script = File(p.join(root.path, 'update.ps1'))
      ..writeAsStringSync(windowsUpdateScript);
    final log = File(p.join(root.path, 'update.log'))
      ..writeAsStringSync('Kinos extrait\n');
    // Un Kinos qui ne se termine pas de lui-même.
    final lingering = await Process.start('ping', ['-n', '120', '127.0.0.1']);

    final started = await startWindowsUpdater(
      script: script.path,
      processId: lingering.pid,
      source: source.path,
      target: target.path,
      exe: 'relaunch.cmd',
      log: log,
      lock: p.join(root.path, 'update.lock'),
    );
    expect(started, isTrue, reason: 'Journal :\n${_read(log)}');

    // La dernière ligne du script, puis la trace du Kinos relancé.
    var text = '';
    for (var i = 0;
        i < 300 &&
            !(text.contains('Kinos relance') && File(marker).existsSync());
        i++) {
      await Future<void>.delayed(const Duration(milliseconds: 200));
      text = _read(log);
    }
    // ignore: avoid_print
    print('Journal final :\n$text');
    expect(
        File(p.join(target.path, 'data', 'app.so')).readAsStringSync(), 'new');
    expect(File(marker).existsSync(), isTrue);
    expect(text, contains('arret force'));
    expect(text, contains('Nouvelle version en place'));
    expect(RegExp('Remplacement').allMatches(text).length, 1);
  }, skip: !Platform.isWindows, timeout: const Timeout(Duration(seconds: 120)));
}
