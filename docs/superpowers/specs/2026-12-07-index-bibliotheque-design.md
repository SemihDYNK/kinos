# Index local de la bibliothèque — conception

7 décembre 2026.

## But

Que les rangées de l'accueil calculées depuis la bibliothèque (Pour vous,
rangées par graine, bien notés, décennies, longs métrages, genres, Du
moment) soient là dès la fin de l'intro, au lieu d'attendre le
téléchargement complet de la bibliothèque à chaque lancement.

Réussi quand : au deuxième lancement et aux suivants, ces rangées
s'affichent sans attendre le réseau, et un changement fait ailleurs (film
ajouté, supprimé, vu) est visible au plus tard quelques secondes après.

## Mesure de départ

Relevé du 7 décembre (`KINOS_TRACE_REQUESTS=1`, un seul lancement, cache
d'images plein) :

| Moment | Événement |
|---|---|
| 0 – 1 s | préchargement sous l'intro |
| 9,6 s | accueil révélé |
| 12,4 s | début du téléchargement des non-vus |
| 38,6 s | fin (7 pages de 200 : 6 s seule, 14,6 s à quatre en parallèle) |
| 38,9 s | affiches des rangées calculées |

Le temps est côté serveur ; le calcul des rangées prend moins de 0,4 s.
Rien de cette bibliothèque n'est gardé entre deux lancements.

## Ce qui existe déjà

`loadDiscoveryLibrary` (`lib/recommendations/seerr/discovery_library.dart`)
fait déjà, pour la seule rangée « À découvrir » :

- les métadonnées lourdes (genres, personnes, studios, mots-clés) gardées
  en JSON dans `DiscoveryCacheEntries` ;
- à chaque passage, un **inventaire léger** (identifiants, identifiants
  externes, état vu, pages de 500, sans personnes) ;
- les **titres modifiés** depuis la dernière synchro (`minDateLastSaved`) ;
- les **titres nouveaux** demandés par identifiants, par lots de 50 ;
- les titres absents de l'inventaire retirés.

Cette synchro tourne déjà sur le vrai serveur. L'index la généralise à
tout l'accueil plutôt que d'en écrire une seconde.

## Conception

### Stockage

Table existante `DiscoveryCacheEntries` (portée, clé, JSON) : **aucune
nouvelle table, aucune migration, pas de `build_runner`**.

- Portée : `library:<serveur>:<profil>` (la bibliothèque visible et l'état
  vu dépendent du profil).
- Clé : `index:v<N>`. `N` est le **numéro de version** : le changer suffit
  à faire ignorer l'ancien index, reconstruit au lancement suivant.
- Durée : 30 jours sans lancement, après quoi l'index est reconstruit.
- Contenu par titre, liste blanche : identifiant, nom, titre original,
  type, année, date de première, date d'ajout, note, durée, classification,
  genres, studios, mots-clés, identifiants externes, étiquettes d'images,
  état de l'utilisateur (vu, favori, nombre de lectures, dernière lecture,
  progression), et les personnes réduites au nécessaire (nom, type,
  identifiant ; réalisateurs et acteurs seulement).
- Jamais de chemin de fichier, de flux ni d'URL.

### Fournisseur

`libraryIndexProvider` (`lib/recommendations/library_index/`), par profil :

1. **Lecture du disque**, publiée aussitôt si l'index existe.
2. **Synchro en arrière-plan** : inventaire léger, titres modifiés, titres
   nouveaux, suppressions. L'état vu vient toujours de l'inventaire du
   jour.
3. **Nouvelle publication seulement si quelque chose a changé**, pour que
   les rangées ne se recalculent pas pour rien. L'ordre des rangées reste
   stable : leur tirage dépend de la graine de session.
4. Écriture de l'index.

Sans index (premier lancement, version changée) : chargement complet
actuel, avec son aperçu de première page, puis écriture.

`unwatchedLibraryProvider` et `playedItemsProvider` gardent leur nom et
leur type, et deviennent des vues de l'index (non vus / vus). Leurs six
consommateurs ne changent pas. `resumableItemsProvider` reste une requête
directe (200 ms).

Le JSON est décodé hors du fil principal ; la conversion en modèles se
fait par tranches pour ne pas faire sauter d'images à la révélation de
l'accueil.

### Fraîcheur

- **Vu / pas vu** : après une lecture terminée ou un marquage à la main,
  le titre est mis à jour dans l'index en mémoire et sur disque, sans
  attendre le serveur.
- **Demande Seerr** : le titre demandé est retiré tout de suite des
  rangées « à demander ».
- **Tirer pour rafraîchir** : relance la synchro.
- **Réglages** : « Vider le cache de la bibliothèque » efface l'index.
- **Hors ligne** : l'index du disque sert tel quel.

### « À découvrir »

`loadDiscoveryLibrary` lit le même index au lieu de tenir le sien : une
seule synchro par lancement au lieu de deux.

## État

Les six étapes sont livrées le 7 décembre 2026 (commits `9d1c93e2` à
`3d90f482`), pas encore publiées. Écarts par rapport au plan : la relance
par « tirer pour rafraîchir » est venue avec l'étape 4, et l'ancien
chargeur de « À découvrir » (`discovery_library.dart`) a été supprimé. Le
retrait immédiat d'un titre demandé sur Seerr est fait pour la rangée « Du
moment » (`47bf6e29` et suivants).

## Étapes

1. **Valider** : mesurer l'inventaire léger sur le vrai serveur (objectif :
   moins de 3 s) et vérifier que « non vu » de l'inventaire donne la même
   liste que le filtre serveur actuel, séries comprises. Si l'un des deux
   échoue, revoir la conception avant d'aller plus loin.
2. Index et synchro, derrière une constante pour revenir à l'ancien
   chargement (comme `useConcurrentUnwatchedFetch`).
3. Les deux fournisseurs deviennent des vues de l'index. Mesure de
   contrôle.
4. Mise à jour locale de l'état vu.
5. « À découvrir » sur le même index.
6. Rafraîchissement forcé et bouton des réglages.

Chaque étape : tests, commit, version du dock.

## Validation de l'étape 1

Sonde temporaire du 7 décembre sur le vrai serveur (1 348 titres, dont
1 276 non vus), retirée ensuite :

| Requête | Temps |
|---|---|
| Inventaire léger, sans images (3 pages de 500) | 1,5 à 2,0 s |
| Inventaire léger, avec étiquettes d'images | 2,4 s |
| Titres modifiés depuis 1 jour (2 titres) | 0,4 s |
| Titres modifiés depuis 7 jours (40 titres) | 1,0 s |

- « Non vu » calculé localement : **liste identique** à celle du filtre
  serveur (1 276 des deux côtés, aucun écart), séries comprises.
- Synchro complète attendue : environ 3 s, contre 26 s aujourd'hui.
- Poids : 4 à 8 Ko par titre avant liste blanche, soit moins de 10 Mo au
  pire ; à remesurer une fois la liste blanche appliquée.

Les deux hypothèses tiennent : la conception est gardée telle quelle.

## Mesure de contrôle (étapes 2 et 3)

7 décembre, version du dock, deux lancements à la suite :

| | Avant | Lancement qui construit l'index | Lancements suivants |
|---|---|---|---|
| Fin du chargement de la bibliothèque | 38,6 s | 36,2 s | index lu sur disque |
| Affiches des rangées calculées | 38,9 s | après 36 s | 13,3 à 16 s |
| Dernière réponse du serveur | 38,6 s | 36,2 s | 18,7 s |

Index sur disque : 2,1 Mo pour 1 348 titres. Les rangées démarrent à
12,4 s parce qu'elles attendent la levée du rideau de l'intro : c'est
désormais elle, et non la bibliothèque, qui fixe le délai.

## Tests

- Index absent, périmé, illisible, de version différente : chargement
  complet.
- Titre ajouté, modifié, supprimé, passé vu : l'index le reflète.
- Rien n'a changé : aucune nouvelle publication.
- Inventaire incomplet ou en échec : l'index précédent est gardé.
- Deux profils : deux index séparés.

## Hors périmètre

Cache des fiches (étape suivante de la feuille de route), cache des
résultats de recherche, préchargement des fiches, taille des affiches.

## Risques

- **Écart entre « non vu » local et filtre serveur** pour les séries
  partiellement vues : levé à l'étape 1.
- **Inventaire léger lent** sur une grosse bibliothèque : levé à
  l'étape 1.
- **`lib/providers/`** est une zone à garder proche de l'amont : la mise à
  jour locale de l'état vu s'y limite à un appel ajouté, le reste vit dans
  `lib/recommendations/`.
- **Poids de l'index** : estimé à quelques Mo pour 1 500 à 2 000 titres,
  à mesurer à l'étape 2.
