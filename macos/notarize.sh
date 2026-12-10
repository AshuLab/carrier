#!/usr/bin/env bash
# Sends a disk image (or the zip of a signed app) to Apple's notary service, waits for the verdict and staples the ticket (ADR 0087).
#   macos/notarize.sh <Carrier-X.Y.Z.dmg | app.zip>
# The credentials come from ONE of these, and never from a command line:
#   CARRIER_NOTARY_PROFILE   a keychain profile made once with `xcrun notarytool store-credentials <name>` (for a person's own Mac);
#   CARRIER_NOTARY_KEY_PATH + CARRIER_NOTARY_KEY_ID + CARRIER_NOTARY_ISSUER   an App Store Connect API key: the .p8 file, its key id and the issuer UUID (for CI).
# CARRIER_NOTARY_TIMEOUT is how long to wait for the verdict (30m by default, a number with s, m or h): Apple's queue has taken minutes, and the service keeps working after the wait ends.
# On success a disk image is stapled (`xcrun stapler staple`) and validated, so it opens with no network.
# A zip cannot carry a ticket: it is accepted by the service and the app inside has to be stapled from its own folder (`xcrun stapler staple Carrier.app`, then zip it again).
# On a verdict that is not Accepted the notary log of the submission (it holds no secret) is printed and the exit status is 1.
set -euo pipefail

fail() {
  echo "notarize: $*" >&2
  exit 1
}

[ "$#" -eq 1 ] || { echo "usage: macos/notarize.sh <Carrier-X.Y.Z.dmg | app.zip>" >&2; exit 2; }
FILE="$1"
SAFE='^[A-Za-z0-9 ._/+@-]+$'
[[ "$FILE" =~ $SAFE ]] || fail "the file path has characters outside A-Z a-z 0-9 space . _ / + @ -"
case "$FILE" in *.dmg) KIND=dmg ;; *.zip) KIND=zip ;; *) fail "the file must be a .dmg or a .zip" ;; esac
[ -f "$FILE" ] || fail "$FILE is not a file"
command -v xcrun >/dev/null || fail "xcrun is not here: this script runs on macOS with Xcode"
xcrun --find notarytool >/dev/null 2>&1 || fail "xcrun cannot find notarytool: select Xcode 13 or later"

# Which credentials: a profile, or an API key, and not both and not half of one. Each value is checked before it reaches notarytool.
CREDENTIALS=()
if [ -n "${CARRIER_NOTARY_PROFILE:-}" ]; then
  [ -z "${CARRIER_NOTARY_KEY_PATH:-}${CARRIER_NOTARY_KEY_ID:-}${CARRIER_NOTARY_ISSUER:-}" ] || fail "set CARRIER_NOTARY_PROFILE or the three CARRIER_NOTARY_KEY_* variables, not both"
  [[ "$CARRIER_NOTARY_PROFILE" =~ ^[A-Za-z0-9][A-Za-z0-9\ ._-]{0,63}$ ]] || fail "CARRIER_NOTARY_PROFILE must be a plain profile name (letters, digits, space . _ -)"
  CREDENTIALS=(--keychain-profile "$CARRIER_NOTARY_PROFILE")
elif [ -n "${CARRIER_NOTARY_KEY_PATH:-}${CARRIER_NOTARY_KEY_ID:-}${CARRIER_NOTARY_ISSUER:-}" ]; then
  [ -n "${CARRIER_NOTARY_KEY_PATH:-}" ] && [ -n "${CARRIER_NOTARY_KEY_ID:-}" ] && [ -n "${CARRIER_NOTARY_ISSUER:-}" ] \
    || fail "an API key needs all three: CARRIER_NOTARY_KEY_PATH, CARRIER_NOTARY_KEY_ID and CARRIER_NOTARY_ISSUER"
  [[ "$CARRIER_NOTARY_KEY_PATH" =~ $SAFE ]] && [ -f "$CARRIER_NOTARY_KEY_PATH" ] || fail "CARRIER_NOTARY_KEY_PATH is not a file with a plain path"
  [[ "$CARRIER_NOTARY_KEY_ID" =~ ^[A-Z0-9]{10}$ ]] || fail "CARRIER_NOTARY_KEY_ID must be the key's 10 letters and digits"
  [[ "$CARRIER_NOTARY_ISSUER" =~ ^[0-9A-Fa-f]{8}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{12}$ ]] || fail "CARRIER_NOTARY_ISSUER must be the issuer UUID"
  CREDENTIALS=(--key "$CARRIER_NOTARY_KEY_PATH" --key-id "$CARRIER_NOTARY_KEY_ID" --issuer "$CARRIER_NOTARY_ISSUER")
else
  fail "no credentials: set CARRIER_NOTARY_PROFILE (xcrun notarytool store-credentials) or CARRIER_NOTARY_KEY_PATH, CARRIER_NOTARY_KEY_ID and CARRIER_NOTARY_ISSUER"
fi

TIMEOUT="${CARRIER_NOTARY_TIMEOUT:-30m}"
[[ "$TIMEOUT" =~ ^[0-9]{1,4}[smh]?$ ]] || fail "CARRIER_NOTARY_TIMEOUT must be a number with an optional s, m or h"

RESULT="$(mktemp "${TMPDIR:-/tmp}/carrier-notary.XXXXXX")"
trap 'rm -f "$RESULT"' EXIT

echo "notarize: submitting $FILE (the queue can take minutes)"
# The JSON result holds the submission id and the verdict; the credentials never appear in it. A failed submit still prints its own error on stderr.
SUBMIT_STATUS=0
xcrun notarytool submit "$FILE" "${CREDENTIALS[@]}" --wait --timeout "$TIMEOUT" --output-format json --no-progress >"$RESULT" || SUBMIT_STATUS=$?

# Plain parsing with plutil/awk would be fragile on JSON; macOS ships a JSON-aware python3 stub only with the Command Line Tools, so osascript's JavaScript is used.
field() {
  osascript -l JavaScript -e 'function run(argv) { const o = JSON.parse(argv[0]); const v = o[argv[1]]; return v === undefined ? "" : String(v); }' "$(cat "$RESULT")" "$1" 2>/dev/null || true
}
ID="$(field id)"
STATUS="$(field status)"
[[ "$ID" =~ ^[0-9A-Fa-f-]{36}$ ]] || ID=""
echo "notarize: submission ${ID:-unknown}: ${STATUS:-no verdict}"

if [ "$STATUS" != "Accepted" ]; then
  if [ -n "$ID" ]; then
    echo "notarize: the notary log of $ID follows" >&2
    xcrun notarytool log "$ID" "${CREDENTIALS[@]}" >&2 || echo "notarize: the log could not be fetched" >&2
  else
    echo "notarize: no submission id came back, so there is no log to fetch (notarytool exited $SUBMIT_STATUS)" >&2
  fi
  fail "$FILE was not notarized"
fi
[ "$SUBMIT_STATUS" -eq 0 ] || fail "notarytool exited $SUBMIT_STATUS after Accepted: not trusting it"

if [ "$KIND" = dmg ]; then
  xcrun stapler staple "$FILE" || fail "stapling $FILE failed"
  xcrun stapler validate "$FILE" || fail "the ticket stapled to $FILE does not validate"
  echo "notarize: $FILE is notarized and stapled"
else
  echo "notarize: $FILE is notarized; a zip carries no ticket: staple the Carrier.app it holds, from its own folder"
fi
