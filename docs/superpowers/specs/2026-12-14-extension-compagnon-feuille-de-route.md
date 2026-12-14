# Extension compagnon Jellyfin — feuille de route

14 décembre 2026. Proposition : rien n'est commencé.

## Pourquoi

Le 14 décembre, trois Kinos connectés en même temps ont suffi à bloquer
Jellyfin plusieurs fois dans la soirée. Relevé pendant un blocage :

- 12 cœurs sur 12 occupés, dont plus de 90 % en appels système ;
- une cinquantaine de connexions ouvertes sur la base ;
- environ 105 000 lectures par seconde (410 Mo/s), toutes servies par la
  mémoire : la base est relue en boucle, le disque n'y est pour rien ;
- des requêtes abandonnées par les clients, toujours en cours côté serveur.

Déclencheur probable côté Kinos : dater une saison relançait une synchro de
toute la bibliothèque par épisode. Corrigé dans l'app (une synchro par lot
de marquages, listes envoyées six par six, renvois espacés).

Il reste une limite que l'app seule ne peut pas lever : chaque Kinos ignore
ce que font les autres, et dix profils demandent dix fois la même
bibliothèque.

## But

Une extension installée sur le serveur, qui répond une fois pour tous les
Kinos et protège Jellyfin des pics.

Réussi quand : cinq Kinos ouverts ensemble, dont un qui date une saison
entière, laissent `System/Info/Public` sous 500 ms.

## Ce qu'elle ne fera pas

- Elle tourne **dans** Jellyfin : si Jellyfin est saturé par autre chose
  (analyse de médiathèque, autre application), elle l'est aussi.
- Elle ne limite pas les autres clients (Streamyfin, interface web).
- Elle n'est jamais obligatoire : sans elle, Kinos marche comme aujourd'hui.

## Étapes

### 0. Mesurer (préalable, sans extension)

- Relever les requêtes lentes de Jellyfin et celles de Kinos
  (`KINOS_TRACE_REQUESTS=1`) : accueil, fiche, saison datée.
- Vérifier sur le vrai serveur l'effet des corrections du 14 décembre.
- **Décision** : si cinq Kinos tiennent déjà, l'extension devient un
  confort et passe après la stabilisation.

### 1. Socle

- Dépôt séparé (C#), licence compatible GPL-3.0, installé par un dépôt
  d'extensions Jellyfin.
- `GET /Kinos/Info` : version et fonctions disponibles. Kinos le lit à la
  connexion et n'utilise que ce qui est annoncé.
- Authentification de Jellyfin, aucune donnée hors du serveur.

### 2. Marquage par lot

- `POST /Kinos/Played` : une liste d'épisodes et leurs dates, en une
  requête, écrite à la suite.
- Remplace une requête par épisode. Petit, utile tout de suite : bon
  premier test de l'extension.

### 3. Bibliothèque partagée

- Un seul index des films et séries en mémoire, commun à tous les profils,
  mis à jour par les événements de Jellyfin plutôt que relu.
- `GET /Kinos/Library?since=` : seulement ce qui a changé, plus l'état vu
  du profil.
- Les droits de chaque profil (médiathèques, contrôle parental) sont
  appliqués à chaque réponse : point à tester en premier.
- C'est l'étape au plus gros gain.

### 4. Accueil en une requête

- `GET /Kinos/Home` : reprises, à suivre, ajouts récents, bandeau, genres.
- Deux demandes identiques au même moment partagent le même calcul.

### 5. Garde-fou de charge

- Nombre limité de calculs lourds à la fois, tous profils confondus.
- Serveur chargé : réponse « réessayer dans N secondes », que Kinos
  respecte en gardant ses données locales à l'écran.

### 6. Vue administrateur (facultatif)

- Dans Kinos : temps de réponse, requêtes en attente, profils actifs.

## Risques

- **Versions** : une extension est liée à la version de Jellyfin ; chaque
  mise à jour majeure demande une nouvelle version de l'extension.
- **Installation** : il faut redémarrer Jellyfin, ce qui a pris plus de
  9 minutes le 14 décembre (41 000 dossiers de personnes à parcourir sur un
  disque lent).
- **Stabilité** : une extension défaillante peut faire tomber Jellyfin.
  À essayer sur un serveur de test avant le vrai.
- **Deux chemins à entretenir** : avec et sans extension.

## Ordre conseillé

0, puis 1 + 2 ensemble, puis 3. Remesurer avant de décider de 4 et 5.
