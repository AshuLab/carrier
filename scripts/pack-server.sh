#!/bin/bash
# Packs the headless server: the AOT executable of build-engine-aot.sh as one tarball for a Mac or a Linux box, with no Node needed (ADR 0107).
# Usage: scripts/pack-server.sh --platform darwin|linux --arch arm64|x64 --engine <dir> --out <file.tar.gz>
# --engine is the folder build-engine-aot.sh made. --out names the tarball; give it as carrier-server-<version>-<platform>-<arch>.tar.gz (the release's file name).
# It holds one folder, carrier-server-<version>/, with bin/carrier (the executable), bin/sqlite.node (SQLite's addon) and bin/sherpa-onnx.node with its two libraries (speech), which it loads from beside it, README.txt, VERSION, LICENSE and THIRD-PARTY-NOTICES.md.
# It refuses an executable that is not for --platform and --arch: AOT builds for the machine it runs on, so a runner of the wrong kind would make a mislabelled tarball.
set -euo pipefail
PLATFORM=""
ARCH=""
ENGINE=""
OUT=""
while [ $# -gt 0 ]; do
  case "$1" in
    --platform|--arch|--engine|--out)
      [ $# -ge 2 ] || { echo "error: $1 needs a value" >&2; exit 1; }
      case "$1" in --platform) PLATFORM="$2" ;; --arch) ARCH="$2" ;; --engine) ENGINE="$2" ;; --out) OUT="$2" ;; esac
      shift 2 ;;
    *) echo "usage: $0 --platform darwin|linux --arch arm64|x64 --engine <dir> --out <file.tar.gz>" >&2; exit 1 ;;
  esac
done
case "$PLATFORM" in darwin|linux) ;; *) echo "error: --platform '$PLATFORM' is not darwin or linux" >&2; exit 1 ;; esac
case "$ARCH" in arm64|x64) ;; *) echo "error: --arch '$ARCH' is not arm64 or x64" >&2; exit 1 ;; esac
[ -d "$ENGINE" ] || { echo "error: --engine '$ENGINE' is not a folder" >&2; exit 1; }
[ -n "$OUT" ] || { echo "error: --out is required" >&2; exit 1; }
case "$OUT" in *.tar.gz) ;; *) echo "error: --out '$OUT' does not end in .tar.gz" >&2; exit 1 ;; esac
[ ! -e "$OUT" ] || { echo "error: $OUT already exists" >&2; exit 1; }
ENGINE="$(cd "$ENGINE" && pwd -P)"
case "$PLATFORM" in darwin) LIB=dylib ;; linux) LIB=so ;; esac
NATIVE=(sqlite.node sherpa-onnx.node "libsherpa-onnx-c-api.$LIB" "libonnxruntime.$LIB")
for f in carrier "${NATIVE[@]}" VERSION LICENSE THIRD-PARTY-NOTICES.md; do [ -f "$ENGINE/$f" ] || { echo "error: $ENGINE has no $f: is it the output of build-engine-aot.sh?" >&2; exit 1; }; done
[ -x "$ENGINE/carrier" ] || { echo "error: $ENGINE/carrier is not executable" >&2; exit 1; }
VERSION="$(cat "$ENGINE/VERSION")"
[[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "error: version '$VERSION' is not X.Y.Z" >&2; exit 1; }

# the executable is for what the name says: `file` names the format and the architecture
KIND="$(file -b "$ENGINE/carrier")"
case "$PLATFORM-$ARCH" in
  darwin-arm64) WANT="Mach-O 64-bit executable arm64" ;;
  darwin-x64) WANT="Mach-O 64-bit executable x86_64" ;;
  linux-x64) WANT="ELF 64-bit LSB executable, x86-64" ;;
  linux-arm64) WANT="ELF 64-bit LSB executable, ARM aarch64" ;;
esac
case "$KIND" in "$WANT"*) ;; *) echo "error: $ENGINE/carrier is '$KIND', not '$WANT' ($PLATFORM-$ARCH)" >&2; exit 1 ;; esac
# and what it loads too: the format word differs (a Mach-O bundle or library, an ELF shared object) and the architecture is the same
for f in "${NATIVE[@]}"; do
  ADDON_KIND="$(file -b "$ENGINE/$f")"
  WANT_ADDON="${WANT/executable/bundle}"
  case "$f" in sherpa-onnx.node|*.dylib) WANT_ADDON="${WANT/executable/dynamically linked shared library}" ;; esac
  case "$PLATFORM" in linux) WANT_ADDON="${WANT/executable/shared object}" ;; esac
  case "$ADDON_KIND" in "$WANT_ADDON"*) ;; *) echo "error: $ENGINE/$f is '$ADDON_KIND', not '$WANT_ADDON' ($PLATFORM-$ARCH)" >&2; exit 1 ;; esac
done

mkdir -p "$(dirname "$OUT")"
OUT="$(cd "$(dirname "$OUT")" && pwd -P)/$(basename "$OUT")"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/carrier-pack.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT
NAME="carrier-server-$VERSION"
mkdir -p "$WORK/$NAME/bin"
cp "$ENGINE/carrier" "${NATIVE[@]/#/$ENGINE/}" "$WORK/$NAME/bin/"
cp "$ENGINE/VERSION" "$ENGINE/LICENSE" "$ENGINE/THIRD-PARTY-NOTICES.md" "$WORK/$NAME/"
cat > "$WORK/$NAME/README.txt" <<README
Carrier $VERSION, headless server for $PLATFORM-$ARCH.

bin/carrier is one executable: it needs no Node.js and nothing else on this machine.
It does not bring Claude, Codex or Antigravity: install the ones you use on this machine and sign in to them.

  bin/carrier server --listen tailscale     run the server in the foreground
  bin/carrier server install --listen tailscale   macOS only: start it at every login and after a crash
  bin/carrier doctor                        check this machine

To run it as "carrier" from anywhere, link it: ln -s "\$PWD/bin/carrier" /usr/local/bin/carrier
Then add the server's address in the Carrier app on another Mac.
On a Mac the executable is signed ad hoc and not notarized: download the tarball with curl or gh, which leaves it unquarantined.
A browser's download is quarantined and macOS refuses it until you run: xattr -dr com.apple.quarantine carrier-server-$VERSION
Guide: https://github.com/AshuLab/carrier/blob/main/docs/server.md
README
COPYFILE_DISABLE=1 tar -czf "$OUT" -C "$WORK" "$NAME"
echo "$OUT ($(du -h "$OUT" | cut -f1))" >&2
