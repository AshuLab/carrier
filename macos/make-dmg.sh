#!/usr/bin/env bash
# The disk image Carrier ships as (ADR 0086): a volume with the app's name, with the app and a link to /Applications, to drag one onto the other.
#   macos/make-dmg.sh <path/to/Carrier.app | path/to/Carrier Desktop.app> <out.dmg>
# Only what macOS ships is used (hdiutil, ditto, osascript): no brew, no third-party tool.
# The window's layout (icon size, the app on the left, the link on the right, no toolbar, status bar or sidebar) is set through Finder, which needs a login session.
# Where Finder cannot be scripted, or does not answer in time, the image is built without the layout and says so on stderr: it still works, it is only plainer.
# CARRIER_DMG_PLAIN=1 skips the layout on purpose.
# With CARRIER_SIGN_IDENTITY set to a real identity (a name or a SHA-1, as for sign-app.sh) the image itself is signed too, with a secure timestamp (CARRIER_SIGN_TIMESTAMP=none for offline tests):
# notarization accepts a signed image and the ticket is stapled to it afterwards (ADR 0087). Unset or "-", the image is not signed, as before.
# The result is verified (`hdiutil verify`), then mounted read-only on a scratch mount point to check it holds Carrier.app and the link, and detached.
# Only the volumes this script mounted are detached, each by the mount point it was given.
set -euo pipefail

usage() {
  echo "usage: macos/make-dmg.sh <path/to/Carrier.app> <out.dmg>" >&2
  exit 2
}

fail() {
  echo "make-dmg: $*" >&2
  exit 1
}

[ "$#" -eq 2 ] || usage
APP="${1%/}"
OUT="$2"

# Allowlist for both paths: they reach hdiutil and the Finder script, so nothing but plain path characters gets through.
SAFE='^[A-Za-z0-9 ._/+@-]+$'
[[ "$APP" =~ $SAFE ]] || fail "the app path has characters outside A-Z a-z 0-9 space . _ / + @ -"
[[ "$OUT" =~ $SAFE ]] || fail "the output path has characters outside A-Z a-z 0-9 space . _ / + @ -"
NAME="$(basename "$APP")"
case "$NAME" in Carrier.app | "Carrier Desktop.app") ;; *) fail "the app must be named Carrier.app or Carrier Desktop.app, not $NAME" ;; esac
[ -d "$APP" ] && [ -f "$APP/Contents/Info.plist" ] || fail "$APP is not an app bundle"
[ -x "$APP/Contents/MacOS/Carrier" ] || fail "$APP has no Contents/MacOS/Carrier"
[[ "$OUT" == *.dmg ]] || fail "the output must end in .dmg"
OUT_DIR="$(dirname "$OUT")"
[ -d "$OUT_DIR" ] || fail "the folder of the output ($OUT_DIR) does not exist"
[ ! -d "$OUT" ] || fail "$OUT is a folder"
OUT="$(cd "$OUT_DIR" && pwd)/$(basename "$OUT")"
for tool in hdiutil ditto; do command -v "$tool" >/dev/null || fail "$tool is not here: this script runs on macOS"; done

VOLUME="${NAME%.app}"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/carrier-dmg.XXXXXX")"
# What this script mounted, to detach on the way out whatever happens.
MOUNTS=()

detach() {
  local mount="$1" attempt
  for attempt in 1 2 3 4 5; do
    hdiutil detach "$mount" -quiet 2>/dev/null && return 0
    sleep 2
  done
  # Finder or Spotlight may still hold it: the last resort is forced, and still only this mount point.
  hdiutil detach "$mount" -force -quiet 2>/dev/null || echo "make-dmg: could not detach $mount" >&2
}

cleanup() {
  local mount
  for mount in ${MOUNTS[@]+"${MOUNTS[@]}"}; do
    detach "$mount"
  done
  rm -rf "$WORK"
}
trap cleanup EXIT

# Mounts an image and prints its mount point. `hdiutil attach` prints one line per partition: device, type, mount point (tab separated, the last one only on the mounted partition).
attach() {
  local listing mount
  listing="$(hdiutil attach "$@" -noautoopen -noverify)" || return 1
  mount="$(printf '%s\n' "$listing" | awk -F'\t' '$3 ~ /^\// { sub(/[ \t]+$/, "", $3); print $3 }' | tail -n 1)"
  [ -n "$mount" ] || return 1
  MOUNTS+=("$mount")
  printf '%s\n' "$mount"
}

forget() {
  local kept=() mount
  for mount in ${MOUNTS[@]+"${MOUNTS[@]}"}; do
    [ "$mount" = "$1" ] || kept+=("$mount")
  done
  MOUNTS=(${kept[@]+"${kept[@]}"})
}

# Runs a command and stops it, by the PID it was given, when it takes longer than the seconds given: a Finder that asks for a permission nobody can click would wait forever.
within() {
  local seconds="$1" pid waited=0
  shift
  "$@" &
  pid=$!
  while kill -0 "$pid" 2>/dev/null; do
    if [ "$waited" -ge "$((seconds * 4))" ]; then
      kill "$pid" 2>/dev/null || true
      wait "$pid" 2>/dev/null || true
      return 124
    fi
    sleep 0.25
    waited=$((waited + 1))
  done
  wait "$pid"
}

# The window: 540 x 360 with the app and the link on one line, a third and two thirds across. The script runs against the name Finder knows the volume by.
layout() {
  local mount="$1" name
  name="$(basename "$mount")"
  osascript <<APPLESCRIPT
tell application "Finder"
  tell disk "$name"
    open
    set current view of container window to icon view
    set toolbar visible of container window to false
    set statusbar visible of container window to false
    set bounds of container window to {200, 120, 740, 480}
    set options to the icon view options of container window
    set arrangement of options to not arranged
    set icon size of options to 112
    set text size of options to 13
    set position of item "$NAME" of container window to {140, 170}
    set position of item "Applications" of container window to {400, 170}
    close
    open
    update without registering applications
    delay 1
    close
  end tell
end tell
APPLESCRIPT
}

echo "make-dmg: staging $APP"
STAGE="$WORK/stage"
mkdir "$STAGE"
# ditto keeps symlinks, modes, extended attributes and the code signature's files exactly.
ditto "$APP" "$STAGE/$NAME"
ln -s /Applications "$STAGE/Applications"

RW="$WORK/rw.dmg"
hdiutil create -quiet -srcfolder "$STAGE" -volname "$VOLUME" -fs HFS+ -format UDRW -ov "$RW"

# Visible (no -nobrowse): Finder has to know the volume to lay its window out.
RW_MOUNT="$(attach -readwrite "$RW")" || fail "could not mount the image to lay it out"

if [ "${CARRIER_DMG_PLAIN:-0}" = 1 ]; then
  echo "make-dmg: CARRIER_DMG_PLAIN is set: the window keeps Finder's default layout" >&2
elif command -v osascript >/dev/null && within 60 layout "$RW_MOUNT" >"$WORK/layout.log" 2>&1; then
  # Finder writes .DS_Store a moment after the script ends.
  for _ in $(seq 1 20); do
    [ -f "$RW_MOUNT/.DS_Store" ] && break
    sleep 0.5
  done
  [ -f "$RW_MOUNT/.DS_Store" ] || echo "make-dmg: Finder did not write .DS_Store: the window keeps its default layout" >&2
else
  echo "make-dmg: Finder cannot be scripted here (no login session, no permission or no answer in 60 s): building the image without the window layout" >&2
  sed 's/^/make-dmg:   /' "$WORK/layout.log" >&2 || true
fi

# After the layout: Finder rewrites the volume's root while it lays the window out, and took the icon with it when this came first.
ICON_NAME="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIconFile' "$APP/Contents/Info.plist" 2>/dev/null || true)"
ICON_NAME="${ICON_NAME%.icns}"
if [ -n "$ICON_NAME" ] && [ -f "$APP/Contents/Resources/$ICON_NAME.icns" ] && command -v SetFile >/dev/null; then
  cp "$APP/Contents/Resources/$ICON_NAME.icns" "$RW_MOUNT/.VolumeIcon.icns"
  SetFile -a C "$RW_MOUNT"
else
  echo "make-dmg: no volume icon (the app has no icon file, or SetFile is not here)" >&2
fi

sync
detach "$RW_MOUNT"
forget "$RW_MOUNT"

echo "make-dmg: compressing"
# LZMA (ULMO) is the smallest of what hdiutil writes; the app needs macOS 26, which reads it.
hdiutil convert "$RW" -format ULMO -ov -quiet -o "$OUT"

# The image is signed after it is final and before it is verified, so what is checked below is the file that ships.
SIGN_IDENTITY="${CARRIER_SIGN_IDENTITY:--}"
if [ "$SIGN_IDENTITY" != "-" ]; then
  [[ "$SIGN_IDENTITY" =~ ^[0-9A-Fa-f]{40}$ ]] || [[ "$SIGN_IDENTITY" =~ ^[A-Za-z0-9][A-Za-z0-9\ ._,:\(\)@\'+-]*$ ]] || fail "CARRIER_SIGN_IDENTITY must be '-', a 40-digit SHA-1 or a certificate name"
  case "${CARRIER_SIGN_TIMESTAMP:-secure}" in secure) DMG_TIMESTAMP=--timestamp ;; none) DMG_TIMESTAMP=--timestamp=none ;; *) fail "CARRIER_SIGN_TIMESTAMP must be 'secure' or 'none'" ;; esac
  DMG_KEYCHAIN=()
  [ -z "${CARRIER_SIGN_KEYCHAIN:-}" ] || DMG_KEYCHAIN=(--keychain "$CARRIER_SIGN_KEYCHAIN")
  echo "make-dmg: signing the image"
  codesign --force --sign "$SIGN_IDENTITY" ${DMG_KEYCHAIN[@]+"${DMG_KEYCHAIN[@]}"} "$DMG_TIMESTAMP" "$OUT" || fail "codesign failed for $OUT"
  codesign --verify --strict "$OUT" || fail "the signature of $OUT does not verify"
fi

hdiutil verify -quiet "$OUT" || fail "hdiutil verify failed for $OUT"

CHECK="$WORK/check"
mkdir "$CHECK"
CHECK_MOUNT="$(attach -readonly -nobrowse -mountpoint "$CHECK" "$OUT")" || fail "could not mount $OUT to check it"
[ -d "$CHECK_MOUNT/$NAME" ] || fail "$OUT has no $NAME"
[ -f "$CHECK_MOUNT/$NAME/Contents/Info.plist" ] || fail "the $NAME in $OUT has no Info.plist"
[ -L "$CHECK_MOUNT/Applications" ] && [ "$(readlink "$CHECK_MOUNT/Applications")" = "/Applications" ] || fail "$OUT has no Applications link to /Applications"
detach "$CHECK_MOUNT"
forget "$CHECK_MOUNT"

echo "make-dmg: $OUT ($(du -h "$OUT" | cut -f1))"
