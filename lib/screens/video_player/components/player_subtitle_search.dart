import 'dart:async';

import 'package:flutter/material.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/jellyfin/jellyfin_open_api.swagger.dart'
    show RemoteSubtitleInfo;
import 'package:kinos/providers/remote_subtitles_provider.dart';
import 'package:kinos/models/playback/playback_model.dart';
import 'package:kinos/providers/user_provider.dart';
import 'package:kinos/providers/video_player_provider.dart';
import 'package:kinos/screens/video_player/components/player_menu_page.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/widgets/shared/anchored_popover.dart';

/// Chercher un sous-titre et le télécharger : la langue sur une ligne, les
/// résultats dessous. Une page du menu du lecteur, ou le contenu d'une fenêtre
/// depuis une fiche ([itemId]).
class PlayerSubtitleSearch extends ConsumerStatefulWidget {
  const PlayerSubtitleSearch(
      {required this.onDone,
      this.onBack,
      this.itemId,
      this.onDownloaded,
      super.key});

  final VoidCallback onDone;

  /// Null hors du menu du lecteur : pas de page d'où revenir.
  final VoidCallback? onBack;

  /// Null : le titre en lecture. Son sous-titre s'affiche alors sur le film
  /// avant même d'être enregistré sur le serveur.
  final String? itemId;
  final Future<void> Function()? onDownloaded;

  @override
  ConsumerState<PlayerSubtitleSearch> createState() =>
      _PlayerSubtitleSearchState();
}

class _PlayerSubtitleSearchState extends ConsumerState<PlayerSubtitleSearch> {
  static const _languages = [
    ('fre', 'Français'),
    ('eng', 'Anglais'),
    ('spa', 'Espagnol'),
    ('deu', 'Allemand'),
    ('ita', 'Italien'),
    ('jpn', 'Japonais'),
  ];

  /// Passer plusieurs langues d'affilée ne demande que la dernière.
  static const _settle = Duration(milliseconds: 500);

  late int _language = _initialLanguage();
  Timer? _wait;

  /// Une seule demande par langue : revenir à la première ne la refait pas.
  final _results = <String, List<RemoteSubtitleInfo>>{};
  final _asked = <String>{};
  final _errors = <String, String>{};
  String? _downloadingId;

  /// Dit dans la page : ailleurs, le message resterait derrière le film.
  String? _problem;

  String get _code => _languages[_language].$1;
  String? get _itemId => widget.itemId ?? ref.read(playBackModel)?.item.id;

  int _initialLanguage() {
    final preferred =
        ref.read(userProvider)?.userConfiguration?.subtitleLanguagePreference;
    final at = _languages.indexWhere((entry) => entry.$1 == preferred);
    return at < 0 ? 0 : at;
  }

  @override
  void initState() {
    super.initState();
    unawaited(_search());
  }

  @override
  void dispose() {
    _wait?.cancel();
    super.dispose();
  }

  Future<void> _search() async {
    final itemId = _itemId;
    final language = _code;
    if (itemId == null || !_asked.add(language)) return;
    try {
      final found = await ref
          .read(remoteSubtitleServiceProvider)
          .search(itemId, language);
      _results[language] = found;
    } catch (error) {
      _asked.remove(language);
      _errors[language] = error is RemoteSubtitleException
          ? error.message
          : 'Recherche indisponible. Réessaie plus tard.';
    }
    if (mounted) setState(() {});
  }

  void _changeLanguage(int by) {
    setState(() {
      _language = (_language + by) % _languages.length;
      _errors.remove(_code);
      _problem = null;
    });
    _wait?.cancel();
    _wait = Timer(_settle, () => unawaited(_search()));
  }

  Future<void> _download(String itemId, RemoteSubtitleInfo subtitle) async {
    if (_downloadingId != null || subtitle.id == null) return;
    final service = ref.read(remoteSubtitleServiceProvider);
    final helper = ref.read(playbackModelHelper);
    final playing =
        widget.itemId == null ? ref.read(playBackModel)?.item.id : null;
    final refresh = widget.onDownloaded;
    setState(() {
      _downloadingId = subtitle.id;
      _problem = null;
    });
    var shown = false;
    try {
      final file = await service.fetch(subtitle, _code);
      if (playing != null) {
        shown = await helper.showDownloadedSubtitle(playing, file);
      }
      await service.save(itemId, file);
    } catch (error) {
      if (!mounted) return;
      final reason = error is RemoteSubtitleException
          ? error.message
          : 'Le téléchargement a échoué. Réessaie plus tard.';
      setState(() {
        _downloadingId = null;
        _problem = shown
            ? 'Le sous-titre est affiché pour cette lecture seulement. $reason'
            : reason;
      });
      return;
    }
    if (refresh != null) unawaited(_refresh(refresh));
    if (mounted) widget.onDone();
  }

  static Future<void> _refresh(Future<void> Function() refresh) async {
    // Le serveur relit d'abord le dossier du film : la fiche est relue
    // aussitôt, puis quand il a eu le temps de finir.
    for (final wait in const [Duration.zero, Duration(seconds: 6)]) {
      try {
        await Future.delayed(wait);
        await refresh();
      } catch (_) {
        // Le fichier est déjà enregistré ; un rafraîchissement de fiche raté
        // ne doit pas le nier.
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final itemId = _itemId;
    final back = widget.onBack;
    final found = _results[_code];
    final status = itemId == null
        ? 'Aucun film ou épisode n’est disponible pour la recherche.'
        : _problem ??
            _errors[_code] ??
            (found == null
                ? 'Recherche en cours…'
                : found.isEmpty
                    ? 'Aucun sous-titre trouvé pour cette langue.'
                    : null);
    return PopoverOptionList(
      checks: false,
      initialIndex: back == null ? 0 : 1,
      options: [
        if (back != null) playerMenuBack('Rechercher des sous-titres', back),
        PopoverOption(
          content: PlayerMenuStepper(
              label: 'Langue',
              value: _languages[_language].$2,
              less: 'Langue précédente',
              more: 'Langue suivante',
              onAdjust: _changeLanguage),
          onAdjust: _changeLanguage,
        ),
        if (status != null)
          PopoverOption(
            enabled: false,
            content: Semantics(liveRegion: true, child: Text(status)),
          ),
        if (itemId != null)
          for (final subtitle in found ?? const <RemoteSubtitleInfo>[])
            PopoverOption(
              content:
                  _Result(subtitle, downloading: subtitle.id == _downloadingId),
              onSelect: () => _download(itemId, subtitle),
            ),
      ],
    );
  }
}

class _Result extends StatelessWidget {
  const _Result(this.subtitle, {required this.downloading});
  final RemoteSubtitleInfo subtitle;
  final bool downloading;

  @override
  Widget build(BuildContext context) {
    final small = Theme.of(context)
        .textTheme
        .bodySmall
        ?.copyWith(color: AppColors.textSecondary);
    final details = [
      if (subtitle.isHashMatch == true) 'Correspondance exacte',
      if (subtitle.forced == true) 'Forcé',
      if (subtitle.hearingImpaired == true) 'Malentendants',
      subtitle.providerName,
      subtitle.format?.toUpperCase(),
      if (subtitle.communityRating case final rating? when rating > 0)
        '★ ${rating.toStringAsFixed(1).replaceFirst('.', ',')}',
      if (subtitle.downloadCount case final count?) '$count téléchargements',
    ].nonNulls.where((part) => part.isNotEmpty).join(' · ');
    return Row(children: [
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(subtitle.name ?? 'Sous-titre',
                maxLines: 2, overflow: TextOverflow.ellipsis),
            if (details.isNotEmpty) Text(details, style: small),
          ],
        ),
      ),
      const SizedBox(width: AppSpacing.sm),
      Text(downloading ? 'Téléchargement…' : 'Télécharger', style: small),
    ]);
  }
}
