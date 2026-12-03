# Tutoriel de premier démarrage — conception

3 décembre 2026.

## But

Après l'ajout d'un serveur, guider le réglage du confort (apparence,
lecture) puis des services (Seerr, Letterboxd, AniList, Sonarr/Radarr),
sans que la personne ait à fouiller les réglages.

Réussi quand : un nouveau venu peut tout régler depuis une seule fenêtre,
peut tout passer, et retrouve ensuite chaque choix dans les réglages.

## Ouverture

- Une fois par profil, **profils existants compris**, à l'arrivée sur
  l'accueil, une fois l'intro et l'ouverture terminées.
- Jamais hors ligne, jamais sur l'écran de verrouillage, jamais dans une
  fenêtre secondaire.
- « Terminer » ou « Quitter le tutoriel » le marquent comme vu. Fermer
  l'application en cours de route le fait revenir au lancement suivant.
  Échap équivaut à « Quitter », avec confirmation.
- « Revoir le tutoriel » dans les réglages le relance.

## Fenêtre

Un assistant pas à pas dans une grande fenêtre de verre (`GlassDialog`) :
à gauche la liste des étapes (cochées, en cours, à venir), à droite le
contenu, en bas Retour, Passer, Suivant. « Quitter le tutoriel » sous la
liste. La liste est cliquable pour revenir à une étape.

Tout est atteignable au clavier directionnel, avec un focus visible.
Les raccourcis ne sont pas affichés dans la fenêtre (choix après la
maquette). Dans la liste des étapes, un service n'est coché que s'il est
réellement configuré ; une étape passée reste vide.
Jetons du thème seulement. Changement d'étape : l'ancienne sort, puis la
nouvelle entre (`AppMotion.swapOut` / `swapIn`).

## Étapes

| # | Étape | Contenu |
|---|---|---|
| 1 | Bienvenue | À quoi sert le tutoriel ; tout reste réglable ensuite. |
| 2 | Apparence | Teinte bridée / vive avec aperçu ; intro (style, moment, son) avec « Aperçu » ; langue de l'application ; épisodes sans spoil. |
| 3 | Lecture | Langue audio, langue et mode des sous-titres ; épisode suivant automatique ; qualité hors de chez soi. |
| 4 | Seerr | Connexion ; une fois connecté, Prochainement et sa région. |
| 5 | Letterboxd | Pseudo (amis, journal) ; import de l'archive ZIP, facultatif. |
| 6 | AniList | Connexion par le navigateur et jeton. |
| 7 | Sonarr et Radarr | Adresse, clé API, test. **Administrateurs Jellyfin seulement.** |
| 8 | Terminé | Récapitulatif de ce qui est actif. |

Un service déjà configuré est coché d'emblée et montre son état à la place
du formulaire. Un réglage affiche sa valeur actuelle : « Suivant » sans y
toucher ne change rien. Chaque choix s'enregistre aussitôt (comme dans les
réglages) ; « Passer » ou « Quitter » n'annulent rien.

Restent hors du tutoriel : moteur de lecture et options techniques,
téléchargements, raccourcis, dispositions, rangées de l'accueil, taille
des affiches, qBittorrent.

## Découpage technique

Dossier neuf `lib/onboarding/` :

- `onboarding_store.dart` — le drapeau « vu » par profil
  (SharedPreferences, clé `onboarding:v1:<serveur>:<utilisateur>` ; aucun
  secret).
- `onboarding_steps.dart` — la liste des étapes d'un profil (l'étape Arr
  dépend du rôle) et l'état « configuré » de chacune. Logique pure, testée.
- `onboarding_dialog.dart` — la fenêtre et la navigation.
- `steps/` — une vue par étape.

Les formulaires ne sont pas dupliqués. Le corps de chaque fenêtre de
réglage existante devient un widget partagé, utilisé par la fenêtre et par
l'étape :

- `SeerrConnectionDialog` (700 lignes, le plus gros morceau) ;
- fenêtre du compte AniList ;
- fenêtre des amis Letterboxd, et import Letterboxd (l'étape ouvre la
  fenêtre d'import existante par-dessus : liste trop grande pour être
  intégrée) ;
- cartes Radarr et Sonarr de `ArrSettingsScreen`.

Les réglages d'apparence et de lecture appellent les mêmes fournisseurs que
les pages de réglages.

Déclenchement : depuis `NavigationScaffold`, quand la page de démarrage est
prête et le rideau retiré. Un changement de profil pendant le tutoriel le
ferme sans le marquer vu.

## Aperçus

- **Teinte** : un fond de fiche réduit (`DetailMeshPainter`) fait avec un
  film récent de la bibliothèque, qui change avec le choix. Sans film
  disponible : teinte de repli.
- **Intro** : « Aperçu » rejoue l'intro en plein écran, puis revient au
  tutoriel. C'est le point risqué : l'intro est liée à l'écran de
  démarrage, et sous Linux une texture vidéo peinte deux fois fait tomber
  Kinos. À essayer en premier, à part. Si ce n'est pas sûr, l'aperçu
  devient une image fixe par style, et on en reparle avant de continuer.

## Erreurs

Chaque étape garde les messages d'erreur de sa fenêtre actuelle. Une
connexion qui échoue ne bloque pas : « Passer » reste toujours actif.

## Tests

- Étapes selon le profil (administrateur ou non), états « configuré ».
- Drapeau : vu après Terminer et Quitter, pas après un changement de
  profil ; une fois par profil.
- Fenêtre : Suivant, Retour, Passer, Échap, parcours au clavier seul, sans
  débordement à la taille minimale de la fenêtre.
- Les fenêtres de réglage existantes gardent leurs tests après extraction.

## Ordre de réalisation

1. Essai de l'aperçu d'intro.
2. Drapeau, étapes, fenêtre avec Bienvenue et Terminé.
3. Apparence et Lecture.
4. Services, un par un (extraction du formulaire, puis étape).
5. Déclenchement automatique et « Revoir le tutoriel », activés en dernier.

Textes en français ; les traductions rejoignent le lot de la version
distribuable.
