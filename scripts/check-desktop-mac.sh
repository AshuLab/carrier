#!/bin/bash
# Tries the app scripts/build-desktop-mac.sh left in desktop/release: the real one, with the Carrier inside it, hidden, muted and over a throwaway Carrier folder.
set -euo pipefail
cd "$(dirname "$0")/.."
export CARRIER_IT_DESKTOP=1 CARRIER_IT_DESKTOP_APP="$PWD/desktop/release/Carrier Desktop.app/Contents/MacOS/Carrier"
[ -x "$CARRIER_IT_DESKTOP_APP" ] || { echo "error: there is no desktop app: run scripts/build-desktop-mac.sh first" >&2; exit 1; }
# Under Rosetta a GitHub runner is too slow for the rest, which is the same page on both: there it is enough that the app opens, reaches its Carrier and may use the microphone.
ONLY=()
[ "$(lipo -archs "$CARRIER_IT_DESKTOP_APP")" = "$(uname -m)" ] || ONLY=(-t "nothing of Node")
pnpm exec vitest run --config vitest.integration.config.ts desktop ${ONLY[@]+"${ONLY[@]}"}
