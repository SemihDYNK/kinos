import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import 'package:kinos/models/item_base_model.dart';
import 'package:kinos/models/items/episode_model.dart';
import 'package:kinos/models/items/item_shared_models.dart';
import 'package:kinos/models/items/movie_model.dart';
import 'package:kinos/models/items/season_model.dart';
import 'package:kinos/models/items/series_model.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/widgets/shared/anchored_popover.dart';

import 'watch_date.dart';
import 'watch_date_service.dart';

/// Le menu de « Vu » : quand l'a-t-on vu. Entrée garde « Aujourd'hui ».
/// Déjà vu, le même menu modifie la date et propose « Marquer comme non
/// vu ». Les sélecteurs (jour, période, mois, année) s'ouvrent sur [host],
/// qui reste là une fois le menu fermé.
class WatchDateMenu extends ConsumerWidget {
  const WatchDateMenu({
    required this.item,
    required this.played,
    required this.host,
    required this.close,
    required this.onChanged,
    super.key,
  });

  final ItemBaseModel item;
  final bool played;
  final BuildContext host;
  final VoidCallback close;
  final ValueChanged<UserData?> onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final last = ref.watch(lastWatchDateProvider);
    final previous = item is EpisodeModel
        ? ref.watch(previousEpisodeDayProvider(item.id)).valueOrNull
        : null;
    final container = item is SeriesModel || item is SeasonModel;
    final release = switch (item) {
      MovieModel(:final premiereDate)
          when premiereDate.isBefore(DateTime.now()) =>
        DateFormat('d MMMM y', 'fr').format(premiereDate),
      EpisodeModel(:final dateAired?) when dateAired.isBefore(DateTime.now()) =>
        DateFormat('d MMMM y', 'fr').format(dateAired),
      _ when container => 'chaque épisode à sa diffusion',
      _ => item.overview.yearAired?.toString(),
    };

    // Le service est lu tout de suite : le menu se ferme avant la fin.
    void pick(Future<WatchDate?> Function() resolve) {
      final service = ref.read(watchDateServiceProvider);
      unawaited(() async {
        final date = await resolve();
        if (date == null) return;
        onChanged(await service.mark(item, date));
      }());
    }

    PopoverOption option(String title, String? detail, VoidCallback onSelect) =>
        PopoverOption(
            onSelect: onSelect,
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: text.bodyMedium
                        ?.copyWith(color: AppColors.textPrimary)),
                if (detail != null)
                  Text(detail,
                      style: text.bodySmall
                          ?.copyWith(color: AppColors.textSecondary)),
              ],
            ));

    final now = DateTime.now();
    final options = [
      option("Aujourd'hui", 'Entrée', () => pick(() async => const WatchNow())),
      if (last != null && last is! WatchDuring)
        option('Comme le précédent', last.label, () => pick(() async => last)),
      if (release != null)
        option('À la sortie', release,
            () => pick(() async => const WatchAtRelease())),
      if (previous != null) ...[
        option(
            "Le même jour que l'épisode précédent",
            DateFormat('d MMMM y', 'fr').format(previous),
            () => pick(() async => WatchOn(previous))),
        if (DateTime(previous.year, previous.month, previous.day + 1)
            .isBefore(now))
          option(
              'Le lendemain',
              DateFormat('d MMMM y', 'fr')
                  .format(previous.add(const Duration(days: 1))),
              () => pick(
                  () async => WatchOn(previous.add(const Duration(days: 1))))),
      ],
      option('Une date précise…', null, () => pick(() => _day(host))),
      if (container)
        option('Pendant une période…', 'épisodes répartis dans l’ordre',
            () => pick(() => _period(host))),
      option('Un mois…', 'sans le jour', () => pick(() => _month(host, last))),
      option('Une année…', 'sans le mois', () => pick(() => _year(host, last))),
      option('Je ne sais plus', 'vu, mais hors journal et hors Wrapped',
          () => pick(() async => const WatchUnknown())),
      if (played)
        option('Marquer comme non vu', null, () {
          final service = ref.read(watchDateServiceProvider);
          unawaited(service.unmark(item).then(onChanged));
        }),
    ];

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
              AppSpacing.sm, AppSpacing.sm, AppSpacing.sm, 0),
          child: Text(played ? 'Modifier la date de visionnage' : 'Vu quand ?',
              style:
                  text.labelMedium?.copyWith(color: AppColors.textSecondary)),
        ),
        Flexible(child: PopoverOptionList(options: options, onSelected: close)),
      ],
    );
  }
}

/// Le même menu, en fenêtre : pour les menus contextuels, qui n'ont pas de
/// bouton où l'ancrer.
Future<void> showWatchDateDialog(BuildContext context, ItemBaseModel item,
    {required ValueChanged<UserData?> onChanged}) {
  return showDialog<void>(
    context: context,
    builder: (dialog) => Dialog(
      backgroundColor: AppColors.surface,
      child: ConstrainedBox(
        constraints: const BoxConstraints(
            minWidth: AppDetailLayout.popoverMinWidth,
            maxWidth: AppDetailLayout.popoverMaxWidth),
        child: WatchDateMenu(
          item: item,
          played: item.userData.played,
          host: context,
          close: () => Navigator.of(dialog).pop(),
          onChanged: onChanged,
        ),
      ),
    ),
  );
}

DateTime _today() {
  final now = DateTime.now();
  return DateTime(now.year, now.month, now.day);
}

Future<WatchDate?> _day(BuildContext context) async {
  if (!context.mounted) return null;
  final day = await showDatePicker(
    context: context,
    initialDate: _today(),
    firstDate: DateTime(1900),
    lastDate: _today(),
    helpText: 'Vu le',
  );
  return day == null ? null : WatchOn(day);
}

Future<WatchDate?> _period(BuildContext context) async {
  if (!context.mounted) return null;
  final range = await showDateRangePicker(
    context: context,
    firstDate: DateTime(1900),
    lastDate: _today(),
    helpText: 'Vu entre',
  );
  return range == null ? null : WatchDuring(range.start, range.end);
}

Future<WatchDate?> _month(BuildContext context, WatchDate? last) async {
  if (!context.mounted) return null;
  final initial = switch (last) {
    WatchInMonth(:final year) || WatchInYear(:final year) => year,
    WatchOn(:final day) => day.year,
    _ => DateTime.now().year,
  };
  return showDialog<WatchDate>(
      context: context, builder: (_) => _MonthDialog(initialYear: initial));
}

Future<WatchDate?> _year(BuildContext context, WatchDate? last) async {
  if (!context.mounted) return null;
  final initial = switch (last) {
    WatchInMonth(:final year) || WatchInYear(:final year) => year,
    WatchOn(:final day) => day.year,
    _ => DateTime.now().year,
  };
  final year = await showDialog<int>(
    context: context,
    builder: (dialog) => AlertDialog(
      title: const Text('Vu en'),
      content: SizedBox(
        width: AppDetailLayout.popoverMaxWidth,
        height: AppDetailLayout.popoverMaxWidth,
        child: YearPicker(
          firstDate: DateTime(1900),
          lastDate: _today(),
          selectedDate: DateTime(initial),
          onChanged: (d) => Navigator.of(dialog).pop(d.year),
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.of(dialog).pop(),
            child: const Text('Annuler')),
      ],
    ),
  );
  return year == null ? null : WatchInYear(year);
}

/// Un mois d'une année : l'année aux flèches, les douze mois en grille.
class _MonthDialog extends StatefulWidget {
  const _MonthDialog({required this.initialYear});
  final int initialYear;

  @override
  State<_MonthDialog> createState() => _MonthDialogState();
}

class _MonthDialogState extends State<_MonthDialog> {
  late int _year = widget.initialYear;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final text = Theme.of(context).textTheme;
    Widget button(Widget child, VoidCallback? onPressed,
            {bool autofocus = false}) =>
        FocusRing(
          borderRadius: AppRadii.controlBorder,
          autofocus: autofocus,
          onActivate: onPressed,
          child: ExcludeFocus(
              child: TextButton(onPressed: onPressed, child: child)),
        );
    return AlertDialog(
      title: const Text('Vu en'),
      content: SizedBox(
        width: AppDetailLayout.popoverMaxWidth,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(children: [
              button(const Icon(Icons.chevron_left_rounded),
                  _year <= 1900 ? null : () => setState(() => _year--)),
              Expanded(
                  child: Text('$_year',
                      textAlign: TextAlign.center,
                      style: text.titleLarge
                          ?.copyWith(color: AppColors.textPrimary))),
              button(const Icon(Icons.chevron_right_rounded),
                  _year >= now.year ? null : () => setState(() => _year++)),
            ]),
            const SizedBox(height: AppSpacing.sm),
            GridView.count(
              crossAxisCount: 4,
              shrinkWrap: true,
              childAspectRatio: 2,
              children: [
                for (var m = 1; m <= 12; m++)
                  button(
                    Text(DateFormat('MMM', 'fr').format(DateTime(_year, m))),
                    _year == now.year && m > now.month
                        ? null
                        : () =>
                            Navigator.of(context).pop(WatchInMonth(_year, m)),
                    autofocus: _year == now.year ? m == now.month : m == 1,
                  ),
              ],
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Annuler')),
      ],
    );
  }
}
