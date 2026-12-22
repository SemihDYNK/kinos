import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kinos/widgets/shared/glass_button.dart';

import 'package:kinos/models/items/item_shared_models.dart';
import 'package:kinos/providers/user_provider.dart';
import 'package:kinos/screens/details_screens/person_detail_screen.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/util/kinos_image.dart';
import 'package:kinos/util/localization_helper.dart';
import 'package:kinos/util/string_extensions.dart';
import 'package:kinos/util/text_metrics.dart';
import 'package:kinos/widgets/shared/modal_bottom_sheet.dart';

/// Un nom et ce qu'il ouvre.
typedef _Link = ({String name, Future<void> Function() open});

void _openPerson(BuildContext context, Person person) =>
    Navigator.of(context).push(MaterialPageRoute(
        builder: (context) => PersonDetailScreen(person: person)));

/// Casting (grille compacte) et informations techniques, en deux colonnes —
/// 60/40, l'une sous l'autre en dessous de [_narrowBreakpoint].
///
/// La page d'une personne vient de Seerr : sans lui, les noms et les photos
/// ne s'ouvrent pas.
class MediaInfoSection extends ConsumerWidget {
  final List<Person> people;
  final List<({String label, String value})> info;
  final EdgeInsets contentPadding;
  final bool cinematic;

  /// Personnes d'une ligne d'[info] (réalisation, scénario), par libellé :
  /// leurs noms deviennent des liens vers leur page.
  final Map<String, List<Person>> links;

  /// Studios, par libellé, et ce qui ouvre leur page.
  final Map<String, List<Studio>> studios;
  final Future<void> Function(Studio studio)? onStudio;

  const MediaInfoSection({
    required this.people,
    required this.info,
    required this.contentPadding,
    this.cinematic = false,
    this.links = const {},
    this.studios = const {},
    this.onStudio,
    super.key,
  });

  static const _narrowBreakpoint = 720.0;

  Map<String, List<_Link>> _links(BuildContext context,
          {required bool people}) =>
      {
        if (people)
          for (final MapEntry(:key, :value) in links.entries)
            key: [
              for (final person in value)
                (
                  name: person.name,
                  open: () async => _openPerson(context, person)
                )
            ],
        if (onStudio case final open?)
          for (final MapEntry(:key, :value) in studios.entries)
            key: [
              for (final studio in value)
                (name: studio.name, open: () => open(studio))
            ],
      };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (people.isEmpty && info.isEmpty) return const SizedBox.shrink();
    final opens = ref.watch(
        userProvider.select((u) => u?.seerrCredentials?.isConfigured ?? false));

    return Padding(
      padding: contentPadding,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final narrow = constraints.maxWidth < _narrowBreakpoint ||
              people.isEmpty ||
              info.isEmpty;
          final castWidth = narrow
              ? constraints.maxWidth
              : constraints.maxWidth *
                      (cinematic ? AppDetailLayout.castWidthFraction : .6) -
                  AppSpacing.lg;
          final infoWidth = narrow
              ? constraints.maxWidth
              : constraints.maxWidth - castWidth - AppSpacing.lg;

          final cast = _CastGrid(
              people: people,
              width: castWidth,
              showRoles: cinematic,
              opens: opens);
          final panel = _InfoPanel(
              info: info,
              compact: cinematic,
              links: _links(context, people: opens));

          // Un seul groupe de traversal : l'ordre de lecture (grille de
          // casting puis panneau) reste cohérent que les colonnes soient
          // côte à côte ou empilées — le panneau n'a de toute façon aucun
          // élément interactif, seule la grille et son lien "tout voir" le
          // sont.
          return FocusTraversalGroup(
            child: narrow
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      cast,
                      if (info.isNotEmpty) ...[
                        const SizedBox(height: AppSpacing.xl),
                        panel,
                      ],
                    ],
                  )
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(width: castWidth, child: cast),
                      const SizedBox(width: AppSpacing.lg),
                      // Un filet à gauche détache la colonne du casting.
                      SizedBox(
                          width: infoWidth,
                          child: DecoratedBox(
                              decoration: BoxDecoration(
                                  border: Border(
                                      left: BorderSide(
                                          color: AppColors.textPrimary
                                              .withValues(alpha: .12)))),
                              child: Padding(
                                  padding: const EdgeInsets.only(
                                      left: AppSpacing.lg),
                                  child: panel))),
                    ],
                  ),
          );
        },
      ),
    );
  }
}

class _CastGrid extends StatelessWidget {
  final List<Person> people;
  final double width;

  final bool showRoles;
  final bool opens;
  const _CastGrid(
      {required this.people,
      required this.width,
      required this.opens,
      this.showRoles = false});

  static const _tileWidth = 88.0;
  static const _maxRows = 1;

  void _seeAll(BuildContext context) {
    showBottomSheetPill(
      context: context,
      content: (context, scrollController) => ListView.builder(
        controller: scrollController,
        shrinkWrap: true,
        itemCount: people.length,
        itemBuilder: (context, index) {
          final person = people[index];
          return FocusRing(
            // Focalisable même sans page : la liste défile au clavier.
            onActivate: opens ? () => _openPerson(context, person) : null,
            hoverOutline: opens,
            child: ExcludeFocus(
              child: ListTile(
                onTap: opens ? () => _openPerson(context, person) : null,
                leading: ClipRRect(
                  borderRadius: AppRadii.controlBorder,
                  child: SizedBox.square(
                    dimension: 40,
                    child: KinosImage(image: person.image, fit: BoxFit.cover),
                  ),
                ),
                title: Text(person.name,
                    style: Theme.of(context).textTheme.bodyMedium),
                subtitle: person.role.isNotEmpty ? Text(person.role) : null,
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (people.isEmpty) return const SizedBox.shrink();

    final columns = (width / (_tileWidth + AppSpacing.sm)).floor().clamp(2, 6);
    final maxVisible = columns * _maxRows;
    final visible = people.take(maxVisible).toList();
    final truncated = people.length > maxVisible;
    // Vignette carrée + libellé (nom, une ligne) — hauteur dérivée de la
    // largeur de cellule réelle, jamais d'un ratio fixe approximatif (même
    // bug/même remède que `season_episode_section.dart` : un
    // `childAspectRatio` reconverti en pixels par le delegate peut tomber
    // quelques dixièmes de pixel sous ce que le libellé réclame en
    // entier — débordement visible en debug). `mainAxisExtent` ci-dessous
    // fixe ça ; le `ClipRect`/`SizedBox` restent pour une raison distincte
    // (cf. commentaire plus bas) : borner le conteneur à exactement une
    // rangée, `visible` pouvant en théorie déborder de `columns` éléments.
    final gridWidth = showRoles
        ? width
            .clamp(
                0.0,
                columns * AppDetailLayout.castMaxWidth +
                    (columns - 1) * AppSpacing.sm)
            .toDouble()
        : width;
    final cellWidth = (gridWidth - (columns - 1) * AppSpacing.sm) / columns;
    // Hauteur de ligne mesurée réellement (`measuredLineHeight`, pas un
    // repère approximatif) et budget explicite du padding que
    // `FocusRing` retire à son enfant (`FocusRing.contentInset`) —
    // `_CastTile` ci-dessous enrobe son contenu dans un `FocusRing`,
    // l'oublier reproduit le débordement de 0,5 px de
    // `season_episode_section.dart` (masqué ici par le `ClipRect` plus
    // bas, qui existe pour une raison distincte).
    final labelHeight =
        measuredLineHeight(context, Theme.of(context).textTheme.bodySmall);
    final tileHeight = cellWidth +
        AppSpacing.xxs +
        labelHeight * (showRoles ? 3 : 1) +
        FocusRing.boxInset(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          // Le lien « tout voir » suit son titre : à l'extrémité de la
          // colonne, il se lisait comme celui du panneau « Informations »
          // voisin. Aligné sur la ligne de base du titre, qui reste ancré en
          // haut de la ligne comme le titre « Informations ».
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Flexible(
                child: Text(context.localized.castAndCrew,
                    style: Theme.of(context).textTheme.headlineMedium)),
            if (truncated) ...[
              const SizedBox(width: AppSpacing.xs),
              FocusRing(
                borderRadius: AppRadii.controlBorder,
                onActivate: () => _seeAll(context),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.xs, vertical: AppSpacing.xxs),
                  child: Text(
                    'tout voir ›',
                    style: Theme.of(context)
                        .textTheme
                        .bodySmall
                        ?.copyWith(color: AppColors.textPrimary),
                  ),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        // `visible` s'arrête déjà à une rangée (itemCount du GridView ne
        // dépasse jamais `columns`), mais rien n'empêchait un éventuel
        // dépassement de peindre au-delà — un fragment de vignette (visage
        // tronqué) restait visible sous la rangée. Hauteur du conteneur
        // contrainte à exactement une rangée, et ClipRect en dernier
        // rempart pour ce cas précis : rien à voir avec le débordement de
        // mainAxisExtent réglé plus haut, qui n'a plus lieu d'être masqué.
        ClipRect(
          child: SizedBox(
            width: gridWidth,
            height: tileHeight,
            child: GridView.builder(
              padding: EdgeInsets.zero,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: visible.length,
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: columns,
                crossAxisSpacing: AppSpacing.sm,
                mainAxisSpacing: AppSpacing.sm,
                mainAxisExtent: tileHeight,
              ),
              itemBuilder: (context, index) => _CastTile(
                  person: visible[index], showRole: showRoles, opens: opens),
            ),
          ),
        ),
      ],
    );
  }
}

class _CastTile extends StatelessWidget {
  final Person person;

  final bool showRole;
  final bool opens;
  const _CastTile(
      {required this.person, required this.opens, this.showRole = false});

  @override
  Widget build(BuildContext context) {
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: AppRadii.controlBorder,
          child: AspectRatio(
            aspectRatio: 1,
            child: KinosImage(
              image: person.image,
              fit: BoxFit.cover,
              placeHolder: ColoredBox(
                color: AppColors.surfaceHigh,
                child: Center(
                  child: Text(
                    person.name.getInitials(),
                    style: Theme.of(context)
                        .textTheme
                        .bodyMedium
                        ?.copyWith(color: secondaryTextOf(context)),
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.xxs),
        Text(
          person.name,
          maxLines: showRole ? 2 : 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context)
              .textTheme
              .bodySmall
              ?.copyWith(color: AppColors.textPrimary),
        ),
        if (showRole && person.role.isNotEmpty)
          Text(person.role,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall),
      ],
    );
    // Sans page à ouvrir : la même place, ni focus ni survol.
    if (!opens) {
      return Padding(
          padding: EdgeInsets.all(FocusRing.boxInset(context) / 2),
          child: content);
    }
    return FocusRing(
      borderRadius: AppRadii.controlBorder,
      onActivate: () => _openPerson(context, person),
      child: ExcludeFocus(child: content),
    );
  }
}

/// Feuille clé/valeur autonome — même style que le panneau "Informations",
/// pour un sous-ensemble d'informations affiché ailleurs (ex. les infos
/// techniques du fichier, déplacées dans le menu "..." du bandeau).
void showMediaInfoSheet(
  BuildContext context,
  String title,
  List<({String label, String value})> info,
) {
  showBottomSheetPill(
    context: context,
    content: (context, scrollController) => ListView(
      controller: scrollController,
      shrinkWrap: true,
      padding: const EdgeInsets.all(AppSpacing.md),
      children: [
        Text(title, style: Theme.of(context).textTheme.headlineMedium),
        const SizedBox(height: AppSpacing.sm),
        for (final entry in info)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(entry.label, style: Theme.of(context).textTheme.bodySmall),
                Text(
                  entry.value,
                  style: Theme.of(context)
                      .textTheme
                      .bodyMedium
                      ?.copyWith(color: AppColors.textPrimary),
                ),
              ],
            ),
          ),
      ],
    ),
  );
}

class _InfoPanel extends StatelessWidget {
  final List<({String label, String value})> info;

  final bool compact;
  final Map<String, List<_Link>> links;
  const _InfoPanel(
      {required this.info, this.compact = false, this.links = const {}});

  Widget _value(BuildContext context, ({String label, String value}) entry) {
    final style = Theme.of(context)
        .textTheme
        .bodyMedium
        ?.copyWith(color: AppColors.textPrimary);
    final names = links[entry.label];
    if (names == null || names.isEmpty) {
      return Text(entry.value, style: style);
    }
    return Wrap(children: [
      for (final (i, link) in names.indexed)
        Row(mainAxisSize: MainAxisSize.min, children: [
          Flexible(child: _NameLink(link: link, style: style)),
          if (i < names.length - 1) Text(', ', style: style),
        ]),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    if (info.isEmpty) return const SizedBox.shrink();
    // Les libellés sur le fond teinté : lisibles, sous les valeurs.
    final labelStyle = Theme.of(context).textTheme.bodySmall?.copyWith(
        color: AppColors.textPrimary
            .withValues(alpha: AppHeroLayout.secondaryOpacity));

    return LayoutBuilder(builder: (context, constraints) {
      final useColumns = compact &&
          constraints.maxWidth >=
              AppDetailLayout.infoColumnsMinWidth *
                  MediaQuery.textScalerOf(context).scale(1);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Informations',
              style: Theme.of(context).textTheme.headlineMedium),
          const SizedBox(height: AppSpacing.sm),
          for (final entry in info)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: useColumns
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                            width: AppDetailLayout.infoLabelWidth,
                            child: Text(entry.label, style: labelStyle)),
                        const SizedBox(width: AppSpacing.xs),
                        Expanded(child: _value(context, entry)),
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(entry.label, style: labelStyle),
                        _value(context, entry),
                      ],
                    ),
            ),
        ],
      );
    });
  }
}

/// Un nom qui ouvre une page (personne, studio), souligné au survol et au focus.
class _NameLink extends StatefulWidget {
  const _NameLink({required this.link, this.style});
  final _Link link;
  final TextStyle? style;

  @override
  State<_NameLink> createState() => _NameLinkState();
}

class _NameLinkState extends State<_NameLink> {
  bool _active = false;
  bool _opening = false;

  /// Un studio se cherche d'abord : un second clic n'ouvre pas deux pages.
  Future<void> _open() async {
    if (_opening) return;
    _opening = true;
    try {
      await widget.link.open();
    } finally {
      _opening = false;
    }
  }

  @override
  Widget build(BuildContext context) => FocusRing(
        borderRadius: AppRadii.controlBorder,
        onActivate: _open,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => setState(() => _active = true),
          onExit: (_) => setState(() => _active = false),
          child: Text(widget.link.name,
              style: widget.style?.copyWith(
                  decoration: _active ? TextDecoration.underline : null,
                  decorationColor: AppColors.textPrimary)),
        ),
      );
}
