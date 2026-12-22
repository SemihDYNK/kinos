import 'package:flutter/material.dart';
import 'package:kinos/theme/app_theme.dart';

/// Le synopsis d'un film ou d'un épisode, et ce qui le suit dans le bandeau.
class MovieHeroContent extends StatelessWidget {
  const MovieHeroContent({required this.summary, this.footer, super.key});
  final String summary;

  /// Sous le synopsis, toujours dans le bandeau (ex. notes des amis).
  final Widget? footer;

  @override
  Widget build(BuildContext context) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (summary.isNotEmpty)
            ConstrainedBox(
                constraints: const BoxConstraints(
                    maxWidth: AppDetailLayout.movieSynopsisWidth),
                child: ExpandableSynopsis(summary)),
          if (footer case final footer?) ...[
            const SizedBox(height: AppSpacing.md),
            footer,
          ],
        ],
      );
}

/// Synopsis replié à [AppDetailLayout.synopsisCollapsedLines] lignes, avec
/// « Voir plus » quand il dépasse ; le dépliage s'anime.
class ExpandableSynopsis extends StatefulWidget {
  const ExpandableSynopsis(this.text,
      {this.lines = AppDetailLayout.synopsisCollapsedLines, super.key});
  final String text;

  /// Les lignes montrées avant « Voir plus ».
  final int lines;

  @override
  State<ExpandableSynopsis> createState() => _ExpandableSynopsisState();
}

class _ExpandableSynopsisState extends State<ExpandableSynopsis> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context)
        .textTheme
        .bodyMedium
        ?.copyWith(color: AppColors.textPrimary);
    return LayoutBuilder(builder: (context, constraints) {
      final painter = TextPainter(
        text: TextSpan(text: widget.text, style: style),
        maxLines: widget.lines,
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
      )..layout(maxWidth: constraints.maxWidth);
      final overflows = painter.didExceedMaxLines;
      painter.dispose();
      // Points de suspension seulement une fois replié : sans limite de
      // lignes, Flutter tronquerait sinon dès la première ligne.
      final folded = overflows && !_expanded;
      final text = Text(widget.text,
          style: style,
          maxLines: folded ? widget.lines : null,
          overflow: folded ? TextOverflow.ellipsis : null);
      if (!overflows) return text;
      // Jamais d'AnimatedSize à durée nulle : sans mouvement, pas
      // d'animation (cf. AppMotion).
      final animated = AppMotion.enabled(context)
          ? AnimatedSize(
              duration: AppDurations.unroll,
              curve: AppMotion.easeOut,
              alignment: Alignment.topLeft,
              child: text)
          : text;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          animated,
          // Le bord et le remplissage de l'anneau décalent le texte : on le
          // ramène sur la ligne du synopsis.
          Transform.translate(
            offset: Offset(-FocusRing.boxInset(context) / 2, 0),
            child: FocusRing(
              borderRadius: AppRadii.controlBorder,
              onActivate: () => setState(() => _expanded = !_expanded),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.xxs),
                child: Text(_expanded ? 'Voir moins' : 'Voir plus',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: AppColors.textPrimary,
                        fontWeight: FontWeight.w600)),
              ),
            ),
          ),
        ],
      );
    });
  }
}
