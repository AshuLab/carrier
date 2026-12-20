#!/bin/bash
# Builds the engine as a folder that runs with a Node >=22 and nothing else: the app's .dmg carries it inside Carrier.app (the headless server is the AOT executable of build-engine-aot.sh, ADR 0107).
# Usage: scripts/build-engine.sh --platform darwin|linux --arch arm64|x64 --out <dir>
# <dir> must not exist or must be empty. It ends up holding package.json, LICENSE, VERSION, dist/ (with the migrations), node_modules/ and THIRD-PARTY-NOTICES.md when the repo has one; the entry is dist/terminal/cli/main.js.
# CARRIER_REUSE_DIST=1 skips `pnpm build` and copies the dist that is already there (the release builds one engine per platform and architecture from one compile).
# node_modules holds the production dependencies only, with no optional ones (so no platform package of the claude-agent-sdk and its 393 MB `claude` binary: the engine drives the user's own Claude, Codex and Antigravity),
# linked as pnpm's hoisted layout: a plain tree with no symlinks, so it copies, tars and codesigns without a link that points outside the folder.
# better-sqlite3 is N-API, so its one prebuilt .node of <platform>-<arch> runs on any Node >=22, and a host of another architecture can pick it (an Apple Silicon runner builds the Intel app).
# The repo's own node_modules and git state are not touched: the install happens in <dir>, from copies of the manifest and the lockfile.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd -P)"
PLATFORM=""
ARCH=""
OUT=""
while [ $# -gt 0 ]; do
  case "$1" in
    --platform|--arch|--out)
      [ $# -ge 2 ] || { echo "error: $1 needs a value" >&2; exit 1; }
      case "$1" in --platform) PLATFORM="$2" ;; --arch) ARCH="$2" ;; --out) OUT="$2" ;; esac
      shift 2 ;;
    *) echo "usage: $0 --platform darwin|linux --arch arm64|x64 --out <dir>" >&2; exit 1 ;;
  esac
done
# an allowlist: the values pick a file name inside better-sqlite3
case "$PLATFORM" in darwin|linux) ;; *) echo "error: --platform '$PLATFORM' is not darwin or linux" >&2; exit 1 ;; esac
case "$ARCH" in arm64|x64) ;; *) echo "error: --arch '$ARCH' is not arm64 or x64" >&2; exit 1 ;; esac
[ -n "$OUT" ] || { echo "error: --out is required" >&2; exit 1; }
if [ -e "$OUT" ]; then
  [ -d "$OUT" ] || { echo "error: $OUT exists and is not a folder" >&2; exit 1; }
  [ -z "$(ls -A "$OUT")" ] || { echo "error: $OUT is not empty" >&2; exit 1; }
fi
mkdir -p "$OUT"
OUT="$(cd "$OUT" && pwd -P)"
# what this run puts in $OUT goes when it fails: $OUT was empty, so everything in it is ours
done_ok=false
cleanup() { [ "$done_ok" = true ] || find "$OUT" -mindepth 1 -delete 2>/dev/null || true; }
trap cleanup EXIT

cd "$ROOT"
if [ "${CARRIER_REUSE_DIST:-}" = 1 ]; then
  [ -f dist/terminal/cli/main.js ] || { echo "error: CARRIER_REUSE_DIST=1 but dist/terminal/cli/main.js does not exist" >&2; exit 1; }
else
  pnpm build >&2
fi
for migrations in dist/storage/migrations dist/sessions/migrations; do
  [ -d "$migrations" ] || { echo "error: $migrations is missing: the engine would start with no tables" >&2; exit 1; }
done
VERSION="$(node -p "require('./package.json').version")"
[[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "error: version '$VERSION' is not X.Y.Z" >&2; exit 1; }

cp -R dist "$OUT/dist"
cp package.json LICENSE "$OUT/"
[ ! -f THIRD-PARTY-NOTICES.md ] || cp THIRD-PARTY-NOTICES.md "$OUT/"
# the install reads these three and they do not stay: --ignore-scripts because nothing the engine needs is built here
cp pnpm-lock.yaml pnpm-workspace.yaml "$OUT/"
(cd "$OUT" && pnpm install --prod --frozen-lockfile --no-optional --node-linker=hoisted --ignore-scripts >&2)
rm -f "$OUT/pnpm-lock.yaml" "$OUT/pnpm-workspace.yaml"
# pnpm's own bookkeeping (.modules.yaml holds the path of the store of the machine that built it) and the command shims, which nothing runs
find "$OUT/node_modules" -mindepth 1 -maxdepth 1 -name '.*' -exec rm -rf {} +

SQLITE="$OUT/node_modules/better-sqlite3"
KEEP="$PLATFORM-$ARCH.node"
[ -f "$SQLITE/prebuilds/$KEEP" ] || { echo "error: better-sqlite3 has no prebuilds/$KEEP" >&2; exit 1; }
find "$SQLITE/prebuilds" -type f ! -name "$KEEP" -delete
rm -rf "$SQLITE/deps" "$SQLITE/src" "$SQLITE/binding.gyp"

# no link may point outside the folder, and the hoisted layout has none at all
if [ -n "$(find "$OUT" -type l)" ]; then
  echo "error: the engine folder holds symlinks:" >&2; find "$OUT" -type l >&2; exit 1
fi
printf '%s\n' "$VERSION" > "$OUT/VERSION"
done_ok=true
echo "engine $VERSION for $PLATFORM-$ARCH in $OUT ($(du -sh "$OUT" | cut -f1))" >&2
