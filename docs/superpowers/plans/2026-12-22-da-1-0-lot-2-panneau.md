# Lot 2 — le panneau unique

**But :** menus, sous-menus, confirmations, collections et critique dans un seul
panneau de verre, dont chaque étape est une page.

**Conception :** `docs/superpowers/specs/2026-12-22-direction-artistique-1-0-design.md`, sections 7 et 8.

**Principe :** `lib/widgets/shared/glass_panel.dart` ouvre une route avec une pile
de pages. `showGlassPanel` ajoute une page si un panneau est ouvert, sinon il en
ouvre un. `showGlassMenu` et `GlassPopupMenuButton` passent par lui : les menus de
toute l'app suivent sans être réécrits.

## Règles

- `Navigator.pop()` ou `pop(false)` depuis une page = retour à la page d'avant.
  Une vraie réponse ferme tout, sauf si la page rend sa réponse à la précédente
  (`returns: true`).
- `GlassPanel.finish(context)` : la prochaine fermeture emporte tout le panneau.
- Une ligne qui ouvre une page le dit (`ItemActionButton.opensPage`).
- Échap ferme tout. Clic à côté aussi, sauf si un texte est saisi.
- Flèche gauche sans voisin à gauche = retour.
- Sans ancre donnée : le dernier clic, sinon l'élément qui a le focus.

## Étapes

1. **Panneau** : pile, tailles, focus rendu, bornes de la fenêtre.
   Tests dans `test/widgets/glass_panel_test.dart`.
2. **Menus** : `showGlassMenu`, `GlassPopupMenuButton`, lignes en gélule, blanches
   sous le focus.
3. **Confirmations** : `showDefaultAlertDialog`, `showDefaultActionDialog`,
   `confirmInPanel`, suppression (focus sur « Annuler », ce qui est effacé et ce
   qui reste), Seerr, Letterboxd, serveurs, images, téléchargements, déconnexion.
4. **Collections, listes, « Vu quand ? »** : pages, création comprise.
5. **Critique** : texte plus grand, auteur et note sur une ligne, page non assombrie.
6. **Vérification** : tous les tests, analyse, écran, version d'essai.

Hors lot : fenêtres longues (lot 5), lecteur.
