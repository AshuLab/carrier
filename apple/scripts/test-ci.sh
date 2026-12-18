#!/bin/bash
# Runs the Apple package's `swift test` with a watchdog: if the tests are still running after $1 seconds (default 420), prints where every thread of the
# test process is stuck (`sample`), kills it and fails, so a hang names its test instead of burning the job's whole timeout.
# The same watchdog as macos/scripts/test-ci.sh, which runs the app's tests (that one also fetches libghostty-vt and places Sparkle, which this package has no use for); change one, change the other.
# The compile comes first and is not timed (the job's timeout covers it).
set -uo pipefail
cd "$(dirname "$0")/.."
LIMIT="${1:-420}"
swift build --build-tests --build-system swiftbuild || exit $?
swift test --build-system swiftbuild &
PID=$!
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
