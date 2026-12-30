#!/bin/bash
# Renders the logos, icons and studio images from brand/compose/*.html
# with headless Chrome, then converts them to WebP / JPEG for the site.
# Run For Life covers, share images and ads come from compose/scene.html, app ads and YouTube pictures from
# compose/studio.html (open them with the parameters written at the top of each file). This script leaves them alone.
# Usage: Website/brand/render.sh
set -e
cd "$(dirname "$0")"
CHROME="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
OUT="$PWD/out"; mkdir -p "$OUT"
IMG="$PWD/../src/assets"
shot() { # name file?query width height
  "$CHROME" --headless=new --disable-gpu --hide-scrollbars --force-device-scale-factor=1 \
    --default-background-color=00000000 --virtual-time-budget=6000 --allow-file-access-from-files \
    --window-size="$3,$4" --screenshot="$OUT/$1.png" "file://$PWD/compose/$2" >/dev/null 2>&1
  echo "  $1.png ($3x$4)"
}
echo "Rendering..."
shot logo-pb           logo-pb.html         1600 400
shot logo-pb-dark      "logo-pb.html?dark"  1600 400
shot logo-rfl          logo-rfl.html        1500 420
shot hero-studio       hero-studio.html     1920 820
shot capsule-next      capsule-next.html    600 800
shot og-home           og-home.html         1200 630
shot icon-bg          "icon.html?bg"       1024 1024
shot icon-raw          icon.html            1024 1024
# Chrome has a minimum window size, so icons are rendered big and scaled down.
for sz in 32 48 512; do sips -z $sz $sz "$OUT/icon-raw.png" --out "$OUT/icon-$sz-raw.png" >/dev/null; done
for sz in 180 192 512; do sips -z $sz $sz "$OUT/icon-bg.png" --out "$OUT/icon-$sz.png" >/dev/null; done

echo "Converting..."
B="$IMG/brand"; G="$IMG/games/run-for-life"; mkdir -p "$B" "$G/screens"
for n in logo-pb logo-pb-dark icon-512-raw; do cp "$OUT/$n.png" "$B/"; done
cwebp -quiet -q 90 -alpha_q 100 "$OUT/logo-pb.png" -o "$B/logo-pb.webp"
cwebp -quiet -q 90 -alpha_q 100 "$OUT/logo-rfl.png" -o "$G/logo.webp"; cp "$OUT/logo-rfl.png" "$G/logo.png"
cwebp -quiet -q 82 "$OUT/hero-studio.png" -o "$B/hero-studio.webp"
cwebp -quiet -q 82 "$OUT/capsule-next.png" -o "$B/capsule-next.webp"
sips -s format jpeg -s formatOptions 86 "$OUT/og-home.png" --out "$B/og-home.jpg" >/dev/null
cp "$OUT/icon-32-raw.png" "$B/favicon-32.png"; cp "$OUT/icon-48-raw.png" "$B/favicon-48.png"
cp "$OUT/icon-180.png" "$B/apple-touch-icon.png"; cp "$OUT/icon-192.png" "$B/icon-192.png"; cp "$OUT/icon-512.png" "$B/icon-512.png"
echo "Done."
