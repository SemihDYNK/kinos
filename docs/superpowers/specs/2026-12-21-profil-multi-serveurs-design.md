# Kinos — un profil, plusieurs serveurs Jellyfin

Statut : à relire par l'utilisateur avant le plan d'implémentation.

## But

Un profil Kinos relie plusieurs serveurs Jellyfin (le sien, celui d'un ami).
Chacun se parcourt et se lit comme une bibliothèque. Le journal, les tickets,
les statistiques, les notes et les goûts restent communs au profil.

Réussi si :

- un profil d'aujourd'hui retrouve toutes ses données, sans migration ;
- passer d'un serveur à l'autre n'efface ni ne mélange rien ;
- une séance vue chez un ami apparaît dans les tickets et les statistiques ;
- un profil à un seul serveur ne voit aucune différence.

## Décisions prises avec l'utilisateur (21 décembre 2026)

- Tous les serveurs sont des bibliothèques, pas de simples sources de séances.
- Diverger de l'amont dans la couche données est assumé.
- Plusieurs Jellyfin d'abord. Plex ensuite, dans une conception à part, à
  partir de `2026-10-29-kinos-plex-design.md`.
- Aucun compte séparé n'existe déjà sur un deuxième serveur : pas de fusion
  de deux journaux.

## Hors de ce chantier

- Plex.
- Accueil, bibliothèque ou recherche mêlant plusieurs serveurs.
- Synchroniser l'état « vu » ou la reprise d'un serveur à l'autre.
- Fusionner deux profils existants.

## Principe

Un seul serveur est actif à la fois. Changer de serveur remplace le compte
actif (`userProvider`) sous le même profil. Les 90 fichiers qui utilisent
`jellyApiProvider` continuent de parler au serveur actif, sans modification.

Écarté :

- **Un client par serveur, choisi par chaque appelant** : 90 fichiers à
  reprendre pour un résultat que l'utilisateur ne verrait pas.
- **Catalogues fusionnés** : doublons, tri, pagination et reprise à résoudre
  partout. Possible plus tard, sur la base posée ici.

## Le profil

Nouveau dossier `lib/profiles/servers/`, en Dart simple avec un JSON écrit à
la main :

```
KinosProfile  id, name, avatar, servers
ProfileServer serverId, userId, label
```

- Rangé dans SharedPreferences, à côté de la liste des comptes : la lecture y
  est immédiate. Depuis la base, le profil serait inconnu un instant au
  démarrage et des données iraient au mauvais endroit. Ni nouvelle table, ni
  nouveau champ freezed : `build_runner` reste interdit.
- Aucun secret dedans. Les jetons restent dans le coffre, sous
  `serverId:userId`, comme aujourd'hui.
- `id` est la partie `[serveur, utilisateur]` que contiennent déjà les portées
  Letterboxd et Kinos du premier compte. Les portées produites sont donc
  identiques au caractère près.
- Un compte sans profil enregistré est un profil à un serveur, calculé à la
  volée. Rien n'est écrit tant qu'on n'ajoute pas de deuxième serveur.
- Le **serveur d'origine** est celui inscrit dans `id`. Une donnée sans serveur
  indiqué lui appartient, même si ce serveur a été retiré depuis.
- Le serveur actif est le compte utilisé en dernier (`lastUsed`), comme
  aujourd'hui au démarrage.

## Où va chaque donnée

Règle posée par l'utilisateur : ce qui décrit **la personne** va au profil
Kinos (AniList, Letterboxd, TMDB, journal, notes) ; ce qui dépend **d'un
serveur** va au compte de ce serveur (Seerr, bibliothèque, reprise).

`letterboxdScopeProvider` suit aujourd'hui le compte actif. Il suivra le
profil, et toutes les portées `kinos:` qui en dérivent avec lui.

| Donnée | Portée | Changement |
|---|---|---|
| Journal, lieux, formats, citations | Profil | Portée ; serveur noté par séance |
| Dates choisies à la main | Profil | Clé préfixée par le serveur |
| Notes Kinos | Profil | Clé préfixée pour un film sans TMDB |
| Letterboxd, réglages des recommandations | Profil | Portée |
| Suivis de Prochainement | Profil | Portée |
| Cache de Prochainement | Serveur | Clé par serveur |
| Compte AniList, liens et plages corrigés à la main | Profil | Portée ; clé par TMDB ou TVDB |
| File d'envoi AniList | Serveur | Aucun |
| Clé TMDB | Profil | Aujourd'hui par appareil : à déplacer |
| Index, « Du moment », recommandations calculées | Serveur | Aucun |
| Pistes et décalage de sous-titres retenus | Serveur | Aucun |
| Téléchargements, file de lecture | Serveur | Aucun |
| Compte Seerr | Serveur | Aucun |
| Sonarr, Radarr | Appareil | Aucun |

**Seerr** sait ce que **ce** serveur possède : il change avec le serveur actif.
Sur un serveur sans Seerr, ses pages disparaissent, comme aujourd'hui.

**AniList.** Une correction faite à la main sur A vaut aussi sur B. Elle est
retrouvée par l'identifiant TMDB ou TVDB de la série et le numéro de saison.
Les corrections existantes, rangées par identifiant Jellyfin, restent lues sur
le serveur d'origine. Une plage d'épisodes n'est reprise sur un autre serveur
que s'il numérote les épisodes de la même façon ; sinon la série y est traitée
comme jamais corrigée. Entre deux corrections, la plus récente l'emporte. Un
titre sans identifiant externe garde une correction propre à son serveur. La
file d'envoi reste par serveur, car elle relit l'épisode ; déconnecter AniList
vide celles de tous les serveurs du profil.

**Clé TMDB.** Elle est aujourd'hui commune à tous les profils de l'appareil
(`tmdb:apiKey` dans le coffre). Une seule fois, elle est copiée dans chaque
profil existant, relue pour vérification, puis l'ancienne est supprimée. Un
nouveau profil commence sans clé.

### Identifiants locaux

Un identifiant Jellyfin ne vaut que sur son serveur. Deux serveurs peuvent
même donner le même identifiant à deux titres, car Jellyfin le calcule à
partir du chemin du fichier.

Une seule fonction fabrique ces clés : `jellyfin:<id>` pour le serveur
d'origine (inchangé), `jellyfin:<serverId>:<id>` pour les autres.

Pour retrouver un titre sur le serveur actif, `ServerItemResolver` cherche
dans l'index local par identifiant TMDB ou TVDB. Pour un épisode, il cherche
la série, puis la saison et le numéro. Sans correspondance, le titre est
traité comme absent de ce serveur, jamais ouvert avec un identifiant étranger.

## Journal

1. **Serveur de chaque séance.** `ViewingEvent` reçoit la liste des serveurs
   d'où elle vient. Absente, c'est le serveur d'origine.
2. **Relecture limitée à un serveur.** `removeSource(jellyfin)` ne retire que
   les séances du serveur relu. Une séance connue de deux serveurs perd
   seulement celui-là, puis le retrouve à la relecture. Si le serveur ne
   répond pas, rien n'est retiré : on lit d'abord, on remplace ensuite.
3. **Séances Letterboxd.** L'identifiant Jellyfin gardé par Letterboxd passe
   par `ServerItemResolver`. Quand le film n'est pas sur le serveur actif, les
   métadonnées déjà connues de la séance sont conservées.
4. **Épisodes.** `ViewingEvent` reçoit l'identifiant TMDB de la série.
   `workKeys` ajoute une clé « série, saison, numéro », avec le titre de la
   série en repli. Fins de saison et de série réunissent ainsi A et B.
5. **Doublons.** La règle actuelle s'étend aux serveurs : même œuvre à un jour
   près, une seule séance ; au-delà, deux séances.
6. **Serveurs inactifs.** Leurs dernières lectures sont relues en arrière-plan,
   un serveur après l'autre, au plus toutes les 12 heures, avec
   `createJellyfinApiForAccount`. Un serveur en panne est passé sans message.
   La page Serveurs montre la date de la dernière relecture réussie.

**Affiche d'une séance**, dans l'ordre : le serveur actif, le serveur
d'origine de la séance, TMDB, puis le repli actuel.

**Clic sur un ticket** : la fiche s'ouvre si le titre est sur le serveur actif.
Sinon, le menu propose « Ouvrir sur <serveur> », qui change de serveur.

**Limite de Jellyfin** : il ne garde que la dernière lecture d'un titre. Les
revisionnages faits hors de Kinos sur un autre serveur ne remontent pas.

## Changer de serveur

1. Arrêter la lecture, envoyer sa position et noter la séance, en attendant au
   plus 5 secondes. Au-delà, le rapport reste dans `playback_queue`.
2. Vider seulement l'état lié au serveur (accueil, vues, favoris, bibliothèque,
   Seerr). `userProvider` ne passe jamais par `null` : le profil et son
   journal restent affichables.
3. Activer l'autre compte, puis ouvrir l'accueil avec la transition de page
   habituelle.

**Réponses en retard.** Une requête partie vers A qui répond après le passage à
B est abandonnée : `JellyRequest` compare le compte au départ et à l'arrivée.
Une tâche longue (relecture du journal, import Letterboxd, envoi des rapports)
reste liée au serveur où elle a commencé : après un changement, elle s'arrête
sans rien demander ni écrire sur l'autre.

**File de lecture.** Elle est déjà filtrée par utilisateur. Les rapports en
attente pour B partent quand B redevient actif.

**Serveur injoignable.** Le mode hors ligne actuel s'applique au serveur actif.
Le sélecteur reste utilisable pour en changer.

## Déjà vu ailleurs

Un titre du serveur actif, non vu ici mais présent dans le journal :

- film ou épisode : la vignette porte « Déjà vu » ;
- film : il sort des recommandations ;
- série : elle en sort dès qu'un épisode est au journal.

L'état du serveur n'est jamais modifié. « Marquer comme vu » reste une action
de l'utilisateur.

## Interface

**Réglages du profil, page « Serveurs »** : une ligne par serveur avec son nom,
le compte, la dernière relecture et son Seerr. Ajouter, renommer, retirer. L'ajout reprend
le formulaire de connexion existant (nom et mot de passe ; Quick Connect plus
tard).

- Un compte qui a déjà son propre profil est refusé, avec l'explication.
- Retirer un serveur efface son jeton, sa file et ses caches. Ses séances
  restent au journal. Une confirmation le dit.
- Le dernier serveur ne se retire pas : c'est « Se déconnecter », qui concerne
  tout le profil.

Letterboxd, AniList et TMDB restent dans les réglages du profil. Seerr se règle
depuis la ligne de son serveur : on voit ainsi ce qui suit la personne et ce
qui suit le serveur.

**Capsule latérale** : le nom du serveur actif, visible à partir de deux
serveurs. Un clic ouvre le menu de verre habituel, entièrement utilisable au
clavier directionnel, avec un focus visible.

**Écran des profils** : une vignette par profil, pas par compte. Nom et photo
sont ceux du profil. Le verrouillage est le même pour tous ses serveurs :
copié à l'ajout, modifié partout à la fois. Changer de serveur ne redemande
pas le code.

## Ordre de livraison

Chaque lot laisse l'app utilisable.

1. **Profil et portées.** Invisible.
2. **Journal** prêt pour plusieurs serveurs. Avant toute interface : sans lui,
   changer de serveur efface des séances.
3. **Changement de serveur**, page Serveurs, sélecteur, écran des profils.
4. **Déjà vu ailleurs**, affiches et ouverture sur un autre serveur.

La règle de fork de `CLAUDE.md` sera mise à jour avec le lot 1.

## Vérifications

- Portées identiques au caractère près pour un compte existant, avec et sans
  identifiant de serveur.
- Relire A garde les séances de B ; relire un serveur en panne n'enlève rien.
- Même épisode sur A et B : fusionné le même jour, deux séances à cinq jours
  d'écart.
- Correction AniList faite sur A retrouvée sur B, et anciennes corrections
  toujours lues.
- Clé TMDB copiée dans chaque profil ; en retirer une ne touche pas les autres.
- Seerr de A jamais interrogé quand B est actif.
- Même identifiant Jellyfin sur A et B pour deux titres : jamais confondus.
- Réponse en retard de A ignorée après le passage à B.
- Changement pendant une lecture : position envoyée à A, séance notée une fois.
- Retrait du serveur d'origine : le journal reste entier.
- Parcours au clavier de la page Serveurs et du sélecteur.
- Essai réel avec deux serveurs Jellyfin avant publication.
