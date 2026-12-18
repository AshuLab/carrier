#!/bin/bash
# Dev tool, not part of the build: draws the 12 factory backgrounds of index.html with headless Chrome and writes them as 2560 x 1600 JPEGs to
# ../apple/Sources/CarrierCore/Resources/BackgroundPresets/<id>.jpg, which are committed. Run it after changing a color in index.html; needs Google Chrome.
set -euo pipefail
cd "$(dirname "$0")"
CHROME="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
OUT="../../../apple/Sources/CarrierCore/Resources/BackgroundPresets"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
mkdir -p "$OUT"
for id in dusk midnight lagoon moss ember graphite mist lavender mint sand rose dawn; do
  "$CHROME" --headless=new --hide-scrollbars --force-device-scale-factor=1 --window-size=2560,1600 \
    --screenshot="$TMP/$id.png" "file://$PWD/index.html#$id" > /dev/null 2>&1
  # sips drops the alpha channel by writing a JPEG; the page is opaque anyway
  sips -s format jpeg -s formatOptions 80 -m /System/Library/ColorSync/Profiles/sRGB\ Profile.icc "$TMP/$id.png" --out "$OUT/$id.jpg" > /dev/null
done
ls -l "$OUT"
