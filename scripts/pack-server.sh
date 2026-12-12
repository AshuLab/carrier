#!/bin/bash
# Packs the headless server: the engine of build-engine.sh plus a launcher, as one tarball for a Mac or a Linux box that has Node >=22.
# Usage: scripts/pack-server.sh --platform darwin|linux --arch arm64|x64 --out <file.tar.gz>
# --out names the tarball; give it as carrier-server-<version>-<platform>-<arch>.tar.gz (the release's file name). It holds one folder, carrier-server-<version>/, with bin/carrier, README.txt and the engine.
# CARRIER_REUSE_DIST=1 is passed to build-engine.sh as it is.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd -P)"
PLATFORM=""
ARCH=""
OUT=""
while [ $# -gt 0 ]; do
  case "$1" in
    --platform|--arch|--out)
      [ $# -ge 2 ] || { echo "error: $1 needs a value" >&2; exit 1; }
      case "$1" in --platform) PLATFORM="$2" ;; --arch) ARCH="$2" ;; --out) OUT="$2" ;; esac
      shift 2 ;;
    *) echo "usage: $0 --platform darwin|linux --arch arm64|x64 --out <file.tar.gz>" >&2; exit 1 ;;
  esac
done
case "$PLATFORM" in darwin|linux) ;; *) echo "error: --platform '$PLATFORM' is not darwin or linux" >&2; exit 1 ;; esac
case "$ARCH" in arm64|x64) ;; *) echo "error: --arch '$ARCH' is not arm64 or x64" >&2; exit 1 ;; esac
[ -n "$OUT" ] || { echo "error: --out is required" >&2; exit 1; }
case "$OUT" in *.tar.gz) ;; *) echo "error: --out '$OUT' does not end in .tar.gz" >&2; exit 1 ;; esac
[ ! -e "$OUT" ] || { echo "error: $OUT already exists" >&2; exit 1; }
mkdir -p "$(dirname "$OUT")"
OUT="$(cd "$(dirname "$OUT")" && pwd -P)/$(basename "$OUT")"

WORK="$(mktemp -d "${TMPDIR:-/tmp}/carrier-pack.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT
"$HERE/build-engine.sh" --platform "$PLATFORM" --arch "$ARCH" --out "$WORK/engine"
VERSION="$(cat "$WORK/engine/VERSION")"
NAME="carrier-server-$VERSION"
mv "$WORK/engine" "$WORK/$NAME"
mkdir "$WORK/$NAME/bin"
cat > "$WORK/$NAME/bin/carrier" <<'LAUNCHER'
#!/bin/sh
# Runs Carrier's engine with the Node on PATH. Follows its own symlinks, so `ln -s .../bin/carrier /usr/local/bin/carrier` works.
self="$0"
while [ -L "$self" ]; do
  dir=$(cd "$(dirname "$self")" && pwd -P)
  self=$(readlink "$self")
  case "$self" in /*) ;; *) self="$dir/$self" ;; esac
done
ROOT=$(cd "$(dirname "$self")/.." && pwd -P)
command -v node >/dev/null 2>&1 || { echo "carrier: Node.js 22 or newer is required and 'node' is not on PATH" >&2; exit 1; }
major=$(node -p "process.versions.node.split('.')[0]" 2>/dev/null)
case "$major" in
  ''|*[!0-9]*) echo "carrier: could not read the version of $(command -v node)" >&2; exit 1 ;;
esac
[ "$major" -ge 22 ] || { echo "carrier: Node.js 22 or newer is required, found $(node -v) at $(command -v node)" >&2; exit 1; }
exec node "$ROOT/dist/terminal/cli/main.js" "$@"
LAUNCHER
chmod 755 "$WORK/$NAME/bin/carrier"
cat > "$WORK/$NAME/README.txt" <<README
Carrier $VERSION, headless server for $PLATFORM-$ARCH.

It needs Node.js 22 or newer on PATH (https://nodejs.org).
It does not bring Claude, Codex or Antigravity: install the ones you use on this machine and sign in to them.

  bin/carrier server --listen tailscale     run the server in the foreground
  bin/carrier server install --listen tailscale   macOS only: start it at every login and after a crash
  bin/carrier doctor                        check this machine

To run it as "carrier" from anywhere, link it: ln -s "\$PWD/bin/carrier" /usr/local/bin/carrier
Then add the server's address in the Carrier app on another Mac.
Guide: https://github.com/AshuLab/carrier/blob/main/docs/server.md
README
COPYFILE_DISABLE=1 tar -czf "$OUT" -C "$WORK" "$NAME"
echo "$OUT ($(du -h "$OUT" | cut -f1))" >&2
