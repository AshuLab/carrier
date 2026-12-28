#!/bin/bash
# Builds the engine with build-engine-aot.sh and proves the executable does what the Node one does, on a PATH with no Node.
# Usage: scripts/check-engine-aot.sh [--exe <path>]
# --exe checks an executable that is already built (the release checks the one it just unpacked from the tarball) instead of building one.
# It compares `--version`, `--help` and `schema` with what the repo's own source prints under Node, then runs the lifecycle (the sessions service and the engine start detached, answer, stop, and `carrier web` serves its page) with a gh that answers every read with an empty list, so no epic is ever found and no agent starts.
# Everything happens in a scratch folder under /tmp with its own CARRIER_HOME (never ~/.carrier); the only processes stopped are the ones these runs started, which `carrier stop` and `carrier chat --stop` reach through the sockets of that folder.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd -P)"
ROOT="$(dirname "$HERE")"
# a budget in KB: 83 MB measured at 0.36.0 on macOS with Bun 1.5.0, more on Linux; a leaked platform package of the claude-agent-sdk alone is 393 MB
BUDGET_KB=170000
EXE=""
while [ $# -gt 0 ]; do
  case "$1" in
    --exe)
      [ $# -ge 2 ] || { echo "error: --exe needs a value" >&2; exit 1; }
      EXE="$2"; shift 2 ;;
    *) echo "usage: $0 [--exe <path>]" >&2; exit 1 ;;
  esac
done
# a short path: a Unix socket path is limited to about 100 bytes
WORK="$(mktemp -d /tmp/carrier-aot.XXXXXX)"
HOME_DIR="$WORK/home"
CARRIER="${EXE:-$WORK/engine/carrier}"
BARE_PATH="$WORK/shim:/usr/bin:/bin"
run() { env -i HOME="$WORK/home-os" PATH="$BARE_PATH" CARRIER_HOME="$HOME_DIR" "$CARRIER" "$@"; }
cleanup() {
  # a failure can leave the sessions service or the engine running: both are asked to stop through the sockets of this scratch folder
  if [ -x "$CARRIER" ]; then
    run stop >/dev/null 2>&1 || true
    run chat --stop >/dev/null 2>&1 || true
  fi
  # what still has a file of this scratch folder open was started by this run (a stop that failed): it is ended by its PID, never by name
  if command -v lsof >/dev/null 2>&1; then
    for pid in $(lsof -t +D "$WORK" 2>/dev/null | sort -u); do kill "$pid" 2>/dev/null || true; done
  fi
  rm -rf "$WORK"
}
trap cleanup EXIT
fail() { echo "FAIL: $*" >&2; exit 1; }

WANT="$(node -p "require('$ROOT/package.json').version")"
if [ -z "$EXE" ]; then
  "$HERE/build-engine-aot.sh" --out "$WORK/engine"
  [ "$(cat "$WORK/engine/VERSION")" = "$WANT" ] || fail "VERSION is $(cat "$WORK/engine/VERSION"), package.json says $WANT"
else
  case "$EXE" in /*) ;; *) fail "--exe must be an absolute path" ;; esac
fi
[ -x "$CARRIER" ] || fail "$CARRIER is not an executable"
# speech's addon travels beside the executable with its two libraries; loading it needs a model, so here only that they are there and, on Linux, that the loader finds them
BESIDE="$(dirname "$CARRIER")"
case "$(uname)" in Darwin) LIB=dylib ;; *) LIB=so ;; esac
for f in sherpa-onnx.node "libsherpa-onnx-c-api.$LIB" "libonnxruntime.$LIB"; do [ -f "$BESIDE/$f" ] || fail "$f is not beside the executable"; done
if [ "$LIB" = so ] && ldd "$BESIDE/sherpa-onnx.node" | grep -q "not found"; then fail "sherpa-onnx.node does not find its libraries"; fi
[ "$(du -k "$CARRIER" | cut -f1)" -le "$BUDGET_KB" ] || fail "the executable is $(du -h "$CARRIER" | cut -f1), over the $((BUDGET_KB / 1000)) MB budget"

# a stand-in gh: every read is an empty list and every write succeeds, with the headers `gh api -i` prints
mkdir "$WORK/shim"
cat > "$WORK/shim/gh" <<'SHIM'
#!/bin/sh
body='[]'
for a in "$@"; do case "$a" in POST|DELETE) body='{}' ;; esac; done
printf 'HTTP/2.0 200 OK\r\nx-ratelimit-limit: 5000\r\nx-ratelimit-remaining: 4999\r\nx-ratelimit-reset: 9999999999\r\n\r\n%s' "$body"
SHIM
for name in open xdg-open; do printf '#!/bin/sh\n' > "$WORK/shim/$name"; done # `carrier web` opens no browser here
chmod 755 "$WORK/shim/"*
# the one watched repo must be a project whose origin is that repository
mkdir -p "$HOME_DIR" "$WORK/project"
git -C "$WORK/project" init -q -b main
git -C "$WORK/project" remote add origin https://github.com/acme/demo.git
printf '{"projects":[{"path":"%s","origin":"added"}]}' "$WORK/project" > "$HOME_DIR/projects.json"
cat > "$HOME_DIR/engine.json" <<'CONFIG'
{"pollIntervalMinutes":0.1,"repos":[{"name":"acme/demo"}],"profiles":{"me":{"kind":"gh"}},"agents":{"author":{"profile":"me","provider":"claude","model":"sonnet"},"reviewer":{"profile":"me","provider":"claude","model":"sonnet"}}}
CONFIG

if PATH="$BARE_PATH" command -v node >/dev/null 2>&1; then echo "warning: node is on $BARE_PATH, so this run does not prove the executable needs none" >&2; fi
reference() { (cd "$ROOT" && env -i HOME="$WORK/home-os" PATH="$PATH" CARRIER_HOME="$HOME_DIR" node src/terminal/cli/main.ts "$@"); }
mkdir -p "$WORK/home-os"
# macOS's git is a launcher that asks Xcode where git is and keeps the answer for a while. An Intel executable on a fresh Apple Silicon runner waits about 100 s for it, and the engine gives git 5 s,
# so it is asked here, in the executable's architecture, just before it is needed
if [ "$(uname)" = Darwin ]; then env -i HOME="$WORK/home-os" PATH="$BARE_PATH" arch "-$(lipo -archs "$CARRIER")" git -C "$WORK/project" remote get-url origin >/dev/null; fi

[ "$(run --version)" = "$WANT" ] || fail "--version is not $WANT"
for args in "--help" "schema"; do
  [ "$(run $args)" = "$(reference $args)" ] || fail "'carrier $args' prints something else than it does under Node"
done

# the sessions service starts detached, answers, and stops
[ "$(run chat --list)" = "No chat sessions." ] || fail "chat --list did not start the sessions service and answer"
[ -S "$HOME_DIR/sessions/state/sessions.sock" ] || fail "no sessions socket after chat --list"
[ "$(run chat --stop)" = "Sessions service stopped" ] || fail "chat --stop did not stop the sessions service"

# the engine starts detached, polls the stand-in gh, answers on its socket, and stops
run start --config "$HOME_DIR/engine.json" >/dev/null || fail "carrier start failed: $(cat "$HOME_DIR/engine/logs/start.log" 2>/dev/null)"
run status | grep -q "watching 1 repo" || fail "carrier status does not show the watched repo"
[ "$(run stop)" = "Carrier stopped" ] || fail "carrier stop did not stop the engine"

# the page is inside the executable, with its script
# not through `run`: $! has to be the executable, to end it
env -i HOME="$WORK/home-os" PATH="$BARE_PATH" CARRIER_HOME="$HOME_DIR" "$CARRIER" web --port 47799 >"$WORK/web.log" 2>&1 &
WEB=$!
PAGE=""
for _ in $(seq 40); do PAGE="$(curl -fs http://127.0.0.1:47799/ || true)"; [ -n "$PAGE" ] && break; sleep 0.25; done
SCRIPT="$(printf '%s' "$PAGE" | sed -n 's/.*src="\([^"]*\.js\)".*/\1/p')"
[ -n "$SCRIPT" ] || fail "carrier web serves no page: $(sed 's/code=.*/code=.../' "$WORK/web.log")"
curl -fs -o /dev/null "http://127.0.0.1:47799$SCRIPT" || fail "carrier web does not serve $SCRIPT"
kill -TERM "$WEB"; wait "$WEB" || fail "carrier web did not end well"
echo "ok: the executable matches Node on --version, --help and schema, and its sessions service and engine start, answer and stop, and carrier web serves its page, with no Node on PATH" >&2
