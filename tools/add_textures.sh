#!/data/data/com.termux/files/usr/bin/bash
# Usage: bash tools/add_textures.sh [folder-with-zips]   (default ~/storage/downloads)
# Takes ambientCG zips (1K-JPG) from the folder and puts them in assets/textures/:
#   Asphalt* -> asphalt, Grass* -> grass, Rock* -> rock, Ground*/Sand*/Dirt* -> ground,
#   *HDRI*   -> sky/sky.<ext>
dir="${1:-$HOME/storage/downloads}"
cd "$(dirname "$0")/.." || exit 1
mkdir -p assets/textures
pick() { find "$1" -type f -iname "$2" | head -1; }
for z in "$dir"/*.zip; do
  [ -f "$z" ] || continue
  b=$(basename "$z"); n=$(echo "$b" | tr 'A-Z' 'a-z')
  case "$n" in
    *hdri*|*environment*) kind=sky;;
    asphalt*|*asphalt*) kind=asphalt;;
    road*) echo "-  $b: Road textures have painted lines, skipped. Use an Asphalt0xx texture."; continue;;
    grass*) kind=grass;;
    rock*|cliff*) kind=rock;;
    ground*|sand*|dirt*|gravel*) kind=ground;;
    *) continue;;
  esac
  t=$(mktemp -d); unzip -q -o "$z" -d "$t"
  if [ "$kind" = sky ]; then
    f=$(pick "$t" "*.hdr"); [ -z "$f" ] && f=$(pick "$t" "*.exr"); [ -z "$f" ] && f=$(pick "$t" "*.jpg"); [ -z "$f" ] && f=$(pick "$t" "*.png")
    if [ -z "$f" ]; then echo "X  $b: no image inside"; rm -rf "$t"; continue; fi
    ext="${f##*.}"; rm -rf assets/textures/sky; mkdir -p assets/textures/sky
    cp "$f" "assets/textures/sky/sky.$ext"; echo "OK $b -> sky/sky.$ext ($(du -h "$f" | cut -f1))"
  else
    c=$(pick "$t" "*_Color.jpg")
    if [ -z "$c" ]; then echo "X  $b: no *_Color.jpg inside (need the JPG version)"; rm -rf "$t"; continue; fi
    rm -rf "assets/textures/$kind"; mkdir -p "assets/textures/$kind"
    cp "$c" "assets/textures/$kind/color.jpg"
    nm=$(pick "$t" "*_NormalGL.jpg"); [ -n "$nm" ] && cp "$nm" "assets/textures/$kind/normal.jpg"
    rg=$(pick "$t" "*_Roughness.jpg"); [ -n "$rg" ] && cp "$rg" "assets/textures/$kind/rough.jpg"
    echo "OK $b -> $kind ($(du -sh assets/textures/$kind | cut -f1))"
  fi
  rm -rf "$t"
done
for k in asphalt grass rock ground; do [ -f "assets/textures/$k/color.jpg" ] || echo "-  $k: missing (game uses its built-in look for it)"; done
[ -d assets/textures/sky ] || echo "-  sky: missing (game uses its built-in sky)"
echo "Next: git add -A && git commit -m 'Add textures' && git push origin main"
