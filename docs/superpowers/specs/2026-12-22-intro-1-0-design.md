# L'intro de la mise à jour 1.0

Conception validée sur maquette le 22 décembre 2026
(`.superpowers/brainstorm/kinos-1-0/intro-1-0-lignes.html`, hors de git :
elle contient des affiches).

## Ce qu'on voit

1. Du noir, sans Galaxie devant (demande de l'utilisateur, 23 décembre).
2. Une seule ligne de lumière monte en biais : le premier film du journal. Elle s'ouvre sur son image, le titre et la date à
   côté.
3. Les lignes suivantes arrivent une à une, puis par dizaines : **un film, une
   ligne**, dans la couleur de son affiche. Jusqu'à huit films notés 5/5
   s'ouvrent chacun depuis sa ligne, avec leur titre, puis se referment. La
   caméra avance ; les lignes trop proches sont floues et légères.
4. Toutes **se rejoignent** en un faisceau blanc. Il s'affine : presque le
   silence.
5. **L'impact** : le faisceau éclaire « KINOS », puis se dédouble et ouvre
   l'accueil, déjà prêt derrière.
   Les lettres sont en verre fin (`shaders/intro_word.frag`, choisi le
   23 décembre parmi cinq matières ; le verre plein faisait bloc) : l'intérieur
   transparent, dans la couleur des films, les bords éclairés par le faisceau et parcourus d'un
   éclat, et la lumière qui les traverse part en rayons aux teintes des films
   ouverts. Un reflet penché passe une fois. Le faisceau (`intro_light.frag`) : un cœur
   blanc et des brins fins. Sur une machine trop lente, les lettres polies et le
   faisceau simple d'avant.

Environ 15 secondes, pendant que l'accueil charge.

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
- Pour la mise au point : `KINOS_UPDATE_INTRO=1`, qui ne note rien.
- Le style choisi ne compte pas ce jour-là. Profil verrouillé : elle se joue sans
  ses films.

## La version courte : le style « 1.0 »

Demandée le 22 décembre 2026, à la place de la galerie de verre dans les réglages
et le tutoriel : 1.0, Galaxie ou Aurore. Qui avait choisi la galerie passe à
« 1.0 ». Galaxie reste le style par défaut sous Linux et macOS, « 1.0 » ailleurs.

- Environ huit secondes. L'écran se remplit de lignes de
  toutes les couleurs dès le début (`fullCrowd`, 360 au moins), même si les films
  manquent ou arrivent trop tard.
- Le réglage « Animation » choisit la longueur (23 décembre) : Complète, la
  longue ; Rapide, la courte ; Automatique, la longue au premier lancement depuis
  le démarrage de l'ordinateur, puis la courte. L'aperçu des réglages suit.
- Quatre films tirés au hasard, le premier compris. Si l'image du premier n'est
  pas arrivée, un autre prend sa place. Les images du démarrage suivant se
  chargent pendant l'utilisation, vingt secondes après l'ouverture, une à la fois.
- Elle se joue pendant que l'accueil charge. Pas prêt à la fin, elle reste sur le
  mot, trente secondes au plus. Passée d'un clic trop tôt, elle va au mot et
  s'ouvre dès que possible.
- Sans compte : Galaxie. Profil verrouillé : la galerie, ses films ne se montrent
  pas.

## Ce qui ne doit jamais arriver

- **Attendre.** L'accueil se prépare derrière. Le journal
  est lu en local, avec un délai : passé ce délai, les lignes partent sans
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
| Animations réduites | « KINOS » en fondu, puis l'accueil |
| Son coupé | La même intro, muette |

## Les couleurs

La dernière ligne et la lumière de « KINOS » prennent la couleur du dernier film
ouvert ; deux reflets au plus viennent des autres films ouverts, les plus proches
de sa teinte (23 décembre). Elle se lit dans l'image qui vient de s'ouvrir, pas
dans son affiche, dont la moyenne est presque toujours brune. Un film en noir et
blanc laisse la place à celui d'avant.
Dans la longue, le premier film reste le premier vu ; les suivants sont tirés
parmi les 5/5, différents à chaque fois, et préparés pendant l'utilisation.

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
Ils se chargent ensemble dès le lancement ; la première ligne les attend, une
seconde et demie au plus, pour ne pas partir muette.
Passée d'un clic, l'intro se tait aussitôt.
