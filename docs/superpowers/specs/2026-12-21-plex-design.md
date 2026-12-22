# Kinos — serveurs Plex

Statut : validée le 21 décembre 2026. Plan : `../plans/2026-12-21-plex.md`.
Remplace `2026-10-29-kinos-plex-design.md` et s'appuie sur
`2026-12-21-profil-multi-serveurs-design.md`.

## But

Un profil Kinos peut relier un serveur Plex comme il relie un Jellyfin, ou
n'avoir que Plex. On y parcourt les films et les séries, on les lit, et ses
séances rejoignent le journal, les tickets et les statistiques.

Réussi si :

- un ami invité sur un serveur Plex, sans Jellyfin et sans Plex Pass, se
  connecte, lit un film à distance et retrouve sa reprise sur sa télé ;
- ses anciennes séances Plex apparaissent dans ses statistiques ;
- passer d'un Jellyfin à un Plex se fait comme entre deux Jellyfin ;
- un profil sans Plex ne voit aucune différence.

## Ce que l'essai a montré (21 décembre 2026)

Sur un vrai serveur Plex 1.43.4, à distance, avec un compte invité hors foyer
et sans Plex Pass, le propriétaire en ayant un :

| Point | Résultat |
|---|---|
| Bibliothèques, genres, collections, recherche, « à suivre » | Oui |
| Lecture du fichier d'origine, un film entier de 78 min, avec ses rapports | Oui |
| Reprise, vu, non vu | Oui, relus exacts |
| Historique | Oui, seulement les séances du compte |
| Jeton | Un par serveur, distinct de celui du compte |
| Identifiant TMDB | 48 titres sur 50 |
| Chapitres / logos | 31 / 28 titres sur 50 |
| Repères d'intro, aperçus au survol | Aucun sur 50 titres |
| Conversion (qualité réduite) | Oui : Plex la refuse (400) à une plateforme qu'il ne connaît pas, annoncée dans l'en-tête `X-Plex-Platform` |

Pas essayé : un serveur sans Plex Pass, la modification des fiches par le
propriétaire.

**Règle de Plex.** La lecture vidéo à distance demande un Pass : celui du
propriétaire, ou celui de la personne. Kinos ne contourne pas cette règle. Un
refus s'affiche en clair, avec ce qu'il faut faire.

## Principe : un traducteur

`JellyService` parle à un `JellyfinOpenApi`, que `FakeJellyfinOpenApi`
remplace déjà pour les tests. Un compte Plex garde ce client, mais ses
requêtes HTTP vont à un `PlexTranslator` au lieu du réseau : il traduit chaque
demande en appel Plex, et la réponse en JSON Jellyfin. Les écrans, les fiches, l'accueil, la file de lecture et le
journal ne savent pas à quel serveur ils parlent.

Écarté :

- **Une couche commune à Jellyfin et Plex** (conception d'octobre) : environ
  200 fichiers utilisent les types Jellyfin. Les reprendre coûterait à chaque
  fusion avec l'amont, sans rien changer à l'écran.
- **Des écrans propres à Plex** : deux interfaces à tenir.
- **Importer seulement les séances** : l'utilisateur veut des bibliothèques.

Ce que cela coûte : le traducteur dépend de la forme des objets Jellyfin, et
une demande oubliée ne se voit qu'à l'usage. D'où deux règles :

- une demande non traduite échoue avec `PlexUnsupported`, qui nomme la
  demande. Jamais une réponse vide, qui passerait pour une bibliothèque vide ;
- un filtre ou un tri inconnu échoue aussi. Plex, lui, ignore un filtre
  inconnu et rend toute la bibliothèque (vérifié).

## Structure

```
lib/plex/
  plex_auth.dart          PIN, compte, liste des serveurs
  plex_connection.dart    choix de l'adresse d'un serveur
  plex_client.dart        requêtes : en-têtes, délais, erreurs, pages
  plex_translator.dart    le traducteur (client HTTP de JellyfinOpenApi)
  plex_items.dart         titre Plex vers BaseItemDto
  plex_query.dart         filtres et tris Jellyfin vers Plex
  plex_playback.dart      pistes, adresse de lecture, repères
  plex_history.dart       historique vers séances
```

Aucun nouveau champ freezed ni nouvelle table : `build_runner` reste interdit.

Points de Kinos modifiés :

| Fichier | Changement |
|---|---|
| `service_provider.dart` | `api` rend le traducteur pour un compte Plex |
| `other_servers_backfill.dart` | `accountApiProvider` fait de même |
| `shared_provider.dart` | La déconnexion d'un compte aussi |
| `connectivity_provider.dart` | La sonde interroge `/identity` |
| `image_provider.dart` | Adresses d'images Plex |
| `custom_cache_manager.dart` | Le jeton en en-tête des images Plex |
| `server_linker.dart`, `auth_provider.dart`, écrans de connexion | Le choix Plex |
| `history_ticket.dart` | « Plex » comme lecteur, au lieu de « Jellyfin » |

`playback_model.dart` et la file de lecture ne changent pas. Les écrans qui
montrent une fonction absente de Plex la masquent (cf. plus bas).

## Reconnaître un compte Plex

- `serverId` : `plex-<machineIdentifier>`. C'est ce préfixe, et lui seul, qui
  dit qu'un compte est Plex, par une seule fonction (`isPlexServer`).
- `userId` : `<compte plex.tv>-<machineIdentifier>`. La file de lecture et des
  caches ne filtrent que par utilisateur : sans le serveur dedans, le même
  compte sur deux serveurs Plex mélangerait leurs rapports.
- L'identifiant d'un titre est son `ratingKey`, un simple nombre. Il ne vaut
  que sur son serveur, comme un identifiant Jellyfin : `localIdentity`
  s'applique sans changement.

## Connexion

**Dans le navigateur.** Kinos ouvre la page d'autorisation de Plex et attend.
Il ne demande et ne voit jamais le mot de passe. L'attente s'arrête à
l'accord, à l'annulation, à l'expiration ou à la fermeture de la fenêtre. Le
lien peut aussi être copié.

**Choix du serveur.** Un seul serveur : il est pris d'office. Plusieurs : une
liste, avec les serveurs déjà reliés marqués. Aucun : le message dit qu'il
faut accepter l'invitation sur plex.tv.

**Où.** À deux endroits :

- premier écran : « Se connecter avec Plex », à côté de l'adresse Jellyfin ;
- Réglages › Profil › Serveurs › Ajouter : « Jellyfin » ou « Plex ».

Les refus de `LinkFailure` valent aussi pour Plex (déjà relié, déjà son propre
profil, non enregistré).

**Jetons.** Celui du serveur va dans le coffre, à la place du jeton Jellyfin.
Celui du compte, dans le même coffre sous une clé à part : il sert à
retrouver l'adresse du serveur quand elle change. Tous deux sont effacés au
retrait. Jamais de jeton dans les journaux, la base ou les préférences.

Plex propose aussi des jetons courts, renouvelés chaque semaine. Le jeton
classique reste accepté : on s'en tient à lui. Un 401 affiche « Reconnectez
Plex » et garde le serveur et ses données.

**Adresse.** Plex en annonce plusieurs, dont certaines injoignables. Toutes
sont essayées ensemble, 4 secondes au plus ; on garde la locale, sinon la
distante, sinon le relais. Quand l'adresse gardée ne répond plus, la liste est
redemandée à plex.tv avant de passer hors ligne.

## Requêtes

Le client Plex reprend les protections de `JellyRequest`, que le traducteur
contourne :

- `ServerGuard` : une réponse arrivée après un changement de serveur est
  jetée ;
- une file limite les requêtes simultanées, une seule file par serveur ;
- 503 avec `Retry-After` : le serveur démarre, on attend le temps demandé ;
- le jeton passe dans l'en-tête, sauf pour le lecteur.

## Bibliothèque et fiches

Traduit : vues, listes paginées, tris, filtres (genre, année, vu, non vu, en
cours, personne, studio, note), recherche, saisons, épisodes, « à suivre »,
derniers ajouts, collections, titres proches, bonus.

- **Unités.** Plex compte en millisecondes, Jellyfin en ticks : conversion
  dans le traducteur seulement (1 ms = 10 000 ticks).
- **Genres, distribution, studios.** Une liste Plex n'en donne que quelques-uns
  par titre. L'index local, qui nourrit les recommandations, relit donc les
  titres complets par paquets de 50 (1,2 s le paquet sur le vrai serveur).
- **Images.** Demandées au serveur à la taille voulue. L'adresse est gardée en
  base avec certains caches : elle ne contient pas le jeton, que le
  gestionnaire d'images ajoute en en-tête pour ce serveur. Les teintes et le
  maillage lisent la même image et n'ont rien à changer.
- **Titres sans TMDB.** Ils s'affichent, mais n'ont ni « Déjà vu » ni
  équivalent sur un autre serveur.

## Lecture

- mpv ouvre le fichier d'origine à son adresse Plex. `PlaybackModelHelper`
  utilise déjà l'adresse complète d'une source quand elle en a une.
- Le jeton est dans cette adresse, comme aujourd'hui la clé de Jellyfin.
- Les pistes audio et sous-titres du fichier sont lues par mpv. Les
  sous-titres externes sont donnés par leur adresse.
- Les rapports passent par `playback_queue`, inchangée. Le traducteur envoie
  début, position et arrêt à Plex. Arrêté à 90 % ou plus, le titre est relu ;
  si Plex ne l'a pas marqué vu, le traducteur le fait.
- Les repères d'intro et de générique sont traduits quand le serveur en a.
- **Qualité.** Le choix de qualité marche comme sur Jellyfin : le serveur
  convertit, et la lecture repart au même endroit. Après dix secondes
  d'attente, le lecteur propose de la baisser.
- **Refus à distance.** Message : « Plex demande un Plex Pass pour regarder à
  distance sur ce serveur. Le Pass du propriétaire suffit. » Jamais une
  attente sans fin.

## Journal

- Les titres vus d'un serveur Plex sont relus comme ceux d'un Jellyfin.
- En plus, son historique donne **chaque** séance avec sa date, revisionnages
  compris, là où Jellyfin ne garde que la dernière.
- Seules les séances du compte relié sont gardées : l'identifiant du compte
  est vérifié sur chaque ligne. Le propriétaire d'un serveur reçoit celles de
  tout le monde, et s'y appelle `1` : ces lignes ne sont prises que si le
  serveur confirme son nom. Dans le doute, aucune séance n'est importée.
- Une séance dont le titre a quitté le serveur n'a plus de lien. Elle est
  retrouvée par titre et année sur TMDB, par Seerr s'il est configuré. Sinon elle
  est gardée avec son titre seul, jamais jetée ni devinée.
- Plus de la moitié des épisodes de l'historique peuvent être sans titre : la
  série, la saison et le numéro suffisent, le ticket dit « Épisode 3 ».
- Un titre encore là mais démarqué n'a aucune séance, comme sur Jellyfin.
- Marqués en masse (une saison, une bibliothèque), les titres se suivent à moins
  d'une minute l'un de l'autre, à quatre ou plus. Ils restent vus, sans date ni
  heures, et s'effacent devant une vraie séance.
- Parcourus en avance rapide, ils se suivent moins vite, mais en moins de la
  moitié de leur durée : leur date est vraie, ils comptent le temps passé
  dessus. Les deux se décident à l'affichage (`lib/stats/bulk_marks.dart`), le
  journal n'est pas modifié.
- Plex ne prend pas de date de visionnage : il note l'instant du marquage.
  Kinos retient cet instant à côté de la date choisie, et le journal montre la
  date choisie.
- La même œuvre à un jour près ne fait qu'une séance, comme entre deux
  Jellyfin. C'est le cas d'un film vu sur Plex et marqué vu sur Jellyfin.
- **Letterboxd l'emporte.** Beaucoup de films d'un journal Letterboxd ont été
  vus sur Plex. Un film qui a une date dans ce journal ne reçoit aucune séance
  de Plex, même à une autre date, même vu plusieurs fois. Sans TMDB d'un côté,
  il est reconnu par son titre, son titre original ou ses autres titres, à un
  an près. Contrepartie : un revisionnage sur Plex absent de Letterboxd ne
  compte pas.
- Dans la base, la source reste `jellyfin` (« lue sur un serveur »). Les
  tickets affichent « Plex » d'après le serveur de la séance.
- Relire Plex ne retire que les séances de ce serveur. En panne, rien n'est
  retiré.

## Ce qui n'existe pas sur Plex

Une seule liste de capacités, `serverCapabilitiesProvider`, dit ce que le
serveur ouvert sait faire. Un écran masque ce qui manque, sans le griser.

| Absent sur Plex | Pourquoi |
|---|---|
| Favori (le cœur) | Pas d'équivalent trouvé |
| Téléchargement hors ligne | Hors de ce chantier |
| Listes de lecture | Hors de ce chantier |
| Aperçus au survol | Autre format, et absents du serveur essayé |
| Recherche de sous-titres en ligne | Passe par Jellyfin |
| Recalage automatique des sous-titres | Plex refuse de donner le texte d'une piste incluse (501) |
| Administration du serveur | Propre à Jellyfin |

**Modification des fiches.** Pour le propriétaire du serveur seulement :
champs, images, identification, collections, et suppression si le serveur
l'autorise. C'est le serveur qui dit qui en est propriétaire (`/accounts`
lisible). Un invité ne voit pas ces actions.

Un compte Plex n'est jamais administrateur dans Kinos, même celui du
propriétaire : les écrans d'administration sont ceux de Jellyfin.

**Seerr** se règle par serveur, comme aujourd'hui, avec une adresse et une clé
ou un compte local. Sur un serveur Plex, l'onglet « Plex » remplace
« Jellyfin » (22 décembre) : un accord à part, que Seerr garde ; retirer le
serveur de Kinos ne le coupe donc pas.

Letterboxd, AniList, TMDB, notes et Prochainement suivent la personne : rien
ne change.

## Ordre de livraison

L'entrée « Plex » reste cachée jusqu'à la fin du lot 3 : aucune version
intermédiaire ne montre un serveur qu'on ne peut pas lire.

1. **Connexion** : compte, choix du serveur, adresse, coffre, ajout et retrait.
2. **Bibliothèque** : accueil, listes, fiches, recherche, images, index.
3. **Lecture** : pistes, rapports, reprise, vu, refus à distance, qualité.
4. **Journal** : historique, tickets, « Déjà vu ».

Après chaque lot : essai sur le vrai serveur avec le compte de test. Les
essais qui écrivent (reprise, vu) n'utilisent que ce compte.

## Vérifications

- Connexion : accord, annulation, expiration, aucun serveur, plusieurs
  serveurs, serveur déjà relié.
- Adresse : locale injoignable, adresse changée, relais seul.
- Deux serveurs Plex avec le même compte : ni rapports ni caches mélangés.
- Titre sans année, sans image, sans TMDB, sans durée ; plusieurs versions
  d'un même film ; épisode spécial (saison 0).
- Pages : première, dernière, bibliothèque vide.
- Demande ou filtre non traduit : échec nommé, jamais une liste vide.
- Aucun jeton dans les journaux, la base, les préférences ou les adresses
  d'images enregistrées.
- Réponse de Plex reçue après le passage à Jellyfin : jetée.
- Historique du propriétaire : aucune séance d'un autre compte.
- Même film sur Plex et Jellyfin le même jour : une séance ; à cinq jours
  d'écart : deux.
- Profil avec Plex seul : démarrage, tutoriel, tuile de connexion, retrait.
- Jellyfin seul : aucune différence, tous les tests actuels passent.
- En vrai, avant publication : un film entier à distance avec le compte de
  test, puis la reprise vue dans l'application Plex.
