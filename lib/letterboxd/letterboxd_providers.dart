import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kinos/providers/database_provider.dart';
import 'package:kinos/profiles/servers/profile_providers.dart';
import 'letterboxd_model.dart';
import 'letterboxd_store.dart';

/// La portée des données de la personne (Letterboxd, et les portées `kinos:`
/// qui en dérivent) : la même sur tous les serveurs de son profil.
final letterboxdScopeProvider = Provider.autoDispose<String?>((ref) {
  final id = ref.watch(currentProfileProvider.select((p) => p?.id));
  return id == null ? null : 'letterboxd:v1:$id';
});
final _scopedSnapshotProvider = StreamProvider.autoDispose
    .family<LetterboxdSnapshot, String>((ref, scope) =>
        LetterboxdStore(ref.watch(appDatabaseProvider), scope).watch());

// A family prevents previous-account data being retained during a reload.
final letterboxdSnapshotProvider =
    Provider.autoDispose<AsyncValue<LetterboxdSnapshot>>((ref) {
  final scope = ref.watch(letterboxdScopeProvider);
  return scope == null
      ? const AsyncData(LetterboxdSnapshot())
      : ref.watch(_scopedSnapshotProvider(scope));
});
