import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:iconsax_plus/iconsax_plus.dart';

import 'package:kinos/providers/seerr_api_provider.dart';
import 'package:kinos/providers/seerr_search_provider.dart';
import 'package:kinos/screens/settings/rows/setting_row.dart';
import 'package:kinos/screens/shared/chips/filter_menu.dart';
import 'package:kinos/seerr/seerr_models.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/util/localization_helper.dart';
import 'package:kinos/util/refresh_state.dart';
import 'package:kinos/widgets/shared/anchored_popover.dart';
import 'package:kinos/widgets/shared/glass_panel.dart';

String yearLabel(BuildContext context, (int? minYear, int? maxYear) yearRange) {
  final minYear = yearRange.$1;
  final maxYear = yearRange.$2;

  if (minYear == null && maxYear == null) return context.localized.year(1);
  if (minYear != null && maxYear != null) {
    return '${context.localized.year(1)}: $minYear-$maxYear';
  }
  if (minYear != null) return '${context.localized.year(1)}: $minYear+';
  return '${context.localized.year(1)}: <=$maxYear';
}

String ratingLabel(BuildContext context, SeerrFilterModel filters) {
  final minRating = filters.voteAverageGte;
  final maxRating = filters.voteAverageLte;

  if (minRating == null && maxRating == null) {
    return context.localized.rating(1);
  }
  if (minRating != null && maxRating != null) {
    return '${context.localized.rating(1)}: ${minRating.toStringAsFixed(1)}-${maxRating.toStringAsFixed(1)}';
  }
  if (minRating != null) {
    return '${context.localized.rating(1)}: ${minRating.toStringAsFixed(1)}+';
  }
  return '${context.localized.rating(1)}: <=${maxRating?.toStringAsFixed(1)}';
}

String runtimeLabel(BuildContext context, SeerrFilterModel filters) {
  final minRuntime = filters.runtimeGte;
  final maxRuntime = filters.runtimeLte;

  if (minRuntime == null && maxRuntime == null) {
    return context.localized.runTime;
  }
  if (minRuntime != null && maxRuntime != null) {
    return '${context.localized.runTime}: $minRuntime-$maxRuntime';
  }
  if (minRuntime != null) return '${context.localized.runTime}: $minRuntime+';
  return '${context.localized.runTime}: <=$maxRuntime';
}

/// Sous le bouton qui l'ouvre, au clic comme au clavier.
RelativeRect _under(BuildContext context) {
  final box = context.findRenderObject()! as RenderBox;
  final overlay = Navigator.of(context, rootNavigator: true)
      .overlay
      ?.context
      .findRenderObject();
  final at = box.localToGlobal(Offset(0, box.size.height + AppSpacing.xs),
      ancestor: overlay);
  return RelativeRect.fromLTRB(at.dx, at.dy, at.dx, at.dy);
}

/// Films, séries, tendances ou recherche.
class SeerrModeMenu extends StatelessWidget {
  const SeerrModeMenu(
      {required this.notifier, required this.current, super.key});
  final SeerrSearch notifier;
  final SeerrSearchMode current;

  @override
  Widget build(BuildContext context) => FilterMenu(
        isSelected: true,
        icon: current.icon,
        label: Text(current.label(context)),
        options: [
          for (final mode in SeerrSearchMode.values)
            PopoverOption(
              content: Text(mode.label(context)),
              selected: mode == current,
              onSelect: () {
                if (mode == current) return;
                notifier.setSearchMode(mode);
                context.refreshData();
              },
            ),
        ],
      );
}

/// Le pays dont on montre les plateformes ; le choix actuel en tête.
class SeerrRegionMenu extends StatelessWidget {
  const SeerrRegionMenu(
      {required this.notifier,
      required this.current,
      required this.regions,
      super.key});
  final SeerrSearch notifier;
  final String? current;
  final List<SeerrWatchProviderRegion> regions;

  @override
  Widget build(BuildContext context) {
    final chosen = (current ?? 'US').toUpperCase();
    final choices = [
      for (final region in regions)
        (
          code: (region.iso31661 ?? 'US').toUpperCase(),
          name:
              region.englishName ?? region.nativeName ?? region.iso31661 ?? '',
        )
    ]..sort((a, b) => a.code == chosen
        ? -1
        : b.code == chosen
            ? 1
            : a.name.compareTo(b.name));
    return FilterMenu(
      isSelected: true,
      icon: Icons.public,
      label: Text('${context.localized.countryRegion}: $chosen'),
      options: [
        for (final region in choices)
          PopoverOption(
            content: Text('${region.name} (${region.code})'),
            selected: region.code == chosen,
            onSelect: () async {
              await notifier.setWatchRegionWithoutSubmit(region.code);
              if (context.mounted) await context.refreshData();
            },
          ),
      ],
    );
  }
}

class SeerrSortMenu extends StatelessWidget {
  const SeerrSortMenu(
      {required this.notifier, required this.current, super.key});
  final SeerrSearch notifier;
  final SeerrSortBy current;

  @override
  Widget build(BuildContext context) => FilterMenu(
        icon: IconsaxPlusLinear.sort,
        label: Text(current.label(context)),
        options: [
          for (final sort in SeerrSortBy.values)
            PopoverOption(
              content: Text(sort.label(context)),
              selected: sort == current,
              onSelect: () {
                if (sort == current) return;
                notifier.setSortBy(sort);
                context.refreshData();
              },
            ),
        ],
      );
}

/// Les bornes d'un filtre : aux extrémités, sans limite.
class SeerrRange {
  const SeerrRange({
    required this.min,
    required this.max,
    required this.step,
    required this.first,
    required this.last,
    required this.format,
  });
  final double min;
  final double max;
  final double step;

  /// Là où part un premier pas quand il n'y a pas encore de limite.
  final double first;
  final double last;
  final String Function(double value) format;

  static SeerrRange years() {
    final now = DateTime.now().year.toDouble();
    return SeerrRange(
        min: now - 100,
        max: now + 10,
        step: 1,
        first: now - 10,
        last: now,
        format: (value) => '${value.round()}');
  }

  static final rating = SeerrRange(
      min: 0,
      max: 10,
      step: .5,
      first: 7,
      last: 8,
      format: (value) => value.toStringAsFixed(1).replaceAll('.', ','));

  static final runtime = SeerrRange(
      min: 0,
      max: 300,
      step: 5,
      first: 90,
      last: 120,
      format: (value) => '${value.round()} min');
}

/// Ouvre un filtre à deux bornes sous sa puce. [onChanged] part peu après le
/// dernier geste, puis à la fermeture s'il reste un changement.
Future<void> openRangeFilter(
  BuildContext context, {
  required String title,
  required SeerrRange range,
  required double? start,
  required double? end,
  required void Function(double? start, double? end) onChanged,
}) =>
    showGlassPanel<void>(
      context,
      anchor: _under(context),
      builder: (_) => _RangePage(
          title: title,
          range: range,
          start: start,
          end: end,
          onChanged: onChanged),
    );

class _RangePage extends StatefulWidget {
  const _RangePage(
      {required this.title,
      required this.range,
      required this.start,
      required this.end,
      required this.onChanged});
  final String title;
  final SeerrRange range;
  final double? start;
  final double? end;
  final void Function(double? start, double? end) onChanged;

  @override
  State<_RangePage> createState() => _RangePageState();
}

class _RangePageState extends State<_RangePage> {
  late double? _start = widget.start;
  late double? _end = widget.end;
  Timer? _timer;

  SeerrRange get _range => widget.range;

  @override
  void dispose() {
    if (_timer?.isActive ?? false) {
      _timer!.cancel();
      final start = _start, end = _end;
      // Jamais pendant le démontage de la page.
      scheduleMicrotask(() => widget.onChanged(start, end));
    }
    super.dispose();
  }

  void _set(double? start, double? end) {
    final from = start == null || start <= _range.min ? null : start;
    final to = end == null || end >= _range.max ? null : end;
    if (from == _start && to == _end) return;
    setState(() {
      _start = from;
      _end = to;
    });
    _timer?.cancel();
    _timer =
        Timer(AppDurations.filterSettle, () => widget.onChanged(_start, _end));
  }

  void _stepStart(int by) {
    final value = _start == null ? _range.first : _start! + by * _range.step;
    _set(value.clamp(_range.min, _end ?? _range.max).toDouble(), _end);
  }

  void _stepEnd(int by) {
    final value = _end == null ? _range.last : _end! + by * _range.step;
    _set(_start, value.clamp(_start ?? _range.min, _range.max).toDouble());
  }

  String _say(double? value) =>
      value == null ? 'Sans limite' : _range.format(value);

  @override
  Widget build(BuildContext context) => PanelPage(
        title: widget.title,
        actions: [
          if (_start != null || _end != null)
            OutlinedButton(
                onPressed: () => _set(null, null),
                child: Text(context.localized.clear)),
        ],
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // À la souris ; au clavier, les deux lignes font la même chose.
            ExcludeFocus(
              child: ExcludeSemantics(
                child: RangeSlider(
                  min: _range.min,
                  max: _range.max,
                  divisions: ((_range.max - _range.min) / _range.step).round(),
                  values: RangeValues(
                      (_start ?? _range.min)
                          .clamp(_range.min, _range.max)
                          .toDouble(),
                      (_end ?? _range.max)
                          .clamp(_range.min, _range.max)
                          .toDouble()),
                  onChanged: (values) => _set(values.start, values.end),
                ),
              ),
            ),
            SettingRow.stepper(
                label: 'Au moins', value: _say(_start), onAdjust: _stepStart),
            SettingRow.stepper(
                label: 'Au plus', value: _say(_end), onAdjust: _stepEnd),
          ],
        ),
      );
}

/// Cherche un studio et l'applique au clic, sous sa puce.
Future<void> openStudioFilter(
        BuildContext context, SeerrSearch notifier, SeerrCompany? selected) =>
    showGlassPanel<void>(
      context,
      anchor: _under(context),
      builder: (_) => _StudioPage(
        selected: selected,
        onPick: (studio) {
          notifier.setStudio(studio);
          if (context.mounted) unawaited(context.refreshData());
        },
      ),
    );

class _StudioPage extends ConsumerStatefulWidget {
  const _StudioPage({required this.selected, required this.onPick});
  final SeerrCompany? selected;
  final ValueChanged<SeerrCompany?> onPick;

  @override
  ConsumerState<_StudioPage> createState() => _StudioPageState();
}

class _StudioPageState extends ConsumerState<_StudioPage> {
  final _query = TextEditingController();
  Timer? _timer;
  List<SeerrCompany>? _found;
  bool _failed = false;

  @override
  void dispose() {
    _timer?.cancel();
    _query.dispose();
    super.dispose();
  }

  void _typed(String text) {
    _timer?.cancel();
    _timer = Timer(AppDurations.filterSettle, () => _search(text.trim()));
  }

  Future<void> _search(String text) async {
    if (text.isEmpty) {
      setState(() => _found = null);
      return;
    }
    List<SeerrCompany>? found;
    try {
      final response =
          await ref.read(seerrApiProvider).searchCompany(query: text);
      if (response.isSuccessful) found = response.body?.results ?? const [];
    } catch (_) {
      // Dit plus bas : la recherche n'a pas abouti.
    }
    // Une autre recherche a pu partir entre-temps.
    if (!mounted || _query.text.trim() != text) return;
    setState(() {
      _failed = found == null;
      _found = found ?? const [];
    });
  }

  void _pick(SeerrCompany? studio) {
    Navigator.of(context).pop();
    widget.onPick(studio);
  }

  KeyEventResult _leaveField(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent ||
        event.logicalKey != LogicalKeyboardKey.arrowDown) {
      return KeyEventResult.ignored;
    }
    FocusManager.instance.primaryFocus
        ?.focusInDirection(TraversalDirection.down);
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final found = _found;
    return PanelPage(
      title: context.localized.studio(1),
      subtitle: widget.selected?.name,
      actions: [
        if (widget.selected != null)
          OutlinedButton(
              onPressed: () => _pick(null),
              child: Text(context.localized.clear)),
      ],
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Theme(
            data: Theme.of(context)
                .copyWith(inputDecorationTheme: AppWindow.fields),
            child: Focus(
              canRequestFocus: false,
              skipTraversal: true,
              onKeyEvent: _leaveField,
              child: TextField(
                controller: _query,
                autofocus: true,
                onChanged: _typed,
                decoration:
                    const InputDecoration(hintText: 'Chercher un studio'),
              ),
            ),
          ),
          if (found != null && found.isEmpty)
            Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Text(
                  _failed
                      ? 'La recherche n\'a pas abouti.'
                      : context.localized.noResults,
                  style: AppWindow.secondary),
            )
          else if (found != null)
            Flexible(
              child: ConstrainedBox(
                constraints:
                    const BoxConstraints(maxHeight: AppPanel.listHeight),
                child: ListView(
                  shrinkWrap: true,
                  padding: const EdgeInsets.only(top: AppSpacing.xs),
                  children: [
                    for (final studio in found)
                      PanelChoice(
                        label: Text(studio.name,
                            maxLines: 1, overflow: TextOverflow.ellipsis),
                        selected: studio.id == widget.selected?.id,
                        onTap: () => _pick(studio),
                      ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
