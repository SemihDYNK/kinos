import 'package:kinos/screens/settings/rows/setting_row.dart';

List<SettingOption> valueOptions<T>(Iterable<T> values, T current,
        String Function(T value) label, void Function(T value) onPick,
        {String? Function(T value)? hint}) =>
    [
      for (final value in values)
        SettingOption(label(value), () => onPick(value),
            selected: value == current, hint: hint?.call(value))
    ];

/// Une durée courte : « 30 s », « 15 min », « 3 h ».
String shortDuration(Duration value) => value.inMinutes < 1
    ? '${value.inSeconds} s'
    : value.inHours < 1
        ? '${value.inMinutes} min'
        : value.inMinutes % 60 == 0
            ? '${value.inHours} h'
            : '${value.inHours} h ${value.inMinutes % 60}';

/// À quelle fréquence : « Toutes les heures », « Chaque jour ».
String everyDuration(Duration value) => value == const Duration(hours: 1)
    ? 'Toutes les heures'
    : value == const Duration(days: 1)
        ? 'Chaque jour'
        : 'Toutes les ${value.inHours >= 1 && value.inMinutes % 60 == 0 ? '${value.inHours} heures' : shortDuration(value)}';
