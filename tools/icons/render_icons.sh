#!/usr/bin/env bash
# Régénère toutes les icônes de plateforme depuis les SVG de icons/ et
# icons/source/. Ne jamais retoucher ces PNG à la main : modifier le SVG, puis
# relancer ce script. Prérequis : resvg et ImageMagick (magick).
#
# - icons/kinos_app_icon.svg           : tuile + K plat (en dessous de 32 px)
# - icons/source/kinos_app_icon_glass.svg : tuile + K de verre clair (32 px et plus)
# - icons/source/kinos_k_glass.svg     : le K de verre seul (Windows, 48 px et plus)
set -euo pipefail
cd "$(dirname "$0")/../.."

for tool in resvg magick; do
  command -v "$tool" >/dev/null || { echo "$tool est requis" >&2; exit 1; }
done

FLAT=icons/kinos_app_icon.svg
GLASS=icons/source/kinos_app_icon_glass.svg
BARE=icons/source/kinos_k_glass.svg
GLASS_MIN=32
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT

# render <svg> <taille> <sortie.png>
render() { resvg --width "$2" --height "$2" "$1" "$3"; }
# tile <taille> <sortie.png> : le verre à partir de GLASS_MIN, le plat dessous.
tile() { if (( $1 >= GLASS_MIN )); then render "$GLASS" "$1" "$2"; else render "$FLAT" "$1" "$2"; fi; }

# macOS : l'AppIcon.appiconset
for s in 16 32 64 128 256 512 1024; do
  tile "$s" "macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_$s.png"
done

# icons/production
tile 512  icons/production/kinos_icon.png
tile 512  icons/production/kinos_icon_512.png
tile 512  icons/production/kinos_icon_desktop.png
tile 1024 icons/production/kinos_macos_icon.png
tile 1024 icons/production/kinos_store_icon.png

# .ico de l'installeur (avec tuile)
for s in 16 32 48 64 256; do tile "$s" "$tmp/inst_$s.png"; done
magick "$tmp"/inst_{16,32,48,64,256}.png icons/production/kinos_icon.ico

# .ico de l'exécutable Windows : K de verre sans tuile à 48 px et plus
# (fond transparent, comme le recommande Microsoft), K plat avec tuile dessous.
for s in 16 24 32 48 64 96 128 256; do
  if (( s >= 48 )); then render "$BARE" "$s" "$tmp/win_$s.png"; else render "$FLAT" "$s" "$tmp/win_$s.png"; fi
done
magick "$tmp"/win_{16,24,32,48,64,96,128,256}.png windows/runner/resources/app_icon.ico
echo "Icônes régénérées."
