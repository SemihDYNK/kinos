import 'package:flutter/material.dart';
import 'package:kinos/models/items/media_streams_model.dart';
import 'package:kinos/screens/details_screens/components/media_stream_selectors.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/widgets/shared/frosted_surface.dart';
import 'package:kinos/widgets/shared/appear_in.dart';

/// Film and episode reading block and track controls in the cinematic hero.
class MovieHeroContent extends StatelessWidget {
  const MovieHeroContent(
      {required this.summary,
      required this.streams,
      required this.onStreamsChanged,
      this.onSearchSubtitles,
      this.trackMemory,
      this.footer,
      super.key});
  final String summary;
  final MediaStreamsModel streams;
  final ValueChanged<MediaStreamsModel> onStreamsChanged;
  final VoidCallback? onSearchSubtitles;

  /// Rappel facultatif sous les sélecteurs (langues retenues d'une série).
  final Widget? trackMemory;

  /// Sous les pistes, toujours dans le bandeau (ex. notes des amis).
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
          if (streams.audioStreams.isNotEmpty ||
              streams.subStreams.isNotEmpty ||
              streams.versionStreams.length > 1) ...[
            const SizedBox(height: AppSpacing.md),
            // Les pistes arrivent parfois après la fiche, et le sélecteur de
            // sous-titres s'ajoute à la barre : elle s'élargit en douceur.
            AppearIn(
                child: SmoothSize(
                    alignment: Alignment.centerLeft,
                    child: FrostedSurface(
                        borderRadius: AppRadii.controlBorder,
                        // Même translucidité que la barre latérale.
                        child: Padding(
                            padding: const EdgeInsets.all(AppSpacing.xs),
                            child: Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  MediaStreamSelectors(
                                      mediaStream: streams,
                                      onChanged: onStreamsChanged,
                                      onSearchSubtitles: onSearchSubtitles),
                                  if (trackMemory case final memory?) memory,
                                ]))))),
          ],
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
