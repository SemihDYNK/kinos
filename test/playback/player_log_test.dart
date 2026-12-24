import 'package:flutter_test/flutter_test.dart';
import 'package:logging/logging.dart';

import 'package:kinos/models/error_log_model.dart';
import 'package:kinos/wrappers/players/player_log.dart';

void main() {
  test('les jetons d\'accès des URL de flux sont masqués', () {
    const url = 'https://srv.example/jellyfin/Videos/abc/stream?static=true'
        '&api_key=SECRET123&PlaySessionId=XYZ&MediaSourceId=abc';
    final redacted = redactPlayerLog('Failed to open $url.');
    expect(redacted, isNot(contains('SECRET123')));
    expect(redacted, isNot(contains('XYZ')));
    expect(redacted, contains('api_key=***'));
    expect(redacted, contains('MediaSourceId=abc'));
  });

  test('le jeton d\'une adresse Plex est masqué, seul ou parmi d\'autres', () {
    for (final url in const [
      'http://srv.example:32400/library/parts/1/film.mkv?X-Plex-Token=SECRET123',
      'http://srv.example:32400/video/start.m3u8?path=1&X-Plex-Token=SECRET123&fast=1',
    ]) {
      final redacted = redactPlayerLog('Failed to open $url.');
      expect(redacted, isNot(contains('SECRET123')));
      expect(redacted, contains('X-Plex-Token=***'));
    }
  });

  group('le journal de l\'app', () {
    const message = 'Échec : http://srv.example/f.mkv?X-Plex-Token=SECRET123';

    test('ne garde aucun jeton, d\'où que vienne l\'erreur', () {
      final entry = ErrorLogModel.fromLogRecord(
          LogRecord(Level.SEVERE, message, 'Autre'));
      expect(entry.clipBoard, isNot(contains('SECRET123')));
      expect('${entry.toJson()}', isNot(contains('SECRET123')));
    });

    test('nettoie les entrées d\'une version précédente', () {
      final entry = ErrorLogModel.fromJson({
        'time': '2026-12-24T10:00:00.000',
        'level': 'severe',
        'message': message,
        'stackTrace': null,
      });
      expect('${entry.toJson()}', isNot(contains('SECRET123')));
    });
  });
}
