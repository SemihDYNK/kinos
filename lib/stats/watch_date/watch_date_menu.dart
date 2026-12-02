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
import 'package:kinos/screens/shared/media/item_context_menu.dart'
    show lastItemMenuAt;
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/widgets/shared/anchored_popover.dart';
import 'package:kinos/widgets/shared/frosted_surface.dart';

import 'watch_date.dart';
import 'watch_date_service.dart';

bool _isContainer(ItemBaseModel item) =>
    item is SeriesModel || item is SeasonModel;

/// Ce que « À la sortie » veut dire pour ce titre ; null s'il n'a pas de
/// sortie connue.
String? _releaseLabel(ItemBaseModel item) {
  final now = DateTime.now();
  return switch (item) {
    MovieModel(:final premiereDate) when premiereDate.isBefore(now) =>
      DateFormat('d MMMM y', 'fr').format(premiereDate),
    EpisodeModel(:final dateAired?) when dateAired.isBefore(now) =>
      DateFormat('d MMMM y', 'fr').format(dateAired),
    _ when _isContainer(item) => 'chaque épisode à sa diffusion',
    _ => item.overview.yearAired?.toString(),
  };
}

/// Les choix du menu de « Vu ».
enum _Pick { today, release, other, unmark }

/// Exécute un choix du menu. Le service est lu avant (le menu se ferme
/// avant la fin) ; « Autre… » ouvre sa fenêtre sur [host].
Future<void> _run(_Pick pick, WatchDateService service, ItemBaseModel item,
    {required BuildContext host,
    required WatchDate? last,
    required Future<DateTime?> Function() previous,
    required ValueChanged<UserData?> onChanged}) async {
  final WatchDate? date = switch (pick) {
    _Pick.today => const WatchNow(),
    _Pick.release => const WatchAtRelease(),
    _Pick.other => host.mounted
        ? await showOtherWatchDate(host,
            container: _isContainer(item),
            last: last,
            previous: await previous())
        : null,
    _Pick.unmark => null,
  };
  if (pick == _Pick.unmark) {
    onChanged(await service.unmark(item));
  } else if (date != null) {
    onChanged(await service.mark(item, date));
  }
}

/// Le menu de « Vu » sous son bouton : aujourd'hui (Entrée), à la sortie,
/// ou une autre date, choisie dans une fenêtre. Déjà vu, le même menu
/// modifie la date et propose « Marquer comme non vu ». La fenêtre s'ouvre
/// sur [host], qui reste là une fois le menu fermé.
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
    // Le titre relu sur le serveur : une tuile peut prendre une série pour
    // un film.
    final item =
        ref.watch(watchTargetProvider(this.item)).valueOrNull ?? this.item;
    final previous = item is EpisodeModel
        ? ref.watch(previousEpisodeDayProvider(item.id)).valueOrNull
        : null;
    final release = _releaseLabel(item);

    PopoverOption option(String title, _Pick pick, {String? detail}) =>
        PopoverOption(
            onSelect: () => unawaited(_run(
                pick, ref.read(watchDateServiceProvider), item,
                host: host,
                last: ref.read(lastWatchDateProvider),
                previous: () async => previous,
                onChanged: onChanged)),
            content: _OptionLabel(title: title, detail: detail));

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
        Flexible(
          child: PopoverOptionList(options: [
            option("Aujourd'hui", _Pick.today),
            if (release != null)
              option('À la sortie', _Pick.release, detail: release),
            option('Autre…', _Pick.other),
            if (played) option('Marquer comme non vu', _Pick.unmark),
          ], onSelected: close),
        ),
      ],
    );
  }
}

class _OptionLabel extends StatelessWidget {
  const _OptionLabel({required this.title, this.detail});
  final String title;
  final String? detail;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title,
            style: text.bodyMedium?.copyWith(color: AppColors.textPrimary)),
        if (detail != null)
          Text(detail!,
              style: text.bodySmall?.copyWith(color: AppColors.textSecondary)),
      ],
    );
  }
}

/// Le même menu, en verre, là où le menu du titre s'était ouvert (clic
/// droit sur une affiche) ; au centre sinon.
Future<void> showWatchDateDialog(
    BuildContext context, WidgetRef ref, ItemBaseModel item,
    {required ValueChanged<UserData?> onChanged}) async {
  final size = MediaQuery.sizeOf(context);
  final at = lastItemMenuAt ?? size.center(Offset.zero);
  lastItemMenuAt = null;
  final service = ref.read(watchDateServiceProvider);
  // Le titre relu sur le serveur : une tuile peut prendre une série pour
  // un film.
  item = await service.resolve(item);
  if (!context.mounted) return;
  final last = ref.read(lastWatchDateProvider);
  Future<DateTime?> previous() async {
    if (item is! EpisodeModel) return null;
    try {
      return await ref.read(previousEpisodeDayProvider(item.id).future);
    } catch (_) {
      return null;
    }
  }

  final release = _releaseLabel(item);
  PopupMenuItem<_Pick> entry(String title, _Pick pick, {String? detail}) =>
      PopupMenuItem<_Pick>(
          value: pick, child: _OptionLabel(title: title, detail: detail));
  final pick = await showGlassMenu<_Pick>(
    context: context,
    position: RelativeRect.fromLTRB(at.dx, at.dy, at.dx, at.dy),
    constraints: const BoxConstraints(
        minWidth: AppMenu.minWidth, maxWidth: AppMenu.maxWidth),
    items: [
      PopupMenuItem<_Pick>(
          enabled: false,
          child: Text(
              item.userData.played
                  ? 'Modifier la date de visionnage'
                  : 'Vu quand ?',
              style: Theme.of(context)
                  .textTheme
                  .labelMedium
                  ?.copyWith(color: AppColors.textSecondary))),
      entry("Aujourd'hui", _Pick.today),
      if (release != null) entry('À la sortie', _Pick.release, detail: release),
      entry('Autre…', _Pick.other),
      if (item.userData.played) entry('Marquer comme non vu', _Pick.unmark),
    ],
  );
  if (pick == null || !context.mounted) return;
  await _run(pick, service, item,
      host: context, last: last, previous: previous, onChanged: onChanged);
}

/// « Autre… » : la fenêtre des autres dates. Renvoie le choix, ou null si
/// on annule.
Future<WatchDate?> showOtherWatchDate(BuildContext context,
        {required bool container, WatchDate? last, DateTime? previous}) =>
    showDialog<WatchDate>(
      context: context,
      builder: (_) =>
          WatchDateDialog(container: container, last: last, previous: previous),
    );

enum _Mode { day, period, month, year }

/// Un jour au calendrier, une période (série, saison), un mois ou une
/// année ; les raccourcis (comme le précédent, l'épisode d'avant) et « Je
/// ne sais plus ». En verre, comme les menus.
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
    WatchOn(:final day) => DateTime(day.year, day.month, day.day),
    _ => _today,
  };
  late DateTime _start = switch (widget.last) {
    WatchDuring(:final start) => DateTime(start.year, start.month, start.day),
    _ => _today,
  };
  late DateTime _end = switch (widget.last) {
    WatchDuring(:final end) => DateTime(end.year, end.month, end.day),
    _ => _today,
  };
  bool _editingEnd = false;

  /// Le mois affiché par le calendrier.
  late DateTime _page = DateTime((_mode == _Mode.period ? _start : _day).year,
      (_mode == _Mode.period ? _start : _day).month);
  late int _year = switch (widget.last) {
    WatchInMonth(:final year) || WatchInYear(:final year) => year,
    WatchOn(:final day) => day.year,
    _ => _today.year,
  };
  late int? _month = switch (widget.last) {
    WatchInMonth(:final month) => month,
    _ => null,
  };

  /// La dernière année de la page d'années affichée (douze par page).
  late int _yearPage = _today.year - (_today.year - _year) ~/ 12 * 12;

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

    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      child: SizedBox(
        width: AppDetailLayout.watchDateWidth,
        child: FrostedSurface(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Vu quand ?',
                      style: text.titleMedium
                          ?.copyWith(color: AppColors.textPrimary)),
                  const SizedBox(height: AppSpacing.md),
                  if (shortcuts.isNotEmpty) ...[
                    Wrap(
                        spacing: AppSpacing.xs,
                        runSpacing: AppSpacing.xs,
                        children: shortcuts),
                    const SizedBox(height: AppSpacing.md),
                  ],
                  Wrap(
                      spacing: AppSpacing.xs,
                      runSpacing: AppSpacing.xs,
                      children: [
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
                  const SizedBox(height: AppSpacing.md),
                  switch (_mode) {
                    _Mode.day => _calendar(
                        isSelected: (d) => d == _day,
                        onPick: (d) => setState(() => _day = d)),
                    _Mode.period => Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                              spacing: AppSpacing.xs,
                              runSpacing: AppSpacing.xs,
                              children: [
                                _Choice(
                                    label: 'Du ${date.format(_start)}',
                                    selected: !_editingEnd,
                                    onTap: () =>
                                        setState(() => _editingEnd = false)),
                                _Choice(
                                    label: 'au ${date.format(_end)}',
                                    selected: _editingEnd,
                                    onTap: () =>
                                        setState(() => _editingEnd = true)),
                              ]),
                          const SizedBox(height: AppSpacing.sm),
                          _calendar(
                              isSelected: (d) => d == _start || d == _end,
                              inRange: (d) =>
                                  d.isAfter(_start) && d.isBefore(_end),
                              onPick: (d) => setState(() {
                                    if (_editingEnd) {
                                      _end = d;
                                      if (_start.isAfter(d)) _start = d;
                                    } else {
                                      _start = d;
                                      if (_end.isBefore(d)) _end = d;
                                      // Le début choisi, la fin ensuite.
                                      _editingEnd = true;
                                    }
                                  })),
                        ],
                      ),
                    _Mode.month => _months(text),
                    _Mode.year => _years(text),
                  },
                  const SizedBox(height: AppSpacing.md),
                  // Trop étroit, « Je ne sais plus » passe au-dessus.
                  OverflowBar(
                    alignment: MainAxisAlignment.spaceBetween,
                    overflowAlignment: OverflowBarAlignment.end,
                    overflowSpacing: AppSpacing.xs,
                    children: [
                      TextButton(
                          onPressed: () => _done(const WatchUnknown()),
                          child: const Text('Je ne sais plus')),
                      Row(mainAxisSize: MainAxisSize.min, children: [
                        TextButton(
                            onPressed: () => _done(null),
                            child: const Text('Annuler')),
                        const SizedBox(width: AppSpacing.xs),
                        FilledButton(
                            onPressed:
                                _choice == null ? null : () => _done(_choice),
                            child: const Text('Valider')),
                      ]),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Un titre entre deux flèches (mois, année, page d'années).
  Widget _pager(TextTheme text, String title,
      {required VoidCallback? previous, required VoidCallback? next}) {
    Widget arrow(IconData icon, String tooltip, VoidCallback? onPressed) =>
        FocusRing(
          borderRadius: AppRadii.controlBorder,
          onActivate: onPressed,
          child: ExcludeFocus(
              child: IconButton(
                  tooltip: tooltip, onPressed: onPressed, icon: Icon(icon))),
        );
    return Row(children: [
      arrow(Icons.chevron_left_rounded, 'Précédent', previous),
      Expanded(
          child: Text(title,
              textAlign: TextAlign.center,
              style: text.titleSmall?.copyWith(color: AppColors.textPrimary))),
      arrow(Icons.chevron_right_rounded, 'Suivant', next),
    ]);
  }

  /// Le mois [_page] en grille, lundi en tête ; les jours à venir sont
  /// éteints.
  Widget _calendar(
      {required bool Function(DateTime) isSelected,
      bool Function(DateTime)? inRange,
      required ValueChanged<DateTime> onPick}) {
    final text = Theme.of(context).textTheme;
    final first = DateTime(_page.year, _page.month);
    final days = DateTime(_page.year, _page.month + 1, 0).day;
    final offset = first.weekday - 1;
    final atToday = _page.year == _today.year && _page.month == _today.month;
    return Column(mainAxisSize: MainAxisSize.min, children: [
      _pager(text, DateFormat('MMMM y', 'fr').format(_page),
          previous: _page.year <= 1900 && _page.month == 1
              ? null
              : () =>
                  setState(() => _page = DateTime(_page.year, _page.month - 1)),
          next: atToday
              ? null
              : () => setState(
                  () => _page = DateTime(_page.year, _page.month + 1))),
      const SizedBox(height: AppSpacing.xs),
      GridView.count(
        crossAxisCount: 7,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        childAspectRatio: 1.15,
        mainAxisSpacing: AppSpacing.xxs,
        crossAxisSpacing: AppSpacing.xxs,
        children: [
          for (final d in const ['L', 'M', 'M', 'J', 'V', 'S', 'D'])
            Center(
                child: Text(d,
                    style: text.labelSmall
                        ?.copyWith(color: AppColors.textSecondary))),
          for (var i = 0; i < offset; i++) const SizedBox.shrink(),
          for (var n = 1; n <= days; n++)
            () {
              final day = DateTime(_page.year, _page.month, n);
              return _Choice(
                label: '$n',
                center: true,
                compact: true,
                selected: isSelected(day),
                inRange: inRange?.call(day) ?? false,
                autofocus: isSelected(day),
                onTap: day.isAfter(_today) ? null : () => onPick(day),
              );
            }(),
        ],
      ),
    ]);
  }

  /// L'année aux flèches, les douze mois en grille.
  Widget _months(TextTheme text) =>
      Column(mainAxisSize: MainAxisSize.min, children: [
        _pager(text, '$_year',
            previous: _year <= 1900 ? null : () => setState(() => _year--),
            next: _year >= _today.year ? null : () => setState(() => _year++)),
        const SizedBox(height: AppSpacing.xs),
        GridView.count(
          crossAxisCount: 4,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          childAspectRatio: 2,
          mainAxisSpacing: AppSpacing.xs,
          crossAxisSpacing: AppSpacing.xs,
          children: [
            for (var m = 1; m <= 12; m++)
              _Choice(
                label: DateFormat('MMM', 'fr').format(DateTime(_year, m)),
                selected: _month == m,
                center: true,
                autofocus: _month == m,
                onTap: _year == _today.year && m > _today.month
                    ? null
                    : () => setState(() => _month = m),
              ),
          ],
        ),
      ]);

  /// Douze années par page, la plus récente en bas à droite.
  Widget _years(TextTheme text) {
    final first = _yearPage - 11;
    return Column(mainAxisSize: MainAxisSize.min, children: [
      _pager(text, '$first – $_yearPage',
          previous:
              first <= 1900 ? null : () => setState(() => _yearPage -= 12),
          next: _yearPage >= _today.year
              ? null
              : () => setState(() => _yearPage += 12)),
      const SizedBox(height: AppSpacing.xs),
      GridView.count(
        crossAxisCount: 4,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        childAspectRatio: 2,
        mainAxisSpacing: AppSpacing.xs,
        crossAxisSpacing: AppSpacing.xs,
        children: [
          for (var y = first; y <= _yearPage; y++)
            _Choice(
              label: '$y',
              selected: _year == y,
              center: true,
              autofocus: _year == y,
              onTap: y < 1900 ? null : () => setState(() => _year = y),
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
      this.inRange = false,
      this.center = false,
      this.compact = false,
      this.autofocus = false});
  final String label;
  final VoidCallback? onTap;
  final bool selected;

  /// Un jour à l'intérieur d'une période choisie.
  final bool inRange;
  final bool center;

  /// Une case du calendrier : sans contour au repos.
  final bool compact;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final enabled = onTap != null;
    return FocusRing(
      borderRadius: AppRadii.controlBorder,
      autofocus: autofocus,
      onActivate: onTap,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          canRequestFocus: false,
          borderRadius: AppRadii.controlBorder,
          hoverColor: AppDetailLayout.popoverHighlight,
          onTap: onTap,
          child: AnimatedContainer(
            duration:
                AppMotion.enabled(context) ? AppDurations.hover : Duration.zero,
            alignment: center ? Alignment.center : null,
            padding: compact || center
                ? EdgeInsets.zero
                : const EdgeInsets.symmetric(
                    horizontal: AppSpacing.sm, vertical: AppSpacing.xs),
            decoration: BoxDecoration(
              borderRadius: AppRadii.controlBorder,
              color: selected
                  ? AppColors.textPrimary
                  : inRange
                      ? AppDetailLayout.popoverHighlight
                      : Colors.transparent,
              border: compact
                  ? null
                  : Border.all(
                      color:
                          selected ? AppColors.textPrimary : AppMaterial.edge),
            ),
            child: Text(label,
                style: text.bodyMedium?.copyWith(
                    color: !enabled
                        ? AppColors.textDisabled
                        : selected
                            ? AppColors.background
                            : AppColors.textPrimary)),
          ),
        ),
      ),
    );
  }
}
