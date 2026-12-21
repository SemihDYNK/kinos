# Un profil, plusieurs serveurs Jellyfin — plan d'implémentation

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Un profil Kinos relie plusieurs serveurs Jellyfin, chacun en bibliothèque, avec un journal, des notes et des comptes personnels communs.

**Architecture:** Un seul compte Jellyfin actif (`userProvider`), sous un `KinosProfile` qui en regroupe plusieurs. Les portées personnelles suivent le profil et gardent leur valeur actuelle ; les portées de serveur ne bougent pas. Chaque séance retient son serveur.

**Tech Stack:** Flutter, Riverpod, Drift (table `Settings` existante), SharedPreferences, flutter_secure_storage.

**Spec:** `docs/superpowers/specs/2026-12-21-profil-multi-serveurs-design.md`

## Global Constraints

- Ne jamais lancer `build_runner`. Aucun champ ajouté à une classe freezed, aucune table ni colonne Drift.
- `dart format` sur les fichiers neufs seulement, jamais sur un dossier ni sur un fichier de l'amont.
- Jetons et clés dans `flutter_secure_storage`, jamais dans SharedPreferences ni dans les journaux.
- Aucun appel `jellyApiProvider` ajouté dans un widget.
- Couleurs, rayons et tailles : jetons de `lib/theme/app_theme.dart`.
- Tout élément interactif : atteignable au clavier directionnel, focus visible, survol.
- Textes de l'interface en français, écrits comme ceux des pages voisines.
- Un profil à un seul serveur ne voit aucune différence.
- Un commit local par tâche. Aucun push. Reconstruire la version du dock après chaque tâche.

## Review Focus

- Jetons du coffre illisibles au démarrage : le profil et ses serveurs restent listés, rien n'est réécrit (tâche 1).
- Compte lié révoqué chez l'ami (401) : les autres serveurs marchent, son journal reste (tâche 7).
- Deux clics rapides dans le sélecteur : un seul changement, le dernier choix l'emporte (tâche 8).
- Même serveur ajouté par une autre adresse : reconnu par son identifiant et refusé (tâche 9).
- Mode incognito pendant un changement de serveur : aucune séance notée, aucun rapport (tâche 8).

## Fichiers

| Fichier | Rôle |
|---|---|
| `lib/profiles/servers/kinos_profile.dart` (neuf) | Modèle, JSON, `serverKey`, `localIdentity` |
| `lib/profiles/servers/profile_providers.dart` (neuf) | Liste enregistrée, profil actif, portées |
| `lib/profiles/servers/server_session.dart` (neuf) | Lie une tâche à son serveur |
| `lib/profiles/servers/server_switcher.dart` (neuf) | Changement de serveur |
| `lib/profiles/servers/server_linker.dart` (neuf) | Ajout et retrait |
| `lib/profiles/servers/server_item_resolver.dart` (neuf) | Titre d'un autre serveur → titre local |
| `lib/profiles/servers/servers_screen.dart`, `add_server_window.dart`, `server_selector.dart` (neufs) | Interface |
| `lib/stats/other_servers_backfill.dart` (neuf) | Lectures des serveurs inactifs |
| `lib/stats/seen_elsewhere.dart` (neuf) | « Déjà vu » |

---

# Lot 1 — Profil et portées (invisible)

### Task 1: Le profil

**Files:**
- Create: `lib/profiles/servers/kinos_profile.dart`, `lib/profiles/servers/profile_providers.dart`
- Test: `test/profiles/kinos_profile_test.dart`

**Interfaces:**
- Produces:

```dart
class ProfileServer { final String serverId, userId, label; }
class KinosProfile {
  final String id;            // jsonEncode([serveur, utilisateur]) du 1er compte
  final String name, avatar;
  final List<ProfileServer> servers;
  String serverKey(String serverId);   // '' pour le serveur d'origine
  factory KinosProfile.single(AccountModel account);
}
String profileIdFor({required String serverId, required String url, required String userId});
String localIdentity(String serverKey, String itemId);
// '' → 'jellyfin:<id>' ; sinon 'jellyfin:<serverKey>:<id>'
final profilesProvider = NotifierProvider<ProfilesNotifier, List<KinosProfile>>;
//   Future<void> save(KinosProfile), remove(String id) ; KinosProfile? ownerOf(AccountModel)
final currentProfileProvider = Provider<KinosProfile?>;
final activeServerKeyProvider = Provider<String>;
```

`profileIdFor` reprend la règle de `letterboxdProfileScope` : `serverId`, ou l'URL sans identifiants, requête ni fragment s'il est vide. L'écriture se fait dans SharedPreferences, clé `kinosProfiles` : la lecture doit être **synchrone**, sinon la portée serait fausse un instant au démarrage. Un JSON illisible donne une liste vide sans être réécrit.

- [ ] **Step 1: Écrire les tests**

```dart
expect(profileIdFor(serverId: 's', url: 'https://x', userId: 'u'), '["s","u"]');
expect(profileIdFor(serverId: '', url: 'https://a:b@x/p?q#f', userId: 'u'),
    letterboxdProfileScope(serverId: '', url: 'https://a:b@x/p?q#f', userId: 'u')
        .substring('letterboxd:v1:'.length));
expect(profile.serverKey('s'), '');      // origine
expect(profile.serverKey('b'), 'b');
expect(localIdentity('', 'i'), 'jellyfin:i');
expect(localIdentity('b', 'i'), 'jellyfin:b:i');
```

  Et : `single account needs no saved profile` (rien d'écrit) ; `switching to a linked account keeps the profile id` ; `origin key survives the origin server being removed` ; `profiles stay listed when the vault is unreadable` ; `corrupt JSON is ignored, not overwritten`.
- [ ] **Step 2:** `flutter test test/profiles/kinos_profile_test.dart` → échec de compilation.
- [ ] **Step 3: Implémenter** les deux fichiers.
- [ ] **Step 4:** même commande → PASS.
- [ ] **Step 5: Commit** `feat(profiles): a Kinos profile can hold several servers`

### Task 2: Les portées personnelles suivent le profil

**Files:**
- Modify: `lib/letterboxd/letterboxd_providers.dart:7-15`, `lib/letterboxd/letterboxd_store.dart:10`, `lib/anilist/anilist_store.dart:5`, `lib/anilist/anilist_runtime.dart:20-96`, `lib/anilist/anilist_providers.dart:290-304`, `lib/anilist/anilist_ui_service.dart`, `lib/anilist/episode_store.dart`, `lib/upcoming/upcoming_store.dart`, `lib/upcoming/upcoming_providers.dart:101`
- Modify: `CLAUDE.md` (règle de fork : divergence assumée dans la couche données pour les serveurs multiples)
- Test: `test/profiles/profile_scopes_test.dart` ; compléter `test/anilist/runtime_test.dart`

**Interfaces:**
- Consumes: `currentProfileProvider`, `activeServerKeyProvider`
- Produces: `letterboxdScopeProvider` (même nom, même type) ; `anilistScopeFor(ref)` = profil ; `String? anilistServerScopeFor(Ref ref)` = compte actif (valeur actuelle) ; `UpcomingStore(db, profileScope, {String serverKey = ''})`

Les fonctions `letterboxdProfileScope` et `anilistProfileScope` gardent leur signature et délèguent à `profileIdFor`. Les portées `kinos:` en dérivent déjà. La file AniList (`job:`) reste sous `anilistServerScopeFor`, les plages (`ranges:`) passent sous le profil. `AnilistRuntime.current` compare aussi la portée du serveur : deux serveurs d'un profil ont désormais la même portée AniList. Le cache de Prochainement prend la clé `cache` pour l'origine, `cache:<serverKey>` sinon.

- [ ] **Step 1: Écrire les tests** : `scopes are byte-identical for an existing account` (littéraux `letterboxd:v1:["server","user"]` et `anilist:v1:["server","user"]`, avec et sans `serverId`) ; `both servers of a profile share the journal, Letterboxd, ratings and AniList account` ; `the library index, season and AniList job scopes differ` ; `a job queued on A is not drained on B` ; `Upcoming follows are shared, its cache is not`.
- [ ] **Step 2:** lancer, constater l'échec.
- [ ] **Step 3: Implémenter.** Déconnecter AniList vide les files de tous les serveurs du profil.
- [ ] **Step 4:** `flutter test test/profiles test/letterboxd test/anilist test/upcoming test/ratings test/recommendations test/stats` → PASS, sans modifier un littéral de portée d'un test existant.
- [ ] **Step 5: Commit** `feat(profiles): personal data follows the Kinos profile`

### Task 3: Corrections AniList valables sur tous les serveurs

**Files:**
- Modify: `lib/anilist/mapping.dart`, `lib/anilist/anilist_store.dart`, `lib/anilist/episode_store.dart`, `lib/anilist/anilist_runtime.dart:230-320`, `lib/anilist/anilist_ui_service.dart:190-220`
- Test: `test/anilist/store_test.dart`, `test/anilist/episode_store_test.dart`

**Interfaces:**
- Produces: `String? AnilistTarget.sharedIdentity` : `<kind>:tmdb:<id>` ou, à défaut, `<kind>:tvdb:<id>`, suivi de `:s<season>` pour une saison ; pour une saison, l'identifiant est celui de `parentIds`. Null sans TMDB ni TVDB, ou si `conflicting`. `readPlan`/`savePlan`/`hasPlan` prennent `AnilistTarget target` au lieu de `seriesId` et `fingerprint`.

Lecture : clé partagée d'abord, puis ancienne clé si le serveur actif est celui d'origine. Écriture : clé partagée quand elle existe, sinon l'ancienne, préfixée par `<serverKey>:` hors origine. Une plage trouvée sous la clé partagée mais d'une autre empreinte ne sert pas de réponse « périmée » si elle a été écrite depuis un autre serveur : la valeur retient donc `server`.

- [ ] **Step 1: Écrire les tests** : `a link saved on A is read on B` ; `an old link keyed by Jellyfin id is still read on the origin server` ; `an old link is never read on another server` ; `ranges with another fingerprint from another server are not reused` ; `a target without external ids stays local to its server`.
- [ ] **Step 2:** lancer, constater l'échec. — [ ] **Step 3: Implémenter.** — [ ] **Step 4:** `flutter test test/anilist` → PASS.
- [ ] **Step 5: Commit** `feat(anilist): manual links hold across the servers of a profile`

### Task 4: Clé TMDB par profil

**Files:**
- Modify: `lib/services/tmdb_key_store.dart`, `lib/screens/settings/widgets/tmdb_key_dialog.dart:51-58`
- Test: `test/services/tmdb_key_store_test.dart`

**Interfaces:**
- Produces: `TmdbKeyStore.read(String profileId)`, `save(String profileId, String key)`, `delete(String profileId)`, `Future<void> migrate(Iterable<String> profileIds)`. Clé du coffre : `tmdb:apiKey:<profileId>`. `tmdbApiKeyProvider` garde son type et attend `migrate` avant de lire.

`migrate` : copie `tmdb:apiKey` dans chaque profil (tous les comptes enregistrés, ramenés à leur profil), relit, puis supprime l'ancienne. Une relecture différente laisse l'ancienne en place. Sans aucun profil, ne fait rien.

- [ ] **Step 1: Écrire les tests** : `the device key is copied to every profile, then removed` ; `a failed copy keeps the old key` ; `a profile created later has no key` ; `deleting one profile's key keeps the others` ; `migrate twice changes nothing`.
- [ ] **Step 2:** échec. — [ ] **Step 3: Implémenter.** — [ ] **Step 4:** `flutter test test/services/tmdb_key_store_test.dart test/stats` → PASS.
- [ ] **Step 5: Commit** `feat(profiles): the TMDB key belongs to the profile`

---

# Lot 2 — Journal pour plusieurs serveurs

### Task 5: Chaque séance retient son serveur

**Files:**
- Modify: `lib/stats/viewing_log.dart`, `lib/stats/watch_date/watch_date.dart` (`withMark`, `WatchMarkStore`), `lib/stats/watch_date/watch_date_service.dart:137`, `lib/stats/viewing_recorder.dart`, `lib/letterboxd/letterboxd_model.dart` (`LetterboxdWork`), `lib/letterboxd/letterboxd_matching.dart`, `lib/ratings/kinos_ratings.dart:47,60-66`
- Modify (lecture d'une note) : `lib/stats/viewing_stats.dart:199`, `lib/stats/wrapped/wrapped_data.dart:381`, `wrapped_slides.dart:110`, `wrapped_providers.dart:102`
- Test: `test/stats/viewing_log_test.dart`, `test/stats/watch_date_test.dart`, `test/ratings/`

**Interfaces:**
- Consumes: `localIdentity`, `activeServerKeyProvider`
- Produces, sur `ViewingEvent` :

```dart
final Set<String> servers;      // clés de serveur ; JSON 'sv', omis si {''}
final String jellyfinServer;    // serveur de jellyfinId ; JSON 'js', omis si ''
final int? seriesTmdbId;        // JSON 'stm'
String? get localKey;           // localIdentity(jellyfinServer, jellyfinId)
```

```dart
// ViewingLogStore, remplace removeSource + addAll, en une transaction :
Future<void> replaceSource(ViewingSource source, Iterable<ViewingEvent> events,
    {String? server, Set<String>? jellyfinIds});
// WatchMarkStore :
Future<void> putAll(Map<String, WatchMark> marks, {String serverKey = ''});
Future<Map<String, WatchMark>> all({String serverKey = ''});
// ratingIdentity reçoit String serverKey = ''.
// LetterboxdWork reçoit jellyfinServer ('' par défaut).
```

Lecture d'une ancienne ligne : `servers` vaut `{''}` si elle vient de Kinos ou de Jellyfin, `{}` si elle vient de Letterboxd seul. `merge` réunit `servers` et garde `jellyfinId` avec **son** `jellyfinServer`. `replaceSource(server: k)` : une séance purement Jellyfin de `{k}` est supprimée ; de `{k, autre}`, elle perd `k`. Les notes se lisent par `e.localKey`.

- [ ] **Step 1: Écrire les tests** : `an old row belongs to the origin server` ; `an origin row is written without the new fields` (JSON identique à aujourd'hui) ; `replacing A keeps the séances of B` ; `a séance known to A and B only loses A` ; `merge never pairs an id with the wrong server` ; `the same Jellyfin id on two servers gives two ratings and two marks`.
- [ ] **Step 2:** échec. — [ ] **Step 3: Implémenter**, et passer `serverKey` à tous les appels de `ratingIdentity`. — [ ] **Step 4:** `flutter test test/stats test/ratings test/letterboxd` → PASS.
- [ ] **Step 5: Commit** `feat(journal): each séance remembers its server`

### Task 6: Relire un serveur sans toucher aux autres

**Files:**
- Modify: `lib/stats/viewing_backfill.dart`, `lib/stats/history/item_seances.dart:36,94`, `lib/stats/history/history_model.dart:367`
- Test: `test/stats/viewing_backfill_test.dart`, `test/stats/work_keys_test.dart`, `test/stats/item_seances_test.dart`

**Interfaces:**
- Consumes: Task 5
- Produces: `workKeys` ajoute, pour un épisode avec saison et numéro, `ep:tmdb:<seriesTmdbId>|<s>|<e>` si l'identifiant est connu, et toujours `ep:t:<titre de série normalisé>|<s>|<e>`. `jellyfinViewings(items, {marks, String serverKey = '', Map<String, int> seriesTmdb = const {}})` ; `seriesTmdb` va de l'id Jellyfin de la série à son TMDB.

Ordre de `_rebuild` : tout lire, puis `replaceSource`. Une réponse absente ou en échec lève une erreur au lieu de compter pour une liste vide (`_items` masque l'échec aujourd'hui). Les TMDB des séries viennent d'une seule requête sur les séries, avec `ItemFields.providerids`. `_items` pour Letterboxd ne demande que les œuvres dont `jellyfinServer` est le serveur actif ; les autres gardent genres, réalisation, distribution et durée de la séance déjà au journal. Doublons entre serveurs : une séance Jellyfin est écartée si une séance d'un **autre** serveur couvre la même œuvre à un jour près. `ItemSeancesSection` compare `localKey`, ou une clé commune de `workKeys` ; pas l'id seul.

- [ ] **Step 1: Écrire les tests**

```dart
// même épisode, A le 1er mars, B le 2 mars : une séance ; B le 6 mars : deux.
expect(workKeys(onA).intersection(workKeys(onB)), isNotEmpty);
```

  Et : `rebuilding A keeps B` ; `a failed read removes nothing` ; `a Letterboxd film absent from the active server keeps its genres and runtime` ; `the seasons of one series seen on A and B make one end of season` ; `an unrelated title with the same Jellyfin id shows no séance`.
- [ ] **Step 2:** échec. — [ ] **Step 3: Implémenter.** — [ ] **Step 4:** `flutter test test/stats` → PASS.
- [ ] **Step 5: Commit** `fix(journal): rereading one server never drops another`

### Task 7: Lire les serveurs inactifs

**Files:**
- Create: `lib/stats/other_servers_backfill.dart`
- Modify: `lib/providers/shared_provider.dart` (lecture d'un compte par identité), l'appelant du démarrage du journal
- Test: `test/stats/other_servers_backfill_test.dart`

**Interfaces:**
- Consumes: `createJellyfinApiForAccount`, `CredentialsModel.header`, `jellyfinViewings`, `replaceSource`, `withoutNearDuplicates`
- Produces: `otherServersBackfillProvider` avec `Future<void> run({bool force = false})` ; `serverReadDatesProvider` : `Map<String serverKey, DateTime>`

Portée `<kinos:profil>:servers:v1`, clé `read:<serverKey>`. Au plus toutes les 12 heures par serveur, 30 secondes après l'arrivée sur l'accueil, un serveur après l'autre, pages de 200, une requête à la fois. L'adresse est `credentials.url`. Le client reste celui de son compte du début à la fin.

- [ ] **Step 1: Écrire les tests** : `reads each inactive server with its own token and user id` ; `skips a server read less than 12 h ago` ; `a 401 or a timeout on B keeps its séances and still reads C` ; `the read date is written only after success` ; `the profile changing midway stops the run`.
- [ ] **Step 2:** échec. — [ ] **Step 3: Implémenter.** — [ ] **Step 4:** PASS.
- [ ] **Step 5: Commit** `feat(journal): séances from inactive servers`, puis `flutter test` complet.

### Task 7b: Une tâche commencée sur un serveur n'agit jamais sur un autre

Depuis la tâche 2, la portée ne change plus d'un serveur à l'autre : les gardes qui la comparent ne voient plus rien. Le pire cas est l'import Letterboxd, qui marque des films comme vus et continue fenêtre fermée.

**Files:**
- Create: `lib/profiles/servers/server_session.dart`
- Modify: `lib/providers/api_provider.dart:95-145` (`JellyRequest`), `lib/stats/viewing_backfill.dart:243-300`, `lib/stats/viewing_recorder.dart`, `lib/stats/watch_date/watch_date_service.dart`, `lib/providers/playback_report_queue_provider.dart:68-105`, `lib/letterboxd/letterboxd_import_controller.dart:415-455`, `lib/letterboxd/letterboxd_import_dialog.dart:83-98`, `lib/letterboxd/friends/letterboxd_friends_providers.dart:206,423,570`, `lib/letterboxd/home/letterboxd_home_providers.dart:153`
- Test: `test/profiles/server_session_test.dart`

**Interfaces:**
- Produces:

```dart
class ServerChangedException implements Exception {}
typedef ServerSession = ({String userId, String serverId});
final serverSessionProvider = Provider<ServerSession?>;
/// Lie [task] au serveur actif, par une valeur de Zone.
Future<T> onThisServer<T>(Ref ref, Future<T> Function(void Function() check) task);
```

`JellyRequest` lit la session de la Zone au départ, puis juste avant l'envoi (après l'attente de son tour), et lève `ServerChangedException` si elle n'est plus la session active. Tous les appels faits par la tâche sont ainsi couverts sans les modifier. La tâche appelle `check()` avant chaque écriture en base. Sans session liée, `JellyRequest` compare simplement le compte au départ et à l'arrivée. Aucune de ces erreurs ne relance la sonde réseau ni n'affiche de message. Les trois `ref.listen(letterboxdScopeProvider…)` écoutent aussi `serverSessionProvider`.

- [ ] **Step 1: Écrire les tests** : `an import started on A marks nothing on B` ; `a rebuild interrupted by a switch writes nothing` ; `a refresh queued on A does not ask B` ; `a queue drain started on A sends nothing to B and keeps the entries, without counting a failure` ; `a séance whose item is fetched after the switch is dropped or saved for A, never for B` ; `a request waiting for its turn is dropped` ; `a response from A arriving on B is dropped` ; `login requests without an account are unaffected`.
- [ ] **Step 2:** échec. — [ ] **Step 3: Implémenter**, puis chercher les gardes restantes : `grep -rnE "letterboxdScopeProvider\) [=!]=|ref.listen\((letterboxdScope|user)Provider" lib`. — [ ] **Step 4:** `flutter test test/profiles test/letterboxd test/providers test/stats` → PASS.
- [ ] **Step 5: Commit** `feat(profiles): a task stays on the server it started on`, puis `flutter test` complet

---

# Lot 3 — Changer de serveur

### Task 8: Le changement

**Files:**
- Create: `lib/profiles/servers/server_switcher.dart`
- Modify: `lib/providers/auth_provider.dart:183`, `lib/stats/viewing_recorder.dart`
- Test: `test/profiles/server_switcher_test.dart`

**Interfaces:**
- Produces: `serverSwitcherProvider` avec `Future<void> switchTo(ProfileServer server)` et l'état `ProfileServer? pending` ; `AuthNotifier.clearServerProviders()` (`clearAllProviders` sans `userProvider`, et appelée par lui) ; `Future<void> ViewingRecorder.settled` (les séances en cours d'écriture)

Ordre : `videoPlayerProvider.stop()` et `settled`, bornés ensemble à 5 secondes ; `clearServerProviders()` ; `updateUser(compte cible)`. L'ouverture de l'accueil revient à l'appelant. `userProvider` ne passe plus par `null` : vérifier chaque `ref.listen(userProvider` et chaque branche « pas d'utilisateur », et ajouter à `clearServerProviders` ce qui comptait sur ce passage.

- [ ] **Step 1: Écrire les tests** : `stop report and séance go to A before the switch` ; `a player stuck for 5 s does not block the switch` ; `the profile id never becomes null` ; `two quick choices end on the last one` ; `incognito writes neither séance nor report` ; `pending reports of B leave when B is active again`.
- [ ] **Step 2:** échec. — [ ] **Step 3: Implémenter.** — [ ] **Step 4:** PASS, avec `flutter test test/providers`.
- [ ] **Step 5: Commit** `feat(profiles): switch server inside a profile`

### Task 9: Ajouter et retirer un serveur

**Files:**
- Create: `lib/profiles/servers/server_linker.dart`
- Modify: `lib/providers/shared_provider.dart` (`removeAccount` sans passer par `userProvider`), `lib/providers/auth_provider.dart:167`, `lib/providers/user_provider.dart:203-213`, `lib/screens/login/login_edit_user.dart`
- Test: `test/profiles/server_linker_test.dart`

**Interfaces:**
- Produces:

```dart
enum LinkFailure { unreachable, badCredentials, alreadyLinked, ownProfile }
Future<LinkFailure?> link({required String url, required String userName, required String password});
Future<void> rename(ProfileServer server, String label);
Future<void> unlink(ProfileServer server);
Future<void> signOutProfile();
```

`link` se connecte avec `createJellyfinApiForAccount`, jamais avec `jellyApiProvider`, qui enverrait le jeton du compte actif au nouveau serveur. Le compte ajouté reprend `authMethod`, `localPin` et `askForAuthOnLaunch`, et un `lastUsed` plus ancien que l'actif pour ne pas le remplacer au démarrage. Un changement de verrouillage s'écrit sur tous les comptes du profil. Le tutoriel de premiers pas est marqué vu pour le compte ajouté (`OnboardingStore.markSeen`) : c'est la même personne. `unlink` du serveur actif passe d'abord à un autre ; il efface jeton, Seerr, file de lecture, index et caches du compte, pas les séances. Il refuse le dernier. `signOutProfile` arrête d'abord le lecteur et attend `ViewingRecorder.settled` (la déconnexion d'aujourd'hui, `AuthNotifier.logOutUser`, ne le fait pas), les retire tous et supprime le profil enregistré, comme la déconnexion actuelle garde les données locales.

- [ ] **Step 1: Écrire les tests** : `the active token is never sent to the new server` ; `the same server by another address is refused` ; `an account with its own profile is refused` ; `the lock is copied, then changed everywhere` ; `unlink keeps the séances` ; `unlinking the origin keeps the profile id` ; `linking the origin account again returns to the same profile` ; `the last server cannot be unlinked` ; `the active account survives a restart after linking`.
- [ ] **Step 2:** échec. — [ ] **Step 3: Implémenter.** — [ ] **Step 4:** PASS.
- [ ] **Step 5: Commit** `feat(profiles): add and remove servers`

### Task 10: Écran des profils

**Files:**
- Modify: `lib/screens/login/login_screen.dart:66-100`, `lib/screens/login/login_user_grid.dart`, `lib/screens/shared/user_icon.dart`, `lib/screens/settings/settings_screen.dart:300-350`, `lib/profiles/profile_photo.dart`
- Test: `test/screens/login_profiles_test.dart`

**Interfaces:**
- Produces: `List<AccountModel> profileTiles(List<AccountModel> accounts, List<KinosProfile> profiles)` : un compte par profil, le dernier utilisé, avec le nom et la photo du profil.

La réorganisation des vignettes garde ensemble les comptes d'un profil. Changer la photo ou le nom s'applique au serveur d'origine et au profil. « Se déconnecter » appelle `signOutProfile` et nomme le profil.

- [ ] **Step 1: Écrire les tests** : `two linked accounts make one tile` ; `it opens the last used server` ; `name and photo stay the profile's on another server` ; `reordering keeps linked accounts together`.
- [ ] **Step 2:** échec. — [ ] **Step 3: Implémenter.** — [ ] **Step 4:** PASS.
- [ ] **Step 5: Commit** `feat(login): one tile per profile`

### Task 11: Page Serveurs et sélecteur

**Files:**
- Create: `lib/profiles/servers/servers_screen.dart`, `add_server_window.dart`, `server_selector.dart`
- Modify: `lib/screens/settings/profile_settings_page.dart`, `lib/screens/settings/search/settings_search_index.dart`, `lib/widgets/navigation_scaffold/components/side_navigation_bar.dart`, `lib/routes/auto_router.dart` et `auto_router.gr.dart` (à la main)
- Test: `test/profiles/servers_screen_test.dart`, `test/profiles/server_selector_test.dart`

**Interfaces:**
- Consumes: `serverSwitcherProvider`, `server_linker`, `serverReadDatesProvider`

Page « Serveurs » dans les réglages du profil : par ligne, nom, compte, « Lu il y a 3 h » ou « Pas encore lu », état de Seerr ; actions Ouvrir, Renommer, Retirer. La page de profil est déjà en deux moitiés (`SettingsOwnerHeader`, 21 décembre) : « Profil Kinos », où va la ligne « Serveurs », puis « Compte sur <serveur> », qui suit le serveur ouvert. Un seul « profil » à l'écran, la personne ; chez un serveur, c'est toujours un « compte ». « Changer d'utilisateur » devient « Changer de profil ». Le réglage Seerr quitte la page de profil pour cette ligne quand il y a deux serveurs ou plus, et ne se modifie que sur le serveur actif : ailleurs, la ligne propose « Ouvrir ce serveur ». L'ajout est une `KinosWindow` : `LoginServerStep`, puis nom et mot de passe. Quick Connect n'est pas dans ce premier lot.

Messages :

- `ownProfile` : « Ce compte a déjà son propre profil sur cet appareil. »
- `alreadyLinked` : « Ce serveur est déjà dans votre profil. »
- `badCredentials` : « Nom ou mot de passe refusé par le serveur. »
- `unreachable` : « Ce serveur ne répond pas. »
- Retrait : « Retirer <nom> ? Kinos oublie ce serveur et son compte Seerr. Vos séances restent dans le journal. »

Sélecteur : une ligne de la capsule, sous le logo, à partir de deux serveurs ; `showGlassMenu`, serveur actif coché. Après `switchTo`, `replaceAll([const DashboardRoute()])`. Le serveur actif reste sélectionnable hors ligne.

- [ ] **Step 1: Écrire les tests** : `one server: no selector and no moved setting` ; `two servers: the selector lists both and marks the active one` ; `arrows and Enter switch server` ; `each failure shows its message and keeps the form` ; `the last server has no Remove` ; `settings search finds Serveurs`.
- [ ] **Step 2:** échec. — [ ] **Step 3: Implémenter.** — [ ] **Step 4:** PASS, puis `flutter analyze` sans nouvelle alerte.
- [ ] **Step 5: Commit** `feat(settings): the Servers page and the server selector`, puis `flutter test` complet. Montrer les deux écrans à l'utilisateur avant le lot 4.

---

# Lot 4 — D'un serveur à l'autre

### Task 12: Retrouver un titre, son affiche et sa fiche

**Files:**
- Create: `lib/profiles/servers/server_item_resolver.dart`
- Modify: `lib/providers/image_provider.dart` (adresse explicite), `lib/stats/stats_screen.dart:51-164,240-253,468-506`, `lib/stats/history/history_section.dart:130,220`, `lib/stats/history/history_providers.dart:322-334`, `lib/stats/history/collection_screen.dart:129`, `lib/stats/wrapped/wrapped_media.dart:39-58,95,146`, `lib/letterboxd/letterboxd_matching.dart`, `lib/letterboxd/letterboxd_identify_dialog.dart:220`, `lib/letterboxd/home/`, `lib/recommendations/` (là où un `LetterboxdWork` est lu)
- Test: `test/profiles/server_item_resolver_test.dart`

**Interfaces:**
- Produces: `serverItemResolverProvider` avec `Future<String?> localId(ViewingEvent event)`, `String? localWorkId(LetterboxdWork work)` et `String? originImageUrl(ViewingEvent event)`

`localId` rend `jellyfinId` si `jellyfinServer` est le serveur actif ; sinon il cherche dans `libraryIndexProvider` par TMDB, et pour un épisode la série par TMDB puis `showsSeriesIdEpisodesGet` par saison et numéro. Aucun des fichiers modifiés n'utilise plus `event.jellyfinId` directement. Affiche : actif, origine, TMDB, repli actuel. Clic sur un ticket absent d'ici : le menu propose « Ouvrir sur <nom> », qui change de serveur puis ouvre la fiche.

- [ ] **Step 1: Écrire les tests** : `a foreign id is never sent to the active server` ; `a film is found by TMDB id` ; `an episode is found by series, season and number` ; `no match returns null` ; `poster order: active, origin, TMDB, fallback` ; `Open on B switches, then opens the title` ; `on B, a Letterboxd film that only A has never opens and is not labelled « Dans la bibliothèque »`.
- [ ] **Step 2:** échec. — [ ] **Step 3: Implémenter.** — [ ] **Step 4:** `flutter test test/profiles test/stats` → PASS ; `grep -rnE "\.jellyfinId" lib/stats lib/letterboxd lib/recommendations` ne montre plus que le modèle, le journal, la clé locale, l'appariement et le résolveur.
- [ ] **Step 5: Commit** `feat(journal): tickets work from any server`

### Task 13: Déjà vu ailleurs

**Files:**
- Create: `lib/stats/seen_elsewhere.dart`
- Modify: `lib/recommendations/providers/recommendation_providers.dart` (filtre des candidats, près de la ligne 78), la vignette d'affiche commune et `lib/screens/shared/media/episode_posters.dart:342`
- Test: `test/stats/seen_elsewhere_test.dart`

**Interfaces:**
- Produces: `seenElsewhereProvider` : `({Set<int> movies, Set<int> series, Set<String> episodes})`, identifiants TMDB et clés `ep:` ; `bool isSeenElsewhere(ItemBaseModel item)`

Ne compte que les séances Kinos ou Jellyfin d'un serveur autre que l'actif, terminées. Une séance Letterboxd seule ne compte pas : le comportement actuel ne change pas. Vide avec un seul serveur. La vignette porte « Déjà vu » si le titre n'est pas vu ici. Un film ou une série dont un épisode est au journal sort des candidats, pas du profil de goût.

- [ ] **Step 1: Écrire les tests** : `seen on B, unwatched on A: badge and no recommendation` ; `one episode seen elsewhere drops the series` ; `it still feeds the taste profile` ; `seen here: the usual mark only` ; `one server: nothing changes` ; `the server is never written to`.
- [ ] **Step 2:** échec. — [ ] **Step 3: Implémenter.** — [ ] **Step 4:** PASS.
- [ ] **Step 5: Commit** `feat(home): titles already seen on another server`

### Task 14: Vérification d'ensemble

- [ ] **Step 1:** `flutter test` et `flutter analyze` : aucun échec, aucune nouvelle alerte.
- [ ] **Step 2:** Copier la base et les préférences réelles, ouvrir la nouvelle version : journal, notes, tickets, Letterboxd, AniList, suivis et clé TMDB identiques.
- [ ] **Step 3:** Avec l'utilisateur et un compte sur un deuxième serveur : ajouter, changer pendant une lecture, relire le journal sur A puis sur B, couper B, retirer B. Compter les séances avant et après chaque étape.
- [ ] **Step 4:** Mettre à jour `CLAUDE.md`, `PROJET.md` et la mémoire. Commit `docs: several servers per profile`. Ni tag ni push sans demande.
