import 'package:flutter/material.dart';

import 'package:auto_route/auto_route.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:iconsax_plus/iconsax_plus.dart';

import 'package:kinos/models/items/images_models.dart';
import 'package:kinos/models/seerr/seerr_dashboard_model.dart';
import 'package:kinos/providers/seerr/seerr_request_provider.dart';
import 'package:kinos/providers/user_provider.dart';
import 'package:kinos/screens/details_screens/components/media_meta_line.dart';
import 'package:kinos/screens/seerr/widgets/request_popup_widgets.dart';
import 'package:kinos/screens/seerr/widgets/seerr_config_selector.dart';
import 'package:kinos/screens/seerr/widgets/seerr_user_label.dart';
import 'package:kinos/screens/shared/kinos_notification_overlay.dart';
import 'package:kinos/screens/shared/media/external_urls.dart';
import 'package:kinos/seerr/seerr_models.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/util/kinos_image.dart';
import 'package:kinos/util/localization_helper.dart';
import 'package:kinos/util/refresh_state.dart';
import 'package:kinos/widgets/shared/item_actions.dart';
import 'package:kinos/widgets/shared/kinos_window.dart';
import 'package:kinos/widgets/shared/pull_to_refresh.dart';

Future<void> openSeerrRequestPopup(
  BuildContext context,
  SeerrDashboardPosterModel poster,
) async {
  await showKinosWindow<void>(
    context,
    builder: (context) => SeerrRequestPopup(requestModel: poster),
  );
  await context.refreshData();
}

/// La demande d'un titre à Seerr : les saisons en vignettes à cocher, les
/// réglages en lignes (qualité, langue, dossier…), et une action qui dit ce
/// qu'elle demande. Entrée demande (le bouton a le focus), Échap ferme.
class SeerrRequestPopup extends ConsumerStatefulWidget {
  final SeerrDashboardPosterModel requestModel;
  const SeerrRequestPopup({required this.requestModel, super.key});

  @override
  ConsumerState<SeerrRequestPopup> createState() => _SeerrRequestPopupState();
}

class _SeerrRequestPopupState extends ConsumerState<SeerrRequestPopup> {
  bool _sending = false;

  void _openInSeerr(SeerrDashboardPosterModel model) {
    final seerrUrl = ref.read(userProvider)?.seerrCredentials?.serverUrl;
    if (seerrUrl == null || seerrUrl.isEmpty) return;
    final type = model.type == SeerrMediaType.movie ? 'movie' : 'tv';
    launchUrl(context, '$seerrUrl/$type/${model.tmdbId}');
  }

  Future<void> _submit(SeerrDashboardPosterModel model) async {
    if (_sending) return;
    setState(() => _sending = true);
    try {
      await KinosSnack.showResponse(
        ref.read(seerrRequestProvider.notifier).submitRequest(),
        successTitle: context.localized.requestedSuccessForItem(model.title),
      );
      if (mounted) Navigator.of(context).pop();
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  /// « Demander », « Demander la saison 2 », « Demander 3 saisons » ; et
  /// quand il n'y a rien à demander, pourquoi.
  String _actionLabel(SeerrRequestModel state, List<SeerrSeason> seasons,
      SeerrDashboardPosterModel model) {
    final available = model.mediaStatus == SeerrMediaStatus.available;
    if (!state.isTv) {
      if (available) return 'Déjà disponible';
      if (!state.canSubmitRequest && state.hasExistingRequest) {
        return 'Déjà demandé';
      }
      return 'Demander ce film';
    }
    final open =
        seasons.where((s) => !state.isRequestedAlready(s.seasonNumber!));
    if (seasons.isNotEmpty && open.isEmpty) {
      return seasons.every((s) =>
              state.seasonStatuses[s.seasonNumber] ==
              SeerrMediaStatus.available)
          ? 'Déjà disponible'
          : 'Déjà demandée';
    }
    final chosen = state.selectedSeasonNumbers ?? const <int>[];
    if (chosen.length == 1) return 'Demander la saison ${chosen.single}';
    if (chosen.isEmpty) return 'Choisissez une saison';
    return 'Demander ${chosen.length} saisons';
  }

  @override
  Widget build(BuildContext context) {
    final notifier = ref.read(seerrRequestProvider.notifier);
    final state = ref.watch(seerrRequestProvider);
    final model = state.poster ?? widget.requestModel;
    final seasons = (state.poster?.seasons ?? const <SeerrSeason>[])
        .where((s) => s.seasonNumber != null && s.seasonNumber! > 0)
        .toList();
    final metaLine = buildMediaMetaLine(
      officialRating: state.contentRating,
      year: DateTime.tryParse(state.releaseDate ?? '')?.year,
      communityRating: state.voteAverage,
      genres: state.genres.map((genre) => genre.name).nonNulls.toList(),
    );

    final year = DateTime.tryParse(state.releaseDate ?? '')?.year;
    return PullToRefresh(
      onRefresh: () => notifier.initialize(widget.requestModel),
      child: (context) => KinosWindow(
        title: model.title,
        kindSpan: TextSpan(children: [
          TextSpan(
              text: [
            if (metaLine.isNotEmpty) metaLine else if (year != null) '$year',
          ].join()),
          if (model.hasDisplayStatus) ...[
            if (metaLine.isNotEmpty || year != null)
              const TextSpan(text: ' · '),
            TextSpan(
                text: model.displayStatusLabel(context),
                style: TextStyle(color: model.displayStatusColor)),
          ],
        ]),
        image: model.images.backDrop?.firstOrNull ?? model.images.primary,
        headerAction: IconButton(
          tooltip: 'Ouvrir dans Seerr',
          onPressed: () => _openInSeerr(model),
          icon: const Icon(IconsaxPlusLinear.export_3),
        ),
        scrolls: true,
        leading: _autoApproves(state) ? const _AutoApprove() : null,
        actions: [
          OutlinedButton(
            onPressed: () => context.pop(),
            child: Text(context.localized.cancel),
          ),
          FilledButton(
            autofocus: true,
            // Désactivé, il doit le paraître : rien à demander.
            style: FilledButton.styleFrom(
              disabledBackgroundColor: AppWindow.fill,
              disabledForegroundColor: AppColors.textSecondary,
            ),
            onPressed: state.canSubmitRequest && !_sending
                ? () => _submit(model)
                : null,
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (_sending) ...[
                const SizedBox.square(
                    dimension: AppSpacing.md,
                    child: CircularProgressIndicator(strokeWidth: 2)),
                const SizedBox(width: AppSpacing.xs),
              ],
              Flexible(child: Text(_actionLabel(state, seasons, model))),
            ]),
          ),
        ],
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (model.overview.trim().isNotEmpty)
              Text(model.overview,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: AppWindow.secondary),
            if (state.isTv && seasons.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.md),
              _Seasons(model: model, state: state, seasons: seasons),
            ],
            if (state.currentUser?.canManageRequests == true) ...[
              const SizedBox(height: AppSpacing.md),
              _Options(state: state),
            ],
            if (state.activeQuota?.hasRestrictions == true) ...[
              const SizedBox(height: AppSpacing.md),
              QuotaLimitCard(quota: state.activeQuota!, type: model.type),
            ],
            if (state.hasRequestPermission == false) ...[
              const SizedBox(height: AppSpacing.md),
              const PermissionDeniedWarning(),
            ],
            if (state.isAnime) ...[
              const SizedBox(height: AppSpacing.sm),
              Text(context.localized.seerrAnimeSeriesNote,
                  style: AppWindow.secondary),
            ],
          ],
        ),
      ),
    );
  }
}

/// Les saisons en vignettes : cliquer coche ou décoche. Celles déjà
/// disponibles ou demandées sont estompées, avec leur statut.
class _Seasons extends ConsumerWidget {
  const _Seasons(
      {required this.model, required this.state, required this.seasons});
  final SeerrDashboardPosterModel model;
  final SeerrRequestModel state;
  final List<SeerrSeason> seasons;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(seerrRequestProvider.notifier);
    final open =
        seasons.where((s) => !state.isRequestedAlready(s.seasonNumber!)).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(children: [
          Expanded(
              child: WindowLabel(context.localized.season(seasons.length))),
          if (open > 1)
            TextButton(
                onPressed: notifier.selectAllSeasons,
                child: Text(context.localized.requestAll)),
        ]),
        const SizedBox(height: AppSpacing.xs),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          clipBehavior: Clip.none,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final season in seasons) ...[
                _SeasonTile(
                  model: model,
                  season: season,
                  status: state.seasonStatuses[season.seasonNumber],
                  locked: state.isRequestedAlready(season.seasonNumber!),
                  selected: state.selectedSeasons[season.seasonNumber] ?? false,
                  onToggle: (value) =>
                      notifier.toggleSeason(season.seasonNumber!, value),
                ),
                const SizedBox(width: AppSpacing.sm),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _SeasonTile extends StatelessWidget {
  const _SeasonTile({
    required this.model,
    required this.season,
    required this.status,
    required this.locked,
    required this.selected,
    required this.onToggle,
  });
  final SeerrDashboardPosterModel model;
  final SeerrSeason season;
  final SeerrMediaStatus? status;
  final bool locked, selected;
  final ValueChanged<bool> onToggle;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final number = season.seasonNumber!;
    final known = status != null && status != SeerrMediaStatus.unknown;
    final poster = season.posterUrl == null
        ? model.images.primary
        : ImageData(
            path: season.posterUrl!, key: 'id${season.id}_season$number');
    final toggle = locked ? null : () => onToggle(!selected);
    return SizedBox(
      width: AppSeerrRequest.seasonWidth,
      child: FocusRing(
        borderRadius: AppRadii.cardBorder,
        onActivate: toggle,
        child: InkWell(
          onTap: toggle,
          borderRadius: AppRadii.cardBorder,
          child: Opacity(
            opacity: locked ? AppSeerrRequest.lockedOpacity : 1,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AnimatedContainer(
                  duration: AppDurations.hover,
                  decoration: BoxDecoration(
                    borderRadius: AppRadii.cardBorder,
                    border: Border.all(
                        width: AppSeerrRequest.selectedOutline,
                        color: selected && !locked
                            ? AppColors.textPrimary
                            : Colors.transparent),
                  ),
                  child: ClipRRect(
                    borderRadius: AppRadii.cardBorder,
                    child: AspectRatio(
                      aspectRatio: AppMedia.posterAspectRatio,
                      child: Stack(fit: StackFit.expand, children: [
                        KinosImage(image: poster, fit: BoxFit.cover),
                        if (selected && !locked)
                          const Align(
                            alignment: Alignment.topRight,
                            child: Padding(
                              padding: EdgeInsets.all(AppSpacing.xxs),
                              child: Icon(Icons.check_circle,
                                  size: AppSpacing.lg,
                                  color: AppColors.textPrimary),
                            ),
                          ),
                      ]),
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.xxs),
                Text('${context.localized.season(1)} $number',
                    style: text.bodyMedium),
                Text(
                  known
                      ? status!.label(context)
                      : season.episodeCount == null
                          ? ''
                          : '${season.episodeCount} ${context.localized.episode(season.episodeCount!).toLowerCase()}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: text.bodySmall?.copyWith(
                      color: known ? status!.color : AppColors.textSecondary),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Les réglages, avec leurs valeurs par défaut : on ne les ouvre que pour les
/// changer. Seuls ceux que Seerr propose sont montrés.
class _Options extends ConsumerWidget {
  const _Options({required this.state});
  final SeerrRequestModel state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(seerrRequestProvider.notifier);
    final languages = ref.watch(seerrLanguageProfilesProvider);
    final language = ref.watch(seerrSelectedLanguageProfileProvider);
    final l = context.localized;
    String folderLabel(String folder) =>
        folder.split('/').where((p) => p.isNotEmpty).lastOrNull ?? folder;
    final user = state.selectedUser ?? state.currentUser;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.xs,
      children: [
        if (state.availableServers.length > 1)
          SeerrOptionRow(
            label: l.server,
            value: state.serverLabel(state.activeServer),
            itemBuilder: (_) => [
              for (final server in state.availableServers)
                ItemActionButton(
                  label: Text(state.serverLabel(server)),
                  selected: server == state.activeServer,
                  action: () => notifier.selectServer(server),
                ),
            ],
          ),
        if (state.availableProfiles.isNotEmpty)
          SeerrOptionRow(
            label: 'Qualité',
            value: state.selectedProfile?.name ?? l.selectProfile,
            itemBuilder: (_) => [
              for (final profile in state.availableProfiles)
                ItemActionButton(
                  label: Text(profile.name ?? l.unknown),
                  selected: profile.id == state.selectedProfile?.id,
                  action: () => notifier.selectProfile(profile),
                ),
            ],
          ),
        if (state.isTv && languages.isNotEmpty)
          SeerrOptionRow(
            label: 'Langue',
            value: language?.name ?? l.unknown,
            itemBuilder: (_) => [
              for (final profile in languages)
                ItemActionButton(
                  label: Text(profile.name ?? l.unknown),
                  selected: profile.id == language?.id,
                  action: () => notifier.selectLanguageProfile(profile),
                ),
            ],
          ),
        if (state.availableRootFolders.isNotEmpty)
          SeerrOptionRow(
            label: 'Dossier',
            value: state.selectedRootFolder == null
                ? l.selectFolder
                : folderLabel(state.selectedRootFolder!),
            itemBuilder: (_) => [
              for (final folder in state.availableRootFolders)
                ItemActionButton(
                  label: Text(folder == state.defaultRootFolder
                      ? l.rootFolderDefaultLabel(folder)
                      : folder),
                  selected: folder == state.selectedRootFolder,
                  action: () => notifier.selectRootFolder(folder),
                ),
            ],
          ),
        if (state.availableTags.isNotEmpty)
          SeerrOptionRow(
            label: l.tags,
            multiple: true,
            value: state.selectedTags.isEmpty
                ? l.noTags
                : state.selectedTags.map((t) => t.label).join(', '),
            itemBuilder: (_) => [
              ItemActionButton(
                label: Text(l.noTags),
                selected: state.selectedTags.isEmpty,
                action: () => notifier.selectTags([]),
              ),
              for (final tag in state.availableTags)
                ItemActionButton(
                  label: Text(tag.label ?? l.unknown),
                  selected: state.selectedTags.any((t) => t.id == tag.id),
                  action: () {
                    final current =
                        List<SeerrServiceTag>.from(state.selectedTags);
                    if (!current.any((t) => t.id == tag.id)) {
                      current.add(tag);
                    } else {
                      current.removeWhere((t) => t.id == tag.id);
                    }
                    notifier.selectTags(current);
                  },
                ),
            ],
          ),
        if (state.currentUser?.canManageUsers == true)
          SeerrOptionRow(
            label: 'Pour',
            value: user?.label ?? l.unknown,
            valueWidget: SeerrUserLabel(user: user),
            itemBuilder: (_) {
              final base = state.currentUser!;
              return [
                ItemActionButton(
                  label: SeerrUserLabel(user: base),
                  selected: user?.id == base.id,
                  action: () => notifier.selectUser(base),
                ),
                for (final other
                    in state.availableUsers.where((u) => u.id != base.id))
                  ItemActionButton(
                    label: SeerrUserLabel(user: other),
                    selected: user?.id == other.id,
                    action: () => notifier.selectUser(other),
                  ),
              ];
            },
          ),
      ],
    );
  }
}

bool _autoApproves(SeerrRequestModel state) {
  final user = state.currentUser;
  return (user?.hasPermission(SeerrPermission.autoApprove) ?? false) ||
      (user?.hasPermission(state.isTv
              ? SeerrPermission.autoApproveTv
              : SeerrPermission.autoApproveMovie) ??
          false);
}

/// « Approuvée automatiquement », au pied de la fenêtre.
class _AutoApprove extends StatelessWidget {
  const _AutoApprove();

  @override
  Widget build(BuildContext context) => Row(children: [
        const Icon(IconsaxPlusLinear.tick_circle,
            size: AppSpacing.md, color: AppColors.textSecondary),
        const SizedBox(width: AppSpacing.xs),
        Flexible(
          child: Text(context.localized.seerrAutoApproveNotice,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppWindow.secondary),
        ),
      ]);
}
