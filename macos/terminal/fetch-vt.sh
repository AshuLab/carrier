#!/bin/sh
# Downloads libghostty-vt 1.0.2 into Vendor/ and checks it against the published sha256.
# Vendor/ghostty-vt.xcframework counts as there only with its headers: a half-written one (no Headers/module.modulemap) is fetched again.
set -eu
cd "$(dirname "$0")"
VERSION=1.0.2
SHA=15477209ce86ad1c944f217e925c84acf796ecc51aba7a935aaa1a7769890bd6
ZIP="Vendor/ghostty-vt-$VERSION.xcframework.zip"
mkdir -p Vendor
if find Vendor/ghostty-vt.xcframework -path '*/Headers/module.modulemap' 2> /dev/null | grep -q .; then
  echo "already there"
  exit 0
fi
curl -fsSL -o "$ZIP" "https://release.files.ghostty.org/libghostty-vt/$VERSION/ghostty-vt-$VERSION.xcframework.zip"
echo "$SHA  $ZIP" | shasum -a 256 -c -
rm -rf Vendor/unzip Vendor/ghostty-vt.xcframework && mkdir Vendor/unzip && unzip -q "$ZIP" -d Vendor/unzip
FW=$(find Vendor/unzip -maxdepth 2 -name '*.xcframework' -type d | head -1)
mv "$FW" Vendor/ghostty-vt.xcframework
rm -rf Vendor/unzip "$ZIP"
echo "ok: Vendor/ghostty-vt.xcframework"
