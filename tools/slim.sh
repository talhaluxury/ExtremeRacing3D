#!/data/data/com.termux/files/usr/bin/bash
# Usage: bash tools/slim.sh [MAX_MB]     (default 25)
# 1) shows sizes  2) shrinks big textures (gltf folders)  3) moves cars bigger than MAX_MB to ~/removed_cars
cd "$(dirname "$0")/.." || exit 1
MAX=${1:-25}
echo "=== BEFORE ==="; du -sh assets/cars assets/props 2>/dev/null
echo; du -sm assets/cars/* 2>/dev/null | sort -n | tail -25
if command -v mogrify >/dev/null 2>&1; then
  echo; echo "Shrinking textures to 1024px ..."
  find assets/cars \( -iname "*.png" -o -iname "*.jpg" -o -iname "*.jpeg" \) -print0 | xargs -0 -r mogrify -resize '1024x1024>' -quality 82
else
  echo; echo "(texture shrink skipped. For it run: pkg install imagemagick)"
fi
mkdir -p ~/removed_cars
for p in assets/cars/*; do
  [ -e "$p" ] || continue
  case "$p" in *.import|*.uid) continue;; esac
  mb=$(du -sm "$p" | cut -f1)
  if [ "$mb" -gt "$MAX" ]; then
    echo "TOO BIG ($mb MB) -> moved: $p"
    mv "$p" ~/removed_cars/
    rm -f "$p.import" "$p.uid"
  fi
done
echo; echo "=== AFTER ==="; du -sh assets/cars
echo "Now: git add -A && git commit -m slim && git push origin main"
