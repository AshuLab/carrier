#!/bin/sh
# The figures of ../textkit-2-one-message.md: three runs of each way of building 5,000 messages, and of a streamed update at two sizes. Needs no window; each run is its own process.
cd "$(dirname "$0")" && swift build -c release -q || exit 1
B=.build/release/SpikeTextKit2
echo "load average: $(uptime | sed 's/.*load averages*: //')"
for run in 1 2 3; do
  for kind in today views shared; do HEIGHTS=${TMPDIR:-/tmp}/spike-heights $B bench $kind 5000; done
done
for kind in today today-tail views tail; do
  for chars in 2000 64000; do $B bench stream $kind $chars; done
done
