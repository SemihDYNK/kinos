# L'intro de la mise à jour 1.0

Conception validée sur maquette le 22 décembre 2026
(`.superpowers/brainstorm/kinos-1-0/intro-1-0-lignes.html`, hors de git :
elle contient des affiches).

## Ce qu'on voit

1. **Galaxie**, comme d'habitude, jusqu'à KINOS. Sa lame traverse l'écran, mais
   découvre du noir au lieu de l'accueil.
2. La lame **entièrement sortie**, une seule ligne de lumière monte en biais :
   le premier film du journal, son titre, sa date.
3. Les lignes suivantes arrivent une à une, puis par dizaines : **un film, une
   ligne**, dans la couleur de son affiche. Jusqu'à huit films notés 5/5
   s'ouvrent dans la lumière, entre deux arêtes, puis se referment.
4. Toutes **se rejoignent** en un faisceau blanc. Il s'affine : presque le
   silence.
5. **L'impact** : le faisceau éclaire « KINOS 1.0 », puis se dédouble et ouvre
   l'accueil, déjà prêt derrière.
   Les lettres sont polies : presque blanches en haut, de la couleur du film du
   bandeau en bas, et un reflet penché comme le faisceau les traverse une fois.

Environ 15 secondes après Galaxie.

## Quand

- **Une seule fois**, au premier démarrage avec un compte. La v1.0.1 la rejoue
  une fois pour tous, nouvelles installations comprises (demande de
  l'utilisateur) ; une installation neuve d'une version plus récente que la
  1.0.x ne l'a pas.
- Reconnu à une trace laissée par une version d'avant : un lancement noté
  (`startupLastLaunch`, depuis la v0.16) ou un compte enregistré. La réponse est
  gardée (`updateIntro:1.0`) avant que ce lancement ne laisse la sienne.
- Notée comme jouée **au moment où elle part** : si quoi que ce soit échoue, elle
  ne se rejoue pas en boucle.
- Pas de « revoir » dans les réglages (choix utilisateur). Pour la mise au
  point : `KINOS_UPDATE_INTRO=1`, qui ne note rien.
- Le style choisi (Galerie, Aurore) ne compte pas ce jour-là. Si la vidéo ne
  peut pas se lire, l'intro calculée la remplace, et les lignes suivent.

## Ce qui ne doit jamais arriver

- **Attendre.** L'accueil se prépare comme d'habitude, avant la lame. Le journal
  est lu en local, avec un délai court : passé ce délai, les lignes partent sans
  lui. Une image pas arrivée à son tour laisse sa place aux lignes.
- **Rester bloqué.** Un clic ou une touche passe tout, à n'importe quel moment,
  en un fondu.
- **Ramer.** Toutes les lignes sont un seul maillage, dessiné d'un coup, sans
  flou ni calque. Si la plupart des images
  dépassent 50 ms pendant une seconde, on passe droit à l'impact. Au-delà de
  800 films, le journal est échantillonné.

## Les cas

| Cas | Ce qu'on voit |
|---|---|
| Journal fourni | Tous ses films |
| Moins de huit films | Ses films, puis ses séries |
| Journal vide | Les films de la bibliothèque, « Dans votre bibliothèque » |
| Rien du tout, ou profil verrouillé | Huit lignes neutres, sans titre |
| Animations réduites | « KINOS 1.0 » en fondu, puis l'accueil |
| Son coupé | La même intro, muette |

## Les couleurs

La couleur moyenne de l'affiche se lit dans le code flou (blurhash) que l'index
local garde déjà : aucune image à charger. Elle est relevée en clarté pour faire
une lumière, jamais changée de teinte. Un film sans couleur connue prend celle
d'un autre film du profil. Le titre est celui de la bibliothèque quand le film
y est (celui de Letterboxd est en anglais).

## Les sons

Choisis avec l'utilisateur, en CC0 sur Freesound, crédités dans `NOTICE`
(`UpdateIntroSounds`). Chacun part d'un moment de l'animation
(`UpdateIntroCues`), jamais d'une piste figée :

- **Les lignes** : un crotale par film nommé ou ouvert, à six hauteurs.
- **La montée** : un orchestre qui s'accorde, coupé quand les lignes ne font
  plus qu'un faisceau.
- **L'impact**, « la signature » : deux coups de timbale, un chœur et le
  crotale, en ré. Le premier coup tombe un quart de seconde avant l'impact.
- **L'ouverture** reste silencieuse ; l'impact finit de résonner dessus.

Même volume que les sons de Galaxie, même réglage « Son au démarrage ».
Passée d'un clic, l'intro se tait aussitôt.
