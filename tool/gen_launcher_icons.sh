#!/usr/bin/env bash
# Renders the launcher icons and splash tagline from assets/brand/source. Needs rsvg-convert and ImageMagick.
set -euo pipefail
cd "$(dirname "$0")/.."
SRC=assets/brand/source
RES=android/app/src/main/res
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT

# Centres the wallet art at (512, 500), 512 units wide.
ART='transform="translate(44 70) scale(0.91)"'

for variant in light dark; do
  svg=$SRC/kaasi-$variant.svg
  defs=$(grep -o '<defs>.*</defs>' "$svg")
  art=$(grep -o '<g transform="translate(-5 -8)">.*</g></svg>' "$svg" | sed 's#</svg>$##')
  head='<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 1024 1024">'
  echo "$head$defs<g $ART>$art</g></svg>" > "$TMP/fg-$variant.svg"
  echo "$head$defs<rect width=\"1024\" height=\"1024\" fill=\"url(#bg)\"/></svg>" > "$TMP/bg-$variant.svg"

  [ $variant = light ] && pre=mipmap- || pre=mipmap-night-
  for d in mdpi:1 hdpi:1.5 xhdpi:2 xxhdpi:3 xxxhdpi:4; do
    dir=$RES/$pre${d%:*}; f=${d#*:}
    adaptive=$(awk "BEGIN{print 108*$f}"); legacy=$(awk "BEGIN{print 48*$f}")
    rsvg-convert -w "$adaptive" -h "$adaptive" "$TMP/fg-$variant.svg" -o "$dir/ic_launcher_foreground.png"
    rsvg-convert -w "$adaptive" -h "$adaptive" "$TMP/bg-$variant.svg" -o "$dir/ic_launcher_background.png"
    rsvg-convert -w "$legacy" -h "$legacy" "$svg" -o "$dir/ic_launcher.png"
  done
done

# Splash tagline: Android 12 branding image, 200x80dp.
for d in mdpi:1 hdpi:1.5 xhdpi:2 xxhdpi:3 xxxhdpi:4; do
  f=${d#*:}
  magick -size "$(awk "BEGIN{print int(200*$f)}")x$(awk "BEGIN{print int(80*$f)}")" xc:none \
    -font assets/fonts/Inter-SemiBold.ttf -pointsize "$(awk "BEGIN{print 16*$f}")" -fill '#A4ACC0' \
    -gravity center -annotate +0+0 'Make every cent count.' "$RES/drawable-${d%:*}/splash_tagline.png"
done
echo "Launcher icons and splash tagline rendered."
