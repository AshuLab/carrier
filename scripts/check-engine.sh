#!/bin/bash
# Builds the engine for this machine with build-engine.sh and proves it runs with a bare PATH and a Node, and holds only what it should.
# Usage: scripts/check-engine.sh
# It runs the engine with PATH=/usr/bin:/bin plus the folder of the first node on PATH, and again with the newest Node 22 of ~/.nvm when there is one.
# Everything happens in scratch folders under /tmp with their own CARRIER_HOME (never ~/.carrier); the only processes stopped are the sessions services these runs started, by the PID in their own folder.
# CARRIER_REUSE_DIST=1 is passed to build-engine.sh as it is.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd -P)"
ROOT="$(dirname "$HERE")"
# the engine folder, a measured budget in KB: 81 MB at 0.30.0 (production dependencies, one better-sqlite3 prebuild); a leaked `claude` binary alone is 393 MB
BUDGET_KB=95000
case "$(uname -s)" in Darwin) PLATFORM=darwin ;; Linux) PLATFORM=linux ;; *) echo "error: no engine for $(uname -s)" >&2; exit 1 ;; esac
case "$(uname -m)" in arm64|aarch64) ARCH=arm64 ;; x86_64) ARCH=x64 ;; *) echo "error: no engine for $(uname -m)" >&2; exit 1 ;; esac
# a short path: a Unix socket path is limited to about 100 bytes
WORK="$(mktemp -d /tmp/carrier-check.XXXXXX)"
HOMES=()
cleanup() {
  local home pid
  for home in ${HOMES[@]+"${HOMES[@]}"}; do
    # chat --stop ends the service; a PID still in its lock file after a failed run is one this script started
    for pid in $(cat "$home/sessions/state/carrier.lock" 2>/dev/null | grep -E '^[0-9]+$' || true); do
      kill -0 "$pid" 2>/dev/null && kill "$pid" 2>/dev/null || true
    done
  done
  rm -rf "$WORK"
}
trap cleanup EXIT
fail() { echo "FAIL: $*" >&2; exit 1; }

ENGINE="$WORK/engine"
"$HERE/build-engine.sh" --platform "$PLATFORM" --arch "$ARCH" --out "$ENGINE"
WANT="$(node -p "require('$ROOT/package.json').version")"
[ "$(cat "$ENGINE/VERSION")" = "$WANT" ] || fail "VERSION is $(cat "$ENGINE/VERSION"), package.json says $WANT"

# what must not be inside
if [ -n "$(find "$ENGINE" -name 'claude-agent-sdk-*')" ]; then fail "a platform package of the claude-agent-sdk is inside"; fi
prebuilds="$(ls "$ENGINE/node_modules/better-sqlite3/prebuilds")"
[ "$prebuilds" = "$PLATFORM-$ARCH.node" ] || fail "better-sqlite3 prebuilds are '$prebuilds', want only $PLATFORM-$ARCH.node"
[ ! -e "$ENGINE/node_modules/better-sqlite3/deps" ] && [ ! -e "$ENGINE/node_modules/better-sqlite3/src" ] || fail "better-sqlite3 still holds deps/ or src/"
[ -z "$(find "$ENGINE" -type l)" ] || fail "symlinks inside the engine folder"
for f in package.json LICENSE VERSION dist/terminal/cli/main.js dist/storage/migrations dist/sessions/migrations; do [ -e "$ENGINE/$f" ] || fail "$f is missing"; done
KB="$(du -sk "$ENGINE" | cut -f1)"
echo "size: $((KB / 1024)) MB (budget $((BUDGET_KB / 1024)) MB)"
[ "$KB" -le "$BUDGET_KB" ] || fail "the engine is $KB KB, over its budget of $BUDGET_KB KB"

# the engine runs with a bare PATH, from another folder than its own: migrations are found next to the code, not in the cwd
run_with() {
  local node="$1" label home out
  label="$("$node" -v)"
  home="$(mktemp -d "$WORK/home.XXXXXX")"
  HOMES+=("$home")
  local bare="/usr/bin:/bin:$(dirname "$node")"
  cd "$WORK"
  out="$(PATH="$bare" node "$ENGINE/dist/terminal/cli/main.js" --version)"
  [ "$out" = "$WANT" ] || fail "[$label] --version printed '$out', want $WANT"
  PATH="$bare" CARRIER_HOME="$home" node "$ENGINE/dist/terminal/cli/main.js" chat --list > "$WORK/list.out" 2>&1 || { cat "$WORK/list.out" >&2; fail "[$label] chat --list failed"; }
  [ -f "$home/sessions/state/sessions.db" ] || fail "[$label] chat --list did not create sessions/state/sessions.db"
  PATH="$bare" CARRIER_HOME="$home" node "$ENGINE/dist/terminal/cli/main.js" chat --stop > /dev/null || fail "[$label] chat --stop failed"
  # the engine's own database, which the sessions service does not open
  PATH="$bare" node --input-type=module -e "
    const { openDatabase } = await import(process.argv[1] + '/dist/storage/db.js');
    const db = openDatabase(process.argv[2]);
    if (db.\$client.prepare(\"select count(*) as n from sqlite_master where type = 'table'\").get().n < 1) process.exit(1);
  " "$ENGINE" "$home/engine.db" || fail "[$label] the engine's migrations were not found or did not run"
  echo "ok: node $label"
}
NODE="$(command -v node)" || fail "no node on PATH"
run_with "$NODE"
for v22 in "$HOME"/.nvm/versions/node/v22*; do
  [ -x "$v22/bin/node" ] && NODE22="$v22/bin/node"
done
if [ -n "${NODE22:-}" ] && [ "$("$NODE22" -v)" != "$("$NODE" -v)" ]; then run_with "$NODE22"; else echo "skip: no Node 22 under ~/.nvm"; fi
echo "engine ok"
