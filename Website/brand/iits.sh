#!/bin/bash
# The covers of Impostor In The Sky from compose/iits.html (no window opens).
set -e
cd "$(dirname "$0")"; OUT="$PWD/out"; G="$PWD/../src/assets/games/impostor-in-the-sky"; mkdir -p "$OUT" "$G/screens"
shot() { "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome" --headless=new --disable-gpu --hide-scrollbars --force-device-scale-factor=1 --default-background-color=00000000 \
  --virtual-time-budget=3000 --allow-file-access-from-files --window-size="$2,$3" --screenshot="$OUT/iits-$1.png" "file://$PWD/compose/iits.html?$1" >/dev/null 2>&1; }
shot capsule 600 800; shot wide 1280 720; shot hero 1920 820; shot og 1200 630; shot logo 1500 420; shot icon 1024 1024
for n in capsule wide hero; do cwebp -quiet -q 84 "$OUT/iits-$n.png" -o "$G/$n.webp"; done
cwebp -quiet -q 90 -alpha_q 100 "$OUT/iits-logo.png" -o "$G/logo.webp"
cp "$OUT/iits-logo.png" "$G/logo.png"; cp "$OUT/iits-capsule.png" "$G/capsule.png"; cp "$OUT/iits-wide.png" "$G/wide.png"
sips -s format jpeg -s formatOptions 86 "$OUT/iits-og.png" --out "$G/og.jpg" >/dev/null
for s in 256 512; do sips -z $s $s "$OUT/iits-icon.png" --out "$G/icon-$s.png" >/dev/null; done
