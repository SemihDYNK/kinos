# Recalage automatique des sous-titres

14 décembre 2026. Livré : le recalage sur une autre piste du fichier, décalage
et vitesse. Étudiée, non faite : la détection de voix.

## Ce qui est fait

« Recaler automatiquement », dans le menu Sous-titres du lecteur, page
« Régler les sous-titres » (`player_subtitle_menu.dart`).
Il compare les débuts de réplique de la piste affichée à ceux d'une piste
texte intégrée au fichier, même dans une autre langue : chaque paire de
débuts vote pour son écart, le plus voté l'emporte s'il tient dans les six
sections du film. Calcul : `lib/playback/subtitle_align.dart`, en isolat ;
enchaînement : `lib/playback/subtitle_auto_sync.dart`.

Mesuré sur *À couteaux tirés* (1 659 répliques françaises, 2 616
anglaises), environ 80 ms de calcul pour les sept vitesses :

| Cas | Confiance | Résultat |
|---|---|---|
| Français contre anglais, décalé de 2,5 s, 40 s ou 5 min | 0,70 | recalé |
| Une réplique sur cinq seulement | 0,75 | recalé |
| Sans rapport (même film glissé de 11 à 47 min, dix essais) | 0,04 au plus | refusé |
| Autre vitesse (six rapports entre 23,976, 24 et 25) | 0,70 | vitesse et décalage retrouvés |
| Extrait de 25 minutes, aux sept vitesses | 0,74 | vitesse et décalage retrouvés |
| Autre montage (20 s ajoutées en cours de film) | 0,36 à 0,59 | refusé par les sections |

Seuil : 0,25.

**Précision : une demi-seconde.** Deux équipes ne font pas démarrer leurs
répliques au même instant : sur ce film, la piste française intégrée part
0,45 s après l'anglaise, d'un bout à l'autre. Sous 0,5 s d'écart, rien n'est
changé et la fenêtre le dit. Une piste de la même langue sert donc de
repère en premier.

**Limites :** piste affichée en image (PGS, VobSub), film sans autre piste
texte intégrée, et titres téléchargés hors ligne (leurs pistes y sont toutes
notées externes) : la fenêtre répond que ce n'est pas possible.

## Ce que cela coûte au serveur

Mesuré sur le vrai serveur (Jellyfin 12.4), un film jamais demandé :

- première piste : **12,4 s** ; ensuite, toutes les pistes du film : 0,1 à
  0,2 s ;
- le serveur répondait en 0,09 s avant comme après. Pendant l'extraction,
  sa charge n'a pas été relevée.

Dans le code de Jellyfin : un seul ffmpeg lit tout le fichier, sans décoder
l'image, en sort toutes les pistes d'un coup (depuis la 10.10) et les garde.
La durée suit donc le poids du fichier ; un très gros 4K peut demander
plusieurs minutes. Cette lecture **ne s'arrête pas** si le client part, dans
la limite de 30 minutes. D'où : jamais d'appel automatique, jamais deux
demandes à la fois, rien de relu pour un même titre. Avant la 10.10, chaque
piste coûterait une lecture entière, trois repères au plus.

## La vitesse (23,976 / 24 / 25 im/s)

Un sous-titre tiré d'une version à une autre vitesse dérive : juste au
début, plusieurs minutes d'écart à la fin. Le calcul essaie la vitesse
normale, puis les six rapports possibles ; une autre vitesse n'est choisie
que si elle fait nettement mieux. Rien de plus n'est demandé au serveur.

mpv l'applique avec `sub-speed` : temps vidéo = temps du sous-titre ×
vitesse + décalage, vérifié en cours de lecture sur mpv 0.42. Elle est
retenue avec le décalage (`-1250@1.0427…`), remise à 1 pour chaque nouvelle
piste, affichée à côté du décalage, et « Réinitialiser » l'enlève aussi. Il
n'y a pas de réglage manuel de la vitesse.

Un autre montage demanderait un décalage par section : mpv n'a pas de
réglage pour cela, il faudrait réécrire le fichier de sous-titres.

## Étudié : la détection de voix

Elle servirait aux films sans autre piste texte et lèverait le doute de la
demi-seconde. Estimations, non mesurées :

- **Le son.** Il est mêlé à l'image dans le fichier. L'extraire depuis le
  client fait télécharger le film entier. Par le serveur : une lecture
  complète, plus le décodage et le réencodage du son, en général une à
  quelques minutes de processeur, sans cache réutilisable garanti. C'est
  plus lourd que l'extraction des sous-titres, sur un serveur déjà fragile.
- **Par extraits** (trois passages de 5 minutes) : 10 à 15 % du film. C'est
  la seule forme raisonnable ; la confiance reposerait sur une centaine de
  répliques au lieu de 1 600.
- **Le détecteur.** Un simple seuil d'énergie confond voix, musique et
  bruitages. Un modèle léger (Silero, environ 2 Mo) marche bien mieux mais
  ajoute onnxruntime, une dizaine de Mo et une compilation native par
  système (Linux, Windows, macOS).
- **Travail** : une à deux semaines, l'essentiel en intégration native.

Pas conseillé maintenant. Si le besoin se confirme, sa place est dans
l'extension compagnon : le serveur a le fichier sous la main, calcule une
fois et sert tous les profils.
