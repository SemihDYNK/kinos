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

/// Le menu de « Vu » : aujourd'hui (Entrée), à la sortie, ou une autre
/// date, choisie dans une fenêtre. Déjà vu, le même menu modifie la date et
/// propose « Marquer comme non vu ». La fenêtre s'ouvre sur [host], qui
/// reste là une fois le menu fermé.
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

    PopoverOption option(String title, VoidCallback onSelect,
            {String? detail}) =>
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

    final options = [
      option("Aujourd'hui", () => pick(() async => const WatchNow())),
      if (release != null)
        option('À la sortie', () => pick(() async => const WatchAtRelease()),
            detail: release),
      option(
          'Autre…',
          () => pick(() async => !host.mounted
              ? null
              : showDialog<WatchDate>(
                  context: host,
                  builder: (_) => WatchDateDialog(
                      container: container, last: last, previous: previous)))),
      if (played)
        option('Marquer comme non vu', () {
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

enum _Mode { day, period, month, year }

/// « Autre… » : un jour au calendrier, une période (série, saison), un mois
/// ou une année ; les raccourcis (comme le précédent, l'épisode d'avant) et
/// « Je ne sais plus ». Renvoie le choix, ou null si on annule.
class WatchDateDialog extends StatefulWidget {
  const WatchDateDialog(
      {required this.container, this.last, this.previous, super.key});

  /// Une série ou une saison : la période est proposée.
  final bool container;
  final WatchDate? last;

  /// Le jour où l'épisode précédent a été vu.
  final DateTime? previous;

  @override
  State<WatchDateDialog> createState() => _WatchDateDialogState();
}

class _WatchDateDialogState extends State<WatchDateDialog> {
  late final DateTime _today = () {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day);
  }();

  late _Mode _mode = switch (widget.last) {
    WatchInMonth() => _Mode.month,
    WatchInYear() => _Mode.year,
    WatchDuring() when widget.container => _Mode.period,
    _ => _Mode.day,
  };
  late DateTime _day = switch (widget.last) {
    WatchOn(:final day) => day,
    _ => _today,
  };
  late DateTime _start = switch (widget.last) {
    WatchDuring(:final start) => start,
    _ => _today,
  };
  late DateTime _end = switch (widget.last) {
    WatchDuring(:final end) => end,
    _ => _today,
  };
  bool _editingEnd = false;
  late int _year = switch (widget.last) {
    WatchInMonth(:final year) || WatchInYear(:final year) => year,
    WatchOn(:final day) => day.year,
    _ => _today.year,
  };
  late int? _month = switch (widget.last) {
    WatchInMonth(:final month) => month,
    _ => null,
  };

  WatchDate? get _choice => switch (_mode) {
        _Mode.day => WatchOn(_day),
        _Mode.period => WatchDuring(_start, _end),
        _Mode.month => _month == null ? null : WatchInMonth(_year, _month!),
        _Mode.year => WatchInYear(_year),
      };

  void _done(WatchDate? date) => Navigator.of(context).pop(date);

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final date = DateFormat('d MMMM y', 'fr');
    final previous = widget.previous;
    final last = widget.last;
    final shortcuts = [
      if (last != null && last is! WatchDuring)
        _Choice(
            label: 'Comme le précédent : ${last.label.toLowerCase()}',
            onTap: () => _done(last)),
      if (previous != null) ...[
        _Choice(
            label: "Jour de l'épisode précédent",
            onTap: () => _done(WatchOn(previous))),
        if (DateTime(previous.year, previous.month, previous.day + 1)
            .isBefore(DateTime.now()))
          _Choice(
              label: 'Le lendemain',
              onTap: () => _done(WatchOn(
                  DateTime(previous.year, previous.month, previous.day + 1)))),
      ],
    ];

    return AlertDialog(
      backgroundColor: AppColors.surface,
      title: const Text('Vu quand ?'),
      content: SizedBox(
        width: AppDetailLayout.watchDateWidth,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (shortcuts.isNotEmpty) ...[
                Wrap(
                    spacing: AppSpacing.xs,
                    runSpacing: AppSpacing.xs,
                    children: shortcuts),
                const SizedBox(height: AppSpacing.md),
              ],
              Wrap(spacing: AppSpacing.xs, children: [
                for (final (mode, label) in [
                  (_Mode.day, 'Jour'),
                  if (widget.container) (_Mode.period, 'Période'),
                  (_Mode.month, 'Mois'),
                  (_Mode.year, 'Année'),
                ])
                  _Choice(
                      label: label,
                      selected: _mode == mode,
                      onTap: () => setState(() => _mode = mode)),
              ]),
              const SizedBox(height: AppSpacing.sm),
              switch (_mode) {
                _Mode.day => _calendar(_day, (d) => setState(() => _day = d)),
                _Mode.period => Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(spacing: AppSpacing.xs, children: [
                        _Choice(
                            label: 'Du ${date.format(_start)}',
                            selected: !_editingEnd,
                            onTap: () => setState(() => _editingEnd = false)),
                        _Choice(
                            label: 'au ${date.format(_end)}',
                            selected: _editingEnd,
                            onTap: () => setState(() => _editingEnd = true)),
                      ]),
                      _calendar(
                          _editingEnd ? _end : _start,
                          (d) => setState(() {
                                if (_editingEnd) {
                                  _end = d;
                                  if (_start.isAfter(d)) _start = d;
                                } else {
                                  _start = d;
                                  if (_end.isBefore(d)) _end = d;
                                  // Le début choisi, la fin ensuite.
                                  _editingEnd = true;
                                }
                              }),
                          key: ValueKey(_editingEnd)),
                    ],
                  ),
                _Mode.month => _months(text),
                _Mode.year => SizedBox(
                    height: AppDetailLayout.watchDateCalendarHeight,
                    child: YearPicker(
                      firstDate: DateTime(1900),
                      lastDate: _today,
                      selectedDate: DateTime(_year),
                      onChanged: (d) => setState(() => _year = d.year),
                    ),
                  ),
              },
            ],
          ),
        ),
      ),
      actionsAlignment: MainAxisAlignment.spaceBetween,
      actions: [
        TextButton(
            onPressed: () => _done(const WatchUnknown()),
            child: const Text('Je ne sais plus')),
        Row(mainAxisSize: MainAxisSize.min, children: [
          TextButton(
              onPressed: () => _done(null), child: const Text('Annuler')),
          const SizedBox(width: AppSpacing.xs),
          FilledButton(
              onPressed: _choice == null ? null : () => _done(_choice),
              child: const Text('Valider')),
        ]),
      ],
    );
  }

  Widget _calendar(DateTime value, ValueChanged<DateTime> onChanged,
          {Key? key}) =>
      SizedBox(
        height: AppDetailLayout.watchDateCalendarHeight,
        child: CalendarDatePicker(
          key: key,
          initialDate: value.isAfter(_today) ? _today : value,
          firstDate: DateTime(1900),
          lastDate: _today,
          onDateChanged: onChanged,
        ),
      );

  /// L'année aux flèches, les douze mois en grille.
  Widget _months(TextTheme text) {
    Widget arrow(IconData icon, VoidCallback? onPressed) => FocusRing(
          borderRadius: AppRadii.controlBorder,
          onActivate: onPressed,
          child: ExcludeFocus(
              child: IconButton(onPressed: onPressed, icon: Icon(icon))),
        );
    return Column(mainAxisSize: MainAxisSize.min, children: [
      Row(children: [
        arrow(Icons.chevron_left_rounded,
            _year <= 1900 ? null : () => setState(() => _year--)),
        Expanded(
            child: Text('$_year',
                textAlign: TextAlign.center,
                style:
                    text.titleLarge?.copyWith(color: AppColors.textPrimary))),
        arrow(Icons.chevron_right_rounded,
            _year >= _today.year ? null : () => setState(() => _year++)),
      ]),
      const SizedBox(height: AppSpacing.sm),
      GridView.count(
        crossAxisCount: 4,
        shrinkWrap: true,
        childAspectRatio: 2,
        mainAxisSpacing: AppSpacing.xs,
        crossAxisSpacing: AppSpacing.xs,
        physics: const NeverScrollableScrollPhysics(),
        children: [
          for (var m = 1; m <= 12; m++)
            _Choice(
              label: DateFormat('MMM', 'fr').format(DateTime(_year, m)),
              selected: _month == m,
              center: true,
              onTap: _year == _today.year && m > _today.month
                  ? null
                  : () => setState(() => _month = m),
            ),
        ],
      ),
    ]);
  }
}

/// Un choix de la fenêtre : survol, focus visible, sélection marquée.
class _Choice extends StatelessWidget {
  const _Choice(
      {required this.label,
      required this.onTap,
      this.selected = false,
      this.center = false});
  final String label;
  final VoidCallback? onTap;
  final bool selected;
  final bool center;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final enabled = onTap != null;
    return FocusRing(
      borderRadius: AppRadii.controlBorder,
      onActivate: onTap,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          canRequestFocus: false,
          borderRadius: AppRadii.controlBorder,
          onTap: onTap,
          child: AnimatedContainer(
            duration:
                AppMotion.enabled(context) ? AppDurations.hover : Duration.zero,
            alignment: center ? Alignment.center : null,
            padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.sm, vertical: AppSpacing.xs),
            decoration: BoxDecoration(
              borderRadius: AppRadii.controlBorder,
              color: selected
                  ? AppDetailLayout.popoverHighlight
                  : Colors.transparent,
              border: Border.all(
                  color: selected ? AppColors.borderStrong : AppColors.border),
            ),
            child: Text(label,
                style: text.bodyMedium?.copyWith(
                    color: !enabled
                        ? AppColors.textDisabled
                        : selected
                            ? AppColors.textPrimary
                            : AppColors.textSecondary)),
          ),
        ),
      ),
    );
  }
}
