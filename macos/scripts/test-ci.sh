#!/bin/bash
# Runs `swift test` with a watchdog: if the tests are still running after $1 seconds (default 420), prints where every thread of the
# test process is stuck (`sample`), kills it and fails, so a hang names its test instead of burning the job's whole timeout.
# The compile comes first and is not timed (the job's timeout covers it): a cold build is minutes, and a watchdog that counted it would kill a slow compile as if it were a hang.
set -uo pipefail
cd "$(dirname "$0")/.."
LIMIT="${1:-420}"
# libghostty-vt is not in git: this downloads it (sha256 checked) and does nothing when it is already there, so a clean checkout builds
terminal/fetch-vt.sh || exit $?
swift build --build-tests --build-system swiftbuild || exit $?
# CarrierTests loads Sparkle.framework through an rpath into the products' PackageFrameworks, and Swift 6.3's swiftbuild leaves it out of there (6.4 does not):
# without it the bundle fails to load, XCTest runs 0 tests and the job fails with every Swift Testing test green.
BIN="$(swift build --build-system swiftbuild --show-bin-path)"
[ -d "$BIN/PackageFrameworks/Sparkle.framework" ] || {
  mkdir -p "$BIN/PackageFrameworks" && ditto .build/artifacts/sparkle/Sparkle/Sparkle.xcframework/macos-arm64_x86_64/Sparkle.framework "$BIN/PackageFrameworks/Sparkle.framework"
} || exit $?
swift test --build-system swiftbuild &
PID=$!
# some tests move with the display's frames: it is woken, and kept awake while the tests run
caffeinate -u -d -w "$PID" &
for ((i = 0; i < LIMIT; i++)); do
  kill -0 "$PID" 2>/dev/null || { wait "$PID"; exit $?; }
  sleep 1
done
echo "test-ci: swift test is still running after ${LIMIT}s, sampling it"
for P in $(pgrep -f "swiftpm-testing|xctest"); do
  echo "=== sample of $P ($(ps -o command= -p "$P" | cut -c1-120))"
  SAMPLE_FILE="$(mktemp)"
  sample "$P" 5 -file "$SAMPLE_FILE" >/dev/null 2>&1 && cat "$SAMPLE_FILE"
  rm -f "$SAMPLE_FILE"
done
pkill -P "$PID" 2>/dev/null; kill "$PID" 2>/dev/null
exit 1
