import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'package:archive/archive_io.dart';
import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

import 'package:kinos/util/update_checker.dart';

/// Les étapes d'une mise à jour, pour la barre de progression.
enum UpdateStage { downloading, verifying, extracting, installing }

/// Une mise à jour impossible, avec sa raison en clair.
class UpdateFailure implements Exception {
  const UpdateFailure(this.message);
  final String message;

  @override
  String toString() => message;
}

/// L'archive publiée pour ce système, ou null : Windows (portable) et macOS
/// seulement, les seuls publiés.
String? updateAssetKey({TargetPlatform? platform}) =>
    switch (platform ?? defaultTargetPlatform) {
      TargetPlatform.windows => 'windows_portable',
      TargetPlatform.macOS => 'macos',
      _ => null,
    };

/// Kinos peut se mettre à jour seul sur ce système.
bool get kinosCanSelfUpdate => !kIsWeb && updateAssetKey() != null;

/// L'empreinte attendue de [fileName] dans un `SHA256SUMS.txt`.
String? expectedSha256(String sums, String fileName) {
  for (final line in sums.split('\n')) {
    final parts = line.trim().split(RegExp(r'\s+'));
    if (parts.length < 2) continue;
    // `sha256sum` marque les fichiers binaires d'une étoile.
    final name = parts.last.replaceFirst(RegExp(r'^\*'), '');
    if (name == fileName) return parts.first.toLowerCase();
  }
  return null;
}

/// Le dossier d'une app macOS (`…/Kinos.app`) d'après son exécutable
/// (`…/Kinos.app/Contents/MacOS/Kinos`), ou null hors d'un paquet `.app`.
String? macAppBundle(String executable) {
  final bundle = p.dirname(p.dirname(p.dirname(executable)));
  return bundle.endsWith('.app') ? bundle : null;
}

/// Le premier dossier `.app` sous [root] (l'archive macOS contient
/// `Kinos/Kinos.app`).
Directory? findAppBundle(Directory root) {
  final queue = [root];
  for (var depth = 0; depth < 3 && queue.isNotEmpty; depth++) {
    final next = <Directory>[];
    for (final dir in queue) {
      for (final entity in dir.listSync(followLinks: false)) {
        if (entity is! Directory) continue;
        if (entity.path.endsWith('.app')) return entity;
        next.add(entity);
      }
    }
    queue
      ..clear()
      ..addAll(next);
  }
  return null;
}

/// Le dossier sous [root] qui contient [exeName] (l'archive Windows a les
/// fichiers de l'app à sa racine).
Directory? findWindowsBundle(Directory root, String exeName) {
  final queue = [root];
  for (var depth = 0; depth < 3 && queue.isNotEmpty; depth++) {
    final next = <Directory>[];
    for (final dir in queue) {
      if (File(p.join(dir.path, exeName)).existsSync()) return dir;
      next.addAll(dir.listSync(followLinks: false).whereType<Directory>());
    }
    queue
      ..clear()
      ..addAll(next);
  }
  return null;
}

/// Le journal du dernier remplacement : chaque étape des scripts y est
/// notée, pour comprendre une mise à jour qui n'a pas pris.
String get updateLogPath =>
    p.join(Directory.systemTemp.path, 'kinos-update.log');

/// Le script qui, une fois Kinos fermé, remplace l'app macOS et la relance.
/// Arguments : PID, app installée, nouvelle app, journal, verrou. Un Kinos qui
/// ne se termine pas au bout de 20 s est arrêté ; en cas d'échec, l'ancienne
/// app est remise en place. Kinos est relancé dans tous les cas, sauf si le
/// verrou est déjà pris (cf. [abandonScript]).
const macUpdateScript = r'''#!/bin/sh
PID="$1"; APP="$2"; NEW="$3"; LOG="$4"; LOCK="$5"
if ! (set -C; : > "$LOCK") 2>/dev/null; then exit 0; fi
exec >>"$LOG" 2>&1
echo "$(date) Remplacement de $APP par $NEW"
i=0
while kill -0 "$PID" 2>/dev/null; do
  sleep 0.2
  i=$((i+1))
  if [ "$i" -eq 100 ]; then
    echo "Kinos ($PID) ne se termine pas : arrêt forcé"
    kill -9 "$PID"
  fi
done
echo "Kinos fermé"
OLD="$APP.kinos-old"
rm -rf "$OLD"
if mv "$APP" "$OLD"; then
  if mv "$NEW" "$APP"; then
    rm -rf "$OLD"
    echo "Nouvelle version en place"
  else
    echo "Échec : la nouvelle app n'a pas pu être déplacée, ancienne remise"
    # Un déplacement interrompu, d'un disque à l'autre, laisse une app
    # incomplète : l'ancienne se rangerait dedans.
    rm -rf "$APP"
    mv "$OLD" "$APP"
  fi
else
  echo "Échec : l'app installée n'a pas pu être déplacée"
fi
xattr -dr com.apple.quarantine "$APP"
open "$APP" && echo "Kinos relancé"
''';

/// Le script qui, une fois Kinos fermé, copie la nouvelle version par-dessus
/// l'ancienne et la relance. Un Kinos qui ne se termine pas au bout de
/// 20 s est arrêté ; robocopy réessaie les fichiers encore verrouillés.
/// Les fichiers remplacés sont d'abord mis de côté, à côté du verrou : si la
/// copie échoue, ils reviennent, plutôt qu'un Kinos à moitié mis à jour. Seuls
/// ceux de l'app sont touchés, le dossier peut en contenir d'autres. Kinos est
/// relancé dans tous les cas.
const windowsUpdateScript = r'''param(
  [int]$ProcessId,
  [string]$Source,
  [string]$Target,
  [string]$Exe,
  [string]$Log,
  [string]$Lock,
  [string]$Via
)
function Note([string]$Message) {
  $line = "{0} {1}" -f (Get-Date -Format o), $Message
  # Kinos peut tenir le journal un instant : quelques essais, sans jamais
  # arreter le remplacement.
  for ($i = 0; $i -lt 10; $i++) {
    try { Add-Content -LiteralPath $Log -Value $line -ErrorAction Stop; return } catch { Start-Sleep -Milliseconds 100 }
  }
}
# Un seul remplacement, meme si deux lancements ont fini par demarrer, et
# aucun si Kinos y a renonce.
try { New-Item -ItemType File -Path $Lock -ErrorAction Stop | Out-Null } catch { exit }
Note "Remplacement de $Target par $Source (via $Via)"
try { Wait-Process -Id $ProcessId -Timeout 20 -ErrorAction Stop } catch {}
if (Get-Process -Id $ProcessId -ErrorAction SilentlyContinue) {
  Note "Kinos ($ProcessId) ne se termine pas : arret force"
  Stop-Process -Id $ProcessId -Force -ErrorAction SilentlyContinue
  Start-Sleep -Seconds 1
}
Note "Kinos ferme"
function Get-Print([string]$Path) {
  try {
    $stream = [IO.File]::Open($Path, 'Open', 'Read', 'ReadWrite')
    try { return [BitConverter]::ToString([Security.Cryptography.SHA256]::Create().ComputeHash($stream)) }
    finally { $stream.Dispose() }
  } catch { return $null }
}
# Un antivirus peut tenir un fichier un instant : comme robocopy, on insiste.
function Copy-File([string]$From, [string]$To) {
  for ($try = 1; $true; $try++) {
    try { Copy-Item -LiteralPath $From -Destination $To -Force -ErrorAction Stop; return }
    catch { if ($try -ge 20) { throw }; Start-Sleep -Seconds 1 }
  }
}
# robocopy saute un fichier de meme taille et de meme heure, meme si son
# contenu a change. /IS et /IT n'y font rien, et un Windows sans /IM refuserait
# toute la copie :
# le contenu est donc compare ensuite. 8 et plus : echec, comme robocopy.
function Copy-App([string]$From, [string]$To) {
  & robocopy.exe $From $To /E /R:20 /W:1 /NP /NFL /NDL /NJH /NJS | Out-Null
  $result = $LASTEXITCODE
  if ($result -ge 8) { return $result }
  try {
    foreach ($name in @(Get-ChildItem -LiteralPath $From -Recurse -Force -Name -ErrorAction Stop)) {
      $file = Join-Path $From $name
      if (Test-Path -LiteralPath $file -PathType Container) { continue }
      $print = Get-Print $file
      if ($print -and $print -eq (Get-Print (Join-Path $To $name))) { continue }
      Copy-File $file (Join-Path $To $name)
    }
  } catch { return 8 }
  return $result
}
$Previous = Join-Path ([IO.Path]::GetDirectoryName($Lock)) 'previous'
$added = @()
$saved = @()
$kept = $true
try {
  [IO.Directory]::CreateDirectory($Previous) | Out-Null
  foreach ($name in @(Get-ChildItem -LiteralPath $Source -Recurse -Force -Name -ErrorAction Stop)) {
    if (Test-Path -LiteralPath (Join-Path $Source $name) -PathType Container) { continue }
    $old = Join-Path $Target $name
    if (-not (Test-Path -LiteralPath $old)) { $added += $name; continue }
    $copy = Join-Path $Previous $name
    [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($copy)) | Out-Null
    Copy-File $old $copy
    $saved += $name
  }
} catch {
  $kept = $false
  Note "Echec : ancienne version impossible a mettre de cote, rien n'est remplace ($_)"
}
if ($kept) {
  $code = Copy-App $Source $Target
  if ($code -lt 8) {
    Note "Nouvelle version en place (robocopy $code)"
    Remove-Item -LiteralPath $Previous -Recurse -Force -ErrorAction SilentlyContinue
  } else {
    foreach ($name in $added) {
      Remove-Item -LiteralPath (Join-Path $Target $name) -Force -ErrorAction SilentlyContinue
    }
    # Un fichier reste verrouille n'a pas change : il n'est pas a remettre.
    foreach ($name in $saved) {
      $copy = Join-Path $Previous $name
      $now = Get-Print (Join-Path $Target $name)
      if ($now -and $now -eq (Get-Print $copy)) { Remove-Item -LiteralPath $copy -Force }
    }
    $back = Copy-App $Previous $Target
    if ($back -lt 8) {
      Note "Echec de la copie (robocopy $code) : ancienne version remise"
    } else {
      Note "Echec de la copie (robocopy $code), et l'ancienne version n'a pas pu etre remise (robocopy $back) : elle est dans $Previous"
    }
  }
}
Start-Process -FilePath (Join-Path $Target $Exe) -WorkingDirectory $Target
Note "Kinos relance"
''';

/// Le script a écrit sa première ligne dans [log] (au plus [timeout]).
Future<bool> scriptStarted(File log,
    {Duration timeout = const Duration(seconds: 10)}) async {
  final until = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(until)) {
    final text = await log.readAsString().catchError((_) => '');
    if (text.contains('Remplacement')) return true;
    await Future<void>.delayed(const Duration(milliseconds: 200));
  }
  return false;
}

/// Le script Windows a posé son verrou [lock] (au plus [timeout]). Le
/// journal, qu'il tient pendant qu'il écrit, n'est pas toujours lisible.
Future<bool> scriptLocked(File lock,
    {Duration timeout = const Duration(seconds: 6)}) async {
  final until = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(until)) {
    if (await lock.exists()) return true;
    await Future<void>.delayed(const Duration(milliseconds: 200));
  }
  return lock.exists();
}

/// Renonce au script, qui n'a pas démarré : Kinos prend son verrou, et un
/// script en retard s'arrête là au lieu de fermer Kinos en pleine lecture. Faux
/// si le script vient de le prendre : il a démarré.
Future<bool> abandonScript(File lock) async {
  try {
    await lock.create(exclusive: true);
    return true;
  } on FileSystemException {
    return !await lock.exists();
  }
}

/// Ajoute [line] au journal [log]. Un journal verrouillé par le script ou
/// illisible ne doit jamais interrompre la mise à jour.
Future<void> noteUpdate(File log, String line) async {
  try {
    await log.writeAsString('$line\n', mode: FileMode.append);
  } on FileSystemException {
    // Le journal n'est qu'une aide au diagnostic.
  }
}

/// Lance le script Windows détaché de Kinos, qui doit lui survivre, et
/// attend qu'il ait démarré. PowerShell lancé sans console (le mode détaché
/// de Dart) peut mourir aussitôt : plusieurs façons sont essayées, de celle
/// qui lui donne sa propre console à la plus directe. Le verrou du script
/// garantit un seul remplacement.
Future<bool> startWindowsUpdater({
  required String script,
  required int processId,
  required String source,
  required String target,
  required String exe,
  required File log,
  required String lock,
}) async {
  List<String> args(String via) => [
        '-NoProfile',
        '-ExecutionPolicy',
        'Bypass',
        '-WindowStyle',
        'Hidden',
        '-File',
        script,
        '-ProcessId',
        '$processId',
        '-Source',
        source,
        '-Target',
        target,
        '-Exe',
        exe,
        '-Log',
        log.path,
        '-Lock',
        lock,
        '-Via',
        via,
      ];
  final launchers = <(String, Future<Process> Function())>[
    (
      'start',
      () => Process.start(
          'cmd.exe',
          [
            '/c',
            'start',
            'Kinos update',
            '/min',
            'powershell.exe',
            ...args('start')
          ],
          mode: ProcessStartMode.detached)
    ),
    (
      'shell',
      () => Process.start('powershell.exe', args('shell'),
          mode: ProcessStartMode.detached, runInShell: true)
    ),
    (
      'direct',
      () => Process.start('powershell.exe', args('direct'),
          mode: ProcessStartMode.detached)
    ),
  ];
  for (final (via, launch) in launchers) {
    try {
      await launch();
    } catch (error) {
      await noteUpdate(log, 'Lancement $via impossible : $error');
      continue;
    }
    if (await scriptLocked(File(lock))) return true;
    await noteUpdate(log, 'Lancement $via : le script n\'a pas demarre');
  }
  // Sur une machine lente, PowerShell met plus que ces quelques secondes à
  // démarrer : l'un des lancements peut encore aboutir.
  if (await scriptLocked(File(lock), timeout: const Duration(seconds: 30))) return true;
  return !await abandonScript(File(lock));
}

/// Télécharge la version [release] pour ce système, vérifie son empreinte,
/// la prépare, puis ferme Kinos : un petit script remplace l'app et la
/// relance. Réglages, identifiants et cache, rangés hors du dossier de
/// l'app, sont conservés.
class KinosUpdater {
  KinosUpdater({http.Client? client}) : _client = client ?? http.Client();
  final http.Client _client;

  /// [beforeExit] : ce que Kinos doit finir avant de se fermer.
  Future<Never> install(
    ReleaseInfo release, {
    void Function(UpdateStage stage, double? progress)? onProgress,
    Future<void> Function()? beforeExit,
  }) async {
    final key = updateAssetKey();
    final url = key == null ? null : release.downloads[key];
    if (url == null) {
      throw const UpdateFailure(
          'Cette version n\'a pas d\'archive pour ce système.');
    }
    final checksums = release.checksumsUrl;
    if (checksums == null) {
      throw const UpdateFailure(
          'Cette version ne publie pas d\'empreintes : mise à jour refusée.');
    }

    final executable = Platform.resolvedExecutable;
    final installed =
        Platform.isMacOS ? macAppBundle(executable) : p.dirname(executable);
    if (installed == null) {
      throw const UpdateFailure(
          'Kinos ne tourne pas depuis une app installée.');
    }
    await _checkWritable(p.dirname(installed));

    final work = await Directory.systemTemp.createTemp('kinos-update-');
    final fileName = Uri.parse(url).pathSegments.last;
    final archive = File(p.join(work.path, fileName));

    // 1. Téléchargement.
    onProgress?.call(UpdateStage.downloading, 0);
    final response = await _client.send(http.Request('GET', Uri.parse(url)));
    if (response.statusCode != 200) {
      throw UpdateFailure(
          'Téléchargement refusé par GitHub (${response.statusCode}).');
    }
    final total = response.contentLength;
    var received = 0;
    final sink = archive.openWrite();
    await for (final chunk in response.stream) {
      sink.add(chunk);
      received += chunk.length;
      if (total != null && total > 0) {
        onProgress?.call(UpdateStage.downloading, received / total);
      }
    }
    await sink.close();

    // 2. Empreinte : l'archive doit être celle de la release, octet pour
    // octet.
    onProgress?.call(UpdateStage.verifying, null);
    final sums = await _client.get(Uri.parse(checksums));
    final expected =
        sums.statusCode == 200 ? expectedSha256(sums.body, fileName) : null;
    if (expected == null) {
      throw const UpdateFailure('Empreinte de l\'archive introuvable.');
    }
    final actual = (await sha256.bind(archive.openRead()).first).toString();
    if (actual != expected) {
      throw const UpdateFailure(
          'L\'archive téléchargée ne correspond pas à son empreinte.');
    }

    // 3. Extraction. Sur macOS, `ditto` garde les liens symboliques et les
    // droits des frameworks, sans lesquels la signature ne tient plus.
    onProgress?.call(UpdateStage.extracting, null);
    final extracted = Directory(p.join(work.path, 'extracted'));
    await extracted.create();
    if (Platform.isMacOS) {
      final result = await Process.run(
          'ditto', ['-x', '-k', archive.path, extracted.path]);
      if (result.exitCode != 0) {
        throw const UpdateFailure('Impossible d\'extraire l\'archive.');
      }
    } else {
      await extractFileToDisk(archive.path, extracted.path);
    }

    // 4. Le script de remplacement, puis la fermeture de Kinos.
    onProgress?.call(UpdateStage.installing, null);
    final log = File(updateLogPath);
    final lock = File(p.join(work.path, 'update.lock'));
    await log.writeAsString(
        '${DateTime.now().toIso8601String()} Kinos ${release.version} '
        'extrait dans ${extracted.path}\n');
    if (Platform.isMacOS) {
      final app = findAppBundle(extracted);
      if (app == null) {
        throw const UpdateFailure('L\'archive ne contient pas Kinos.app.');
      }
      final script = File(p.join(work.path, 'update.sh'));
      await script.writeAsString(macUpdateScript);
      await Process.start(
          '/bin/sh',
          [script.path, '$pid', installed, app.path, log.path, lock.path],
          mode: ProcessStartMode.detached);
    } else {
      final exeName = p.basename(executable);
      final bundle = findWindowsBundle(extracted, exeName);
      if (bundle == null) {
        throw UpdateFailure('L\'archive ne contient pas $exeName.');
      }
      final script = File(p.join(work.path, 'update.ps1'));
      await script.writeAsString(windowsUpdateScript);
      if (!await startWindowsUpdater(
          script: script.path,
          processId: pid,
          source: bundle.path,
          target: installed,
          exe: exeName,
          log: log,
          lock: lock.path)) {
        throw UpdateFailure('Le script de mise à jour n\'a pas démarré '
            '(journal : ${log.path}).');
      }
      await beforeExit?.call();
      exit(0);
    }
    // Le script note son départ : sans lui, Kinos se fermait pour rien.
    if (!await _started(log) && await abandonScript(lock)) {
      throw UpdateFailure('Le script de mise à jour n\'a pas démarré '
          '(journal : ${log.path}).');
    }
    await beforeExit?.call();
    exit(0);
  }

  /// Le script a écrit sa première ligne dans [log] (au plus 10 s).
  static Future<bool> _started(File log) => scriptStarted(log);

  /// Kinos doit pouvoir écrire là où il est installé ; sinon, la mise à
  /// jour reste manuelle.
  static Future<void> _checkWritable(String dir) async {
    try {
      final probe = File(p.join(dir, '.kinos-update-check'));
      await probe.writeAsString('');
      await probe.delete();
    } catch (_) {
      throw UpdateFailure('Kinos ne peut pas écrire dans $dir : '
          'téléchargez la nouvelle version depuis GitHub.');
    }
  }
}
