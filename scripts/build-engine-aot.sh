#!/bin/bash
# Builds the engine as one executable with Bun AOT (ADR 0106): the program, its dependencies, the migrations, the page of `carrier web` and this machine's native modules (SQLite's and sherpa-onnx's), and no Node.
# Usage: scripts/build-engine-aot.sh --out <dir>
# <dir> must not exist or must be empty. It ends up holding carrier (the executable), sqlite.node (SQLite's addon) and sherpa-onnx.node with its two libraries (speech), all loaded from beside it, VERSION, LICENSE and THIRD-PARTY-NOTICES.md.
# It builds for the machine it runs on: AOT does not cross-compile, so one runner per platform and architecture.
# The one exception is an Apple Silicon Mac making the Intel executable: CARRIER_BUN="arch -x86_64 /path/to/bun-darwin-x64/bun" runs an x64 Bun under Rosetta, and it builds for x64 (the way the app's Intel build is made on the same runner).
# CARRIER_BUN is split on spaces, so the path of that Bun cannot hold one.
# It needs `pnpm install --frozen-lockfile` done (the compile type-checks the program and reads the dependencies from node_modules) and the Bun of .bun-version on PATH.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd -P)"
OUT=""
while [ $# -gt 0 ]; do
  case "$1" in
    --out)
      [ $# -ge 2 ] || { echo "error: --out needs a value" >&2; exit 1; }
      OUT="$2"; shift 2 ;;
    *) echo "usage: $0 --out <dir>" >&2; exit 1 ;;
  esac
done
[ -n "$OUT" ] || { echo "error: --out is required" >&2; exit 1; }
# absolute before anything else: the checks and the cleanup below run from the repo's folder, and a relative path would name another folder there than the one the caller meant
case "$OUT" in /*) ;; *) OUT="$PWD/$OUT" ;; esac
if [ -e "$OUT" ]; then
  [ -d "$OUT" ] || { echo "error: $OUT exists and is not a folder" >&2; exit 1; }
  [ -z "$(ls -A "$OUT")" ] || { echo "error: $OUT is not empty" >&2; exit 1; }
fi

cd "$ROOT"
# the command that runs Bun, as words: a plain `bun`, or a prefix and a path
read -r -a BUN <<< "${CARRIER_BUN:-bun}"
command -v "${BUN[0]}" >/dev/null 2>&1 || { echo "error: ${BUN[0]} is not on PATH (Bun $(cat .bun-version), https://bun.com/docs/installation)" >&2; exit 1; }
WANT_BUN="$(cat .bun-version)"
HAVE_BUN="$("${BUN[@]}" --version)"
[ "$HAVE_BUN" = "$WANT_BUN" ] || { echo "error: Bun $HAVE_BUN runs here, .bun-version says $WANT_BUN" >&2; exit 1; }
[ -d node_modules ] || { echo "error: node_modules is missing: run pnpm install --frozen-lockfile first" >&2; exit 1; }
VERSION="$(node -p "require('./package.json').version")"
[[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "error: version '$VERSION' is not X.Y.Z" >&2; exit 1; }

mkdir -p "$OUT"
OUT="$(cd "$OUT" && pwd -P)"
# what this run puts in $OUT goes when it fails: $OUT was empty, so everything in it is ours
done_ok=false
cleanup() { [ "$done_ok" = true ] || find "$OUT" -mindepth 1 -delete 2>/dev/null || true; }
trap cleanup EXIT

# the page is built here, so that no executable is made with an old one or with none
pnpm build:web >&2
# package.json is what `carrier --version` reads; the two migrations folders keep their relative paths inside the executable, which is where each database finds its own; so does web/dist, which `carrier web` serves.
# --no-script: a "compile" script in package.json would replace this command.
"${BUN[@]}" compile --no-script --aot-allow-code-from-disk src/terminal/cli/main.ts \
  --asset package.json --asset src/storage/migrations --asset src/sessions/migrations --asset web/dist \
  --outfile "$OUT/carrier" >&2
[ -x "$OUT/carrier" ] || { echo "error: bun compile left no executable in $OUT" >&2; exit 1; }
# better-sqlite3's addon for the platform this Bun builds for, beside the executable, which loads it from there (src/storage/native.ts, ADR 0108):
# the copy compiled in would be extracted to /tmp at each start, and the hardened runtime refuses that copy in the app (another Team ID); this one is signed with the app.
# --aot-allow-code-from-disk above is what lets the executable load it. Its name is not better_sqlite3.node, which Bun refuses to load from disk by name.
TARGET="$("${BUN[@]}" -e 'process.stdout.write(process.platform + "-" + process.arch)')"
ADDON="node_modules/better-sqlite3/prebuilds/$TARGET.node"
[ -f "$ADDON" ] || { echo "error: better-sqlite3 has no addon for $TARGET ($ADDON)" >&2; exit 1; }
cp "$ADDON" "$OUT/sqlite.node"
# speech (src/audio/engines/sherpa/native.ts): the addon and the two libraries it finds beside itself. pnpm installs the package of this machine only, so a cross build asks for the other with --cpu
SPEECH="$(node -e "const { createRequire } = require('node:module'); process.stdout.write(require('node:path').dirname(createRequire(require.resolve('sherpa-onnx-node')).resolve('sherpa-onnx-$TARGET/sherpa-onnx.node')))")" \
  || { echo "error: sherpa-onnx-$TARGET is not installed: run pnpm install --frozen-lockfile --cpu arm64 --cpu x64" >&2; exit 1; }
case "$TARGET" in darwin-*) LIB=dylib ;; *) LIB=so ;; esac
cp "$SPEECH/sherpa-onnx.node" "$SPEECH/libsherpa-onnx-c-api.$LIB" "$SPEECH/libonnxruntime.$LIB" "$OUT/"
cp LICENSE THIRD-PARTY-NOTICES.md "$OUT/"
printf '%s\n' "$VERSION" > "$OUT/VERSION"
done_ok=true
echo "engine $VERSION (Bun $WANT_BUN AOT) in $OUT ($(du -sh "$OUT" | cut -f1))" >&2
