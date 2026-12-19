import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

/// Copie une image PNG dans le presse-papiers du système, pour la coller
/// ailleurs (Ctrl V) sans passer par un fichier. Le presse-papiers de
/// Flutter ne porte que du texte : on passe par l'outil du système —
/// `wl-copy` (Wayland) ou `xclip` (X11) sous Linux, `osascript` sous
/// macOS, PowerShell sous Windows.
Future<void> copyPngToClipboard(Uint8List png) async {
  if (Platform.isLinux) {
    final wayland = Platform.environment['WAYLAND_DISPLAY'] != null;
    final process = await Process.start(
        wayland ? 'wl-copy' : 'xclip',
        wayland
            ? const ['--type', 'image/png']
            : const ['-selection', 'clipboard', '-t', 'image/png', '-i']);
    process.stdin.add(png);
    await process.stdin.close();
    // L'outil reste en arrière-plan pour servir le presse-papiers : on
    // n'attend que son premier retour.
    final code = await process.exitCode
        .timeout(const Duration(seconds: 3), onTimeout: () => 0);
    if (code != 0) {
      throw ProcessException(wayland ? 'wl-copy' : 'xclip', const [],
          'le presse-papiers a refusé l\'image', code);
    }
    return;
  }
  final file = File(p.join(Directory.systemTemp.path, 'kinos-seance.png'));
  await file.writeAsBytes(png, flush: true);
  final ProcessResult result;
  if (Platform.isMacOS) {
    result = await Process.run('osascript', [
      '-e',
      'set the clipboard to (read (POSIX file "${file.path}") as «class PNGf»)',
    ]);
  } else if (Platform.isWindows) {
    final path = file.path.replaceAll("'", "''");
    result = await Process.run('powershell', [
      '-NoProfile',
      '-STA',
      '-Command',
      'Add-Type -AssemblyName System.Windows.Forms; '
          'Add-Type -AssemblyName System.Drawing; '
          "\$image = [System.Drawing.Image]::FromFile('$path'); "
          '[System.Windows.Forms.Clipboard]::SetImage(\$image); '
          '\$image.Dispose()',
    ]);
  } else {
    throw UnsupportedError('Copie d\'image non prise en charge ici');
  }
  if (result.exitCode != 0) {
    throw ProcessException(
        'presse-papiers', const [], '${result.stderr}', result.exitCode);
  }
}
