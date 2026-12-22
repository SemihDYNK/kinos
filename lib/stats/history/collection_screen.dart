import 'dart:async';
import 'dart:math' as math;

import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/profiles/servers/server_item_resolver.dart';
import 'package:kinos/models/item_base_model.dart';
import 'package:kinos/providers/user_provider.dart';
import 'package:kinos/screens/shared/focused_outlined_text_field.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/util/adaptive_layout/adaptive_layout.dart';
import 'package:kinos/widgets/shared/frosted_surface.dart';
import 'package:kinos/widgets/shared/scroll_pinned_back_button.dart';

import 'package:kinos/ratings/kinos_ratings.dart';
import '../stats_screen.dart' show statsItemsProvider, viewingEventsProvider;
import 'collection_pile.dart';
import 'seance_cache.dart';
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

/// La pile d'un ticket : sa saison. Un film ou une fin de série restent
/// seuls.
String? collectionPileKey(Seance s) {
  final series = s.event.seriesTitle?.trim().toLowerCase();
  if (s.event.isMovie ||
      series == null ||
      series.isEmpty ||
      s.special == SeanceSpecial.seriesFinale) {
    return null;
  }
  return '$series\n${s.event.season ?? ''}';
}

/// Les cases de la grille, dans l'ordre de [sorted] : un ticket seul, ou la
/// pile des épisodes d'une saison, à la place de son premier ticket. Devant :
/// la fin de saison, sinon le dernier épisode vu.
List<List<T>> collectionPiles<T>(List<T> sorted, Seance Function(T) seanceOf) {
  final cells = <List<T>>[];
  final piles = <String, List<T>>{};
  for (final entry in sorted) {
    final key = collectionPileKey(seanceOf(entry));
    if (key == null) {
      cells.add([entry]);
    } else if (piles[key] case final pile?) {
      pile.add(entry);
    } else {
      cells.add(piles[key] = [entry]);
    }
  }
  int front(T a, T b) {
    final x = seanceOf(a), y = seanceOf(b);
    final finale = (y.special == SeanceSpecial.seasonFinale ? 1 : 0) -
        (x.special == SeanceSpecial.seasonFinale ? 1 : 0);
    return finale != 0 ? finale : y.event.at.compareTo(x.event.at);
  }

  for (final pile in piles.values) {
    final top = ([...pile]..sort(front)).first;
    pile
      ..remove(top)
      ..insert(0, top);
  }
  return cells;
}

/// Tous les tickets du journal, pas seulement ceux de la période affichée :
/// ceux d'un film absent de Jellyfin, trop loin dans l'historique pour la
/// bande, y sont aussi. Les épisodes d'une saison font une pile, qui se déplie
/// sur place. Filtres par matière, lieu et année, recherche par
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

  /// Les séances lues depuis l'ouverture ; les autres viennent du disque
  /// ([seanceCacheProvider]) sans rien demander à personne. Ce qui manque est
  /// lu par paquets, un seul à la fois, pour ménager le serveur.
  final _fresh = <String, CachedSeance>{};

  /// Le paquet en cours, ce qui en est arrivé, et depuis combien de tours.
  var _batch = <String>{};
  final _got = <String>{};
  var _ready = <String, CachedSeance>{};
  var _waited = 0;

  /// Sans réponse : montrées telles quelles, et relues la prochaine fois.
  final _failed = <String, Seance>{};
  final _latest = <String, Seance>{};

  /// Les fiches d'épisodes du paquet, demandées ensemble.
  final _episodes = <String, ItemBaseModel>{};
  Timer? _timer;

  /// La pile ouverte ([collectionPileKey]), sinon la grille entière.
  String? _pile;

  /// Les cases qui reprennent le focus : la pile refermée dans la grille,
  /// le premier ticket de la pile ouverte.
  final _landing = FocusNode(canRequestFocus: false, skipTraversal: true);
  final _pileLanding = FocusNode(canRequestFocus: false, skipTraversal: true);

  /// La case d'où sort la pile ouverte.
  Rect _origin = Rect.zero;
  final _page = GlobalKey();
  final _spread = GlobalKey<PileSpreadState>();
  String? _landingId;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(
        AppHistoryLayout.collectionBatchEvery, (_) => _collect());
  }

  /// Range ce qui est arrivé du paquet, et l'écrit ; passe au suivant quand
  /// tout est là, ou après trop d'attente.
  void _collect() {
    if (!mounted || _batch.isEmpty) return;
    final ready = _ready;
    _ready = {};
    _waited++;
    _got.addAll(ready.keys);
    final done = _got.containsAll(_batch);
    final late = _waited >= AppHistoryLayout.collectionBatchPatience;
    if (ready.isNotEmpty) {
      ref.read(seanceCacheStoreProvider)?.addAll(ready);
    }
    setState(() {
      _fresh.addAll(ready);
      if (done || late) {
        for (final id in _batch) {
          if (!_got.contains(id)) {
            if (_latest[id] case final seance?) _failed[id] = seance;
          }
        }
        _batch = {};
        _got.clear();
        _waited = 0;
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _query.dispose();
    _landing.dispose();
    _pileLanding.dispose();
    super.dispose();
  }

  void _openPile(String key, String firstId, BuildContext cell) {
    final box = cell.findRenderObject() as RenderBox?;
    final page = _page.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || page == null) return;
    setState(() {
      _origin = box.localToGlobal(Offset.zero, ancestor: page) & box.size;
      _pile = key;
      _landingId = firstId;
    });
    _focusIn(_pileLanding);
  }

  /// Les tickets reviennent dans leur case, puis la pile se referme.
  void _closePile() {
    final spread = _spread.currentState;
    if (spread != null) {
      spread.close();
    } else {
      _closedPile();
    }
  }

  void _closedPile() {
    setState(() => _pile = null);
    _focusIn(_landing);
  }

  void _focusIn(FocusNode cell) =>
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) cell.traversalDescendants.firstOrNull?.requestFocus();
      });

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
    final posters = ref.watch(statsItemsProvider(allIds));
    final chosenNow = ref.watch(seanceVenuesProvider);
    final cache = ref.watch(seanceCacheProvider);
    final seerr = ref.watch(
        userProvider.select((u) => u?.seerrCredentials?.isConfigured ?? false));
    final ratings = ref.watch(kinosRatingsProvider);
    final byId = <String, ItemBaseModel>{
      ..._episodes,
      for (final p in posters.valueOrNull ?? const <ItemBaseModel>[]) p.id: p
    };
    final chosen = chosenNow.valueOrNull ?? const {};
    final all = events == null
        ? const <Seance>[]
        : watchSeances(ref, events, items: byId);
    final serials = seanceSerials(all);
    // Avant les lieux, le cache et les films, tout serait à relire.
    final known = chosenNow.hasValue && cache.hasValue && !posters.isLoading;

    // Ce qui est déjà su, et ce qui reste à lire : l'inconnu d'abord, puis
    // ce qui a pu changer.
    final entries = <String, CachedSeance>{};
    final unread = <Seance>[];
    final stale = <Seance>[];
    final now = DateTime.now();
    if (known) {
      for (final s in all) {
        final entry = _fresh[s.id] ?? cache.requireValue[s.id];
        if (entry != null) entries[s.id] = entry;
        if (_failed.containsKey(s.id)) continue;
        if (entry == null ||
            entry.fingerprint !=
                seanceFingerprint(s, chosen: chosen[s.id], seerr: seerr)) {
          unread.add(s);
        } else if (!_fresh.containsKey(s.id) && entry.expired(now)) {
          stale.add(s);
        }
      }
    }
    if (_batch.isEmpty) {
      _batch = {
        for (final s
            in unread.followedBy(stale).take(AppHistoryLayout.collectionBatch))
          s.id
      };
    }

    // Les épisodes du paquet en une seule demande, avant de les lire un à un.
    final batch = [
      for (final s in all)
        if (_batch.contains(s.id)) s
    ];
    final episodeIds = [
      for (final s in batch)
        if (!s.event.isMovie)
          if (resolver.knownId(s.event) case final id?)
            if (!byId.containsKey(id)) id
    ]..sort();
    for (final s in batch) {
      _latest[s.id] ??= s;
    }
    var fetched = true;
    if (episodeIds.isNotEmpty) {
      final answer = ref.watch(statsItemsProvider(episodeIds.join(',')));
      fetched = answer.hasValue;
      for (final item in answer.valueOrNull ?? const <ItemBaseModel>[]) {
        _episodes[item.id] = item;
        byId[item.id] = item;
      }
    }
    final live = <String, Seance>{};
    if (fetched) {
      for (final s in batch) {
        if (_got.contains(s.id)) continue;
        final read = watchCollectionSeance(ref, s, items: byId, chosen: chosen);
        live[s.id] = _latest[s.id] = read.seance;
        if (read.settled) {
          _ready[s.id] = CachedSeance(
            fingerprint:
                seanceFingerprint(s, chosen: chosen[s.id], seerr: seerr),
            venue: read.seance.venue,
            special: read.seance.special,
            detail: read.seance.specialDetail,
            release: read.seance.release,
            runtime: read.seance.runtimeMinutes,
            ratingIdentity: read.ratingIdentity,
            open: read.open,
            readAt: now,
          );
        }
      }
    }
    final pairs = [
      for (final s in all)
        if (entries[s.id] case final entry?)
          (
            seance: s,
            resolved: entry.apply(s,
                chosen: chosen[s.id],
                onPlex: resolver.seenOnPlex(s.event),
                rating: ratings[entry.ratingIdentity]?.value)
          )
        else if (live[s.id] ?? _failed[s.id] case final resolved?)
          (seance: s, resolved: resolved)
    ];
    final upTo = pairs.length;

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
      if (s.event.knowsYear) years.add(s.event.at.year);
    }
    final yearList = years.toList()..sort((a, b) => b.compareTo(a));

    final needle = _fold(_query.text.trim());
    final shown = [
      for (final p in pairs)
        if (_matchesMaterial(p.resolved) &&
            _where.accepts(p.resolved) &&
            _kind.accepts(p.resolved) &&
            (_year == 0 ||
                p.resolved.event.knowsYear &&
                    p.resolved.event.at.year == _year) &&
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
    final opened = _pile == null
        ? null
        : [
            for (final p in shown)
              if (collectionPileKey(p.resolved) == _pile) p
          ];
    // Une pile vidée (journal relu) rend la grille.
    final inPile = opened != null && opened.isNotEmpty;
    final cells = collectionPiles(shown, (p) => p.resolved);

    void open(List<({Seance seance, Seance resolved})> tickets, String id) {
      final originals = [for (final p in tickets) p.seance];
      showSeanceShare(context,
          seances: originals,
          index: originals.indexWhere((s) => s.id == id),
          items: byId,
          serials: serials);
    }

    // Les fiches des épisodes à l'écran (et de la pile ouverte), par paquets :
    // lus du disque, leurs tickets les demanderaient sinon une par une.
    String? episodeId(Seance s) =>
        s.event.isMovie ? null : resolver.knownId(s.event);
    final wanted = [
      for (final p in [
        for (final pile in cells) ...pile.take(3),
        if (inPile) ...opened.skip(3),
      ])
        if (episodeId(p.seance) case final id?)
          if (!byId.containsKey(id)) id
    ];
    final pending = <String>{};
    for (var i = 0; i < wanted.length; i += 100) {
      final chunk = wanted.sublist(i, math.min(i + 100, wanted.length));
      final answer = ref.watch(statsItemsProvider(chunk.join(',')));
      for (final item in answer.valueOrNull ?? const <ItemBaseModel>[]) {
        _episodes[item.id] = item;
        byId[item.id] = item;
      }
      if (!answer.hasValue && !answer.hasError) pending.addAll(chunk);
    }
    bool waiting(Seance s) => pending.contains(episodeId(s));

    Widget ticket(Seance seance,
            {required VoidCallback onOpen,
            bool cover = false,
            String? label}) =>
        SeanceTile(
          key: ValueKey(seance.id),
          seance: seance,
          serial: serials[seance.id],
          items: byId,
          chosen: chosen,
          seasonCover: cover,
          openLabel: label ?? 'Ouvrir et partager le ticket',
          onOpen: onOpen,
        );

    Widget chip(String label, bool selected, VoidCallback onTap) =>
        HistoryFilterChip(label,
            selected: selected, onTap: () => setState(onTap));

    final meta = AppTypography.meta.copyWith(color: AppColors.textSecondary);

    Widget header(String title, String count) => SliverPadding(
          padding: padding.copyWith(top: top + AppSpacing.xl),
          sliver: SliverToBoxAdapter(
            child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              // La place du bouton retour, posé par ScrollPinnedBackButton.
              const SizedBox(width: backButtonSlot),
              const SizedBox(width: AppSpacing.sm),
              Flexible(
                child: Text(title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: text.displaySmall),
              ),
              const SizedBox(width: AppSpacing.md),
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.xs),
                child: Text(count, style: meta),
              ),
            ]),
          ),
        );

    Widget grid(int count, Widget Function(int) cell) => SliverPadding(
          padding: padding.copyWith(top: AppSpacing.lg, bottom: AppSpacing.xxl),
          sliver: SliverGrid.builder(
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: AppHistoryLayout.collectionCell,
              mainAxisSpacing: AppSpacing.lg,
              crossAxisSpacing: AppSpacing.md,
              childAspectRatio:
                  AppHistoryLayout.ticketWidth / AppHistoryLayout.ticketHeight,
            ),
            itemCount: count,
            itemBuilder: (context, i) => cell(i),
          ),
        );

    Widget sized(Widget child) => FittedBox(
          fit: BoxFit.contain,
          child: SizedBox(
            width: AppHistoryLayout.ticketWidth,
            height: AppHistoryLayout.ticketHeight,
            child: child,
          ),
        );

    Widget page(List<Widget> slivers) => ScrollPinnedBackButton(
          restLeft: padding.left,
          restTop: top + AppSpacing.xl,
          child: CustomScrollView(slivers: slivers),
        );

    Widget gridCell(int i) {
      final pile = cells[i];
      final front = pile.first.seance;
      if (pile.take(3).any((p) => waiting(p.seance))) {
        return const SizedBox.shrink();
      }
      if (pile.length == 1) {
        final cell = sized(ticket(front, onOpen: () => open(shown, front.id)));
        return front.id == _landingId
            ? Focus(focusNode: _landing, child: cell)
            : cell;
      }
      final key = collectionPileKey(pile.first.resolved)!;
      return Builder(builder: (context) {
        final cell = sized(_PileCell(
          count: pile.length,
          behind: [
            for (final p in pile.skip(1).take(2))
              ticket(p.seance, cover: true, onOpen: () {}),
          ],
          child: ticket(front,
              cover: true,
              label: 'Ouvrir la pile',
              onOpen: () => _openPile(key, front.id, context)),
        ));
        return Visibility(
          visible: !inPile || key != _pile,
          maintainSize: true,
          maintainState: true,
          maintainAnimation: true,
          child: front.id == _landingId
              ? Focus(focusNode: _landing, child: cell)
              : cell,
        );
      });
    }

    // La grille reste en place sous la pile ouverte, floutée.
    final collection = page([
      header(
          'Collection',
          upTo < all.length
              ? 'Lecture des séances… $upTo / ${all.length}'
              : '${shown.length} '
                  '${shown.length > 1 ? 'tickets' : 'ticket'}'
                  '${shown.length == all.length ? '' : ' sur ${all.length}'}'),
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
                chip('5/5 · $fives', _material == CollectionMaterial.five,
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
        grid(cells.length, gridCell),
    ]);

    Widget spread(List<({Seance seance, Seance resolved})> tickets) {
      final event = tickets.first.resolved.event;
      final series = event.seriesTitle ?? event.title;
      return PileSpread(
        key: _spread,
        origin: _origin,
        title:
            event.season == null ? series : '$series · Saison ${event.season}',
        count: '${tickets.length} '
            '${tickets.length > 1 ? 'tickets' : 'ticket'}',
        padding: padding.copyWith(top: top),
        itemCount: tickets.length,
        onClosed: _closedPile,
        itemBuilder: (context, i) {
          final seance = tickets[i].seance;
          if (waiting(seance)) return const SizedBox.shrink();
          final number = seance.event.episode;
          final cell = sized(Stack(fit: StackFit.expand, children: [
            ticket(seance, cover: true, onOpen: () => open(tickets, seance.id)),
            // Même affiche pour toute la saison : le numéro les distingue.
            if (number != null) _Badge('Épisode $number'),
          ]));
          return i == 0 ? Focus(focusNode: _pileLanding, child: cell) : cell;
        },
      );
    }

    return PopScope(
      // Retour (souris, routeur) : la pile d'abord.
      canPop: !inPile,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) _closePile();
      },
      child: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.escape): () => _typing
              ? FocusManager.instance.primaryFocus?.unfocus()
              : inPile
                  ? _closePile()
                  : context.router.maybePop(),
        },
        child: Focus(
          autofocus: true,
          child: Scaffold(
            backgroundColor: AppColors.background,
            body: Stack(key: _page, fit: StackFit.expand, children: [
              HeroMode(
                enabled: !inPile,
                child: ExcludeFocus(excluding: inPile, child: collection),
              ),
              if (inPile) spread(opened),
            ]),
          ),
        ),
      ),
    );
  }
}

/// La pile d'une saison : les tranches de deux tickets dépassent au-dessus
/// de celui de devant, qui porte le nombre d'épisodes. Rien ne sort de la
/// case sur les côtés, ni ne se voit dans les encoches.
class _PileCell extends StatelessWidget {
  const _PileCell(
      {required this.count, required this.behind, required this.child});
  final int count;
  final List<Widget> behind;
  final Widget child;

  @override
  Widget build(BuildContext context) =>
      Stack(clipBehavior: Clip.none, fit: StackFit.expand, children: [
        // Le plus loin d'abord.
        for (var i = behind.length; i > 0; i--)
          ClipRect(
            clipper: const _AboveFront(),
            child: Transform.translate(
              offset: Offset(0, -AppHistoryLayout.deckLift * i),
              child: Transform.scale(
                scale: 1 - AppHistoryLayout.deckShrink * i,
                alignment: Alignment.topCenter,
                child: ExcludeFocus(
                    child: ExcludeSemantics(
                        child: IgnorePointer(child: behind[i - 1]))),
              ),
            ),
          ),
        child,
        _Badge('$count épisodes'),
      ]);
}

/// Ce qui dépasse au-dessus du ticket de devant (ses coins arrondis compris).
class _AboveFront extends CustomClipper<Rect> {
  const _AboveFront();

  @override
  Rect getClip(Size size) =>
      Rect.fromLTRB(0, -size.height, size.width, AppHistoryLayout.radius);

  @override
  bool shouldReclip(_AboveFront old) => false;
}

/// Un mot dans le coin haut droit d'un ticket.
class _Badge extends StatelessWidget {
  const _Badge(this.label);
  final String label;

  @override
  Widget build(BuildContext context) => Positioned(
        top: AppSpacing.sm,
        right: AppSpacing.sm,
        child: IgnorePointer(
          child: FrostedSurface(
            color: AppNavigation.surface,
            borderRadius: AppMaterial.pill,
            child: Padding(
              padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm, vertical: AppSpacing.xxs),
              child: Text(label,
                  style: AppTypography.meta
                      .copyWith(color: AppColors.textPrimary)),
            ),
          ),
        ),
      );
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
