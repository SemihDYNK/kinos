import 'package:kinos/widgets/shared/pill_face.dart';
import 'package:kinos/widgets/shared/glass_button.dart';
import 'package:flutter/material.dart';

import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/widgets/shared/anchored_popover.dart';

/// Sélecteur sobre "Libellé · valeur" qui ouvre une liste de choix — jamais
/// une pastille remplie (cf. CLAUDE.md, pas de couleur d'accent
/// décorative). Ouvre un [AnchoredPopover] ancré sur lui-même plutôt qu'une
/// feuille modale pleine largeur : un choix parmi une liste courte ne
/// justifie pas ce poids. Partagé par [MediaStreamSelectors] (version,
/// piste audio, sous-titres), le sélecteur de saison de la fiche série et
/// son équivalent Arr : même composant, même interaction, où qu'un choix
/// parmi une liste courte soit nécessaire.
class LabeledSelector extends StatefulWidget {
  final String label;
  final String value;
  final List<
      ({
        String label,
        bool selected,
        VoidCallback onSelect,
        Widget? subtitle
      })> options;

  const LabeledSelector({
    required this.label,
    required this.value,
    required this.options,
    this.pill = false,
    super.key,
  });

  /// Un bouton de verre à lui seul, dans une ligne de boutons ; sinon un
  /// texte à poser dans un panneau.
  final bool pill;

  @override
  State<LabeledSelector> createState() => _LabeledSelectorState();
}

class _LabeledSelectorState extends State<LabeledSelector> {
  final _controller = AnchoredPopoverController();
  bool _hovered = false;

  /// La même face que « Noter » : elle passe au blanc sous le focus clavier.
  Widget _pill() => FocusRing(
        borderRadius: AppMaterial.pill,
        hoverOutline: false,
        onActivate: _controller.toggle,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => setState(() => _hovered = true),
          onExit: (_) => setState(() => _hovered = false),
          child: Builder(
              builder: (context) => DecoratedBox(
                    decoration: BoxDecoration(
                        borderRadius: AppMaterial.pill,
                        color: AppColors.scrim
                            .withValues(alpha: AppDetailLayout.trackPillScrim)),
                    child: glassButtonBackground(
                        context,
                        {if (_hovered) WidgetState.hovered},
                        SizedBox(
                          height: AppDetailLayout.ratingButtonHeight,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                                horizontal: AppSpacing.md),
                            child: Builder(builder: (context) {
                              final ink = PillFace.focusedOf(context)
                                  ? AppColors.background
                                  : AppColors.textPrimary;
                              final style =
                                  Theme.of(context).textTheme.labelLarge;
                              return Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text('${widget.label}  ',
                                        style: style?.copyWith(
                                            color: ink.withValues(
                                                alpha: AppHeroLayout
                                                    .secondaryOpacity),
                                            fontWeight: FontWeight.w400)),
                                    Flexible(
                                        child: Text(widget.value,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style:
                                                style?.copyWith(color: ink))),
                                  ]);
                            }),
                          ),
                        )),
                  )),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return AnchoredPopover(
      controller: _controller,
      preferredDirection: AxisDirection.down,
      popoverBuilder: (context, close) => PopoverOptionList(
        onSelected: close,
        options: widget.options
            .map((option) => PopoverOption(
                  content: option.subtitle == null
                      ? Text(option.label)
                      : Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(option.label),
                            option.subtitle!,
                          ],
                        ),
                  selected: option.selected,
                  onSelect: option.onSelect,
                ))
            .toList(),
      ),
      child: widget.pill
          ? _pill()
          : FocusRing(
              borderRadius: AppRadii.controlBorder,
              onActivate: _controller.toggle,
              child: ExcludeFocus(
                child: InkWell(
                  borderRadius: AppRadii.controlBorder,
                  onTap: _controller.toggle,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.xs, vertical: AppSpacing.xxs),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (widget.label.isNotEmpty)
                          Text(
                            '${widget.label} · ',
                            style: Theme.of(context)
                                .textTheme
                                .bodyMedium
                                ?.copyWith(
                                    color: AppColors.textPrimary.withValues(
                                        alpha: AppHeroLayout.secondaryOpacity)),
                          ),
                        // Flexible + ellipsis : sans borne, une valeur longue (un
                        // chemin de dossier racine...) déborde du Row plutôt que
                        // de respecter la largeur réellement disponible — ce
                        // déclencheur vit parfois dans un conteneur étroit (une
                        // boîte de dialogue d'édition, par exemple).
                        Flexible(
                          child: Text(
                            widget.value,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context)
                                .textTheme
                                .bodyMedium
                                ?.copyWith(color: AppColors.textPrimary),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.xxs),
                        const Icon(Icons.keyboard_arrow_down_rounded,
                            size: 18, color: AppColors.textSecondary),
                      ],
                    ),
                  ),
                ),
              ),
            ),
    );
  }
}
