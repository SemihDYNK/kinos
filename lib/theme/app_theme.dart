import 'package:kinos/util/motion_input.dart';
import 'package:kinos/widgets/shared/glass_button.dart';
import 'package:kinos/widgets/shared/page_motion.dart';
import 'package:kinos/widgets/shared/poster_halo.dart';
import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

/// Jetons de design du client.
///
/// Règle : aucune couleur, taille ou espacement codé en dur dans un widget.
/// Tout passe par ce fichier.

// ---------------------------------------------------------------------------
// Couleurs
// ---------------------------------------------------------------------------

abstract final class AppColors {
  /// Fond principal. Neutre, sans teinte bleue.
  static const background = Color(0xFF0A0A0A);

  /// Surface élevée. L'élévation se fait par la valeur, jamais par l'ombre.
  static const surface = Color(0xFF141414);
  static const surfaceHigh = Color(0xFF1C1C1C);
  static const surfaceHover = Color(0xFF232323);

  static const textPrimary = Color(0xFFFAFAFA);
  static const textSecondary = Color(0xFF8A8A8A);
  static const textDisabled = Color(0xFF4A4A4A);

  static const border = Color(0xFF1F1F1F);
  static const borderStrong = Color(0xFF3A3A3A);

  /// Anneau de focus. Constant, jamais teinté par la palette dynamique.
  /// C'est le repère du mode salon : il doit être identique partout.
  static const focus = Color(0xFFFAFAFA);

  /// Repli du bandeau quand l'extraction de palette échoue ou rend un gris.
  static const heroFallback = surface;

  /// Voile de contraste sous un texte posé sur une image (bandeaux,
  /// jaquettes). Noir pur : indépendant de la teinte de fond, il ne sert
  /// qu'à garantir la lisibilité quelle que soit la jaquette en dessous.
  static const scrim = Color(0xFF000000);

  static const error = Color(0xFFE05252);
  static const success = Color(0xFF4CAF7D);

  /// État intermédiaire — ni l'échec net d'[error], ni la réussite
  /// franche de [success] : un import bloqué en attente d'action, un
  /// téléchargement en retard... Introduit pour le module Arr (file
  /// d'attente Radarr/Sonarr), aucun état de ce type ailleurs jusqu'ici.
  static const warning = Color(0xFFE0A852);

  /// Piste des barres de progression posées sur une image (vignettes de
  /// reprise). Distincte de [border] : plus claire, pensée pour rester
  /// visible sur une jaquette sombre comme sur une jaquette claire.
  static const progressTrack = Color(0xFF333333);

  /// Statuts calendrier Radarr/Sonarr (film/épisode annoncé, déjà
  /// téléchargé, ou en retard sur bibliothèque) — distincts d'
  /// [error]/[success]/[warning] : ce ne sont pas des résultats
  /// d'action, mais l'état d'une sortie dans le temps.
  static const calendarAnnounced = Color(0xFF6B8AB8);
  static const calendarDownloaded = success;
  static const calendarMissing = Color(0xFFB86B6B);
}

// ---------------------------------------------------------------------------
// Espacement — multiples de 8
// ---------------------------------------------------------------------------

abstract final class AppSpacing {
  static const xxs = 4.0;
  static const xs = 8.0;
  static const sm = 12.0;
  static const md = 16.0;
  static const lg = 24.0;
  static const xl = 32.0;
  static const xxl = 48.0;

  /// Marge horizontale des écrans.
  static const screenPadding = 32.0;

  /// Écart entre cartes d'une grille.
  static const gridGap = 24.0;
}

abstract final class AppMedia {
  static const posterHeightRatio = 1.5;
  static const posterAspectRatio = 2 / 3;
  static const resumeAspectRatio = 16 / 9;
  static const resumeTargetWidth = 280.0;
  static const denseGridMinWidth = 900.0;
  static const denseGridMinColumns = 6;
  static const denseGridMaxColumns = 8;
}

abstract final class AppMediaIcons {
  static const badgeSize = 28.0;
  static const badgeIconSize = 16.0;
  static const playTargetSize = 48.0;
  static const playIconSize = 22.0;
  static const circle = BorderRadius.all(Radius.circular(999));
  static const surface = Color(0xB3141414);
}

abstract final class AppBrand {
  /// La lumière du film derrière le logo ([MarkLight]) : elle s'éteint avant
  /// le bord de la fenêtre.
  static const lightReach = 20.0;
  static const lightSteps = 24;
  static const lightRay = .045;
  static const lightRayBlur = .8;
  static const lightHalo = .22;
  static const lightHaloBlur = 5.0;

  static const markSize = 28.0;
  static const wordmarkWidth = 132.0;
  static const startupMarkSize = 128.0;
  // Le K posé est dessiné à ce multiple de la résolution de l'écran, puis
  // réduit : un anticrénelage qui ne dépend pas du moteur de rendu.
  static const startupMarkSupersample = 2.0;
  static const startupGuideWidth = 1.5;
  static const startupGuideOpacity = .6;
  static const startupApertureFeather = 28.0;
  // Creux du K (jonction des deux branches), en fraction de la taille du
  // signe depuis son centre : point d'où part l'ouverture.
  static const startupMarkNotch = Offset(-48 / 256, 0);
  static const startupWaitWidth = 96.0;
  static const startupWaitSegment = 28.0;
  static const startupWaitGap = AppSpacing.xl;
  static const startupWaitOpacity = .55;
  static const startupWaitTrackOpacity = .08;
  static const wordmarkAspectRatio = 949 / 256;
  // Intro vidéo à l'essai (tools/blender/intro_concepts.py, concept v6) :
  // rendue en 16:9, autour d'une teinte de référence (degrés) que Kinos
  // fait tourner vers la dominante du film ; à la dernière image, le mot
  // posé, centré, occupe cette fraction de la largeur de l'image (il
  // mesure 908,88 unités du signe, la caméra est à 4,9 m, objectif 32 mm).
  static const startupVideoAspect = 16 / 9;
  // Zoom lent sur l'image où la vidéo attend (agrandissement par seconde) :
  // au départ, la vitesse de la caméra en fin d'intro (le mot grossit de
  // 4,5 % par seconde), puis une dérive lente.
  static const startupVideoZoomRate = .04;
  static const startupVideoZoomRateSlow = .012;
  static const startupVideoReferenceHue = 198.0;
  static const startupVideoWordWidth = .4041;
  // Saturation appliquée à la vidéo d'après celle de la dominante (gain,
  // bornes) : rendue peu saturée, elle paraissait grise.
  static const startupVideoSaturationGain = 3.0;
  static const startupVideoSaturationMin = 1.5;
  static const startupVideoSaturationMax = 2.0;
  // La traînée derrière la lame de son ouverture (la lame elle-même est
  // dans la vidéo) : longueur (part de la largeur de l'écran), lueur, part
  // de la dominante dans sa couleur.
  static const startupVideoBladeTrail = .28;
  static const startupVideoBladeTrailGlow = .22;
  static const startupVideoBladeTint = .45;

  // Le K de verre clair (KinosGlassMark), dans le repère de 256 unités du
  // signe. En dessous de cette taille la matière se brouille : le K plat.
  static const glassMarkMinSize = 32.0;
  static const glassBodyTop = Color(0xFFF7F7F9);
  static const glassBodyBottom = Color(0xFFB9B9C2);
  static const glassRimTop = Color(0xFFFFFFFF);
  static const glassRimMid = Color(0x598D8D96);
  static const glassRimBottom = Color(0x996D6D76);
  static const glassRimWidth = 6.0;
  static const glassSpot = Color(0xF2FFFFFF);
  static const glassGlow = Color(0x4DFFFFFF);
  static const glassGlowBlur = 18.0;
  // Les lames sont posées un cran devant le fût : ombre fine à la jonction.
  static const glassSeam = Color(0xA6000000);
  static const glassSeamOffset = Offset(-2.5, 2);
  static const glassSeamBlur = 2.4;
}

abstract final class AppNavigation {
  /// Le logo dans les couleurs du film garde ce contraste sur le plus clair
  /// des fonds que le voile laisse passer sous la barre latérale.
  static const brandContrast = 3.0;
  static const brandGround = Color(0xFF6B6B6B);

  static const glassBorder = Color(0x33FFFFFF);

  /// Au-delà de ce défilement, l'ombre du haut se renforce, et le bouton
  /// retour d'une fiche se pose sur du verre.
  static const scrollThreshold = 50.0;

  /// Part de la fenêtre défilée où l'image du bandeau n'est plus à l'écran.
  static const imageGone = .5;

  /// Les voiles qui gardent la navigation lisible sans verre, sur une image
  /// claire : force au bord de la fenêtre, et distance où ils s'éteignent.
  /// De la couleur du fond des pages : invisibles hors d'une image. Ces
  /// forces sont celles d'une image blanche ; quand la clarté de l'image est
  /// connue, `veilStrength` n'en garde que ce qu'il faut.
  static const topVeil = .84;
  static const topVeilExtent = 220.0;

  /// L'ombre du haut une fois la page défilée. Pleine jusque sous le texte des
  /// onglets ([AppMotion.topShade]) : un titre qui passe dessous s'y éteint, au
  /// lieu de se mélanger à eux. Puis elle s'efface en douceur.
  static const topShade = .97;
  static const topShadeExtent = 200.0;
  static const sideVeil = .45;
  static const sideVeilExtent = 320.0;
  static const sideVeilFade = [.45, .8];

  /// Le gris le plus clair sous un onglet, sous une icône ; et ce qui reste
  /// du voile à leur hauteur.
  static const topInkGround = .41;
  static const sideInkGround = .52;
  static const topVeilAtInk = .72;
  static const sideVeilAtInk = .92;

  /// Un onglet non actif.
  static const idleTab = .85;

  /// La nappe de lumière de la page ouverte : sa force, celle du survol, et
  /// jusqu'où elle déborde de sa commande.
  static const glow = .34;

  /// Le gris le plus clair que la nappe peut faire derrière un onglet, derrière
  /// une icône : sur une image déjà claire, elle baisse.
  static const topGlowCeiling = .45;
  static const sideGlowCeiling = .56;
  static const glowHover = .6;
  static const glowReach = 26.0;
  static const inset = 12.0;
  static const collapsedWidth = 68.0;
  static const expandedWidth = 240.0;
  // En forme de gélule, comme la capsule des saisons : des bouts
  // entièrement arrondis (la moitié de la largeur repliée, de la hauteur
  // de la barre du haut), et des pastilles d'élément actif arrondies de
  // même.
  static const radius = collapsedWidth / 2;
  static const selectionRadius = rowHeight / 2;
  static const rowHeight = 48.0;
  static const iconSize = 22.0;
  static const itemGap = 4.0;
  static const borderWidth = 1.0;
  static const border = BorderRadius.all(Radius.circular(radius));
  static const selection = BorderRadius.all(Radius.circular(selectionRadius));

  /// Les rangées de la barre latérale : un peu moins hautes que larges une
  /// fois repliée, pour que la pastille active, le voile de survol et
  /// l'anneau de focus restent des gélules couchées, jamais un ovale
  /// debout. Leurs bouts sont entièrement arrondis, quelle que soit la
  /// largeur (repliée ou dépliée).
  static const railRowHeight = 42.0;
  static const railPill = BorderRadius.all(Radius.circular(railRowHeight));
}

abstract final class AppLibraryLayout {
  static const searchWidth = 320.0;
  static const filterPanelWidth = 800.0;
  static const inlineWidth = 1300.0;
}

abstract final class AppTopNavigation {
  static const indicatorHeight = 2.0;

  /// Hauteur mesurée de la capsule : sert à centrer d'autres commandes sur
  /// elle (bouton retour épinglé).
  static const capsuleHeight = 63.0;

  /// La capsule du haut garde ses coins de la barre latérale ; l'onglet
  /// actif et l'anneau de focus suivent sa courbe, en retrait d'un même
  /// écart partout (concentriques).
  static const capsuleBorder = AppNavigation.border;
  static const tabBorder =
      BorderRadius.all(Radius.circular(AppNavigation.radius - AppSpacing.xxs));
  static const searchFieldWidth = 280.0;

  /// Hauteur commune du bouton loupe et du champ ouvert : celle des onglets.
  static const searchControlHeight = AppNavigation.rowHeight;

  /// Écart entre le bas de la capsule et le voile de résultats.
  static const searchPopoverGap = AppSpacing.xs;
  static const searchPopoverWidth = 460.0;
  static const searchPopoverHeightFraction = .60;
  static const searchPopoverEmptyHeight = 96.0;
  static const resultPosterWidth = 48.0;
  static const contentInset = 100.0;
}

/// Le passage d'un serveur à l'autre (`ServerPassageView`) : deux lames de
/// verre qui se ferment, puis s'ouvrent sur le nouvel accueil.
abstract final class AppServerPassage {
  static const close = Duration(milliseconds: 560);
  static const open = Duration(milliseconds: 720);
  static const nameIn = Duration(milliseconds: 640);
  static const nameOut = Duration(milliseconds: 160);

  /// L'avance du nom, qui s'efface, sur les lames, qui s'ouvrent.
  static const nameLead = Duration(milliseconds: 90);
  static const swap = Duration(milliseconds: 420);

  /// Le temps de lire le nom, même si le serveur répond aussitôt.
  static const hold = Duration(milliseconds: 860);
  static const slowAfter = Duration(milliseconds: 1300);
  static const limit = Duration(seconds: 8);
  static const curve = Curves.easeInOutCubic;

  /// Où l'arête coupe le haut et le bas de la page, en part de la largeur.
  static const seamTop = .64;
  static const seamBottom = .36;
  static const travel = .72;
  static const lag = .08;
  static const settle = .03;

  /// Le verre : la page à cette échelle, floutée puis assombrie.
  static const scale = .25;
  static const blur = 34.0;
  static const darkness = .6;
  static const sheen = .10;
  static const sheenWidth = .22;
  static const edge = .85;
  static const edgeFoot = .14;
  static const edgeWidth = 1.5;

  /// Écart supplémentaire entre les lettres du nom à leur arrivée.
  static const spread = 26.0;
}

/// « Votre fil » : le repère « Aujourd'hui ».
abstract final class AppThreadRow {
  /// Où s'ouvre le repère, en part de la largeur de la rangée.
  static const markerAt = .4;
  static const markerWidth = 96.0 + AppSpacing.gridGap;
  static const line = 1.5;
  static const lineOpacity = .7;
}

/// Bandeau d'une page de genre : une part de la hauteur de la fenêtre,
/// bornée.
abstract final class AppGenrePage {
  static const bannerHeightFraction = .42;
  static const bannerMinHeight = 340.0;
  static const bannerMaxHeight = 480.0;

  /// L'image d'une tuile, un peu avancée dans son cadre même au repos.
  static const tileZoom = 1.04;

  /// Le voile d'une tuile, du haut vers le bas où le nom se lit.
  static const tileVeilTop = .1;
  static const tileVeilBottom = .85;

  /// La hauteur, sous le bandeau, où la teinte revient au noir.
  static const tintFade = 560.0;
}

abstract final class AppGlass {
  static const blur = 26.0;

  /// La saturation rendue sous le flou.
  static const saturation = 1.2;

  /// L'atténuation des zones claires (cf. `glassFilter`), calculée pour qu'un
  /// texte blanc garde 4,5:1 sur douze couleurs vives, choix actif compris,
  /// sans rendre le blanc plus sombre qu'il ne faut. Le rouge et le vert y
  /// pèsent chacun leur part : un ciel orange doit s'assombrir aussi.
  static const toneBase = 1.04;
  static const toneRed = .20;
  static const toneGreen = .52;
  static const toneBlue = .08;

  /// Voile sombre d'un panneau, pour le détacher de la page.
  static const panelVeil = Color(0x38141416);

  /// Sur une page noire et sans image, un voile clair : le panneau s'en
  /// détache.
  static const plainVeil = Color(0x523A3A3F);

  /// Le verre du mode léger fort, sans flou : un voile assez dense pour qu'un
  /// texte blanc reste lisible sur n'importe quelle image.
  static const flatVeil = Color(0xE6141416);

  /// Le même sur une page noire ([plainVeil]).
  static const flatPlainVeil = Color(0xF02A2A2E);

  static const border = Color(0x33FFFFFF);
  static const episodeTargetWidth = 260.0;
}

/// La matière des éléments flottants (capsule, menus, fenêtres, boutons
/// secondaires, puces) : graphite translucide et flou, un voile plus clair
/// en haut, un liseré lumineux sur le bord haut (et, plus faible, sur le
/// bord bas), une lueur qui monte du bas et une ombre portée qui donne la
/// profondeur. La lumière des bords est toujours blanche ; sur une fiche,
/// seul le remplissage des boutons et la lueur du bas prennent la teinte
/// claire de l'image ([GlassTint]).
abstract final class AppMaterial {
  /// Voile vertical posé sur la couleur de fond du panneau.
  static const sheenTop = Color(0x0AFFFFFF);
  static const sheenBottom = Color(0x02FFFFFF);

  /// Contour discret, et liseré du bord haut qui s'éteint en descendant.
  static const edge = Color(0x14FFFFFF);
  static const highlight = Color(0x24FFFFFF);
  static const highlightDepth = 12.0;

  /// Le liseré du bord bas, plus faible que celui du haut, qui remonte
  /// sur quelques pixels.
  static const lowlight = Color(0x12FFFFFF);
  static const lowlightDepth = 8.0;

  /// Réactions des boutons de verre : grossissement au survol (le bouton
  /// principal un peu moins), enfoncement à l'appui, contour avivé.
  static const primaryHoverScale = 1.03;
  static const pressScale = .97;

  /// Lueur qui monte du bas : part de la hauteur, bornée.
  static const glow = Color(0x0DFFFFFF);
  static const glowFraction = .3;
  static const glowMaxHeight = 20.0;

  /// Ombre portée, peinte hors du panneau seulement (sous un verre
  /// translucide, elle assombrirait ce qu'on voit à travers).
  static const shadow = Color(0x26000000);
  static const shadowBlur = 20.0;
  static const shadowOffset = Offset(0, 4);

  /// État actif (onglet, puce, segment) et survol.
  static const activeFill = Color(0x1FFFFFFF);
  static const activeHighlight = Color(0x2EFFFFFF);
  static const activeGlow = Color(0x1AFFFFFF);
  static const activeEdge = Color(0x59FFFFFF);
  static const hoverFill = Color(0x0FFFFFFF);
  static const idleFill = Color(0x08FFFFFF);
  static const idleEdge = Color(0x1FFFFFFF);

  /// Halo des barres de progression et du curseur du lecteur : blanc,
  /// comme la partie vue.
  static const progressGlow = Color(0x33FAFAFA);
  static const progressGlowBlur = 8.0;
  static const thumbGlow = Color(0x4DFAFAFA);
  static const thumbGlowBlur = 12.0;

  /// Boutons de verre : la lueur du bas suit leur contour, en croissant
  /// glissé vers la droite. Mesures pour un bouton de
  /// [buttonReferenceHeight], mises à l'échelle des autres : décalage,
  /// flou et agrandissement de la forme qui la découpe.
  static const buttonReferenceHeight = 46.0;
  static const buttonGlowOffset = Offset(-4, -9);
  static const buttonGlowBlur = 9.0;
  static const buttonGlowInset = 7.0;

  /// Les panneaux de la taille d'une commande (sélecteur de pistes,
  /// onglets, puces) reçoivent la même lumière que les boutons ; les
  /// badges, plus petits, et les grands panneaux gardent la lueur en bande.
  static const controlMinHeight = 30.0;
  static const controlMaxHeight = 72.0;
  static const controlScaleMin = .6;
  static const controlScaleMax = 1.25;

  /// Sa force : dans la teinte claire d'une fiche, puis en blanc ailleurs ;
  /// ce qu'elle gagne au survol ; en blanc sur le bouton principal.
  static const buttonGlowTint = .30;
  static const buttonGlowNeutral = .10;
  static const buttonGlowActive = .10;
  static const primaryGlow = .34;

  /// Le point de brillance : le liseré s'avive vers 10 h (angle et
  /// demi-largeur, en fraction de tour depuis 3 h), et un reflet très
  /// léger se pose en haut à gauche. Dans la teinte vive d'une fiche,
  /// jamais en blanc ; en blanc atténué ailleurs.
  static const shineAngle = .617;
  static const shineSpread = .106;
  static const shineNeutral = .7;
  static const shineSpot = .14;
  static const shineSpotCenter = Alignment(-.44, -.76);
  static const shineSpotSize = Size(.6, .46);
  static const shineSpotFade = .7;

  /// Le reflet se mesure sur le bout gauche d'une forme large : au plus
  /// cette part de sa hauteur.
  static const shineSpotReach = 3.0;

  /// La teinte vive, tirée de la teinte claire : pleinement saturée, à
  /// peine plus sombre. Une teinte presque grise le reste.
  static const vividSaturationFloor = .08;
  static const vividLightnessDrop = .03;

  /// Bouton principal : liserés du haut et du bas, plus marqués que sur
  /// le verre, et la même lumière que lui (croissant du bas, point de
  /// brillance), en blanc sur son aplat ; autour, une bande de verre bordée d'un trait fin, et sur
  /// une fiche un halo de la teinte, avivé au survol.
  static const primaryHighlight = Color(0x73FFFFFF);
  static const primaryLowlight = Color(0x29FFFFFF);

  /// Formes rondes : boutons, puces, onglets, segments.
  static const pill = BorderRadius.all(Radius.circular(999));
  static const pillShape = StadiumBorder();
}

/// La face des commandes (cf. `PillFace`) : remplissages, halo court et
/// anneau de focus.
abstract final class AppPill {
  static const idle = Color(0x1CFFFFFF);
  static const hoverTint = .30;
  static const selectedTint = .27;
  static const selectedNeutral = Color(0x38FFFFFF);

  /// Le verre coloré de l'action principale : la teinte de l'image, plus
  /// profonde (clarté abaissée jusqu'à 4,5:1 sous un texte blanc), et sa
  /// lumière qui se pose en bas. Sans image, un verre blanc.
  static const deepSaturation = 1.25;
  static const deepMaxSaturation = .72;
  static const deepLightness = .42;
  static const deepOpacity = .80;
  static const deepHoverOpacity = .94;
  static const clear = Color(0x42FFFFFF);
  static const clearHover = Color(0x5CFFFFFF);
  static const pool = .30;

  /// Le grain de verre dépoli : un point sur tant de pixels, et son opacité.
  static const grainArea = 1.2;
  static const grain = .012;
  static const grainPrimary = .02;

  /// Le halo autour de l'action principale.
  static const glow = .35;
  static const glowBlur = 18.0;

  static const focusGap = 3.0;
  static const focusStroke = 2.0;
  static const focusGlow = .45;
  static const focusGlowBlur = 20.0;

  /// Le libellé d'un choix non actif.
  static const idleLabel = .78;
}

/// La lumière qu'une affiche survolée ou focalisée diffuse autour d'elle
/// (cf. `PosterHalo`).
abstract final class AppHalo {
  /// Elle dépasse l'affiche de tant, puis s'éteint sur trois écarts types.
  static const outset = 14.0;
  static const sigma = 24.0;
  static const reach = outset + 3 * sigma;

  /// Un ticket, plus petit qu'une affiche, éclaire de moins loin : sa part de
  /// ces trois longueurs.
  static const ticketSpread = .5;

  static const saturation = 1.5;
  static const gain = 1.15;
  static const opacity = .95;

  /// La part de la couleur dominante, pour qu'une affiche presque noire
  /// éclaire aussi ; et sa clarté minimale.
  static const dominantShare = .38;
  static const minLightness = .35;

  /// En dessous (écart moyen entre canaux, sur 255), l'affiche est en noir et
  /// blanc : pas de dominante.
  static const minChroma = 4;

  /// Elle part dès le survol et monte en douceur, en sortant de derrière
  /// l'affiche ([startReach] : sa part de [reach] au départ).
  static const fadeIn = Duration(milliseconds: 420);
  static const fadeOut = Duration(milliseconds: 320);
  static const curve = Curves.easeOutSine;
  static const startReach = .7;

  /// Largeur de l'affiche dans l'image floutée d'avance, et combien en garder.
  static const bakeWidth = 48.0;
  static const cached = 64;
}

abstract final class AppPlayerStyle {
  static const segmentBottomInset = 176.0;
  static const staticLoadingProgress = .75;
  static const segmentPartialOpacity = .75;
  static const surface = Color(0xD91C1C1C);
  static const controlSurface = Color(0xA6141414);

  /// Icônes de la barre du lecteur, et lecture/pause, seule plus grande.
  static const iconSize = 30.0;
  static const playIconSize = 46.0;

  /// Le rond d'un bouton, et celui de lecture ; la teinte du film dessous au
  /// survol, et son halo, plus fort sous le focus clavier.
  static const buttonSize = 46.0;
  static const playButtonSize = 60.0;
  static const hoverTint = .2;
  static const hoverHalo = BoxShadow(blurRadius: 26, spreadRadius: 4);
  static const hoverHaloOpacity = .16;
  static const focusHalo = BoxShadow(blurRadius: 22, spreadRadius: 7);
  static const focusHaloOpacity = .5;
  static const disabledOpacity = .4;

  /// La barre de progression : son fond, la part en mémoire, l'écart entre
  /// deux chapitres et le plus petit morceau dessiné, son curseur.
  static const trackRest = Color(0x47FFFFFF);
  static const trackBuffer = Color(0x4DFFFFFF);
  static const trackGap = 4.0;
  static const trackMinPiece = 6.0;
  static const thumbSize = 15.0;

  /// La vitesse, posée sur la barre à la place du curseur, et le temps
  /// qu'elle y reste.
  static const speedMark = Size(40, 20);
  static const speedMarkStay = Duration(seconds: 2);

  /// Les menus de la barre.
  static const menuWidth = 400.0;
  static const menuMaxHeight = 640.0;

  /// Les icônes dessinées du lecteur (cf. `PlayerGlyphIcon`) : leur trait,
  /// l'enfoncement du clic, et l'oubli de la somme des sauts de 10 s.
  static const glyphStroke = 1.6;

  /// Les icônes sont dessinées à cette échelle de l'écran, puis réduites :
  /// Impeller sur OpenGL (Linux) ne lisse pas les tracés libres. À 2, la
  /// réduction bilinéaire moyenne exactement quatre points par pixel.
  static const glyphSupersample = 2.0;

  /// La marge autour de l'icône dans le dessin agrandi, en part de sa
  /// taille : un mouvement peut sortir un peu du cadre.
  static const glyphBleed = .25;
  static const pressScale = .9;
  static const pressMs = 240;
  static const pressPeak = .33;
  static const seekSumReset = Duration(milliseconds: 900);

  static const speedIconSize = 14.0;

  /// Le logo du titre, en haut à gauche.
  static const logoHeight = 64.0;

  /// En pause : ce qui précède le détail et le voile, sa largeur, sa place
  /// au-dessus de la barre et la taille de fenêtre qu'il lui faut.
  static const pauseDelay = Duration(seconds: 1);
  static const pauseDim = .55;
  static const pauseWidth = 560.0;
  static const pauseBottomInset = 150.0;
  static const pauseMinWindow = Size(1000, 640);
}

/// L'ombre sous les commandes du lecteur (cf. `PlayerVeil`), du bord vers
/// l'image : ses étendues, et ses opacités à chaque étape.
abstract final class AppPlayerVeil {
  static const bottomHeight = 470.0;
  static const bottomAlphas = [.86, .79, .64, .40, .17, .045, .0];
  static const bottomStops = [.0, .14, .32, .52, .72, .88, 1.0];

  static const titleSize = Size(1180, 380);
  static const titleAlphas = [.84, .76, .56, .28, .08, .0];
  static const titleStops = [.0, .26, .48, .70, .88, 1.0];

  static const actionsSize = Size(420, 230);
  static const actionsAlphas = [.72, .5, .18, .0];
  static const actionsStops = [.0, .4, .72, 1.0];
}

/// La fenêtre de demande Seerr (« fenêtre cinéma »).
abstract final class AppSeerrRequest {
  static const seasonWidth = 96.0;

  /// Une saison déjà disponible ou demandée : estompée, non cochable.
  static const lockedOpacity = .45;

  /// Contour d'une saison choisie.
  static const selectedOutline = 2.0;
}

/// L'aperçu au survol de la barre du lecteur : l'image, le temps dessus.
abstract final class AppSeekPreview {
  static const width = 320.0;
  static const aspectRatio = 16 / 9;

  /// Écart entre le bas de l'aperçu et le centre de la barre.
  static const gap = 20.0;

  static const radius = BorderRadius.all(Radius.circular(16));
  static const secondaryOpacity = .75;
}

/// L'écran de chargement d'un film ou d'un épisode.
abstract final class AppPlaybackLoading {
  /// Entrée de l'image, puis du titre et de sa ligne, décalés.
  static const entrance = Duration(milliseconds: 900);

  /// Avancée lente de l'image, d'un bout à l'autre du chargement.
  static const drift = Duration(seconds: 14);
  static const driftScale = 1.07;

  /// Balayage du trait de progression.
  static const sweep = Duration(milliseconds: 1500);
  static const lineWidth = 280.0;
  static const lineHeight = 2.0;
  static const segment = 72.0;

  /// Montée du titre à l'entrée.
  static const rise = 24.0;

  /// Hauteur maximale du logo du film.
  static const logoHeight = 132.0;
  static const titleSize = 96.0;

  /// Part de l'écran laissée au texte.
  static const textWidth = .6;

  /// Voile sous le texte (cf. « Texte sur image »).
  static const scrim = .85;
}

abstract final class AppHeroLayout {
  /// Débord, en pixels, de la couche masquée du bandeau sous sa zone
  /// affichée : le bord fractionnaire de son calque n'y laisse plus de ligne.
  static const seamGuard = 3.0;

  static const minHeight = 520.0;
  static const couchHeight = 620.0;
  static const viewportHeightFraction = .75;

  /// La rangée qui suit le bandeau monte d'autant sur le bas de son image :
  /// « Continuer à regarder » tient à l'écran, sans que l'image ni les
  /// textes du bandeau ne bougent.
  static const rowOverlap = 64.0;
  static const imageAlignment = Alignment.topCenter;
  static const logoWidth = 480.0;
  static const logoHeight = 180.0;
  static const textWidthFraction = .48;
  static const narrowTextWidthFraction = .88;
  static const narrowWidth = 1000.0;
  static const synopsisWidth = 520.0;
  static const titleMin = 64.0;
  static const titleMax = 144.0;
  static const imageFadeStart = .66;

  /// La teinte reste pleine jusque-là, puis descend vers le noir.
  static const tintHold = .55;

  /// Le fond maillé de l'accueil, plus discret que celui des fiches : sous
  /// le bas du bandeau, les couleurs de la diapo là où elles sont dans son
  /// image, en ovales couchés. Leur hauteur va de [meshTop] à [meshBottom]
  /// (parts de la zone teintée), leur rayon de [meshMinRadius] à
  /// [meshMaxRadius] (parts de la largeur) selon la présence de la couleur.
  static const meshTop = .66;
  static const meshBottom = .90;
  static const meshMinRadius = .16;
  static const meshMaxRadius = .34;
  static const meshSquash = .62;
  static const meshStrength = .78;

  /// Opacité d'une couleur à peine présente, en part de [meshStrength].
  static const meshFaint = .5;

  /// Le masque des taches, en part de la zone teintée : pleines sous le
  /// bandeau, éteintes avant la fin de « Continuer à regarder ».
  static const meshMaskStops = [0.0, .60, .82, .95];
  static const meshMaskOpacities = [1.0, 1.0, .50, 0.0];

  /// Le flou de couleur sous l'image : l'image elle-même, décodée sur
  /// quelques pixels et étirée (aucun flou calculé, la zone défile). Il
  /// prend le relais de l'image qui s'efface et s'éteint plus bas, dans la
  /// teinte ; voilé comme le bas de l'image.
  static const bleedDecodeWidth = 24;
  static const bleedFadeEnd = .7;
  static const bleedOutBy = .94;
  static const bleedScrim = .55;

  /// La part de la teinte dans le bas du voile de lecture de l'image.
  static const scrimTintShare = 1.0;

  /// Nombre d'étapes des fondus adoucis (courbe, pas de ligne droite).
  static const fadeSteps = 10;
  static const imageUniformScrimOpacity = .12;
  static const imageScrimOpacity = .85;
  static const imageReadingScrimOpacity = .75;
  static const imageUpperScrimOpacity = .20;
  static const imageReadingScrimStart = .70;
  static const imageUpperScrimStart = .25;
  static const secondaryOpacity = .75;
  static const titleBottomSpace = 88.0;
  static double titleSizeFor(double width, AppDensity density) =>
      (width * .084 * density.scale).clamp(titleMin, titleMax);
}

abstract final class AppDetailLayout {
  /// Avatars des amis Letterboxd, dans le bandeau d'un film : une seule
  /// rangée qui tient dans la largeur du synopsis.
  static const friendAvatarSize = 40.0;

  /// Largeur d'une cellule d'ami : cinq étoiles et demie ([friendStarSize]
  /// × 5,5) y tiennent. Avec l'anneau de focus (8 px) et l'écart entre
  /// cellules, sept amis et « +N » tiennent sur une seule ligne du synopsis.
  static const friendCellWidth = 68.0;

  /// Taille d'une étoile de note : fixe pour toutes les notes.
  static const friendStarSize = 12.0;

  /// Barre verticale entre ta cellule (photo et note) et celles des amis.
  static const friendDividerHeight = 52.0;

  /// Amis affichés avant « +N ».
  static const friendsVisible = 7;

  /// Tuile d'une critique Letterboxd, née de la photo de l'ami : largeur,
  /// hauteur maximale (part de la fenêtre), texte.
  static const reviewTileWidth = 580.0;
  static const reviewPadding = EdgeInsets.fromLTRB(26, 24, 26, 20);
  static const reviewTileMaxHeightFraction = .6;
  static const reviewTextSize = 19.0;
  static const reviewTextHeight = 1.55;

  /// Note Kinos : bouton de la fiche (hauteur des boutons d'action),
  /// étoiles du bouton et de la saisie.
  static const ratingButtonHeight = 40.0;
  static const ratingStarSize = 16.0;

  /// Le cercle du bouton « vu » : il occupe près des deux tiers du bouton,
  /// sans en changer la taille.
  static const watchedIconSize = 30.0;
  static const ratingDialogStarSize = 44.0;

  /// Marque d'une critique sous la note d'un ami.
  static const reviewMarkSize = 12.0;

  /// Le bandeau d'une série laisse la place de la saison : à l'ouverture, elle
  /// tient toute à l'écran (onglets et rangée d'épisodes).
  static const seriesViewportFraction = .63;
  static const seriesMinHeight = 440.0;
  static const seriesTopPadding = 104.0;
  static const seriesBottomPadding = 24.0;
  static const seriesSynopsisLines = 2;

  /// L'image d'une série s'efface plus haut que celle d'un film : la ligne des
  /// saisons et les épisodes se lisent dessus. Parts de la hauteur, et part de
  /// l'image qui reste à chacune.
  static const seriesImageStops = [0.0, .34, .55, .70, 1.0];
  static const seriesImageLeft = [1.0, 1.0, .30, .10, 0.0];

  /// Le flou de ses couleurs, dessous, s'éteint avec elle : sur une image
  /// claire, il ferait un pan gris à côté des épisodes.
  static const seriesBleedStart = .40;
  static const seriesBleedEnd = .92;

  /// La teinte de la fiche sous le verre des pistes, qui débordent sur
  /// l'image : le même fond que les autres boutons, jamais un gris.
  static const trackPillTint = .72;
  static const seriesTintTailHeight = 24.0;
  static const seriesEpisodeWidth = 304.0;
  static const seriesEpisodeGap = 22.0;

  /// La saison dépliée (« Tout voir ») : la largeur visée d'une case, et le
  /// nombre d'épisodes à partir duquel la rangée ne suffit plus.
  static const seriesGridCell = 256.0;

  /// La ligne des saisons : la place de la coche, de « Tout voir » et des
  /// écarts, et la part des onglets quand la fenêtre est étroite.
  static const seasonLineControls = 200.0;
  static const seasonTabsMinShare = .4;
  static const seasonTabsFade = 32.0;
  static const seriesGridColumns = 6;
  static const seriesRowFull = 5;

  /// Une rangée laissée entre deux épisodes revient sur l'un d'eux après
  /// ce délai.
  static const episodeRowSettle = Duration(milliseconds: 140);

  /// Rangée d'épisodes d'une série : glissement à l'arrivée d'une saison
  /// (part de la largeur) et flou d'un épisode masqué (anti-spoil).
  static const episodeRowSlide = .04;

  /// Au changement de saison, la part du fondu où l'ancienne rangée sort
  /// seule avant que la nouvelle n'entre.
  static const seasonSwapGap = .35;

  /// Hauteur d'un onglet de la capsule des saisons, plus fine que la barre
  /// du haut.
  static const seasonTabHeight = 36.0;
  static const spoilerBlur = 14.0;
  static const spoilerVeil = .35;
  // La teinte couvre toute la fiche : la marge sous le bandeau ne réserve
  // plus la place du dégradé, et le contenu suit de près.
  static const tintTailHeight = 24.0;
  static const tintFadeStart = .80;

  /// Part de la teinte dans le fond de toute la fiche, sous le bandeau
  /// ([AppTokens.heroDeep]).
  static const pageTint = .45;

  /// La hauteur sur laquelle la teinte descend vers le fond assombri,
  /// sous le bandeau.
  static const pageFadeLength = 1100.0;

  /// Le fond maillé : les couleurs de l'image, en ovales prolongés sous
  /// l'endroit où elles s'y trouvent (cf. `pageMeshZones`). Ils descendent
  /// jusqu'à [meshDepth] de la descente ; leur rayon (part de la largeur)
  /// va de [meshMinRadius] à [meshMaxRadius] selon la présence de la
  /// couleur, et [meshSquash] les couche.
  static const meshDepth = .65;
  static const meshMinRadius = .16;
  static const meshMaxRadius = .36;
  static const meshSquash = .72;

  /// Opacité au cœur d'une tache, et part gardée par une couleur à peine
  /// présente.
  static const meshStrength = .95;
  static const meshFaint = .7;

  /// Les taches s'éteignent avec la descente vers le fond assombri (part
  /// de [pageFadeLength]).
  static const meshFadeShare = 1.0;
  static const movieViewportFraction = .86;
  static const movieMinHeight = 760.0;
  static const movieBottomPadding = 48.0;
  static const movieImageFadeStart = .78;
  static const movieImageScrim = .12;

  /// À gauche d'une fiche, sous les textes, l'image se fond dans la teinte :
  /// le synopsis se lit même sur un film clair. Parts de la largeur, et part
  /// de teinte à chacune.
  static const movieSideStops = [0.0, .14, .33, .48, .64];
  static const movieSideTint = [.96, .94, .76, .36, 0.0];

  /// Sur une série, la teinte est plus légère et s'arrête plus tôt, tant que
  /// l'image est sombre sous les textes. Elle remonte vers celle d'un film
  /// entre ces deux clartés de l'image (gris de 0 à 1).
  static const seriesSideStops = [0.0, .10, .24, .36, .48];
  static const seriesSideTint = [.88, .82, .54, .20, 0.0];
  static const seriesSideLight = (from: .42, to: .72);
  static const movieReadingScrimStart = .70;
  static const popoverMinWidth = 240.0;
  static const popoverMaxWidth = 360.0;

  /// La fenêtre « Autre date » de « Vu » : calendrier, mois, années.
  static const watchDateWidth = 420.0;
  static const popoverCheckSize = 18.0;
  static const popoverHighlight = Color(0x1AFFFFFF);
  static const popoverDisabledOpacity = 0.4;
  static const movieSynopsisWidth = 680.0;
  static const synopsisCollapsedLines = 4;
  static const castWidthFraction = .70;
  static const castMaxWidth = 152.0;
  static const infoLabelWidth = 104.0;
  static const infoColumnsMinWidth = 360.0;
  static const viewportHeightFraction = .60;
  static const topPadding = 112.0;
  static const readingWidth = 760.0;
  static double minHeightFor(AppDensity density) => density == AppDensity.couch
      ? AppHeroLayout.couchHeight
      : AppHeroLayout.minHeight;
}

/// Les affiches des profils du Wrapped (en haut de leur ticket) : la lune
/// du noctambule, le bleu de nuit, le globe du voyageur, le sépia et le
/// cadre crème du nostalgique.
abstract final class AppWrappedTicket {
  static const night = Color(0xFF1A2A55);
  static const moon = Color(0xF2FFFFF0);
  static const moonGlow = Color(0x40FFFFF0);
  static const world = Color(0xFF1B4A5A);
  static const stamp = Color(0xCCFFDCA0);
  static const sepia = Color(0xFF8A6A3A);
  static const classicFrame = Color(0xFFD8C9A8);
}

/// Page Statistiques.
/// Le Wrapped : un générique lent, calé sur la durée de chaque diapo.
/// Le Wrapped graphique : chaque diapo se compose sur une toile fixe
/// (16:9 à l'écran, 9:16 en story), mise à l'échelle de la fenêtre. Les
/// tailles ci-dessous sont en pixels de cette toile.
abstract final class AppWrappedCanvas {
  /// Les toiles : la diapo et la story.
  static const slide = Size(1600, 900);
  static const story = Size(1080, 1920);

  /// Marges : bord de la diapo, bord de la story, gouttière.
  static const inset = 120.0;
  static const storyInset = 90.0;
  static const storyTop = 110.0;

  /// La marge sous le pied d'une story (le logo et la signature).
  static const storyBottom = 60.0;
  static const gutter = 24.0;

  /// L'échelle typographique : le chiffre-image, les grands titres, le
  /// titre, le sous-titre, le corps, la légende, les petites capitales.
  static const hero = 380.0;
  static const huge = 300.0;
  static const large = 190.0;
  static const title = 150.0;
  static const mid = 96.0;
  static const stat = 64.0;
  static const lead = 26.0;
  static const body = 22.0;
  static const caption = 17.0;
  static const eyebrow = 18.0;
  static const eyebrowTracking = .32;

  /// Interlignage du chiffre-image (police condensée).
  static const displayHeight = .86;

  /// Le texte secondaire, le texte effacé, le filigrane (opacité du
  /// blanc).
  static const dim = .62;
  static const faint = .3;
  static const ghost = .1;
  static const track = .16;

  /// L'entrée d'un élément : durée (secondes), montée (pixels), courbe.
  static const rise = .6;
  static const riseDistance = 24.0;
  static const riseCurve = Cubic(.22, 1, .36, 1);

  /// Un chiffre qui se compte (secondes).
  static const count = 1.5;

  /// Les traits partagés d'une diapo à l'autre (tiges, barres, épisodes) :
  /// la durée du passage, le décalage entre deux traits, sa borne, et le
  /// balancement des tiges.
  static const markMorph = Duration(milliseconds: 900);
  static const markStagger = Duration(milliseconds: 30);
  static const markStaggerSpan = Duration(milliseconds: 700);
  static const swayDepth = .1;
  static const markGlow = 18.0;

  /// Entre deux diapos : l'ancienne sort (et un carton d'acte se traverse),
  /// puis la nouvelle entre.
  static const exit = Duration(milliseconds: 140);
  static const actExit = Duration(milliseconds: 420);
  static const actZoom = 7.0;
  static const exitLift = 18.0;
  static const exitShrink = .015;

  /// L'aura : saturation et clarté de ses nappes, leur force, le fond, le
  /// voile des bords, la vitesse de dérive et le passage d'une teinte à
  /// l'autre.
  static const auraSaturation = .36;
  static const auraLightness = .24;
  static const auraAlpha = .32;
  static const auraGroundSaturation = .3;
  static const auraGroundLightness = .04;
  static const auraVignette = .65;
  static const auraDrift = .08;
  static const auraShift = Duration(milliseconds: 1200);
  static const auraGrain = .08;

  /// Les affiches : rayon, et l'ombre portée.
  static const posterRadius = 8.0;
  static const posterShadow = 30.0;

  /// La parallaxe des éventails (réalisateur, acteur) : profondeur de la
  /// première affiche, ajout par affiche, et la dérive seule (sans souris),
  /// en secondes par aller-retour.
  static const parallaxDepth = 6.0;
  static const parallaxStep = 5.0;
  static const parallaxDriftPeriod = 9.0;
  static const fanBob = 6.0;
}

abstract final class AppWrapped {
  /// Entrée d'un texte (secondes), et le resserrement de ses lettres
  /// (fraction de la taille de police au départ).
  static const reveal = 1.8;
  static const tracking = 2.6;
  static const trackingFrom = .06;

  /// Espacement des petites capitales (fraction de la taille).
  static const capTracking = .35;

  /// Avancée lente de l'image sur toute la diapo.
  static const kenBurns = .06;

  /// Cartons d'acte : la nappe du deuxième film (30) et le halo du
  /// troisième (10).
  static const actSecondAlpha = .45;
  static const actAccentAlpha = .22;

  /// Voile sur les images derrière les piles d'affiches des notes.
  static const ratingsVeil = .8;

  /// Durée de chaque image quand plusieurs films se relaient (secondes).
  static const backdropCycle = 3.2;

  /// Voile sous le texte : uniforme, et dégradé depuis le côté du texte.
  static const veil = .5;
  static const scrim = .85;
  static const scrimReach = .8;

  /// Marges et tailles de texte, en fraction de la diapo.
  static const inset = .09;
  static const bigFraction = .13;
  static const midFraction = .055;
  static const smallFraction = .022;
  static const capFraction = .016;
  static const minCap = 11.0;
  static const minSmall = 13.0;

  /// En vertical, le texte suit la largeur : sa taille est celle d'une
  /// diapo 16:9 de même largeur, agrandie de ce facteur.
  static const storyTextScale = 1.5;

  /// La galerie de verre, décor des cartons (comme l'intro Galaxie) : le
  /// fond, la saturation maximale de la teinte, le nombre de lames, la
  /// vitesse du travelling (profondeur par seconde) et la force du voile
  /// sous le texte.
  static const galaxyGround = Color(0xFF030506);
  static const galaxyMaxSaturation = .45;
  static const galaxyBlades = 20;
  static const galaxySpeed = .05;
  static const galaxyVeil = .6;

  /// La lumière des arêtes derrière une story, chargée de texte.
  static const storyGalaxyLight = .7;

  /// Le nombre de grandes lames derrière une story.
  static const storySlabs = 3;

  /// La lame de verre qui passe d'une diapo à l'autre : durée, largeur et
  /// inclinaison (fractions de la largeur), traînée de lumière derrière.
  static const blade = Duration(milliseconds: 1150);
  static const bladeWidth = .08;
  static const bladeLean = .1;
  static const bladeTrail = .24;

  /// Le mur d'affiches de l'ouverture : colonnes, inclinaison, dérive.
  static const wallColumns = 14;
  static const wallTilt = -.14;
  static const wallDrift = .08;

  /// Le voyage : durée de chaque époque (secondes, bridée pour que toutes
  /// tiennent dans [epochSpan]), son fondu d'entrée, le temps posé sur la
  /// dernière, et le grain de pellicule au plus ancien.
  static const epochStep = 1.7;
  static const epochSpan = 12.0;
  static const epochFade = 1.4;
  static const epochHold = 1.8;
  static const grainMax = .14;

  /// Le compteur de l'année : durée du roulement d'un chiffre.
  static const rollDuration = Duration(milliseconds: 600);

  /// Le récap qui prolonge le film de l'année : durée du glissement de la
  /// bannière, et le retard de son texte, qui attend la place libérée.
  static const recapShift = 1.6;
  static const recapJoin = 1.8;

  /// La fenêtre d'export : sa largeur, la hauteur de la rangée de
  /// vignettes, et la taille de son titre.
  static const exportPanelWidth = 1240.0;
  static const exportThumbsHeight = 340.0;
  static const exportTitle = 44.0;

  /// L'entrée de la fenêtre d'export (la fenêtre, puis ses vignettes en
  /// cascade), et le vol d'une vignette vers son aperçu en grand.
  static const exportEnter = Duration(milliseconds: 700);
  static const exportPreview = Duration(milliseconds: 380);

  /// L'aperçu en grand : sa part de l'écran, et le voile sur l'appli
  /// derrière (elle reste visible).
  static const exportPreviewHeight = .8;
  static const exportPreviewVeil = .45;

  /// La carte du Wrapped sur l'accueil (décembre) : hauteur, taille du
  /// titre, et le nombre de films en dessous duquel elle ne s'affiche pas.
  static const homeCardHeight = 180.0;
  static const homeCardTitle = 56.0;
  static const homeMinFilms = 5;

  /// L'année en filigrane de la carte, et la hauteur des chiffres de la
  /// police condensée (fraction de sa taille), pour les centrer eux-mêmes.
  static const homeCardWatermark = 170.0;
  static const digitHeight = .7;

  /// La story : largeur du logo (pages 16:9), la couleur franche de son
  /// fond (saturation bornée, clarté fixe), le papier crème des films sans
  /// couleur, et son grain.
  static const storyLogo = .2;
  static const storySaturationMin = .45;
  static const storySaturationMax = .65;
  static const storyLightness = .42;
  static const storyGraySaturation = .12;
  static const storyPaper = Color(0xFFE8E2D6);

  /// Le fond en nappes des stories : la plus profonde (fraction de la
  /// clarté), la plus claire (clarté ajoutée), l'écart de teinte de la
  /// voisine, la taille des taches et leur force.
  static const meshDeep = .35;
  static const meshLift = .2;
  static const meshHueShift = 24.0;
  static const meshRadius = .5;
  static const meshStrength = .9;

  /// Le fond du noctambule : la nuit.
  static const nightGround = Color(0xFF15253A);

  static const storyGrain = .12;

  /// Portraits et avatars.
  static const portraitFraction = .42;
  static const avatarFraction = .1;

  /// Indication des raccourcis, effacée après ce délai sans mouvement.
  static const hintDelay = Duration(seconds: 3);
  static const progressHeight = 2.0;

  /// Durée de chaque diapo (secondes).
  static const opening = 10.0;
  static const act = 5.0;
  static const time = 15.0;
  static const rhythm = 9.0;
  static const genre = 9.0;
  static const person = 10.0;
  static const ratings = 12.0;
  static const friends = 10.0;
  static const hotTake = 9.0;
  static const voyage = 16.0;
  static const elsewhere = 8.0;
  static const filmOfYear = 11.0;
  static const recap = 14.0;
  static const ever = 11.0;
  static const when = 10.0;
  static const pace = 9.0;
  static const finished = 10.0;
  static const profile = 11.0;
  static const nextYear = 11.0;
  static const versus = 10.0;
  static const soulmate = 11.0;
  static const world = 10.0;
  static const records = 10.0;
  static const channel = 9.0;
  static const anime = 9.0;
  static const abandoned = 9.0;
  static const returning = 10.0;

  /// Pays nommés sur le tour du monde, affiches partagées avec l'âme sœur.
  static const worldCountries = 5;
  static const soulmatePosters = 4;

  /// Épisodes d'anime au minimum pour leur diapo.
  static const animeMinEpisodes = 10;
}

abstract final class AppStatsLayout {
  /// Portrait carré de l'en-tête.
  static const portraitSize = 64.0;

  /// Hauteur des histogrammes (activité, notes).
  static const barsHeight = 120.0;
  static const ratingBarsHeight = 104.0;

  /// Calendrier : écart entre les cases ; la taille suit la largeur, pour
  /// remplir toute la ligne jusqu'à [dayMaxSize].
  static const dayGap = 3.0;
  static const dayMaxSize = 40.0;

  /// Rangée des mois au-dessus du calendrier, des valeurs au-dessus des
  /// barres.
  static const labelRowHeight = 18.0;

  /// Bandeau du film à l'affiche (le mieux noté de la période), et la
  /// fraction basse où l'image se dissout dans la teinte.
  static const bannerHeight = 440.0;
  static const bannerFadeStart = .45;

  /// La teinte du bandeau se résorbe au fond de la page sur cette hauteur
  /// sous le bandeau (sélecteurs de période et chiffres).
  static const tintTail = 260.0;

  /// Couleur des données : la teinte du film à l'affiche, éclaircie et
  /// à saturation bornée (blanc sous [dataMinTintSaturation]).
  static const dataLightness = .68;
  static const dataSaturationMin = .35;
  static const dataSaturationMax = .6;
  static const dataMinTintSaturation = .05;

  /// Lavis de couleur derrière le verre des records sans film.
  static const recordWashAlpha = .45;

  /// Tuiles des genres : six par rangée, trois en fenêtre étroite.
  static const genreColumns = 6;
  static const genreNarrowColumns = 3;
  static const genreNarrowWidth = 760.0;
  static const genreTileAspectRatio = 16 / 10;

  /// Portraits des réalisateurs et acteurs : cinq par rangée, le premier
  /// plus grand, en 3:4.
  static const peopleCount = 5;
  static const personLeadScale = 1.4;
  static const personMaxWidth = 132.0;
  static const personAspectRatio = 3 / 4;

  /// Cadrage des portraits : le tiers haut de la photo, où se trouve le
  /// visage, plutôt que son bord supérieur.
  static const portraitAlignment = Alignment(0, -.5);

  /// Les deux colonnes des goûts sous cette largeur s'empilent.
  static const twoColumnsMinWidth = 760.0;
}

/// Les tailles de texte d'un ticket de l'historique.
class TicketMetrics {
  const TicketMetrics(
      {required this.date,
      required this.title,
      required this.stars,
      required this.label,
      required this.review,
      required this.inset,
      required this.gap});
  final double date;
  final double title;
  final double stars;
  final double label;
  final double review;

  /// Marge du talon ; écart entre ses lignes.
  final double inset;
  final double gap;
}

/// Historique des séances (page Statistiques) : les tickets, leurs
/// matières et leur partage. Validé le 17 décembre 2026 (maquette
/// `kinos-historique-maquette.html`, piste A, matières).
abstract final class AppHistoryLayout {
  /// Le ticket de la bande, côté verso (1:2, comme les tickets de
  /// collection) ; [cut] : hauteur de la perforation de l'image partagée.
  static const ticketWidth = 256.0;

  /// La page Collection : la largeur d'une case de la grille (6 à 8 colonnes
  /// sur une fenêtre ordinaire), le paquet de séances lues à la fois et le
  /// délai entre deux paquets, la largeur de la recherche.
  static const collectionCell = 214.0;
  static const collectionBatch = 40;
  static const collectionBatchEvery = Duration(milliseconds: 700);

  /// Combien de tours attendre un paquet avant de passer au suivant.
  static const collectionBatchPatience = 20;
  static const collectionSearchWidth = 280.0;
  static const ticketHeight = 512.0;
  static const cut = 330.0;
  static const radius = 16.0;
  static const notch = 11.0;
  static const windowInset = 10.0;
  static const windowRadius = 10.0;
  static const stubInset = 18.0;

  /// Le verso (étude du 19 décembre 2026, `kinos-ticket-recto-verso-
  /// maquette.html`) : une grille fixe, la même pour toutes les séances.
  /// La marge du ticket, la hauteur de la ligne du bas (sous la
  /// perforation), la colonne des libellés, le retrait des cases, et
  /// l'opacité des filets.
  static const versoInset = 12.0;
  static const versoCells = 46.0;
  static const versoLabelColumn = 82.0;
  static const versoPad = 8.0;
  static const versoRuleAlpha = .3;

  /// Tailles du verso : libellés en petites capitales, valeurs, titre,
  /// étoiles, critique ; le titre tient sur [versoTitleLines] lignes.
  static const versoLabel = 9.0;
  static const versoValue = 11.5;
  static const versoTitle = 15.0;
  static const versoStars = 13.0;
  static const versoReview = 11.5;
  static const versoTitleLines = 2;

  /// Le retournement d'un ticket : la face sort (accélère), puis l'autre
  /// entre (décélère) ; jamais les deux à la fois. La perspective de la
  /// rotation.
  static const flipOut = Duration(milliseconds: 140);
  static const flipIn = Duration(milliseconds: 240);
  static const flipPerspective = .0012;

  /// La critique entière : le ticket tourne à l'horizontale et devient un
  /// panneau 2:1, sans sa forme de ticket ; les infos à gauche (cette part
  /// de la largeur), la critique à droite. Au plus cette part de la
  /// largeur et de la hauteur de la fenêtre.
  static const readerColumn = .32;
  static const readerWidthShare = .86;
  static const readerHeightShare = .66;

  /// Les matières des séances spéciales. La dorure (jour de sortie,
  /// oscarisé, numéros ronds) : du métal sombre au point de lumière.
  static const foil = [
    Color(0xFF6B4A12),
    Color(0xFFC9993F),
    Color(0xFFFFF6D6),
    Color(0xFFD9A646),
    Color(0xFF5E4313),
  ];

  /// La dorure de l'image exportée : le reflet y est figé, alors elle reste
  /// de l'or d'un bout à l'autre, sans blanc ni brun éteint, pour que le
  /// titre entier se lise doré.
  static const foilFlat = [
    Color(0xFFA9792A),
    Color(0xFFD2A24A),
    Color(0xFFF4DC97),
    Color(0xFFD9A646),
    Color(0xFFA0722A),
  ];

  /// L'encre holographique du verso (avant-première).
  static const holoInk = [
    Color(0xFFFF8FD0),
    Color(0xFF8FD8FF),
    Color(0xFFA8FFB4),
    Color(0xFFFFF08F),
    Color(0xFFFFB08F),
    Color(0xFFFF8FD0),
  ];

  /// L'affiche sur métal (avant-première) : un arc-en-ciel en densité
  /// couleur, qui ne prend que sur les clairs de l'affiche.
  static const metal = [
    Color(0xFFFF4FB0),
    Color(0xFF4FC3FF),
    Color(0xFF4FFFA0),
    Color(0xFFFFE14F),
    Color(0xFFFF7A4F),
    Color(0xFFFF4FB0),
  ];
  static const metalAlpha = .7;

  /// Les 5 étoiles (note 10/10) : un modificateur, jamais une matière. Sans
  /// matière, un voile de nacre et cinq étoiles nacrées ; l'avant-première
  /// passe en holo champagne ; la ressortie et la classique virent à l'or ;
  /// l'or du jour de sortie et de l'Oscar prend du relief et un reflet de la
  /// couleur du film.
  static const nacre = [
    Color(0xFFFFB3D6),
    Color(0xFFB3FFE2),
    Color(0xFFCDB8FF),
    Color(0xFFFFE2B3),
    Color(0xFFB3E2FF),
    Color(0xFFFFB3D6),
  ];
  static const nacreStars = [
    Color(0xFFFF9FCC),
    Color(0xFF8FF0CF),
    Color(0xFFB49BFF),
    Color(0xFFFFD38F),
    Color(0xFF8FD0FF),
    Color(0xFFFF9FCC),
  ];
  static const nacreAlpha = .7;

  /// Les cinq étoiles, dans le talon du recto, au centre, sous le titre
  /// (le numéro rond est à gauche) : place (fractions du ticket) et taille
  /// (part de la largeur).
  static const nacreSpots = [
    (x: .32, y: .955, size: .06),
    (x: .41, y: .945, size: .075),
    (x: .5, y: .935, size: .09),
    (x: .59, y: .945, size: .075),
    (x: .68, y: .955, size: .06),
  ];
  static const metalGold = [
    Color(0xFFFFD58A),
    Color(0xFFFFF3CF),
    Color(0xFFE2A94A),
    Color(0xFFFFF8E0),
    Color(0xFFC98A34),
    Color(0xFFFFD58A),
  ];

  /// La ressortie à 5/5 : marge champagne et reflet d'or.
  static const goldPaper = Color(0xFFF1E8D4);
  static const goldVeil = Color(0xFFE3B55E);

  /// La note 5/5 : étoiles du verso plus grandes, leur halo ; le relief de
  /// l'or (décalage de l'ombre, flou) et la largeur du reflet coloré.
  static const perfectStars = 1.25;

  /// Le grain nacré du 5/5, plus lisible que celui du papier.
  static const perfectGrainAlpha = .13;

  /// Un grain de 5/5 plus fin et plus serré que celui du papier : trois fois
  /// plus de points, plus petits.
  static const perfectGrainStep = 1.7;
  static const perfectGrainWidth = .75;

  /// Sur la marge claire de la ressortie : le nacré plus soutenu.
  static const perfectPaperGrainAlpha = .3;
  static const nacrePaper = [
    Color(0xFFD9488F),
    Color(0xFF22B68A),
    Color(0xFF7A5CF0),
    Color(0xFFE0922B),
    Color(0xFF2E8FE0),
    Color(0xFFD9488F),
  ];
  static const perfectGlowAlpha = .55;
  static const perfectGlowBlur = 5.0;
  static const reliefShift = 5.0;
  static const reliefBlur = 2.5;
  static const hlWidth = .09;
  static const hlLightness = .68;
  static const hlSaturation = .7;

  /// Ne garde de l'affiche que ses clairs, en alpha (le masque du métal).
  static const metalMask = <double>[
    0, 0, 0, 0, 255, //
    0, 0, 0, 0, 255, //
    0, 0, 0, 0, 255, //
    .51, 1.716, .173, 0, -306,
  ];

  /// Le vieux tirage (ressortie) : papier baryté, encres, voile d'argent.
  static const printPaper = Color(0xFFF5F4F0);
  static const printInk = Color(0xFF1A1A1C);
  static const printInkSoft = Color(0xFF6E6E73);

  /// Le pelliculage brillant de la ressortie : un reflet qui glisse sur
  /// l'affiche avec la souris.
  static const printGloss = Color(0xFFFFFFFF);
  static const printGlossAlpha = .24;
  static const printMargin = 12.0;

  /// Le jour entre l'affiche et l'arrondi des encoches de la perforation.
  static const printNotchGap = 5.0;
  static const printFoot = 54.0;

  /// Le logo frappé (part de la hauteur), le poinçon de la fin de série,
  /// l'écart entre ses saisons, la tranche dorée, le numéro rond.
  static const logoHeight = .14;
  static const punch = 20.0;
  static const seasonGap = 2.0;
  static const giltWidth = 3.0;

  /// Le prix dessiné dans le grain du 5/5 : sa force au repos, ce que la
  /// souris y ajoute autour d'elle, l'ombre qui le détache d'une image
  /// claire ; la part des points posés, leur taille, la finesse de l'image et
  /// combien on en garde.
  static const prizeForce = .42;
  static const prizeLit = .48;
  static const prizeLitRadius = .52;
  static const prizeShade = .28;
  static const prizeShift = .8;
  static const prizeFill = .85;
  static const prizeGrainWidth = .9;
  static const prizeDensity = 2.0;
  static const prizeImages = 12;

  /// Les encres du dessin, plus claires que le métal d'un texte.
  static const prizeGold = [
    Color(0xFFD9A646),
    Color(0xFFECC474),
    Color(0xFFFFF6D6),
    Color(0xFFECC474),
    Color(0xFFD9A646),
  ];
  static const prizeBronze = [
    Color(0xFFC98A5C),
    Color(0xFFE0A878),
    Color(0xFFFFE3C8),
    Color(0xFFE0A878),
    Color(0xFFC98A5C),
  ];

  /// La tranche de cristal de la Palme d'or, aux couleurs du film.
  static const crystalWidth = 6.5;
  static const crystalGrey = .08;
  static const crystalVivid = 1.6;
  static const crystalSaturationMin = .5;
  static const crystalSaturationMax = .85;
  static const crystalLightnessMin = .58;
  static const crystalLightnessMax = .72;

  /// La tranche de bronze du César, et l'encre de ses textes.
  static const bronzeWidth = 4.8;
  static const bronzeStrip = 4.0;
  static const bronzeEdge = Color(0xFFB8764C);
  static const bronze = [
    Color(0xFF7A4A2E),
    Color(0xFFC07C50),
    Color(0xFFF3CDA6),
    Color(0xFFC98658),
    Color(0xFF7A4A2E),
  ];
  static const bronzeFlat = [
    Color(0xFFA5673F),
    Color(0xFFC98658),
    Color(0xFFEBC09A),
    Color(0xFFC98658),
    Color(0xFFA5673F),
  ];

  /// Le reflet qui court sur ces tranches.
  static const edgeSheen = .5;
  static const edgeSheenReach = .7;
  static const roundSize = 30.0;

  /// L'icône du bouton « Relire Letterboxd » de l'historique.
  static const refreshIcon = 14.0;

  /// Le partage des faces (image composée en [storyDesign]) : leur agrandissement
  /// côte à côte, seule, en éventail ; l'éventail au plus [shareFanMax]
  /// séances, sa portée et son angle.
  static const shareFacesScale = 1.31;
  static const shareFaceScale = 1.65;
  static const shareFanScale = 1.15;
  static const shareFanMax = 4;
  static const shareFanReach = 96.0;
  static const shareFanAngle = 7.0;

  /// La face de derrière, assombrie ; une critique courte grandit au plus
  /// de ce facteur pour remplir sa case.
  static const shareBackLight = .86;
  static const reviewGrowth = 2.6;

  /// Les étoiles aux couleurs de l'affiche : assez claires pour se lire
  /// pleines, sans crier.
  static const starLightness = .62;
  static const starSaturation = .6;

  /// La flèche du coin, qui retourne le ticket.
  static const flipButton = 26.0;

  /// La citation posée sur le recto : sa taille (part de la hauteur du
  /// ticket), le nombre de lignes, et ce que les autres éléments lui
  /// laissent : le haut (flèche), le bas (talon, et la matière qui y
  /// frappe son titre : part de la hauteur).
  static const quoteFont = .034;
  static const quoteLines = 8;
  static const quoteFootLogo = .17;
  static const quoteFootOscar = .09;
  static const quoteFootSeasons = .26;
  static const quoteFootAwarded = .3;
  static const quoteFootPrint = .16;
  static const flipIcon = 15.0;
  static const flipInset = 8.0;

  /// Écart entre deux tickets ; colonne du nom du mois.
  static const gap = 24.0;
  static const monthColumn = 28.0;

  /// Bord déchiré des billets de cinéma : dents de [toothWidth] sur
  /// [toothHeight].
  static const toothWidth = 12.0;
  static const toothHeight = 8.0;

  /// Perforation : tirets (Kinos) ou points (cinéma).
  static const dash = 5.0;
  static const dashGap = 4.0;
  static const dot = 1.6;
  static const dotGap = 5.0;

  /// Critique dans la bande : au-delà de [longReview] caractères,
  /// « Lire la suite ».
  static const longReview = 260;

  /// Partage : extrait automatique (phrases entières jusqu'à
  /// [excerptMax] caractères) ; au-delà de [storyLongReview] caractères
  /// de critique, l'affiche rapetisse et le texte prend la place.
  static const excerptMax = 240;
  static const storyLongReview = 420;
  static const storyVeryLongReview = 1400;

  /// L'image partagée : composée à [storyDesign], rendue en [storyExport]
  /// (story 9:16).
  static const storyDesign = Size(540, 960);
  static const storyExport = Size(1080, 1920);

  /// L'arrivée des tickets dans la bande : l'écart entre deux, et leur
  /// glissé depuis la droite.
  static const arrivalStagger = Duration(milliseconds: 30);
  static const arrivalOffset = 24.0;

  /// Le partage : le glissé d'une séance à la voisine (part de la largeur
  /// de l'image), et la hauteur des vignettes d'images au choix.
  static const shareSlide = .08;

  /// La plus petite affiche d'une story, en part de la hauteur du ticket.
  static const storyMinCut = .3;

  /// Le partage : combien d'affiches et d'images de fond proposer.
  static const remoteImages = 150;

  /// Les lignes de vignettes montrées d'emblée au partage ; le reste
  /// derrière « Voir plus ».
  static const thumbRows = 3;

  /// Le recadrage : l'affiche suit le pointeur (un glissé de toute la
  /// fenêtre la fait aller d'un bord à l'autre), et la colonne des libellés
  /// de curseurs.
  static const reframeSpeed = 2.0;
  static const sliderLabel = 110.0;

  /// Le talon d'une story : l'écart avant le pied (en espaces), son filet,
  /// la citation un ton sous le titre ; l'en-tête de l'image (en hauteurs
  /// de mention).
  static const storyFootGap = 2.4;
  static const storyRuleAlpha = .14;
  static const quoteAlpha = .82;
  static const storyHeader = 1.35;

  /// « Vos séances » sur une fiche : le petit ticket réduit, en pile. Au
  /// repos, chaque ticket plus ancien dépasse de [pilePeek] à droite, monte
  /// de [pileLift] et penche de [pileTilt] (radians) ; étalés, ils sont
  /// séparés de [pileGap]. [pileCount] : la taille du « ×3 ».
  static const ficheScale = .72;
  static const pilePeek = 10.0;
  static const pileLift = 6.0;
  static const pileTilt = .038;

  /// L'assombrissement de la grille floutée sous une pile dépliée.
  static const pileScrim = .55;

  /// La pile de la Collection : chaque ticket derrière monte de [deckLift]
  /// et rétrécit de [deckShrink].
  static const deckLift = 9.0;
  static const deckShrink = .055;
  static const pileGap = 16.0;

  /// À droite de la pile fermée : la largeur de ses informations, la place
  /// sans laquelle elles ne s'affichent pas, et les séances détaillées avant
  /// « et 2 autres ». Elles s'effacent sur [asideOut] du mouvement, les
  /// tickets s'étalent à partir de [pileStart].
  static const asideWidth = 520.0;
  static const asideMinWidth = 240.0;
  static const asideSeances = 3;

  /// Les fins de saison ne prennent qu'une ligne chacune : on en dit plus.
  static const asideSeasons = 8;
  static const asideOut = .35;
  static const pileStart = .25;
  static const pileCount = 28.0;
  static const thumbHeight = 72.0;

  /// Cinéma présumé : une séance sans lecture à la maison, dans les
  /// [cinemaWindowDays] jours qui suivent la sortie en salle (la
  /// chronologie des médias française n'ouvre pas la VOD avant quatre
  /// mois). Ressortie : vu en salle [rereleaseYears] ans après la sortie.
  static const cinemaWindowDays = 120;

  /// Les premiers jours de la sortie en salle : un film n'est pas encore
  /// dans une bibliothèque, donc une « lecture » Jellyfin ce jour-là n'est
  /// qu'un marquage et ne fait pas d'une séance du journal Letterboxd une
  /// séance à la maison.
  static const cinemaOnlyDays = 45;
  static const rereleaseYears = 2;

  /// Classique : un film vu [classicYears] ans ou plus après sa sortie, à
  /// la maison ou ailleurs (au cinéma, c'est une ressortie).
  static const classicYears = 50;

  /// La carte à poinçons d'une fin de saison : le diamètre d'un rond, et
  /// l'écart entre deux, en fois la taille des libellés / du rond.
  static const cardDot = 2.2;
  static const cardGap = .6;

  /// Papier ancien (classique) : le centre de l'affiche reste intact, tout
  /// se passe dans l'épaisseur du papier. Un contour irrégulier à deux
  /// échelles (une ondulation lente, un grain fin), un bord jauni, des
  /// rousseurs près des bords et une auréole d'humidité.
  static const deckleStep = 3.0;
  static const deckleBase = 1.3;
  static const deckleWave = .8;
  static const deckleNoise = .9;
  static const paperReach = 22.0;
  static const paperYellow = Color(0xFFC9954A);
  static const paperDeep = Color(0xFFB57A3A);
  static const paperFox = Color(0xFF8A561F);
  static const paperLight = Color(0xFFFFF2CF);
  static const foxDots = 12;
  static const foxBlobs = 3;

  /// Le reflet de l'affiche dans le verre : ses couleurs, là où elles se
  /// trouvent, sous la fenêtre ; leur rayon en part de la largeur.
  static const meshStrength = .7;
  static const meshFaint = .45;
  static const meshMinRadius = .32;
  static const meshMaxRadius = .62;
  static const meshSquash = .75;
  static const meshDepth = .85;

  /// Reflet des matières, en part de la largeur du ticket : au repos (et
  /// dans l'image exportée), puis suivant la souris.
  static const sheenRest = .3;
  static const sheenSpread = .3;

  /// Verre irisé (avant-première) : décalages de teinte et opacité.
  static const holoHues = [40.0, 150.0, 250.0];
  static const holoLightness = .74;
  static const holoSaturation = .8;
  static const holoAlpha = .2;
  static const holoStripeAlpha = .03;
  static const holoStripeGap = 5.0;

  /// Métal satiné (jour de sortie) : stries et bande de lumière.
  static const satinLineAlpha = .06;
  static const satinBandAlpha = .4;
  static const satinSaturation = .14;

  /// Grain du papier (cinéma) : un point tous les [grainStep] px.
  static const grainStep = 3.0;
  static const grainAlpha = .07;

  /// Verre du ticket : la teinte du film, de haut en bas.
  static const glassLightness = [.3, .16, .09];
  static const glassSaturation = .5;
  static const glassAlpha = [.55, .72, .9];
  static const frostBlur = 22.0;

  /// Tailles des textes d'un ticket selon sa mise en page.
  static const verso = TicketMetrics(
      date: versoValue,
      title: versoTitle,
      stars: versoStars,
      label: versoLabel,
      review: versoReview,
      inset: versoInset,
      gap: 6);
  static const reader = TicketMetrics(
      date: 15,
      title: 26,
      stars: 18,
      label: 11,
      review: 16.5,
      inset: 28,
      gap: 12);
  static const story = TicketMetrics(
      date: 64,
      title: 19,
      stars: 24,
      label: 11,
      review: 17,
      inset: 24,
      gap: 10);
  static const letter = TicketMetrics(
      date: 30, title: 18, stars: 16, label: 10, review: 15, inset: 22, gap: 8);

  /// Note seule, en grand, dans le talon de l'image partagée.
  static const bigStars = 46.0;

  /// Le ticket « lettre » (critique longue) : la vignette de l'affiche.
  static const letterPoster = Size(84, 126);

  /// Fond de l'aperçu de partage.
  static const shareBackdropBlur = 60.0;
  static const shareBackdropDim = .65;
  static const sharePanelWidth = 420.0;
}

/// Page « Prochainement ».
abstract final class AppUpcomingLayout {
  /// Hauteur du bandeau, en part de la hauteur de la fenêtre, bornée.
  static const bannerFactor = .46;
  static const bannerMin = 300.0;
  static const bannerMax = 540.0;

  /// Le voile du bandeau couvre sa partie basse, sous le texte.
  static const bannerScrimHeight = .75;

  /// Titres du carrousel : TMDB ne fournit pas de logo par Seerr, le titre
  /// écrit en pleine taille écrasait la diapo.
  static const heroTitleScale = .5;

  /// L'image du bandeau s'arrête à cette distance du bord bas, sous le
  /// fondu opaque : son bord antialiasé dessinait une ligne.
  static const bannerEdgeInset = 2.0;

  /// Page d'une personne : portrait carré à côté du nom, mosaïque de ses
  /// affiches en fond (rangées, opacité sous le voile).
  static const portraitSize = 136.0;
  static const mosaicRows = 2;
  static const mosaicOpacity = .5;

  /// Page d'un studio : son logo tient lieu de titre.
  static const studioLogoHeight = 84.0;
  static const studioLogoWidth = 380.0;

  /// Teinte sous le nom d'un studio, du coin bas gauche vers l'image.
  static const studioVeilRadius = 1.5;
  static const studioVeilStops = [0.0, .3, .55, .8, 1.0];
  static const studioVeil = [.95, .85, .5, .14, .0];

  /// Pastilles « Vos suivis ».
  static const followAvatar = 56.0;
  static const followWidth = 88.0;

  /// Touche de raccourci affichée à côté d'un filtre.
  static const keyHintPadding =
      EdgeInsets.symmetric(horizontal: 5, vertical: 1);
}

abstract final class AppManagementLayout {
  static const settingsNavigationWidth = 272.0;
  static const settingsSplitWidth = 1000.0;
  static const settingsValueWidth = 220.0;
  static const numberFieldWidth = 88.0;
  static const requestPosterWidth = 40.0;
  static const avatarSize = 28.0;
  static const requesterWidth = 200.0;
  static const requestStatusWidth = 260.0;
  static const requestWideWidth = 1000.0;
  static const statusDotSize = 8.0;
}

/// Les réglages : la liste des pages à gauche, puis des lignes en gélule sur
/// deux colonnes.
abstract final class AppSettings {
  static const navigationWidth = 256.0;
  static const navigationRow = 42.0;
  static const searchHeight = 46.0;
  static const columnGap = 56.0;
  static const columnMaxWidth = 780.0;
  static const sectionGap = 30.0;

  /// Le haut de la page s'éteint sous la barre, jamais coupé net.
  static const fadeAbove = 46.0;

  static const rowHeight = 52.0;
  static const rowPadding = EdgeInsets.symmetric(horizontal: 16, vertical: 7);
  static const rowRadius = BorderRadius.all(Radius.circular(26));
  static const rowGap = 18.0;
  static const rowHover = Color(0x12FFFFFF);
  static const rowOpen = Color(0x1CFFFFFF);
  static const navActive = Color(0x22FFFFFF);
  static const field = Color(0x1AFFFFFF);
  static const fieldFocused = Color(0x26FFFFFF);

  /// Au clavier, la ligne devient blanche et son texte sombre.
  static const focusInk = Color(0xFF0C0C0C);
  static const focusSoftInk = Color(0xFF333333);
  static const focusGlow = [
    BoxShadow(color: Color(0x60FFFFFF), blurRadius: 20, spreadRadius: 5)
  ];

  static final soft = AppColors.textPrimary.withValues(alpha: .82);
  static final softer = AppColors.textPrimary.withValues(alpha: .72);
  static const danger = Color(0xFFFF8C82);
  static const connected = Color(0xFF5FCE86);
  static const disconnected = Color(0x50FFFFFF);

  static const switchSize = Size(42, 24);
  static const switchInset = 3.0;
  static const switchOff = Color(0x2EFFFFFF);
  static const switchKnob = Color(0xC0FFFFFF);
  static const switchOffFocused = Color(0x33000000);
  static const switchKnobFocused = Color(0xFF555555);

  static const stepButton = 32.0;
  static const stepValueWidth = 62.0;
  static const keyFill = Color(0x1FFFFFFF);
  static const keyFillFocused = Color(0x1A000000);
  static const keyMinWidth = 44.0;

  /// Part de la ligne laissée à la valeur, au plus.
  static const valueShare = .5;
  static const keyPadding = EdgeInsets.symmetric(horizontal: 13, vertical: 5);
  static const menuWidth = 290.0;
  static const menuMaxHeight = 480.0;

  static const title = TextStyle(
    fontFamily: AppTypography.fontFamily,
    fontSize: 46,
    fontWeight: FontWeight.w700,
    fontVariations: [FontVariation('wght', 700)],
    letterSpacing: -1.15,
    height: 1.1,
    color: AppColors.textPrimary,
  );
  static const section = TextStyle(
    fontFamily: AppTypography.fontFamily,
    fontSize: 19,
    fontWeight: FontWeight.w600,
    fontVariations: [FontVariation('wght', 600)],
    letterSpacing: -.19,
    height: 1.3,
    color: AppColors.textPrimary,
  );
  static const label = TextStyle(
    fontFamily: AppTypography.fontFamily,
    fontSize: 15,
    fontWeight: FontWeight.w400,
    fontVariations: [FontVariation('wght', 400)],
    height: 1.4,
    color: AppColors.textPrimary,
  );
  static const hint = TextStyle(
    fontFamily: AppTypography.fontFamily,
    fontSize: 14,
    fontWeight: FontWeight.w400,
    fontVariations: [FontVariation('wght', 400)],
    height: 1.4,
  );

  /// Choix sur image et aperçus.
  static const choiceRadius = BorderRadius.all(Radius.circular(12));
  static const choiceOuterRadius = BorderRadius.all(Radius.circular(17.5));
  static const choiceRatio = 16 / 8.4;
  static const choiceRing = 2.5;
  static const choiceRingGap = 3.0;
  static const posterStripHeight = 190.0;
  static const photoSize = 132.0;
  static const subtitleWide = 21 / 8;
  static const subtitleNarrow = 16 / 9;
}

/// Fenêtres portées par un titre (cadre « bandeau d'image ») : largeurs,
/// hauteur du bandeau et voile qui garde le titre lisible sur l'image.
abstract final class AppWindow {
  static const width = 640.0;
  static const wideWidth = 800.0;
  static const headerPadding = EdgeInsets.fromLTRB(
      AppSpacing.lg, AppSpacing.lg, AppSpacing.lg, AppSpacing.md);
  static const bodyPadding = EdgeInsets.fromLTRB(
      AppSpacing.lg, AppSpacing.xxs, AppSpacing.lg, AppSpacing.xs);
  static const footerPadding = EdgeInsets.fromLTRB(
      AppSpacing.lg, AppSpacing.sm, AppSpacing.lg, AppSpacing.md);
  static const labelPadding =
      EdgeInsets.only(left: AppSpacing.md, bottom: AppSpacing.xxs);

  /// Texte secondaire : lisible sur le verre, quelle que soit la page.
  static final secondary = AppTypography.body
      .copyWith(color: AppColors.textPrimary.withValues(alpha: .88));

  /// Fond des champs et des lignes, posé sur le verre.
  static const fill = Color(0x1AFFFFFF);
  static const fillHover = Color(0x29FFFFFF);
  static const fieldRadius = BorderRadius.all(Radius.circular(23));
  static const fieldFocus = 2.0;
  static const _field = OutlineInputBorder(
      borderRadius: fieldRadius, borderSide: BorderSide.none);
  static const _fieldFocused = OutlineInputBorder(
      borderRadius: fieldRadius,
      borderSide: BorderSide(color: AppColors.focus, width: fieldFocus));
  static const _fieldError = OutlineInputBorder(
      borderRadius: fieldRadius,
      borderSide: BorderSide(color: AppColors.error));

  /// Les champs d'une fenêtre : des gélules sans contour, cernées de blanc
  /// sous le focus.
  static const fields = InputDecorationThemeData(
    filled: true,
    fillColor: fill,
    isDense: true,
    contentPadding: EdgeInsets.symmetric(horizontal: 20, vertical: 14),
    hintStyle: TextStyle(color: AppColors.textSecondary),
    border: _field,
    enabledBorder: _field,
    disabledBorder: _field,
    focusedBorder: _fieldFocused,
    errorBorder: _fieldError,
    focusedErrorBorder: _fieldFocused,
  );
  static const checkSize = 20.0;

  /// Largeurs maximales des vignettes de l'éditeur d'images.
  static const posterTileWidth = 160.0;
  static const backdropTileWidth = 380.0;
  static const logoTileWidth = 260.0;
  static const logoRatio = 2.4;
  static const avatarSize = 144.0;
  static const cropSize = 320.0;

  /// Une affiche de la grille des résultats d'identification, avec son
  /// titre et son année.
  static const resultWidth = 180.0;
  static const resultHeight = 300.0;
  static const checkRadius = BorderRadius.all(Radius.circular(6));
}

/// La tuile « épisode suivant » du lecteur.
abstract final class AppPlayerLayout {
  static const nextTileWidth = 470.0;
  static const nextThumbWidth = 176.0;
  static const endStarSize = 32.0;

  /// Du bouton au bas d'un menu : il s'ouvre au-dessus de la barre.
  static const menuGap = 56.0;
}

/// Largeur des menus contextuels : assez pour un titre, jamais une colonne.
abstract final class AppMenu {
  static const minWidth = 240.0;
  static const maxWidth = 320.0;
}

/// Le panneau de verre unique et ses pages.
abstract final class AppPanel {
  static const width = 470.0;
  static const padding = EdgeInsets.fromLTRB(
      AppSpacing.lg, AppSpacing.lg, AppSpacing.lg, AppSpacing.md);
  static const imageSize = Size(78, 50);
  static const imageRadius = BorderRadius.all(Radius.circular(12));
  static const rowRadius = BorderRadius.all(Radius.circular(22));
  static const rowHover = Color(0x1CFFFFFF);

  /// Au-delà, une liste défile dans le panneau.
  static const listHeight = 380.0;

  /// Glissement d'une page qui entre.
  static const slide = 26.0;
}

/// Le tutoriel de premier démarrage : la fenêtre et sa liste d'étapes.
abstract final class AppOnboardingLayout {
  static const width = 1000.0;
  static const height = 620.0;
  static const railWidth = 236.0;
  static const markSize = 18.0;
  static const markIconSize = 12.0;
  static const markStroke = 1.5;

  /// Largeur de lecture du texte d'introduction d'une étape.
  static const leadWidth = 520.0;

  /// Largeur d'un formulaire de service.
  static const formWidth = 520.0;

  /// En dessous, les cartes Radarr et Sonarr s'empilent.
  static const arrColumnsMinWidth = 620.0;

  /// Le texte secondaire sur le verre de la fenêtre.
  static const secondaryAlpha = .72;

  /// Un bouton sans effet (« Retour » sur la première étape).
  static const disabledOpacity = .35;

  /// Le logo complet sur « Bienvenue ».
  static const wordmarkWidth = 320.0;

  /// Les cartes de choix : aperçu de teinte, vignettes des intros.
  static const choiceSpacing = AppSpacing.sm;
  static const tintCardWidth = 260.0;
  static const tintCardHeight = 150.0;
  static const tintCardArtHeight = 70.0;
  static const tintPillWidth = 54.0;
  static const tintPillHeight = 16.0;
  static const introCardWidth = 170.0;
  static const introCardHeight = 64.0;

  /// Une évocation de chaque intro, en trois couleurs.
  static const introGalaxy = [
    Color(0xFF140D2E),
    Color(0xFF6D4BD1),
    Color(0xFF050509),
  ];
  static const introFilms = [
    Color(0xFF0A0806),
    Color(0xFFB98A52),
    Color(0xFFF6EADB),
  ];
  static const introAurora = [
    Color(0xFF1F8F6F),
    Color(0xFF07090C),
    Color(0xFF8A3F8F),
  ];
}

abstract final class AppPageLayout {
  static const titleSize = 42.0;
  static const titleHeight = 1.1;
  static const titleTracking = -1.2;
  static const compactWidth = 760.0;
  static const settingsWidth = 1120.0;
  static const toolbarHeight = 48.0;
  static const rowHeight = 64.0;
  static const episodeWidth = 160.0;
  static const episodeCompactWidth = 112.0;
  static const requestPosterWidth = 64.0;
}

/// Écran de connexion : deux étapes (serveur, compte) sur une seule
/// colonne de lecture. Les largeurs restent bornées pour que les rangées
/// de serveurs et le formulaire ne s'étirent pas sur un écran 4K.
abstract final class AppLoginLayout {
  static const maxWidth = 1000.0;
  static const contentWidth = 640.0;
  static const descriptionWidth = 520.0;
  static const dialogWidth = 440.0;
  static const leadingBox = 40.0;
  static const leadingIcon = 18.0;
  static const trailingIcon = 18.0;
  static const statusIcon = 20.0;
  static const spinner = 18.0;
  static const progressStroke = 2.0;
  static const statusBorder = 1.0;
  static const errorSurfaceOpacity = .12;
}

/// Rayons : arrondis francs (la matière de Kinos, cf. [AppMaterial]). Les
/// boutons, puces et segments sont des pastilles ([AppMaterial.pill]).
abstract final class AppRadii {
  static const card = 12.0;
  static const control = 14.0;
  static const sheet = 30.0;

  static const cardBorder = BorderRadius.all(Radius.circular(card));
  static const controlBorder = BorderRadius.all(Radius.circular(control));
  static const sheetBorder = BorderRadius.all(Radius.circular(sheet));
}

abstract final class AppDurations {
  /// Un filtre s'applique quand le geste s'arrête, pas à chaque pas.
  static const filterSettle = Duration(milliseconds: 400);

  /// Une fenêtre qui a réussi le dit, puis se ferme.
  static const windowDone = Duration(milliseconds: 1200);

  static const bufferingDelay = Duration(milliseconds: 180);
  static const hover = Duration(milliseconds: 120);
  static const selection = Duration(milliseconds: 240);
  static const favourite = Duration(milliseconds: 400);

  /// Glissement d’une rangée de jaquettes à l’appui sur un chevron.
  static const rowScroll = Duration(milliseconds: 360);
  static const posterHover = Duration(milliseconds: 260);

  /// Le verre de la navigation se pose, ou se retire.
  static const scrollGlass = Duration(milliseconds: 240);
  static const navigationExpand = Duration(milliseconds: 320);
  static const navigationCollapse = Duration(milliseconds: 220);
  static const navigationSelection = Duration(milliseconds: 240);

  /// Le glissement de la pastille d'onglets ([GlassTabs]).
  static const pillSlide = Duration(milliseconds: 450);
  static const favouriteRemoval = Duration(milliseconds: 180);
  static const popover = Duration(milliseconds: 180);

  /// Pause de frappe avant de lancer une recherche.
  static const searchDebounce = Duration(milliseconds: 400);

  /// Attente d'un éventuel second clic sur l'image du lecteur.
  static const doubleClick = Duration(milliseconds: 250);

  /// Temps pendant lequel un réglage trouvé par la recherche reste éclairé.
  static const settingsSpot = Duration(milliseconds: 1600);

  /// Entrée d'un menu contextuel : rapide, il doit être là sous le doigt.
  static const menuIn = Duration(milliseconds: 160);

  /// Le panneau s'ouvre, ou une de ses pages entre.
  static const panelIn = Duration(milliseconds: 200);

  /// Un menu se referme deux fois plus vite qu'il ne s'ouvre.
  static const menuOut = Duration(milliseconds: 90);

  /// Une image arrivée entre en fondu sur sa case de couleur.
  static const imageIn = Duration(milliseconds: 200);

  /// Une étape de formulaire qui en remplace une autre.
  static const fadeSizeSwap = Duration(milliseconds: 260);

  /// Statistiques : les nombres défilent et les barres grandissent vers
  /// les valeurs d'une autre période, les barres en léger décalage.
  static const statsChange = Duration(milliseconds: 600);
  static const statsStagger = Duration(milliseconds: 18);

  /// Le fondu croisé des images de fond d'ambiance.
  static const ambientSwap = Duration(milliseconds: 700);
  static const unroll = Duration(milliseconds: 260);
  static const focusRing = Duration(milliseconds: 100);
  // Clic sur une tuile : enfoncement, d'où part la transition de page.
  static const pressIn = Duration(milliseconds: 90);
  static const pressSettle = Duration(milliseconds: 180);
  static const heroTint = Duration(milliseconds: 300);
  static const heroSlide = Duration(milliseconds: 420);
  static const pageTransition = Duration(milliseconds: 220);

  /// Le langage de mouvement : une sortie part vite (elle accélère), une
  /// entrée prend son temps (elle décélère), et jamais les deux à la fois.
  static const exit = Duration(milliseconds: 140);
  static const enter = Duration(milliseconds: 240);

  /// Un changement de page : la sortie de l'ancienne, puis l'entrée de la
  /// nouvelle.
  static const pageSwap = Duration(milliseconds: 380);
  static const startupLogo = Duration(milliseconds: 1300);
  // Avance maximale des animations de démarrage par image affichée : une
  // image bloquée (l'accueil qui se construit) les ralentit au lieu de les
  // faire sauter.
  static const startupFrameCap = Duration(milliseconds: 25);
  // Avant l'ouverture, le rideau attend que les images sortent à temps
  // (écart entre deux images au plus [startupSettleFrame], plusieurs
  // d'affilée), au plus [startupSettleMax].
  static const startupSettleFrame = Duration(milliseconds: 20);
  static const startupSettleMax = Duration(milliseconds: 700);

  /// Au-delà de cet écart moyen entre deux images pendant l'attente du
  /// calme (moins de 15 images/s), l'ouverture ne s'anime pas.
  static const startupStrugglingFrame = Duration(milliseconds: 66);
  // Premier lancement de la session : travelling dans une galerie de verre
  // où la lumière s'allume, le K s'éclaire au fond, clap, puis le mot et
  // un plan fixe (cf. AppMotion.startupIntro* et AppMotion.startupGallery*).
  static const startupIntro = Duration(milliseconds: 6200);
  // Lancements suivants : la même scène sans « KINOS », arrêtée à la fin
  // de l'assemblage, et jouée en accéléré pour ne pas peser au quotidien.
  static const startupIntroShort = Duration(milliseconds: 2500);
  // Avance des sons de l'intro sur leur moment : la latence de la sortie
  // audio.
  static const startupSoundLead = Duration(milliseconds: 35);
  static const startupReveal = Duration(milliseconds: 900);
  // Ouverture après l'intro longue : le faisceau du K s'allume et s'élargit.
  static const startupIntroReveal = Duration(milliseconds: 2000);
  // Attente de l'accueil au-delà de ce délai : un trait signale que l'app
  // travaille. En deçà, rien ne s'affiche.
  static const startupWaitDelay = Duration(milliseconds: 400);
  static const startupWaitFade = Duration(milliseconds: 300);
  static const startupWaitSweep = Duration(milliseconds: 1400);
  // Le texte du bandeau d'accueil se pose pendant l'ouverture.
  static const startupContentDelay = Duration(milliseconds: 320);
  static const startupLoadTimeout = Duration(seconds: 30);
  // Préparation de l'intro vidéo (lecteur, première image) : au-delà,
  // l'intro calculée en direct la remplace.
  static const startupVideoPrepare = Duration(seconds: 2);
  // Marge accordée à l'intro vidéo au-delà de sa durée : bloquée, elle ne
  // retient pas le démarrage.
  static const startupVideoGrace = Duration(seconds: 2);
  // La boucle d'attente au début de l'intro vidéo (un tour), et l'attente
  // maximale de la dominante du film avant de lancer l'intro quand même.
  static const startupVideoLoop = Duration(seconds: 4);
  // L'intro vidéo attend la dominante sur sa première image, au plus ce
  // temps, avant de tourner en boucle.
  static const startupVideoHold = Duration(milliseconds: 2500);
  static const startupVideoTintWait = Duration(milliseconds: 7500);
  // Délai avant de libérer le lecteur de l'intro vidéo, une fois plus
  // rien à l'écran pour la montrer.
  static const startupVideoRelease = Duration(seconds: 1);
  // Après l'intro vidéo : la boucle de fin (un tour, jouée tant que
  // l'accueil n'est pas prêt) puis la lame qui ouvre sur l'accueil.
  static const startupVideoTail = Duration(seconds: 4);
  static const startupVideoBlade = Duration(milliseconds: 1800);
  // Ralenti du zoom de l'attente une fois la lame partie.
  static const startupVideoZoomSettle = Duration(milliseconds: 500);
  // L'accueil se construit ce temps avant la fin de l'intro vidéo.
  static const startupVideoHandoffLead = Duration(milliseconds: 900);
  // Passage du zoom de l'attente de sa vitesse de départ à la dérive lente
  // (constante de temps).
  static const startupVideoZoomEase = Duration(milliseconds: 1500);
  // Attente maximale des vignettes de l'accueil avant d'ouvrir le rideau.
  static const startupArtworkBudget = Duration(milliseconds: 600);
}

abstract final class AppMotion {
  /// La descente d'un voile de navigation : pleine sous l'encre, puis éteinte.
  static const veil = Curves.easeInOutCubic;

  /// L'ombre du haut défilée : tenue sous les onglets, puis éteinte.
  static const topShade = Interval(.3, 1, curve: Curves.easeInOutSine);

  /// Celui de gauche s'étale davantage : plus raide, il dessinait une bande.
  static const sideVeil = Curves.easeInOutSine;

  static const startupMarkCloseup = 7.0;
  static const startupMarkTilt = .65;
  static const startupMarkAngle = -.32;
  // Profondeur du pivot initial, en fraction de la taille du signe : plus
  // la valeur est grande, plus la perspective est marquée.
  static const startupMarkPerspective = .9;
  // Largeur du bord adouci du remplissage, en fraction du signe.
  static const startupMarkFillEdge = .18;
  static const startupMarkOffsets = [
    Offset(-.30, 0),
    Offset(.34, -.25),
    Offset(.34, .25),
  ];
  static const startupMarkAssembly = [
    Interval(.06, .55, curve: easeOut),
    Interval(.14, .66, curve: easeOut),
    Interval(.22, .74, curve: easeOut),
  ];
  static const startupMarkTrace = Interval(0, .45, curve: easeOut);

  // Version longue (premier lancement de la session). L'assemblage et le
  // clap occupent le début de AppDurations.startupIntro, jusqu'à
  // [startupIntroAssemblyEnd] ; les intervalles ci-dessous sont en
  // fraction de cette partie. Ensuite vient le mot : le K glisse pour que
  // « KINOS » soit centré, les lettres INOS arrivent écartées et se
  // resserrent, puis le mot complet se pose.
  static const startupIntroAssemblyEnd = .798;
  static const startupIntroWord = Interval(.798, .927);
  // Dans le mot (fraction de [startupIntroWord]) : glissement du K, puis
  // chaque lettre, en décalé.
  static const startupIntroWordSlide = Interval(0, .8, curve: easeOut);
  static const startupIntroLetters = [
    Interval(.05, .70, curve: easeOut),
    Interval(.12, .78, curve: easeOut),
    Interval(.19, .86, curve: easeOut),
    Interval(.26, .94, curve: easeOut),
  ];
  // Écart supplémentaire entre lettres à leur arrivée, en unités du signe.
  static const startupIntroTracking = 48.0;

  // Assemblage (fraction de la partie assemblage). La caméra avance dans
  // une galerie de verre (cf. StartupAurora.galleryAt) ; au fond, le K
  // s'éclaire d'un bloc, rétroéclairé, déjà aux couleurs du film. Puis la
  // branche du haut s'ouvre, prend son élan et se referme comme un clap,
  // et la marque encaisse le choc.
  static const startupIntroArrivals = [
    Interval(.545, .747, curve: Cubic(.4, 0, .2, 1)),
    Interval(.545, .747, curve: Cubic(.4, 0, .2, 1)),
    Interval(.545, .747, curve: Cubic(.4, 0, .2, 1)),
  ];
  // Images d'affilée sorties à temps avant de lancer l'ouverture.
  static const startupSettleFrames = 8;
  // Branche du haut : arrivée fermée, elle s'ouvre (radians), prend son
  // élan, puis se referme en accélérant.
  static const startupIntroClapOpen = -.32;
  static const startupIntroClapLift = -.07;
  static const startupIntroClapOpening =
      Interval(.869, .913, curve: Cubic(.3, 0, .2, 1));
  static const startupIntroClapWindup = Interval(.913, .919, curve: easeOut);
  static const startupIntroClapClose =
      Interval(.919, .929, curve: Cubic(.6, 0, 1, .6));
  // Instant du clap (fin de la fermeture), puis choc encaissé sans rebond.
  static const startupIntroClap = .929;
  // Marge après le clap avant que l'intro vidéo passe la main à l'accueil.
  static const startupVideoHandoffAfterClap = .02;
  static const startupIntroImpact = .04;
  static const startupIntroImpactIn = Interval(.929, .937);
  static const startupIntroImpactOut = Interval(.937, .99, curve: easeOut);
  // Le dégradé de couleur (repli sans shader) naît au clap (fraction de
  // toute l'intro : startupIntroAssemblyEnd × startupIntroClap ≈ .741) et
  // s'étend comme une onde avant de se poser.
  static const startupIntroBloom = Interval(.741, .85, curve: easeOut);
  // Aurore du clap (cf. StartupAurora) : clarté de chaque tache, écart de
  // teinte des voisines (degrés), saturation maximale (le K blanc doit
  // rester lisible) et vitesse de dérive.
  // Une tache claire, une très sombre, deux intermédiaires : c'est ce
  // contraste, plus que la teinte, qui les distingue.
  static const startupAuroraLightness = [.44, .14, .30, .22];
  // Écart de teinte de chaque tache par rapport à la dominante (degrés).
  static const startupAuroraHues = [0.0, 40.0, -35.0, 70.0];
  // Aurore neutre, en attendant la dominante du film : gris profonds.
  static const startupAuroraNeutralLightness = [.16, .06, .11, .09];
  static const startupAuroraSaturation = .70;
  // Vitesse de dérive : elle n'a que deux secondes environ pour se voir.
  static const startupAuroraSpeed = .9;
  // Point d'ancrage de chaque tache (fraction de l'écran depuis son
  // centre), et amplitude de sa dérive autour.
  static const startupAuroraAnchors = [
    Offset(-.28, -.22),
    Offset(.30, -.18),
    Offset(-.22, .26),
    Offset(.26, .24),
  ];
  static const startupAuroraDrift = Offset(.24, .22);
  // Lumière du clap (cf. StartupAurora.paintLiquid) : côté le plus long
  // de son image (agrandie à l'écran), grain, et clap depuis longtemps
  // passé quand il n'a pas été vu (intro passée).
  static const startupLiquidResolution = 2560.0;
  static const startupLiquidGrain = .05;
  static const startupLiquidCalm = 30.0;
  // Couleurs de la lumière : l'encre (la dominante) et le cœur chaud
  // (voisine, plus claire). Teinte décalée (degrés), saturation, clarté.
  static const startupLiquidInk = (0.0, .85, .5);
  static const startupLiquidHot = (22.0, .95, .68);
  static const startupLiquidNeutralLightness = [.5, .75];
  // Les lettres éclairées : un dégradé du haut (chaud) vers le bas (la
  // dominante), qui monte entre ces deux instants avant le clap
  // (secondes) : le K s'allume déjà coloré.
  static const startupLetterTop = (22.0, .95, .74);
  static const startupLetterBottom = (0.0, .85, .6);
  static const startupLetterChargeFrom = -1.9;
  static const startupLetterChargeTo = -.9;
  // Avant le clap, les lettres n'ont que cette part de leur éclat ; elles
  // le prennent en entier en ce temps après le clap (secondes).
  static const startupLetterRestraint = .6;
  static const startupLetterBurst = .18;
  // L'intro commence tant de secondes avant le clap (de la scène, en
  // version longue).
  static const startupLightLead = 4.7;
  // La galerie de verre (secondes de la scène longue, depuis son début) :
  // sortie du noir ; travelling (profondeur parcourue, durée) avec un arc
  // latéral qui s'éteint ; la lumière qui court dans les arêtes (début,
  // durée, profondeur atteinte) ; le K qui s'éclaire (début, durée) ; le
  // reflet d'objectif au clap (amortissement) ; profondeur du K et distance
  // où il a sa taille finale.
  static const startupGalleryFadeIn = .8;
  static const startupGalleryDolly = 6.1;
  static const startupGalleryDollyTime = 4.4;
  static const startupGalleryArc = .35;
  static const startupGalleryArcRate = .55;
  static const startupGalleryIgniteFrom = .7;
  static const startupGalleryIgniteTime = 3.0;
  static const startupGalleryIgniteDepth = 11.0;
  static const startupGalleryLitFrom = 2.7;
  static const startupGalleryLitTime = 1.0;
  static const startupGalleryFlare = 3.2;
  static const startupGalleryMarkDepth = 9.5;
  static const startupGalleryMarkRest = 3.4;
  // Flou du pochoir des lettres (fraction de la hauteur) : la brillance
  // et les rayons, puis la lumière renvoyée sur le verre.
  static const startupLightGlowBlur = .012;
  static const startupLightSpillBlur = .07;
  // Passage du repli neutre à la vraie dominante, si elle arrive tard.
  static const startupTintFade = Duration(milliseconds: 400);
  // Balayage du blanc : régulier sur toute sa durée, pour qu'on le voie
  // traverser le K plutôt que surgir.
  static const startupMarkFill =
      Interval(.28, .78, curve: Cubic(.45, 0, .25, 1));
  static const startupMarkCamera =
      Interval(.12, .87, curve: Cubic(.65, 0, .2, 1));
  static const startupMarkFade = Interval(.08, .40, curve: easeOut);
  // Sortie : la caméra plonge dans le creux du K, qui grandit en
  // s'effaçant pendant que l'ouverture part de ce creux.
  static const startupExitZoom = 4.0;
  static const startupExitDive = Interval(0, .55, curve: Cubic(.55, 0, .8, .3));
  static const startupAperture = Interval(.08, 1, curve: Cubic(.65, 0, .35, 1));
  // Ouverture après l'intro longue (fraction de
  // AppDurations.startupIntroReveal) : les deux branches du K sont un
  // projecteur. L'espace entre elles s'allume sur l'accueil, puis elles
  // pivotent autour du creux du K en s'écartant, et le faisceau s'élargit
  // jusqu'à couvrir l'écran. INOS, dans le faisceau, s'efface à l'allumage.
  static const startupIntroBeamOn = Interval(0, .16, curve: easeOut);
  // La lumière s'allonge depuis le creux du K (jusqu'à 1,5 fois le plus
  // grand côté de l'écran), derrière un front adouci (part de sa longueur).
  // Sa pointe va à vitesse presque régulière : sur une courbe qui démarre
  // vite, elle traversait l'écran en quatre images.
  static const startupIntroBeamReach =
      Interval(.02, .40, curve: Cubic(.4, 0, .4, 1));
  static const startupIntroBeamFront = .45;
  // Lueur du cône de lumière (opacité maximale près du K), éteinte
  // pendant l'élargissement.
  static const startupIntroBeamGlow = .28;
  // Ouverture de l'intro vidéo : la traînée de la lame s'éteint à la fin
  // de son passage.
  static const startupVideoBladeTrailOut =
      Interval(.7, 1, curve: Curves.easeOut);
  static const startupIntroBeamGlowOut = Interval(.50, .85, curve: easeOut);
  // Le rayon traverse l'écran et tient un instant à l'angle de la bouche
  // du K avant de s'élargir : sinon on ne voit jamais le projecteur.
  static const startupIntroBeamOpen =
      Interval(.48, 1, curve: Cubic(.6, 0, .3, 1));
  // Demi-angle final du faisceau : l'écran entier (il part de celui de la
  // bouche du K, cf. StartupIntroBeam.mouthAngle).
  static const startupIntroBeamTo = 3.1416;
  static const startupIntroWordOut = Interval(0, .25, curve: easeOut);
  // Les volets (branches du K) bordent le faisceau jusqu'à la verticale
  // (vers 74 %) et s'effacent en l'approchant : au-delà, ils se
  // retourneraient par-dessus la hampe en K à l'envers.
  static const startupIntroMarkOut = Interval(.62, .76, curve: easeOut);
  static const easeOut = Cubic(.23, 1, .32, 1);

  /// Taille de départ d'un menu contextuel qui s'ouvre.
  static const menuInScale = .94;

  /// Cascade des lignes d'un menu : écart (part de l'ouverture) et
  /// descente, en pixels.
  static const menuLineStep = .08;
  static const menuLineDrop = 4.0;
  static const heroTitleReveal = Interval(0, .75, curve: easeOut);
  static const heroSynopsisReveal = Interval(.16, 1, curve: easeOut);
  static const pageTravelFraction = .015;

  /// Glissement d'un changement de page, en pixels (latéral pour les
  /// bibliothèques et les pages, vertical pour une fiche).
  static const pageSlide = 24.0;

  /// Courbes d'entrée (décélère) et de sortie (accélère).
  static const enterCurve = Curves.easeOutCubic;

  /// Pour un `AnimatedSwitcher` : l'ancien contenu sort seul (le premier
  /// tiers), le nouveau n'entre qu'ensuite — jamais les deux superposés.
  static const swapIn = Interval(.37, 1, curve: Curves.easeOutCubic);
  static const swapOut = Interval(.63, 1, curve: Curves.easeInCubic);

  /// Cascade d'entrée : l'écart entre deux blocs (part de la transition) et
  /// leur montée, en pixels.
  static const cascadeStep = .08;
  static const cascadeRise = 14.0;
  static const exitCurve = Curves.easeInCubic;
  static const playerSeekTravel = .12;
  static const playerVolumePulse = 1.12;
  static const heroTextTravel = AppSpacing.sm;
  // Changement de diapo : le texte glisse du côté de la navigation, et
  // l'image entrante se pose depuis un léger agrandissement.
  static const heroTextSlideTravel = AppSpacing.xl;
  static const heroImageSettle = .04;
  // Opacité d'un élément caché qui doit rester dessiné (prêt à apparaître
  // sans coût à sa première image) : imperceptible.
  static const hiddenButPainted = .004;
  // Défilement de l'accueil : l'image du bandeau ne suit le contenu qu'à
  // moitié (elle paraît plus loin) et s'éteint avant d'avoir quitté
  // l'écran ; le texte, au premier plan, défile normalement et s'efface en
  // approchant du haut.
  static const heroParallax = .5;
  static const heroScrollFadeEnd = 1.0;
  static const heroScrollFade = Curves.easeIn;
  // Opacité plancher de l'image : elle ne disparaît jamais tout à fait.
  static const heroScrollMinOpacity = .3;
  static const heroTextFadeLead = AppSpacing.xxl;
  static const menuScale = .95;
  static const pressScale = .96;

  /// Part du déroulé pendant laquelle le voile finit d'apparaître en fondu.
  static const unrollFadeEnd = .35;
  static const navigationReveal = Cubic(.2, 1, .3, 1);

  /// La pastille d'onglets ([GlassTabs]) : un léger rebond à l'arrivée.
  static const pillSpring = Cubic(.34, 1.32, .5, 1);
  static const navigationLabels = Interval(.25, 1, curve: Curves.easeOut);
  static const posterReveal = Cubic(.2, 1.3, .35, 1);
  static const posterZoom = .025;
  // Marge qu'un conteneur qui découpe (défilement horizontal) doit laisser
  // autour des jaquettes : le soulèvement plus la moitié du grossissement
  // d'une carte de ~300 px.
  static const posterLiftRoom = AppSpacing.gridGap;

  /// Flou de la brillance du focus : elle s'éteint dans cette marge.
  static const posterFocusGlow = 16.0;
  // Tuile paysage (genres) : l'image s'avance dans son cadre au survol et
  // au focus.
  static const tileImageZoom = .06;
  static const posterLift = 4.0;
  static const posterActionScale = .88;
  static const heartLift = .30;
  static const heartRecoil = .94;
  static const heartSettle = 1.04;
  static const iconGrid = 24.0;
  static const iconStroke = 1.8;
  // Les raccourcis du compositeur peuvent laisser une touche enfoncée côté Flutter.
  static bool enabled(BuildContext context) =>
      !MediaQuery.disableAnimationsOf(context) &&
      !MediaQuery.accessibleNavigationOf(context) &&
      !MotionInputBoundary.keyboardOf(context);
}

// ---------------------------------------------------------------------------
// Densité — bureau vs salon
// ---------------------------------------------------------------------------

enum AppDensity {
  desk,
  couch;

  /// Facteur appliqué aux tailles de cible et aux espacements.
  double get scale => switch (this) {
        AppDensity.desk => 1.0,
        AppDensity.couch => 1.35,
      };

  /// Taille minimale d'une cible interactive.
  double get minTarget => switch (this) {
        AppDensity.desk => 36.0,
        AppDensity.couch => 52.0,
      };

  /// Épaisseur de l'anneau de focus. Plus épais à trois mètres.
  double get focusWidth => switch (this) {
        AppDensity.desk => 2.0,
        AppDensity.couch => 3.0,
      };

  /// Colonnes de la grille de jaquettes selon la largeur disponible.
  int columnsFor(double width) {
    final target = switch (this) {
      AppDensity.desk => 180.0,
      AppDensity.couch => 240.0,
    };
    if (this == AppDensity.desk && width >= AppMedia.denseGridMinWidth) {
      return (width / target)
          .floor()
          .clamp(AppMedia.denseGridMinColumns, AppMedia.denseGridMaxColumns);
    }
    return (width / target).floor().clamp(3, 10);
  }
}

// ---------------------------------------------------------------------------
// Typographie
// ---------------------------------------------------------------------------
//
// L'échelle est le principal levier de caractère du projet : rapport de 1 à 3
// entre le titre d'écran et les métadonnées. Ne pas l'aplatir.

abstract final class AppTypography {
  /// Police variable embarquée (`assets/fonts/inter/`), même convention que
  /// Rubik : un seul fichier, un axe `wght` piloté par [fontVariations].
  /// `null` retomberait sur la police système ; ne jamais laisser ce cas ici.
  static const fontFamily = 'Inter';

  static const heroEditorial = TextStyle(
    fontFamily: 'BarlowCondensed',
    fontSize: 112,
    fontWeight: FontWeight.w700,
    height: .95,
    letterSpacing: -1.5,
    color: AppColors.textPrimary,
  );

  /// Titre de bandeau. 40–48 px selon la densité.
  static const display = TextStyle(
    fontFamily: fontFamily,
    fontSize: 44,
    fontWeight: FontWeight.w600,
    fontVariations: [FontVariation('wght', 600)],
    letterSpacing: -1.1, // ≈ -0.025em
    height: 1.05,
    color: AppColors.textPrimary,
  );

  /// Palier intermédiaire de [display], même rapport -0.025em/1.05.
  static const displayMedium = TextStyle(
    fontFamily: fontFamily,
    fontSize: 36,
    fontWeight: FontWeight.w600,
    fontVariations: [FontVariation('wght', 600)],
    letterSpacing: -0.9, // ≈ -0.025em
    height: 1.05,
    color: AppColors.textPrimary,
  );

  /// Palier le plus bas de [display], même rapport -0.025em/1.05.
  static const displaySmall = TextStyle(
    fontFamily: fontFamily,
    fontSize: 30,
    fontWeight: FontWeight.w600,
    fontVariations: [FontVariation('wght', 600)],
    letterSpacing: -0.75, // ≈ -0.025em
    height: 1.05,
    color: AppColors.textPrimary,
  );

  /// Titre de section ("Continuer à regarder").
  static const sectionTitle = TextStyle(
    fontFamily: fontFamily,
    fontSize: 22,
    fontWeight: FontWeight.w600,
    fontVariations: [FontVariation('wght', 600)],
    letterSpacing: -0.33, // ≈ -0.015em
    height: 1.2,
    color: AppColors.textPrimary,
  );

  /// [sectionTitle] réduit, pour les emplacements Material plus modestes
  /// (headlineSmall, titleLarge) : même rapport -0.015em/1.2.
  static const sectionTitleSmall = TextStyle(
    fontFamily: fontFamily,
    fontSize: 20,
    fontWeight: FontWeight.w600,
    fontVariations: [FontVariation('wght', 600)],
    letterSpacing: -0.3, // ≈ -0.015em
    height: 1.2,
    color: AppColors.textPrimary,
  );

  /// Rupture de registre sur les titres de rangée d'inventaire du
  /// catalogue ("Bien notés, jamais vus", "Genres étroits"...) — cf.
  /// spec du lot graines/inventaire : visible mais sobre, entre
  /// [sectionTitleSmall] (20px) et [cardTitle] (14px). `textSecondary`
  /// (pas `textPrimary`) et sans le `letterSpacing` négatif des titres
  /// `sectionTitle*` — un changement de registre typographique, jamais
  /// un titre de section explicite superposé ("Votre catalogue" n'existe
  /// pas, cf. spec : "aucune rangée ni titre de transition explicite").
  static const catalogSectionTitle = TextStyle(
    fontFamily: fontFamily,
    fontSize: 18,
    fontWeight: FontWeight.w500,
    fontVariations: [FontVariation('wght', 500)],
    height: 1.2,
    color: AppColors.textSecondary,
  );

  /// Titre de carte.
  static const cardTitle = TextStyle(
    fontFamily: fontFamily,
    fontSize: 14,
    fontWeight: FontWeight.w500,
    fontVariations: [FontVariation('wght', 500)],
    height: 1.3,
    color: AppColors.textPrimary,
  );

  static const body = TextStyle(
    fontFamily: fontFamily,
    fontSize: 15,
    fontWeight: FontWeight.w400,
    fontVariations: [FontVariation('wght', 400)],
    height: 1.5,
    color: AppColors.textPrimary,
  );

  /// Métadonnées : année, durée, résolution, temps restant.
  static const meta = TextStyle(
    fontFamily: fontFamily,
    fontSize: 13,
    fontWeight: FontWeight.w400,
    fontVariations: [FontVariation('wght', 400)],
    height: 1.4,
    color: AppColors.textSecondary,
  );

  /// Sur-titre en capitales espacées ("reprendre la lecture").
  static const overline = TextStyle(
    fontFamily: fontFamily,
    fontSize: 12,
    fontWeight: FontWeight.w400,
    fontVariations: [FontVariation('wght', 400)],
    letterSpacing: 0.96, // ≈ 0.08em
    color: AppColors.textSecondary,
  );

  static const button = TextStyle(
    fontFamily: fontFamily,
    fontSize: 14,
    fontWeight: FontWeight.w500,
    fontVariations: [FontVariation('wght', 500)],
    height: 1.2,
  );
}

// ---------------------------------------------------------------------------
// Extension de thème — accès aux jetons non couverts par ThemeData
// ---------------------------------------------------------------------------

@immutable
class AppTokens extends ThemeExtension<AppTokens> {
  const AppTokens({
    required this.density,
    required this.heroTint,
    required this.heroTextSecondary,
    this.heroLight = AppColors.textPrimary,
  });

  final AppDensity density;

  /// La teinte claire de l'image courante (bouton Lire et verre des
  /// boutons d'une fiche) ; blanc sans teinte.
  final Color heroLight;

  /// Le fond d'une fiche sous son bandeau : la teinte, assombrie vers le
  /// noir de l'app, pour que la page entière garde l'ambiance de l'image.
  Color get heroDeep =>
      Color.lerp(AppColors.background, heroTint, AppDetailLayout.pageTint)!;

  /// Dominante courante du bandeau. Déjà bridée par le service de palette.
  final Color heroTint;

  /// Gris secondaire décalé en teinte, à luminance constante.
  final Color heroTextSecondary;

  static const fallback = AppTokens(
    density: AppDensity.desk,
    heroTint: AppColors.heroFallback,
    heroTextSecondary: AppColors.textSecondary,
  );

  @override
  AppTokens copyWith({
    AppDensity? density,
    Color? heroTint,
    Color? heroTextSecondary,
    Color? heroLight,
  }) =>
      AppTokens(
        density: density ?? this.density,
        heroTint: heroTint ?? this.heroTint,
        heroTextSecondary: heroTextSecondary ?? this.heroTextSecondary,
        heroLight: heroLight ?? this.heroLight,
      );

  @override
  AppTokens lerp(covariant AppTokens? other, double t) {
    if (other == null) return this;
    return AppTokens(
      density: t < 0.5 ? density : other.density,
      heroTint: Color.lerp(heroTint, other.heroTint, t) ?? heroTint,
      heroTextSecondary:
          Color.lerp(heroTextSecondary, other.heroTextSecondary, t) ??
              heroTextSecondary,
      heroLight: Color.lerp(heroLight, other.heroLight, t) ?? heroLight,
    );
  }
}

extension AppTokensAccess on BuildContext {
  AppTokens get tokens =>
      Theme.of(this).extension<AppTokens>() ?? AppTokens.fallback;
}

// ---------------------------------------------------------------------------
// Construction du thème
// ---------------------------------------------------------------------------

ThemeData buildAppTheme({
  AppDensity density = AppDensity.desk,
  Color heroTint = AppColors.heroFallback,
  Color heroTextSecondary = AppColors.textSecondary,
  Color heroLight = AppColors.textPrimary,
}) {
  const scheme = ColorScheme.dark(
    surface: AppColors.background,
    onSurface: AppColors.textPrimary,
    surfaceContainer: AppColors.surface,
    surfaceContainerHigh: AppColors.surfaceHigh,
    primary: AppColors.textPrimary,
    onPrimary: AppColors.background,
    primaryContainer: AppColors.surfaceHigh,
    onPrimaryContainer: AppColors.textPrimary,
    secondary: AppColors.textSecondary,
    onSecondary: AppColors.background,
    secondaryContainer: AppColors.surfaceHigh,
    onSecondaryContainer: AppColors.textPrimary,
    outline: AppColors.border,
    outlineVariant: AppColors.borderStrong,
    error: AppColors.error,
  );

  final base = ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: scheme,
    scaffoldBackgroundColor: AppColors.background,
    fontFamily: AppTypography.fontFamily,
    visualDensity: VisualDensity.standard,
    splashFactory: NoSplash.splashFactory,
  );

  return base.copyWith(
    extensions: [
      AppTokens(
        density: density,
        heroTint: heroTint,
        heroTextSecondary: heroTextSecondary,
        heroLight: heroLight,
      ),
    ],
    // Les 15 slots Material sont couverts explicitement : aucun ne doit
    // retomber sur le style par défaut de ThemeData (Roboto, tailles Material
    // stock) — l'échelle du projet est le seul levier de caractère de l'UI.
    textTheme: base.textTheme.copyWith(
      displayLarge: AppTypography.heroEditorial
          .copyWith(fontSize: AppHeroLayout.titleMin),
      displayMedium: AppTypography.displayMedium,
      displaySmall: AppTypography.displaySmall,
      headlineLarge: AppTypography.sectionTitle,
      headlineMedium: AppTypography.sectionTitle,
      headlineSmall: AppTypography.sectionTitleSmall,
      titleLarge: AppTypography.sectionTitleSmall,
      titleMedium: AppTypography.cardTitle,
      titleSmall: AppTypography.cardTitle,
      bodyLarge: AppTypography.body,
      bodyMedium: AppTypography.body,
      bodySmall: AppTypography.meta,
      labelLarge: AppTypography.button,
      labelMedium: AppTypography.overline,
      labelSmall: AppTypography.overline,
    ),

    // Les pages sans transition propre changent comme les autres : la
    // page d'avant sort, puis la nouvelle entre (cf. `page_motion.dart`).
    pageTransitionsTheme: const PageTransitionsTheme(builders: {
      TargetPlatform.linux: KinosPageTransitionsBuilder(),
      TargetPlatform.windows: KinosPageTransitionsBuilder(),
      TargetPlatform.macOS: KinosPageTransitionsBuilder(),
      TargetPlatform.android: KinosPageTransitionsBuilder(),
      TargetPlatform.iOS: KinosPageTransitionsBuilder(),
      TargetPlatform.fuchsia: KinosPageTransitionsBuilder(),
    }),

    // Élévation par la valeur, jamais par l'ombre.
    cardTheme: const CardThemeData(
      color: AppColors.surface,
      elevation: 0,
      shadowColor: Colors.transparent,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: AppRadii.cardBorder),
    ),

    dividerTheme: const DividerThemeData(
      color: AppColors.border,
      thickness: 1,
      space: 1,
    ),

    // Bouton principal : blanc plein ; sur une fiche, la teinte claire de
    // l'image ([GlassTint]).
    filledButtonTheme: FilledButtonThemeData(
      style: ButtonStyle(
        backgroundBuilder: glassPrimaryBackground,
        // Le verre peint le fond (il grossit au survol) ; inactif, un
        // simple voile.
        backgroundColor: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.disabled)
                ? AppPill.idle
                : Colors.transparent),
        foregroundColor: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.disabled)
                ? AppColors.textDisabled
                : AppColors.textPrimary),
        textStyle: const WidgetStatePropertyAll(AppTypography.button),
        minimumSize: WidgetStatePropertyAll(Size(0, density.minTarget)),
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: AppSpacing.lg),
        ),
        shape: const WidgetStatePropertyAll(AppMaterial.pillShape),
        elevation: const WidgetStatePropertyAll(0),
      ),
    ),

    outlinedButtonTheme: OutlinedButtonThemeData(
      style: ButtonStyle(
        foregroundColor: const WidgetStatePropertyAll(AppColors.textPrimary),
        textStyle: const WidgetStatePropertyAll(AppTypography.button),
        minimumSize: WidgetStatePropertyAll(Size(0, density.minTarget)),
        // Bouton secondaire : une pastille de verre (liseré, lueur du bas),
        // plus claire au survol ; teintée sur une fiche ([GlassTint]).
        backgroundColor: const WidgetStatePropertyAll(Colors.transparent),
        backgroundBuilder: glassButtonBackground,
        // Le contour est peint par le verre, qui grossit avec lui.
        side: const WidgetStatePropertyAll(BorderSide.none),
        shape: const WidgetStatePropertyAll(AppMaterial.pillShape),
        overlayColor: const WidgetStatePropertyAll(Colors.transparent),
        animationDuration: AppDurations.hover,
      ),
    ),

    iconButtonTheme: IconButtonThemeData(
      style: ButtonStyle(
        foregroundColor: const WidgetStatePropertyAll(AppColors.textPrimary),
        minimumSize: WidgetStatePropertyAll(
          Size.square(density.minTarget),
        ),
        shape: const WidgetStatePropertyAll(CircleBorder()),
        overlayColor: const WidgetStatePropertyAll(AppMaterial.activeFill),
      ),
    ),

    inputDecorationTheme: const InputDecorationThemeData(
      filled: true,
      fillColor: AppColors.surface,
      hintStyle: TextStyle(color: AppColors.textSecondary),
      contentPadding: EdgeInsets.symmetric(
          horizontal: AppSpacing.md, vertical: AppSpacing.sm),
      border: OutlineInputBorder(
          borderRadius: AppRadii.controlBorder,
          borderSide: BorderSide(color: AppColors.borderStrong)),
      enabledBorder: OutlineInputBorder(
          borderRadius: AppRadii.controlBorder,
          borderSide: BorderSide(color: AppColors.borderStrong)),
      focusedBorder: OutlineInputBorder(
          borderRadius: AppRadii.controlBorder,
          borderSide: BorderSide(color: AppColors.focus)),
    ),
    // Interrupteurs et cases monochromes : l'état se lit au contraste, jamais
    // à une couleur d'accent. Piste de verre ; activé, le pouce s'allume.
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.disabled)
              ? AppColors.textDisabled
              : states.contains(WidgetState.selected)
                  ? AppColors.textPrimary
                  : AppColors.textSecondary),
      trackColor: WidgetStateProperty.resolveWith((states) =>
          states.contains(WidgetState.selected) &&
                  !states.contains(WidgetState.disabled)
              ? AppMaterial.activeEdge
              : AppMaterial.idleFill),
      trackOutlineColor: WidgetStateProperty.resolveWith((states) =>
          states.contains(WidgetState.selected)
              ? AppMaterial.activeEdge
              : AppMaterial.idleEdge),
      overlayColor: const WidgetStatePropertyAll(Colors.transparent),
    ),
    // Segments : seul le segment choisi a une forme.
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        backgroundColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.selected)
                ? AppPill.selectedNeutral
                : states.contains(WidgetState.hovered)
                    ? AppPill.idle
                    : Colors.transparent),
        foregroundColor: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.selected)
                ? AppColors.textPrimary
                : AppColors.textPrimary.withValues(alpha: .75)),
        side: const WidgetStatePropertyAll(BorderSide.none),
        shape: const WidgetStatePropertyAll(AppMaterial.pillShape),
        overlayColor: const WidgetStatePropertyAll(Colors.transparent),
        textStyle: const WidgetStatePropertyAll(AppTypography.button),
      ),
    ),
    checkboxTheme: CheckboxThemeData(
      fillColor: WidgetStateProperty.resolveWith((states) =>
          states.contains(WidgetState.selected)
              ? AppColors.textPrimary
              : Colors.transparent),
      checkColor: const WidgetStatePropertyAll(AppColors.background),
      side: const BorderSide(color: AppColors.borderStrong, width: 1.5),
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(4))),
    ),
    popupMenuTheme: const PopupMenuThemeData(
      textStyle: AppTypography.cardTitle,
      color: AppColors.surfaceHigh,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: AppRadii.sheetBorder),
    ),
    dialogTheme: const DialogThemeData(
      titleTextStyle: AppTypography.sectionTitle,
      contentTextStyle: AppTypography.body,
      actionsPadding: EdgeInsets.fromLTRB(
          AppSpacing.lg, AppSpacing.sm, AppSpacing.lg, AppSpacing.lg),
      alignment: Alignment.center,
      backgroundColor: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: AppRadii.sheetBorder),
    ),
    menuTheme: const MenuThemeData(
        style: MenuStyle(
      backgroundColor: WidgetStatePropertyAll(AppColors.surfaceHigh),
      surfaceTintColor: WidgetStatePropertyAll(Colors.transparent),
      elevation: WidgetStatePropertyAll(0),
      shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: AppRadii.sheetBorder)),
    )),
    // Notifications : flottantes, arrondies.
    snackBarTheme: const SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: AppColors.surfaceHigh,
      contentTextStyle: AppTypography.body,
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: AppRadii.sheetBorder),
    ),
    tooltipTheme: const TooltipThemeData(
      decoration: BoxDecoration(
        color: AppColors.surfaceHigh,
        borderRadius: AppMaterial.pill,
      ),
      textStyle: AppTypography.meta,
      waitDuration: Duration(milliseconds: 500),
    ),

    // Le défilement lisse trackpad/souris, pas le rebond mobile.
    scrollbarTheme: const ScrollbarThemeData(
      thumbColor: WidgetStatePropertyAll(AppColors.borderStrong),
      thickness: WidgetStatePropertyAll(6),
      radius: Radius.circular(3),
      crossAxisMargin: 2,
    ),
  );
}

/// La brillance blanche autour d'une affiche focalisée.
List<BoxShadow> posterFocusGlow(bool focused) => [
      BoxShadow(
          color: AppColors.focus.withValues(alpha: focused ? .65 : 0),
          blurRadius: AppMotion.posterFocusGlow,
          blurStyle: BlurStyle.outer),
    ];

// ---------------------------------------------------------------------------
// Anneau de focus
// ---------------------------------------------------------------------------
//
// À utiliser sur TOUT élément interactif. C'est la règle absolue du projet :
// rien ne doit être atteignable à la souris sans l'être au clavier.

class PosterHoverMotion extends StatelessWidget {
  const PosterHoverMotion(
      {required this.active, required this.builder, super.key});
  final bool active;
  final Widget Function(BuildContext context, double reveal) builder;

  @override
  Widget build(BuildContext context) {
    final motion = AppMotion.enabled(context);
    return TweenAnimationBuilder<double>(
      tween: Tween(end: motion && active ? 1 : 0),
      duration: !motion
          ? Duration.zero
          : active
              ? AppDurations.posterHover
              : AppDurations.hover,
      curve: AppMotion.posterReveal,
      builder: (context, progress, _) => Transform.translate(
        offset: Offset(0, -AppMotion.posterLift * progress),
        child: Transform.scale(
          scale: 1 + AppMotion.posterZoom * progress,
          child: builder(
              context,
              motion
                  ? progress
                  : active
                      ? 1
                      : 0),
        ),
      ),
    );
  }
}

/// Retour de clic d'une tuile : elle s'enfonce sous le pointeur, et
/// l'action (ouvrir la fiche, la page d'un genre…) part de cette taille
/// réduite. La transition de page prolonge le geste d'un seul trait :
/// l'enfoncement est l'élan, l'extension vers la bannière la détente, sans
/// arrêt entre les deux. Au clavier, [trigger] joue l'enfoncement avant
/// l'action. Sans mouvement, l'action part tout de suite.
class PressBounce extends StatefulWidget {
  const PressBounce({required this.child, super.key});
  final Widget child;

  @override
  State<PressBounce> createState() => PressBounceState();
}

class PressBounceState extends State<PressBounce>
    with SingleTickerProviderStateMixin {
  late final _scale =
      AnimationController(vsync: this, value: 1, lowerBound: 0, upperBound: 2);
  bool _triggering = false;

  @override
  void dispose() {
    _scale.dispose();
    super.dispose();
  }

  bool get _motion => mounted && AppMotion.enabled(context);

  void _down(PointerDownEvent event) {
    if (!_motion || event.buttons != kPrimaryButton || _triggering) return;
    _scale.animateTo(AppMotion.pressScale,
        duration: AppDurations.pressIn, curve: AppMotion.easeOut);
  }

  void _up(PointerEvent _) {
    // Le tap (qui appelle [trigger]) arrive dans la même distribution
    // d'événement : on attend de savoir s'il a eu lieu.
    scheduleMicrotask(() {
      if (!mounted || _triggering) return;
      _scale.animateTo(1,
          duration: AppDurations.pressSettle, curve: AppMotion.easeOut);
    });
  }

  /// Enfonce la tuile si elle ne l'est pas encore (clavier, clic très
  /// bref), puis appelle [action].
  Future<void> trigger(VoidCallback action) async {
    if (!_motion || _triggering) {
      if (!_triggering) action();
      return;
    }
    _triggering = true;
    try {
      // Un clic bref a à peine commencé à enfoncer la tuile : l'élan doit
      // se voir avant la détente. Le reste de l'enfoncement est court.
      if (_scale.value > AppMotion.pressScale + .005) {
        await _scale.animateTo(AppMotion.pressScale,
            duration: AppDurations.pressIn, curve: AppMotion.easeOut);
      }
      if (!mounted) return;
      action();
      // La transition mesure la tuile à l'image qui suit l'ouverture : elle
      // part donc de la taille enfoncée. La tuile, alors masquée par le
      // vol, reprend sa taille ensuite, sans que cela se voie.
      for (var frame = 0; frame < 3; frame++) {
        await SchedulerBinding.instance.endOfFrame;
      }
      if (!mounted) return;
      _scale.animateTo(1,
          duration: AppDurations.pressSettle, curve: AppMotion.easeOut);
    } on TickerCanceled {
      // Démonté pendant le geste : rien à rétablir.
    } finally {
      _triggering = false;
    }
  }

  @override
  Widget build(BuildContext context) => Listener(
        onPointerDown: _down,
        onPointerUp: _up,
        onPointerCancel: _up,
        child: ScaleTransition(scale: _scale, child: widget.child),
      );
}

class FocusRing extends StatefulWidget {
  /// Espace vertical (et horizontal, la valeur est la même dans les deux
  /// sens) que le padding interne de [FocusRing] retire à son enfant —
  /// deux fois `density.focusWidth` (une fois de chaque côté). À budgéter
  /// explicitement dans toute cellule de grille à hauteur fixe
  /// (`mainAxisExtent`) qui enrobe son contenu dans un [FocusRing] :
  /// l'oublier a causé un débordement de 0.5 px sous les vignettes
  /// d'épisode (`season_episode_section.dart`) — l'anneau ne se dessine
  /// *pas* "en dehors du contenu" comme le suggérait un commentaire
  /// obsolète ci-dessous, son padding réduit bien la boîte disponible.
  static double contentInset(BuildContext context) =>
      context.tokens.density.focusWidth * 2;

  /// Insets du bord et du padding, tous deux inclus dans la boîte Flutter.
  static double boxInset(BuildContext context) => contentInset(context) * 2;

  const FocusRing({
    super.key,
    required this.child,
    this.onActivate,
    this.borderRadius = AppRadii.cardBorder,
    this.autofocus = false,
    this.focusNode,
    this.posterMotion = false,
    this.pressMotion = false,
    this.hoverOutline = true,
  });

  /// Faux : le survol de la souris n'éclaire pas l'élément (il
  /// montre lui-même son survol, comme la barre latérale) ; le focus
  /// clavier garde le sien.
  final bool hoverOutline;

  /// Vrai sous un anneau en gélule focalisé : la commande qu'il entoure prend
  /// l'allure du focus (cf. `PillFace`), même si c'est lui qui le porte.
  static bool focusedOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_RingFocus>()?.focused ??
      false;

  final Widget child;
  final VoidCallback? onActivate;
  final BorderRadius borderRadius;
  final bool autofocus;
  final FocusNode? focusNode;
  final bool posterMotion;

  /// Rebond au clic avant l'action (cf. [PressBounce]) ; toujours actif avec
  /// [posterMotion].
  final bool pressMotion;

  @override
  State<FocusRing> createState() => _FocusRingState();
}

class _FocusRingState extends State<FocusRing> {
  bool _hasFocus = false;

  /// Le focus est arrivé à la souris : il attend une touche pour se montrer.
  bool _quiet = false;
  bool _hovered = false;

  bool get _focused {
    if (!_hasFocus) return false;
    if (_quiet && MotionInputBoundary.keyboardOf(context)) _quiet = false;
    return !_quiet;
  }

  final _bounce = GlobalKey<PressBounceState>();

  bool get _pressMotion => widget.pressMotion || widget.posterMotion;

  void _activate() {
    final action = widget.onActivate;
    if (action == null) return;
    final bounce = _pressMotion ? _bounce.currentState : null;
    bounce == null ? action() : bounce.trigger(action);
  }

  @override
  Widget build(BuildContext context) {
    return FocusableActionDetector(
      focusNode: widget.focusNode,
      autofocus: widget.autofocus,
      onShowFocusHighlight: (v) => setState(() {
        _hasFocus = v;
        _quiet = v && MotionInputBoundary.pointerLast(context);
      }),
      onShowHoverHighlight:
          widget.posterMotion ? null : (v) => setState(() => _hovered = v),
      shortcuts: const {
        SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
        SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
        SingleActivator(LogicalKeyboardKey.select): ActivateIntent(),
      },
      actions: {
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) {
            _activate();
            return null;
          },
        ),
      },
      mouseCursor: widget.onActivate != null
          ? SystemMouseCursors.click
          : MouseCursor.defer,
      child: MouseRegion(
        onEnter:
            widget.posterMotion ? (_) => setState(() => _hovered = true) : null,
        onExit: widget.posterMotion
            ? (_) => setState(() => _hovered = false)
            : null,
        child: GestureDetector(
          onTap: widget.onActivate == null ? null : _activate,
          child: _withPress(
            // Le focus clavier soulève la jaquette comme le survol : au
            // clavier directionnel (mode salon), c'est le seul retour de
            // mouvement.
            widget.posterMotion
                ? PosterHoverMotion(
                    active: _hovered || _focused,
                    builder: (context, _) => _surface(context))
                : _surface(context),
          ),
        ),
      ),
    );
  }

  Widget _withPress(Widget child) => _pressMotion && widget.onActivate != null
      ? PressBounce(key: _bounce, child: child)
      : child;

  Widget _surface(BuildContext context) {
    final density = context.tokens.density;
    return AnimatedContainer(
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : AppDurations.focusRing,
      curve: Curves.easeOut,
      decoration: BoxDecoration(
        borderRadius: widget.borderRadius,
        border: Border.all(
          color: _focused ? AppColors.focus : Colors.transparent,
          width: density.focusWidth,
        ),
        // Une affiche focalisée brille : on ne la confond jamais avec une
        // affiche survolée, qui n'a que son halo.
        boxShadow: posterFocusGlow(_focused && _pressMotion),
      ),
      // Ce padding retire bien de l'espace à l'enfant (il ne se
      // dessine pas "en dehors" du contenu) — cf. [contentInset], à
      // budgéter dans toute cellule de grille à hauteur fixe.
      padding: EdgeInsets.all(density.focusWidth),
      child: _RingFocus(
          focused: _focused && widget.borderRadius == AppMaterial.pill,
          child: widget.posterMotion
              ? PosterActive(active: _hovered || _focused, child: widget.child)
              : _hoverVeil(context)),
    );
  }

  /// Le survol : un voile clair, sans contour. Devant un élément à image,
  /// derrière une commande, qui a sa propre face.
  Widget _hoverVeil(BuildContext context) {
    final veil = BoxDecoration(
        borderRadius: widget.borderRadius,
        color: _hovered && widget.hoverOutline
            ? AppMaterial.hoverFill
            : AppMaterial.hoverFill.withValues(alpha: 0));
    final behind = widget.borderRadius == AppMaterial.pill;
    return AnimatedContainer(
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : AppDurations.hover,
        decoration: behind ? veil : null,
        foregroundDecoration: behind ? null : veil,
        child: widget.child);
  }
}

/// Le focus d'un [FocusRing] en gélule, pour la commande qu'il entoure.
class _RingFocus extends InheritedWidget {
  const _RingFocus({required this.focused, required super.child});
  final bool focused;

  @override
  bool updateShouldNotify(_RingFocus oldWidget) => focused != oldWidget.focused;
}

/// L'intro « aurore » de la v0.18.2 (cf. `lib/screens/shared/classic/`) :
/// ses temps d'origine, que l'intro actuelle a changés.
abstract final class AppClassicIntro {
  // Premier lancement de la session : allumage, assemblage en profondeur,
  // clap, puis le mot.
  static const startupIntro = Duration(milliseconds: 2850);

  // Lancements suivants : la même intro sans « KINOS », arrêtée à la fin
  // de l'assemblage (startupIntro × startupIntroAssemblyEnd).
  static const startupIntroShort = Duration(milliseconds: 2150);

  // Fin de l'assemblage et du clap, en fraction de l'intro ; ensuite le
  // mot. Les intervalles d'assemblage sont en fraction de cette partie.
  static const startupIntroAssemblyEnd = .754;
  static const startupIntroWord = Interval(.754, .912);

  // L'aurore naît au clap et s'étend avant de se poser.
  static const startupIntroBloom =
      Interval(.588, .72, curve: AppMotion.easeOut);

  // La caméra part d'un gros plan incliné et recule ; le contour du K se
  // dessine en fantôme, les pièces arrivent des bords et du fond.
  static const startupIntroCamera =
      Interval(.10, .68, curve: Cubic(.75, 0, .25, 1));
  static const startupIntroCloseup = 6.0;
  static const startupIntroTilt = .35;
  static const startupIntroDepth = .6;
  static const startupIntroSpread = 2.2;
  static const startupIntroTrace =
      Interval(0, .50, curve: Cubic(.45, 0, .25, 1));
  static const startupIntroTraceFade =
      Interval(0, .12, curve: AppMotion.easeOut);
  static const startupIntroGhostOut =
      Interval(.78, .88, curve: AppMotion.easeOut);
  static const startupIntroArrivals = [
    Interval(.14, .52, curve: AppMotion.easeOut),
    Interval(.26, .64, curve: AppMotion.easeOut),
    Interval(.20, .58, curve: AppMotion.easeOut),
  ];

  // La branche du haut prend son élan puis se referme comme un clap ; la
  // marque encaisse le choc, sans rebond.
  static const startupIntroClapWindup =
      Interval(.62, .71, curve: AppMotion.easeOut);
  static const startupIntroClapClose =
      Interval(.71, .78, curve: Cubic(.6, 0, 1, .6));
  static const startupIntroClap = .78;
  static const startupIntroImpact = .02;
  static const startupIntroImpactIn = Interval(.78, .80);
  static const startupIntroImpactOut =
      Interval(.80, .94, curve: AppMotion.easeOut);
}

/// L'intro de la mise à jour 1.0 (`lib/update_intro/`). Les longueurs sont dans
/// une image haute de 1080, mise à l'échelle de la fenêtre ; les temps, en
/// secondes depuis la sortie de la lame de Galaxie.
abstract final class AppUpdateIntro {
  static const height = 1080.0;

  /// L'inclinaison des lignes, celle de la lame (largeur gagnée par unité de
  /// hauteur), et l'abscisse de leur axe, en part de la largeur.
  static const lean = .2495;
  static const axis = .27;
  static const referenceWidth = 1920.0;

  // Les lignes. Au-delà de [maxLines], le journal est échantillonné.
  static const maxLines = 800;
  static const spread = 2900.0;
  static const nearOffsets = [
    0.0,
    640.0,
    -300.0,
    1010.0,
    330.0,
    -440.0,
    820.0,
    130.0
  ];
  static const nearWidth = 2.4;
  static const nearOpacity = .9;

  /// Assez de films pour une foule ; en dessous, chacun a son moment.
  static const crowd = 40;
  static const crowdStarts = [0.0, 2.6, 3.2, 3.75];
  static const crowdFrom = 4.1;
  static const crowdTime = 5.1;
  static const crowdRush = 2.1;

  /// Le premier film s'ouvre sur sa ligne : tout ce qui suit attend un peu,
  /// et la foule arrive plus vite.
  static const openingFrom = .75;
  static const openingLength = 2.75;
  static const openingWidth = 560.0;
  static const openingDelay = .5;

  /// Une ligne monte, puis son film s'ouvre.
  static const lineLead = .32;
  static const fewFrom = 2.2;
  static const fewStep = .75;
  static const crowdDim = 1.0;

  /// L'avancée de la caméra dans les lignes, et le flou des plus proches.
  static const cameraPush = .42;
  static const nearBlur = 15.0;
  static const curveSteps = 18;

  // Les films qui s'ouvrent dans la lumière.
  static const maxFilms = 8;
  static const filmOffsets = [
    560.0,
    -120.0,
    900.0,
    250.0,
    -330.0,
    700.0,
    60.0,
    430.0
  ];
  static const filmWidths = [
    430.0,
    380.0,
    470.0,
    400.0,
    360.0,
    440.0,
    400.0,
    520.0
  ];
  static const filmImageHeight = 1080;

  // La réunion, le silence, l'impact, l'ouverture.
  static const gatherAfter = 9.3;
  static const gatherTime = 2.1;
  static const hush = .5;
  static const hold = 2.2;
  static const open = 1.25;
  static const beamWidth = 13.0;
  static const beamWidthThin = 2.2;
  static const beamWidthImpact = 34.0;
  static const meetingGlow = 330.0;

  /// La brume : sous la première ligne, puis à l'impact.
  static const airFirst = .16;
  static const airImpact = .34;

  /// La lumière d'un film ouvert sur ses voisines : portée et force.
  static const spillReach = 300.0;
  static const spill = .30;

  /// Le titre d'un film ouvert, et ses marges dans l'image.
  static const filmTitle = 30.0;
  static const filmTitleInset = 30.0;
  static const filmTitleBottom = 92.0;

  // « KINOS ».
  static const wordHeight = 256.0;
  static const wordFromAxis = 126.0;
  static const wordMargin = 110.0;

  /// Le reflet qui traverse les lettres : son départ après l'impact, sa durée,
  /// et sa demi-largeur, en hauteurs de lettre.
  static const shineFrom = .7;
  static const shineTime = 1.2;
  static const shineWidth = 1.1;

  // La version courte (« Rapide ») : quatre films au hasard, la foule, le mot.
  static const briefFilms = 4;
  static const briefOpeningFrom = .3;
  static const briefOpeningLength = 1.75;
  static const briefFilmsFrom = 1.9;
  static const briefFilmsStep = .62;
  static const briefFilmLength = 1.45;
  // Les lignes montent par dizaines dès le début, et l'écran en est plein.
  static const briefCrowdFrom = .04;
  static const briefCrowdTime = 2.6;
  static const briefCrowdRush = 1.7;
  static const briefLines = 360;
  static const briefGrey = .1;
  static const briefSaturation = .68;

  /// Les couleurs des lignes sans film connu, ou quand il y en a trop peu.
  static const briefColours = [
    Color(0xFFD9483B),
    Color(0xFFE8893A),
    Color(0xFFE9C04E),
    Color(0xFF7FB45A),
    Color(0xFF2FA58A),
    Color(0xFF3FA7C9),
    Color(0xFF4A72D4),
    Color(0xFF7E5BD0),
    Color(0xFFB756B8),
    Color(0xFFDB5C8A),
    Color(0xFFB98A62),
    Color(0xFFD8CDBB),
  ];
  static const briefGather = 4.3;
  static const briefGatherTime = 1.6;
  static const briefHush = .35;
  static const briefHold = 1.25;
  static const briefOpen = 1.1;
  static const skipAfter = .35;

  /// Les films du prochain démarrage se chargent bien après l'ouverture.
  static const nextFilmsDelay = Duration(seconds: 20);
  static const briefShineFrom = .35;
  static const briefShineTime = .85;

  static const briefImageBudget = Duration(milliseconds: 900);

  // Titres des premiers films.
  static const firstTitle = 66.0;
  static const title = 32.0;
  static const titleGap = 26.0;
  static const firstTitleGap = 46.0;
  static const titleHeights = [600.0, 430.0, 760.0, 250.0];

  /// Le premier des deux coups de l'impact tombe un peu avant lui.
  static const impactPickup = .26;

  /// Ce que résonne encore l'impact une fois l'accueil ouvert.
  static const soundTail = Duration(seconds: 4);

  static const skipFade = Duration(milliseconds: 260);

  /// Attente maximale du journal, écran noir ; et de l'image de chaque film.
  static const filmsBudget = Duration(seconds: 4);
  static const imageBudget = Duration(milliseconds: 1800);

  /// Attente maximale des sons : la première ligne sonne, elle aussi.
  static const soundsBudget = Duration(milliseconds: 1500);

  /// Le premier dessin, hors de l'écran.
  static const warmBudget = Duration(milliseconds: 250);

  /// Avance de l'animation par image affichée, au plus.
  static const frameCap = Duration(milliseconds: 50);

  /// La plupart des images plus espacées que [strugglingFrame], pendant
  /// [strugglingTime] : on passe droit à l'impact, au rythme de l'horloge.
  static const strugglingFrame = Duration(milliseconds: 50);
  static const strugglingTime = Duration(seconds: 1);

  // Animations réduites : le mot en fondu, puis l'accueil.
  static const stillFade = .5;
  static const stillHold = 2.2;
}
