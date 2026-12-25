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
    final lock = File(p.join(root.path, 'update.lock'));
    // Un Kinos qui ne se termine pas de lui-même.
    final lingering = await Process.start('sleep', ['60']);

    final result = await Process.run('/bin/sh',
        [
          script.path,
          '${lingering.pid}',
          app.path,
          fresh.path,
          log.path,
          lock.path
        ],
        environment: {'PATH': '${bin.path}:${Platform.environment['PATH']}'});

    expect(result.exitCode, 0);
    expect(File(p.join(app.path, 'version')).readAsStringSync(), 'new');
    expect(Directory('${app.path}.kinos-old').existsSync(), isFalse);
    expect(File(opened).readAsStringSync().trim(), app.path);
    final text = log.readAsStringSync();
    expect(text, contains('Remplacement'));
    expect(text, contains('arrêt forcé'));
    expect(text, contains('Nouvelle version en place'));
    // Le script tient le verrou : trop tard pour y renoncer.
    expect(await abandonScript(lock), isFalse);
  }, skip: Platform.isWindows, timeout: const Timeout(Duration(seconds: 60)));

  test('the macOS script puts the old app back when the new one cannot move',
      () async {
    final root = await Directory.systemTemp.createTemp('kinos-script-');
    addTearDown(() => root.delete(recursive: true));
    final app = Directory(p.join(root.path, 'Kinos.app'))..createSync();
    File(p.join(app.path, 'version')).writeAsStringSync('old');
    final fresh = Directory(p.join(root.path, 'new', 'Kinos.app'))
      ..createSync(recursive: true);
    File(p.join(fresh.path, 'version')).writeAsStringSync('new');
    final bin = Directory(p.join(root.path, 'bin'))..createSync();
    final opened = p.join(root.path, 'opened');
    for (final (name, body) in [
      ('xattr', 'exit 0'),
      ('open', 'cat "\$1/version" > "$opened"'),
      // Un déplacement vers un autre disque, interrompu en chemin.
      (
        'mv',
        'if [ "\$1" = "${fresh.path}" ]; then\n'
            '  mkdir "\$2"; echo partial > "\$2/version"; exit 1\n'
            'fi\n'
            'exec /bin/mv "\$@"'
      ),
    ]) {
      final tool = File(p.join(bin.path, name))
        ..writeAsStringSync('#!/bin/sh\n$body\n');
      await Process.run('chmod', ['+x', tool.path]);
    }
    final script = File(p.join(root.path, 'update.sh'))
      ..writeAsStringSync(macUpdateScript);
    final log = File(p.join(root.path, 'update.log'))..writeAsStringSync('');
    // Un Kinos déjà fermé.
    final closed = await Process.start('true', []);
    await closed.exitCode;

    await Process.run('/bin/sh', [
      script.path,
      '${closed.pid}',
      app.path,
      fresh.path,
      log.path,
      p.join(root.path, 'update.lock')
    ], environment: {
      'PATH': '${bin.path}:${Platform.environment['PATH']}'
    });

    expect(File(p.join(app.path, 'version')).readAsStringSync(), 'old');
    expect(app.listSync(), hasLength(1));
    expect(Directory('${app.path}.kinos-old').existsSync(), isFalse);
    expect(File(opened).readAsStringSync(), 'old');
    expect(log.readAsStringSync(), contains('ancienne remise'));
  }, skip: Platform.isWindows, timeout: const Timeout(Duration(seconds: 60)));

  // Le fichier tenu a la même taille que l'ancien, ou une autre : robocopy
  // saute le premier, que le script compare ensuite, et échoue sur le second.
  for (final heldText in ['new', 'newer']) {
    test(
        'the Windows script puts every old file back when one cannot be copied '
        '($heldText)',
        () async {
      final root = await Directory.systemTemp.createTemp('kinos-script-');
      addTearDown(() => _delete(root));
      final target = Directory(p.join(root.path, 'Kinos'))..createSync();
      final source = Directory(p.join(root.path, 'extracted'))..createSync();
      final marker = File(p.join(root.path, 'relaunched'));
      void write(Directory app, String name, String text) =>
          File(p.join(app.path, name))
            ..createSync(recursive: true)
            ..writeAsStringSync(text)
            // Même taille, même heure : seul le contenu dit qu'il a changé.
            ..setLastModifiedSync(DateTime(2026, 12, 1));
      for (final (app, version) in [(target, 'old'), (source, 'new')]) {
        write(app, 'a.dll', version);
        write(app, p.join('data', 'app.so'), version);
        write(app, 'z.dll', version);
        write(app, 'relaunch.cmd',
            '@echo off\r\necho $version> "${marker.path}"\r\n');
      }
      write(source, p.join('data', 'app.so'), heldText);
      write(source, p.join('data', 'added.dll'), 'new');
      // Un fichier de l'utilisateur, rangé à côté de l'app.
      write(target, 'mine.txt', 'mine');
      final script = File(p.join(root.path, 'update.ps1'))
        ..writeAsStringSync(windowsUpdateScript);
      final log = File(p.join(root.path, 'update.log'))..writeAsStringSync('');

      // Un antivirus tient un fichier de l'app : il se lit, sans s'écrire.
      final held = p.join(target.path, 'data', 'app.so');
      final holder = await Process.start('powershell.exe', [
        '-NoProfile',
        '-Command',
        "\$f = [IO.File]::Open('$held', 'Open', 'Read', 'Read'); "
            "'held'; Start-Sleep -Seconds 150; \$f.Close()"
      ]);
      addTearDown(() async {
        holder.kill();
        await holder.exitCode;
      });
      await holder.stdout.first.timeout(const Duration(seconds: 40));
      // Un Kinos déjà fermé.
      final closed = await Process.start('cmd.exe', ['/c', 'exit']);
      await closed.exitCode;

      await Process.run('powershell.exe', [
        '-NoProfile',
        '-ExecutionPolicy',
        'Bypass',
        '-File',
        script.path,
        '-ProcessId',
        '${closed.pid}',
        '-Source',
        source.path,
        '-Target',
        target.path,
        '-Exe',
        'relaunch.cmd',
        '-Log',
        log.path,
        '-Lock',
        p.join(root.path, 'update.lock'),
        '-Via',
        'test',
      ]);
      for (var i = 0; i < 50 && !marker.existsSync(); i++) {
        await Future<void>.delayed(const Duration(milliseconds: 200));
      }

      final text = _read(log);
      // ignore: avoid_print
      print('Journal final :\n$text');
      String read(String name) =>
          File(p.join(target.path, name)).readAsStringSync();
      expect(read('a.dll'), 'old');
      expect(read(p.join('data', 'app.so')), 'old');
      expect(read('z.dll'), 'old');
      expect(read('mine.txt'), 'mine');
      expect(File(p.join(target.path, 'data', 'added.dll')).existsSync(), isFalse);
      expect(text, contains('ancienne version remise'));
      expect(text, contains('Kinos relance'));
      expect(marker.existsSync(), isTrue);
      expect(marker.readAsStringSync().trim(), 'old');
    }, skip: !Platform.isWindows, timeout: const Timeout(Duration(seconds: 150)));
  }

  test('a script given up on never touches Kinos, however late it starts',
      () async {
    final root = await Directory.systemTemp.createTemp('kinos-script-');
    addTearDown(() => _delete(root));
    final target = Directory(p.join(root.path, 'Kinos.app'))..createSync();
    File(p.join(target.path, 'version')).writeAsStringSync('old');
    final source = Directory(p.join(root.path, 'new', 'Kinos.app'))
      ..createSync(recursive: true);
    File(p.join(source.path, 'version')).writeAsStringSync('new');
    final log = File(p.join(root.path, 'update.log'))..writeAsStringSync('');
    final lock = File(p.join(root.path, 'update.lock'));
    final windows = Platform.isWindows;
    final script = File(p.join(root.path, windows ? 'update.ps1' : 'update.sh'))
      ..writeAsStringSync(windows ? windowsUpdateScript : macUpdateScript);
    // Le Kinos en cours, qu'un script en retard fermerait.
    final kinos = windows
        ? await Process.start('ping', ['-n', '120', '127.0.0.1'])
        : await Process.start('sleep', ['120']);
    addTearDown(kinos.kill);
    var closed = false;
    unawaited(kinos.exitCode.then((_) => closed = true));

    expect(await abandonScript(lock), isTrue);
    final watch = Stopwatch()..start();
    if (windows) {
      await Process.run('powershell.exe', [
        '-NoProfile',
        '-ExecutionPolicy',
        'Bypass',
        '-File',
        script.path,
        '-ProcessId',
        '${kinos.pid}',
        '-Source',
        source.path,
        '-Target',
        target.path,
        '-Exe',
        'none.cmd',
        '-Log',
        log.path,
        '-Lock',
        lock.path,
        '-Via',
        'test',
      ]);
    } else {
      await Process.run('/bin/sh', [
        script.path,
        '${kinos.pid}',
        target.path,
        source.path,
        log.path,
        lock.path
      ]);
    }

    // Les scripts laissent 20 s à Kinos avant de le fermer.
    expect(watch.elapsed, lessThan(const Duration(seconds: 19)));
    expect(closed, isFalse);
    expect(File(p.join(target.path, 'version')).readAsStringSync(), 'old');
    expect(_read(log), isEmpty);
  }, timeout: const Timeout(Duration(seconds: 90)));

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
    final source = Directory(p.join(root.path, 'extracted'))..createSync();
    Directory(p.join(source.path, 'data')).createSync();
    // Même taille, même heure : robocopy les croit identiques.
    for (final (app, version) in [(target, 'old'), (source, 'new')]) {
      File(p.join(app.path, 'data', 'app.so'))
        ..writeAsStringSync(version)
        ..setLastModifiedSync(DateTime(2026, 12, 1));
    }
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
