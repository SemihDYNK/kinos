import 'package:flutter/material.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/jellyfin/jellyfin_open_api.enums.swagger.dart';
import 'package:kinos/models/settings/home_row_model.dart';
import 'package:kinos/providers/api_provider.dart';
import 'package:kinos/providers/settings/home_rows_provider.dart';
import 'package:kinos/screens/settings/rows/setting_row.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/widgets/shared/kinos_window.dart';

/// Ajoute une rangée à l'accueil : son type, puis si besoin son genre, son
/// réalisateur, son studio, sa décennie ou sa collection.
Future<void> showAddHomeRow(BuildContext context) =>
    showKinosWindow<void>(context, builder: (_) => const _AddHomeRow());

class _AddHomeRow extends ConsumerStatefulWidget {
  const _AddHomeRow();

  @override
  ConsumerState<_AddHomeRow> createState() => _AddHomeRowState();
}

class _AddHomeRowState extends ConsumerState<_AddHomeRow> {
  HomeRowType? _type;

  void _add(HomeRowType type, {String? label, Map<String, String>? params}) {
    ref.read(homeRowsProvider.notifier).add(
        type: type,
        title: type.defaultTitle(label),
        params: params ?? const {});
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final type = _type;
    return KinosWindow(
      title: type?.label ?? 'Ajouter une rangée',
      scrolls: true,
      onBack: type == null ? null : () => setState(() => _type = null),
      child: type == null
          ? Column(children: [
              for (final value in HomeRowType.values)
                SettingRow(
                  label: value.label,
                  onTap: () => value.needsParam
                      ? setState(() => _type = value)
                      : _add(value),
                ),
            ])
          : _ValuePicker(
              type: type,
              onPicked: (params, label) =>
                  _add(type, label: label, params: params)),
    );
  }
}

class _ValuePicker extends ConsumerStatefulWidget {
  const _ValuePicker({required this.type, required this.onPicked});
  final HomeRowType type;
  final void Function(Map<String, String> params, String label) onPicked;

  @override
  ConsumerState<_ValuePicker> createState() => _ValuePickerState();
}

class _ValuePickerState extends ConsumerState<_ValuePicker> {
  late final Future<List<(String id, String name)>> _options = _load();

  Future<List<(String id, String name)>> _load() async {
    final api = ref.read(jellyApiProvider);
    switch (widget.type) {
      case HomeRowType.genre:
        final response = await api.genresGet(sortBy: [ItemSortBy.sortname]);
        return (response.body?.items ?? [])
            .map((e) => (e.id ?? '', e.name ?? ''))
            .where((e) => e.$1.isNotEmpty)
            .toList();
      case HomeRowType.director:
        final response =
            await api.personsGet(personTypes: const ['Director'], limit: 200);
        return (response.body ?? []).map((e) => (e.id, e.name)).toList();
      case HomeRowType.studio:
        final response = await api.studiosGet(limit: 200);
        return (response.body?.items ?? [])
            .map((e) => (e.id ?? '', e.name ?? ''))
            .where((e) => e.$1.isNotEmpty)
            .toList();
      case HomeRowType.collection:
        final response = await api.usersUserIdItemsGet(
          includeItemTypes: const [BaseItemKind.boxset],
          recursive: true,
          limit: 200,
        );
        return (response.body?.items ?? [])
            .map((e) => (e.id ?? '', e.name ?? ''))
            .where((e) => e.$1.isNotEmpty)
            .toList();
      case HomeRowType.decade:
        final currentDecade = (DateTime.now().year ~/ 10) * 10;
        return [
          for (var d = currentDecade; d >= 1920; d -= 10)
            (d.toString(), '${d}s')
        ];
      case HomeRowType.topRated:
      case HomeRowType.unwatched:
      case HomeRowType.rediscover:
      case HomeRowType.similar:
      case HomeRowType.forYou:
      case HomeRowType.setAside:
      case HomeRowType.tasteSeeds:
      case HomeRowType.catalogWellRated:
      case HomeRowType.catalogNarrowGenres:
      case HomeRowType.catalogDecades:
      case HomeRowType.seerrDiscovery:
      case HomeRowType.seasonal:
      case HomeRowType.thread:
      case HomeRowType.catalogLongFilms:
        return const [];
    }
  }

  Map<String, String> _paramsFor(String id, String name) =>
      switch (widget.type) {
        HomeRowType.genre => {'genreId': id, 'genreName': name},
        HomeRowType.director => {'personId': id, 'personName': name},
        HomeRowType.studio => {'studioId': id, 'studioName': name},
        HomeRowType.collection => {'boxSetId': id, 'boxSetName': name},
        HomeRowType.decade => {'decade': id},
        _ => const {},
      };

  @override
  Widget build(BuildContext context) =>
      FutureBuilder<List<(String id, String name)>>(
        future: _options,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Padding(
              padding: EdgeInsets.symmetric(vertical: AppSpacing.xl),
              child: Center(child: CircularProgressIndicator()),
            );
          }
          final options = snapshot.data ?? const [];
          if (options.isEmpty) {
            return Padding(
              padding: AppSettings.rowPadding,
              child: Text(
                  snapshot.hasError
                      ? "Le serveur n'a pas répondu."
                      : 'Rien à proposer pour le moment.',
                  style: AppWindow.secondary),
            );
          }
          return Column(children: [
            for (final (id, name) in options)
              SettingRow(
                  label: name,
                  onTap: () => widget.onPicked(_paramsFor(id, name), name)),
          ]);
        },
      );
}
