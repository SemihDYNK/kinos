import 'dart:async';
import 'dart:math' as math;

import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/profiles/servers/server_item_resolver.dart';
import 'package:kinos/models/item_base_model.dart';
import 'package:kinos/screens/shared/focused_outlined_text_field.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/util/adaptive_layout/adaptive_layout.dart';
import 'package:kinos/widgets/shared/frosted_surface.dart';
import 'package:kinos/widgets/shared/scroll_pinned_back_button.dart';

import '../stats_screen.dart' show statsItemsProvider, viewingEventsProvider;
import 'history_model.dart';
import 'history_providers.dart';
import 'history_section.dart';
import 'history_share.dart';
import 'history_ticket.dart';

/// Comment la collection se range.
enum CollectionSort {
  recent('Plus récents'),
  oldest('Plus anciens'),
  rarity('Rareté'),
  rating('Mieux notés');

  const CollectionSort(this.label);
  final String label;
}

/// Où la séance a eu lieu : « Tous » ou un lieu.
enum CollectionWhere {
  all('Tous'),
  home('À la maison'),
  cinema('Au cinéma'),
  elsewhere('Ailleurs');

  const CollectionWhere(this.label);
  final String label;

  bool accepts(Seance s) => switch (this) {
        all => true,
        home => s.venue == SeanceVenue.home,
        cinema => s.venue == SeanceVenue.cinema,
        elsewhere => s.venue == SeanceVenue.elsewhere,
      };
}

/// La matière d'un ticket, en filtre : une des séances spéciales, le 5/5
/// (un modificateur, pas une matière), ou aucune.
enum CollectionMaterial { all, special, five, plain }

/// Le rang de rareté d'une séance : la matière la plus rare d'abord (l'ordre
/// de [SeanceSpecial]), le 5/5 devant les autres à matière égale.
int collectionRank(Seance s) =>
    (s.special?.index ?? SeanceSpecial.values.length) * 2 +
    (s.rating == 10 ? 0 : 1);

/// Tous les tickets du journal, pas seulement ceux de la période affichée :
/// ceux d'un film absent de Jellyfin, trop loin dans l'historique pour la
/// bande, y sont aussi. Filtres par matière, lieu et année, recherche par
/// titre, tri par date, par rareté ou par note.
@RoutePage()
class CollectionScreen extends ConsumerStatefulWidget {
  const CollectionScreen({super.key});

  @override
  ConsumerState<CollectionScreen> createState() => _CollectionScreenState();
}

class _CollectionScreenState extends ConsumerState<CollectionScreen> {
  final _query = TextEditingController();
  var _typing = false;
  var _sort = CollectionSort.recent;
  var _where = CollectionWhere.all;
  var _material = CollectionMaterial.all;
  var _kind = HistoryFilter.all;
  SeanceSpecial? _special;
  int _year = 0;

  /// Combien de séances sont lues (lieu et matière affinés par la sortie en
  /// salle) : le nombre grandit par paquets, pour que la page n'interroge
  /// pas tout le serveur d'un coup.
  var _read = AppHistoryLayout.collectionBatch;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(AppHistoryLayout.collectionBatchEvery, (_) {
      if (mounted) {
        setState(() => _read += AppHistoryLayout.collectionBatch);
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _query.dispose();
    super.dispose();
  }

  bool _matchesMaterial(Seance s) => switch (_material) {
        CollectionMaterial.all => true,
        CollectionMaterial.special => s.special == _special,
        CollectionMaterial.five => s.rating == 10,
        CollectionMaterial.plain => s.special == null,
      };

  String _fold(String text) => text.toLowerCase();

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final padding = AdaptiveLayout.adaptivePadding(context,
        horizontalPadding: AppSpacing.screenPadding);
    // Plein cadre sous la capsule du haut : la page se range elle-même.
    final top =
        MediaQuery.paddingOf(context).top + AppTopNavigation.contentInset;
    final events = ref.watch(viewingEventsProvider).valueOrNull;
    final resolver = ref.watch(serverItemResolverProvider);
    final allIds = events == null
        ? ''
        : ({
            for (final e in events)
              if (e.isMovie)
                if (resolver.knownId(e) case final id?) id
          }.toList()
              ..sort())
            .join(',');
    final posters =
        ref.watch(statsItemsProvider(allIds)).valueOrNull ?? const [];
    final byId = <String, ItemBaseModel>{for (final p in posters) p.id: p};
    final chosen = ref.watch(seanceVenuesProvider).valueOrNull ?? const {};
    final all = events == null
        ? const <Seance>[]
        : watchSeances(ref, events, items: byId);
    final serials = seanceSerials(all);
    final upTo = math.min(_read, all.length);
    final pairs = [
      for (var i = 0; i < upTo; i++)
        (
          seance: all[i],
          resolved:
              watchResolvedSeance(ref, all[i], items: byId, chosen: chosen)
        ),
    ];

    // Ce qui est là : les matières et les années présentes, avec leur compte.
    final counts = <SeanceSpecial, int>{};
    var fives = 0;
    var plain = 0;
    final years = <int>{};
    for (final p in pairs) {
      final s = p.resolved;
      if (s.special case final special?) {
        counts[special] = (counts[special] ?? 0) + 1;
      } else {
        plain++;
      }
      if (s.rating == 10) fives++;
      years.add(s.event.at.year);
    }
    final yearList = years.toList()..sort((a, b) => b.compareTo(a));

    final needle = _fold(_query.text.trim());
    final shown = [
      for (final p in pairs)
        if (_matchesMaterial(p.resolved) &&
            _where.accepts(p.resolved) &&
            _kind.accepts(p.resolved) &&
            (_year == 0 || p.resolved.event.at.year == _year) &&
            (needle.isEmpty ||
                _fold('${seanceTitle(p.resolved.event)} '
                        '${p.resolved.event.year ?? ''}')
                    .contains(needle)))
          p
    ];
    int byDate(Seance a, Seance b) => b.event.at.compareTo(a.event.at);
    shown.sort((a, b) {
      final x = a.resolved, y = b.resolved;
      return switch (_sort) {
        CollectionSort.recent => byDate(x, y),
        CollectionSort.oldest => byDate(y, x),
        CollectionSort.rarity => collectionRank(x) != collectionRank(y)
            ? collectionRank(x).compareTo(collectionRank(y))
            : byDate(x, y),
        CollectionSort.rating => (y.rating ?? -1) != (x.rating ?? -1)
            ? (y.rating ?? -1).compareTo(x.rating ?? -1)
            : byDate(x, y),
      };
    });
    final originals = [for (final p in shown) p.seance];

    void open(int index) => showSeanceShare(context,
        seances: originals, index: index, items: byId, serials: serials);

    Widget chip(String label, bool selected, VoidCallback onTap) =>
        HistoryFilterChip(label,
            selected: selected, onTap: () => setState(onTap));

    final meta = AppTypography.meta.copyWith(color: AppColors.textSecondary);
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): () => _typing
            ? FocusManager.instance.primaryFocus?.unfocus()
            : context.router.maybePop(),
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          backgroundColor: AppColors.background,
          body: ScrollPinnedBackButton(
            restLeft: padding.left,
            restTop: top + AppSpacing.xl,
            child: CustomScrollView(slivers: [
              SliverPadding(
                padding: padding.copyWith(top: top + AppSpacing.xl),
                sliver: SliverToBoxAdapter(
                  child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        // La place du bouton retour, posé par ScrollPinnedBackButton.
                        const SizedBox(width: backButtonSlot),
                        const SizedBox(width: AppSpacing.sm),
                        Text('Collection', style: text.displaySmall),
                        const SizedBox(width: AppSpacing.md),
                        Padding(
                          padding: const EdgeInsets.only(bottom: AppSpacing.xs),
                          child: Text(
                              upTo < all.length
                                  ? 'Lecture des séances… $upTo / ${all.length}'
                                  : '${shown.length} '
                                      '${shown.length > 1 ? 'tickets' : 'ticket'}'
                                      '${shown.length == all.length ? '' : ' sur ${all.length}'}',
                              style: meta),
                        ),
                      ]),
                ),
              ),
              SliverPadding(
                padding: padding.copyWith(top: AppSpacing.md),
                sliver: SliverToBoxAdapter(
                  child: Wrap(
                    spacing: AppSpacing.sm,
                    runSpacing: AppSpacing.sm,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      SizedBox(
                        width: AppHistoryLayout.collectionSearchWidth,
                        child: FocusedOutlinedTextField(
                          label: 'Rechercher un ticket',
                          controller: _query,
                          onChanged: (_) => setState(() {}),
                          onFocus: (focused) => _typing = focused,
                        ),
                      ),
                      _MenuChip<CollectionSort>(
                          title: 'Tri',
                          value: _sort,
                          options: [
                            for (final v in CollectionSort.values) (v.label, v)
                          ],
                          onPicked: (v) => setState(() => _sort = v)),
                      _MenuChip<HistoryFilter>(
                          title: 'Type',
                          value: _kind,
                          options: [
                            for (final v in HistoryFilter.values)
                              if (v != HistoryFilter.away) (v.label, v)
                          ],
                          onPicked: (v) => setState(() => _kind = v)),
                      _MenuChip<int>(
                          title: 'Année',
                          value: _year,
                          options: [
                            ('Toutes', 0),
                            for (final y in yearList) ('$y', y),
                          ],
                          onPicked: (v) => setState(() => _year = v)),
                      _MenuChip<CollectionWhere>(
                          title: 'Lieu',
                          value: _where,
                          options: [
                            for (final v in CollectionWhere.values) (v.label, v)
                          ],
                          onPicked: (v) => setState(() => _where = v)),
                    ],
                  ),
                ),
              ),
              SliverPadding(
                padding: padding.copyWith(top: AppSpacing.sm),
                sliver: SliverToBoxAdapter(
                  child: Wrap(
                    spacing: AppSpacing.xxs,
                    runSpacing: AppSpacing.xxs,
                    children: [
                      chip('Tout', _material == CollectionMaterial.all,
                          () => _material = CollectionMaterial.all),
                      for (final special in SeanceSpecial.values)
                        if ((counts[special] ?? 0) > 0)
                          chip(
                              '${special.label} · ${counts[special]}',
                              _material == CollectionMaterial.special &&
                                  _special == special, () {
                            _material = CollectionMaterial.special;
                            _special = special;
                          }),
                      if (fives > 0)
                        chip(
                            '5/5 · $fives',
                            _material == CollectionMaterial.five,
                            () => _material = CollectionMaterial.five),
                      if (plain > 0)
                        chip(
                            'Sans matière · $plain',
                            _material == CollectionMaterial.plain,
                            () => _material = CollectionMaterial.plain),
                    ],
                  ),
                ),
              ),
              if (events == null)
                const SliverFillRemaining(
                    hasScrollBody: false,
                    child: Center(child: CircularProgressIndicator()))
              else if (shown.isEmpty)
                SliverPadding(
                  padding: padding.copyWith(top: AppSpacing.xl),
                  sliver: SliverToBoxAdapter(
                      child: Text(
                          all.isEmpty
                              ? 'Aucune séance dans le journal.'
                              : upTo < all.length
                                  ? 'Les séances se lisent encore…'
                                  : 'Aucun ticket pour ces filtres.',
                          style: meta)),
                )
              else
                SliverPadding(
                  padding: padding.copyWith(
                      top: AppSpacing.lg, bottom: AppSpacing.xxl),
                  sliver: SliverGrid.builder(
                    gridDelegate:
                        const SliverGridDelegateWithMaxCrossAxisExtent(
                      maxCrossAxisExtent: AppHistoryLayout.collectionCell,
                      mainAxisSpacing: AppSpacing.lg,
                      crossAxisSpacing: AppSpacing.md,
                      childAspectRatio: AppHistoryLayout.ticketWidth /
                          AppHistoryLayout.ticketHeight,
                    ),
                    itemCount: shown.length,
                    itemBuilder: (context, i) {
                      final seance = shown[i].seance;
                      return FittedBox(
                        fit: BoxFit.contain,
                        child: SizedBox(
                          width: AppHistoryLayout.ticketWidth,
                          height: AppHistoryLayout.ticketHeight,
                          child: SeanceTile(
                            key: ValueKey(seance.id),
                            seance: seance,
                            serial: serials[seance.id],
                            items: byId,
                            chosen: chosen,
                            onOpen: () => open(i),
                          ),
                        ),
                      );
                    },
                  ),
                ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Un réglage qui s'ouvre en menu : « Tri · Plus récents ».
class _MenuChip<T extends Object> extends StatelessWidget {
  const _MenuChip(
      {required this.title,
      required this.value,
      required this.options,
      required this.onPicked});
  final String title;
  final T value;
  final List<(String, T)> options;
  final ValueChanged<T> onPicked;

  Future<void> _open(BuildContext context) async {
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    final at = box.localToGlobal(Offset(0, box.size.height));
    final picked = await showGlassMenu<T>(
      context: context,
      position: RelativeRect.fromLTRB(at.dx, at.dy, at.dx, at.dy),
      constraints: const BoxConstraints(
          minWidth: AppMenu.minWidth, maxWidth: AppMenu.maxWidth),
      items: [
        for (final (label, v) in options)
          PopupMenuItem<T>(
            value: v,
            child: Row(children: [
              SizedBox(
                  width: AppSpacing.lg,
                  child: v == value
                      ? const Icon(Icons.check_rounded, size: AppSpacing.md)
                      : null),
              Expanded(child: Text(label)),
            ]),
          ),
      ],
    );
    if (picked != null) onPicked(picked);
  }

  @override
  Widget build(BuildContext context) {
    final label = options.where((o) => o.$2 == value).firstOrNull?.$1 ?? '';
    return Semantics(
      button: true,
      label: '$title : $label',
      child: FocusRing(
        borderRadius: AppRadii.controlBorder,
        onActivate: () => _open(context),
        child: InkWell(
          borderRadius: AppRadii.controlBorder,
          onTap: () => _open(context),
          child: DecoratedBox(
            decoration: BoxDecoration(
              border: Border.all(color: AppColors.borderStrong),
              borderRadius: AppRadii.controlBorder,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm, vertical: AppSpacing.xxs),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Text('$title · ',
                    style: AppTypography.meta
                        .copyWith(color: AppColors.textSecondary)),
                Text(label,
                    style: AppTypography.meta
                        .copyWith(color: AppColors.textPrimary)),
                const SizedBox(width: AppSpacing.xxs),
                const Icon(Icons.expand_more_rounded,
                    size: AppSpacing.md, color: AppColors.textSecondary),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
