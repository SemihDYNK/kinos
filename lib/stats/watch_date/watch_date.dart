import 'dart:convert';

import 'package:intl/intl.dart';

import 'package:kinos/models/syncing/database_item.dart';

import '../viewing_log.dart';

/// Quand on a vu un titre qu'on marque comme vu, à la main.
sealed class WatchDate {
  const WatchDate();

  /// Ce qui s'affiche dans « Comme le précédent : … ».
  String get label;
}

/// Maintenant : le comportement d'avant, l'heure comprise.
class WatchNow extends WatchDate {
  const WatchNow();
  @override
  String get label => "Aujourd'hui";
}

/// Un jour précis.
class WatchOn extends WatchDate {
  const WatchOn(this.day);
  final DateTime day;
  @override
  String get label => 'Le ${DateFormat('d MMMM y', 'fr').format(day)}';
}

/// Un mois, sans le jour (« vu en décembre »).
class WatchInMonth extends WatchDate {
  const WatchInMonth(this.year, this.month);
  final int year;
  final int month;
  @override
  String get label =>
      'En ${DateFormat('MMMM y', 'fr').format(DateTime(year, month))}';
}

/// Une année, sans le mois.
class WatchInYear extends WatchDate {
  const WatchInYear(this.year);
  final int year;
  @override
  String get label => 'En $year';
}

/// À sa sortie : la date de sortie d'un film, la date de diffusion de
/// chaque épisode d'une série ou d'une saison.
class WatchAtRelease extends WatchDate {
  const WatchAtRelease();
  @override
  String get label => 'À la sortie';
}

/// Une série ou une saison vue entre deux dates : les épisodes sont
/// répartis dans l'ordre sur la période.
class WatchDuring extends WatchDate {
  const WatchDuring(this.start, this.end);
  final DateTime start;
  final DateTime end;
  @override
  String get label {
    final f = DateFormat('d MMM y', 'fr');
    return 'Du ${f.format(start)} au ${f.format(end)}';
  }
}

/// Vu, mais on ne sait plus quand : hors journal et hors Wrapped.
class WatchUnknown extends WatchDate {
  const WatchUnknown();
  @override
  String get label => 'Date inconnue';
}

/// La précision d'un marquage ; null : date inconnue.
DatePrecision? precisionOf(WatchDate date) => switch (date) {
      WatchNow() ||
      WatchOn() ||
      WatchAtRelease() ||
      WatchDuring() =>
        DatePrecision.day,
      WatchInMonth() => DatePrecision.month,
      WatchInYear() => DatePrecision.year,
      WatchUnknown() => null,
    };

/// Midi, heure locale : un jour envoyé à Jellyfin (en UTC) revient le même
/// jour, quel que soit le fuseau.
DateTime noon(DateTime day) => DateTime(day.year, day.month, day.day, 12);

/// La date envoyée à Jellyfin pour un choix qui vaut pour tout le titre.
/// [release] sert à « date inconnue » : Jellyfin exige une date, la sortie
/// est la plus vraisemblable (sinon une date neutre, jamais maintenant).
DateTime? uniformDate(WatchDate date, {DateTime? release}) => switch (date) {
      WatchNow() => null,
      WatchOn(:final day) => noon(day),
      WatchInMonth(:final year, :final month) => DateTime(year, month, 1, 12),
      WatchInYear(:final year) => DateTime(year, 1, 1, 12),
      WatchUnknown() => noon(release ?? DateTime(2000)),
      WatchAtRelease() || WatchDuring() => null,
    };

/// Les jours de [count] épisodes vus entre [start] et [end], dans l'ordre,
/// répartis régulièrement (le premier au début, le dernier à la fin).
List<DateTime> spreadDays(DateTime start, DateTime end, int count) {
  final from = noon(start), to = noon(end);
  if (count <= 0) return const [];
  if (count == 1 || !to.isAfter(from)) return List.filled(count, from);
  final days = DateTime(to.year, to.month, to.day)
      .difference(DateTime(from.year, from.month, from.day))
      .inDays;
  return [
    for (var i = 0; i < count; i++)
      noon(DateTime(
          from.year, from.month, from.day + (days * i / (count - 1)).round()))
  ];
}

/// Ce que Kinos retient d'un marquage : la date envoyée à Jellyfin et ce
/// qu'on en sait vraiment.
class WatchMark {
  const WatchMark({required this.sent, required this.precision, this.kept});

  /// La date envoyée (heure locale).
  final DateTime sent;

  /// La date retenue par le serveur, s'il n'a pas gardé [sent] : Plex note
  /// toujours l'instant du marquage.
  final DateTime? kept;

  WatchMark keptAt(DateTime? at) =>
      WatchMark(sent: sent, precision: precision, kept: at);

  /// null : date inconnue, hors journal.
  final DatePrecision? precision;

  /// Jellyfin garde la date envoyée ; une autre date veut dire qu'il a été
  /// revu depuis, et le marquage ne vaut plus.
  bool matches(DateTime lastPlayed) =>
      lastPlayed.toUtc().difference((kept ?? sent).toUtc()).inMinutes.abs() <=
      2;

  Map<String, Object?> toJson() => {
        't': sent.millisecondsSinceEpoch,
        'p': precision?.name ?? 'unknown',
        if (kept != null) 'k': kept!.millisecondsSinceEpoch,
      };

  static WatchMark? fromJson(Object? json) {
    if (json is! Map || json['t'] is! int) return null;
    return WatchMark(
      sent: DateTime.fromMillisecondsSinceEpoch(json['t'] as int),
      precision: DatePrecision.values.asNameMap()[json['p']],
      kept: json['k'] is int
          ? DateTime.fromMillisecondsSinceEpoch(json['k'] as int)
          : null,
    );
  }
}

/// Applique le marquage d'un titre à sa séance Jellyfin : la date et sa
/// précision, ou rien du tout pour une date inconnue.
ViewingEvent? withMark(
    ViewingEvent event, DateTime lastPlayed, WatchMark? mark) {
  if (mark == null || !mark.matches(lastPlayed)) return event;
  final precision = mark.precision;
  if (precision == null) return null;
  return event.copyWith(at: mark.sent, precision: precision);
}

/// Les marquages d'un profil, un par titre (film ou épisode), dans la
/// table `Settings` comme le journal (pas de migration).
class WatchMarkStore {
  WatchMarkStore(this.db, String profileScope)
      : scope = '$profileScope:watchdate:v1';
  final AppDatabase db;
  final String scope;

  /// Un identifiant Jellyfin ne vaut que sur son serveur ; celui d'origine
  /// garde l'écriture d'avant.
  static String _prefix(String serverKey) =>
      serverKey.isEmpty ? 'w:' : 'w:$serverKey:';

  Future<void> putAll(Map<String, WatchMark> marks,
      {String serverKey = ''}) async {
    if (marks.isEmpty) return;
    await db.transaction(() async {
      for (final MapEntry(key: id, value: mark) in marks.entries) {
        await db.setSetting(
            '${_prefix(serverKey)}$id', jsonEncode(mark.toJson()),
            scope: scope);
      }
    });
  }

  /// Les marquages d'un serveur : identifiant du titre → marquage.
  Future<Map<String, WatchMark>> all({String serverKey = ''}) async {
    final prefix = _prefix(serverKey);
    final marks = <String, WatchMark>{};
    for (final row in await db.getSettingsForScope(scope).get()) {
      if (!row.key.startsWith(prefix)) continue;
      final id = row.key.substring(prefix.length);
      // Celui d'un autre serveur, dont la clé précède l'identifiant.
      if (id.contains(':')) continue;
      try {
        if (WatchMark.fromJson(jsonDecode(row.value)) case final mark?) {
          marks[id] = mark;
        }
      } on FormatException {
        continue;
      }
    }
    return marks;
  }
}
