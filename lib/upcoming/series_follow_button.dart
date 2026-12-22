import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/letterboxd/letterboxd_import_controller.dart'
    show letterboxdDiscoveryClient;
import 'package:kinos/providers/user_provider.dart';
import 'package:kinos/widgets/shared/glass_button.dart';

import 'upcoming_logic.dart';
import 'upcoming_models.dart';
import 'upcoming_providers.dart';
import 'upcoming_strings.dart';

/// « Suivre » sur la fiche d'une série en cours : ses prochains épisodes
/// arrivent dans Prochainement. Rien sans Prochainement, ni pour une série
/// terminée (sauf si on la suit déjà).
class SeriesFollowButton extends ConsumerStatefulWidget {
  const SeriesFollowButton(
      {required this.tmdbId,
      required this.name,
      required this.ended,
      super.key});
  final String? tmdbId;
  final String name;
  final bool ended;

  @override
  ConsumerState<SeriesFollowButton> createState() => _SeriesFollowButtonState();
}

class _SeriesFollowButtonState extends ConsumerState<SeriesFollowButton> {
  /// Suivie, mais son affiche n'est pas encore lue.
  bool _adding = false;

  Future<void> _toggle(int id, bool followed) async {
    if (_adding) return;
    final follows = ref.read(upcomingProvider.notifier);
    var follow =
        UpcomingFollow(kind: UpcomingFollowKind.tv, id: id, name: widget.name);
    if (!followed) {
      setState(() => _adding = true);
      final client = letterboxdDiscoveryClient(
          ref.read(userProvider)?.seerrCredentials,
          interval: Duration.zero);
      try {
        final details = await client?.get('tv/$id',
            language: Localizations.localeOf(context).languageCode);
        if (details != null) {
          follow = followCandidates('tv', id, details)
                  .where((f) => f.key == follow.key)
                  .firstOrNull ??
              follow;
        }
      } catch (_) {
        // Sans son affiche, elle se suit quand même.
      } finally {
        client?.close();
      }
    }
    await follows.toggleFollow(follow);
    if (mounted) setState(() => _adding = false);
  }

  @override
  Widget build(BuildContext context) {
    final id = int.tryParse(widget.tmdbId ?? '');
    if (id == null || !ref.watch(upcomingAvailableProvider)) {
      return const SizedBox.shrink();
    }
    final key = '${UpcomingFollowKind.tv.name}:$id';
    final followed =
        ref.watch(upcomingProvider.select((s) => s.isFollowed(key)));
    if (widget.ended && !followed) return const SizedBox.shrink();
    final shown = followed || _adding;
    return Semantics(
      toggled: shown,
      child: OutlinedButton.icon(
        onPressed: () => _toggle(id, followed),
        icon: GlassInk(
            child: Icon(shown
                ? Icons.check_rounded
                : Icons.notifications_none_rounded)),
        label: Text(shown ? EntityStrings.followed : EntityStrings.follow),
      ),
    );
  }
}
