#!/bin/bash
# Does the end stay in place, whatever the rows are? 14 sets of rows of every length (seeds 1 to 13 and 42, 2,860 rows), each opened by the recipe named, in its own process.
# "End in place" is the last row made and the bottom of the content at the bottom of the view, as `endStableMs` of the `open` scenario says it (-1 is never).
# Writes sweeps.txt; takes about 12 minutes.
cd "$(dirname "$0")" && swift build -c release -q || exit 1
B=.build/release/SpikeList
OUT=${1:-sweeps.txt}
: > "$OUT"
sweep() { # list, window, extra arguments...
  local list=$1 window=$2; shift 2
  local ok=0 n=0 fails="" times=""
  for s in 1 2 3 4 5 6 7 8 9 10 11 12 13 42; do
    local e
    e=$(timeout 60 $B --list $list --scenario open --rows 2860 --profile varied --seed $s --window $window "$@" | grep RESULT | sed 's/.*endStableMs=\([-0-9.]*\).*/\1/'); n=$((n+1))
    if [ "${e%%.*}" -ge 0 ] 2>/dev/null; then ok=$((ok+1)); times="$times $e"; else fails="$fails $s"; fi
  done
  echo "$list window=$window $*: end in place $ok of $n, failed seeds:${fails:- none}, ms:$times" >> "$OUT"
}
for w in 100 0; do
  sweep swiftui $w --anchor 1 --scrolls 0   # defaultScrollAnchor(.bottom) alone
  sweep swiftui $w --anchor 1 --scrolls 3   # what the app does today: the anchor and three scrolls to the end
  sweep swiftui $w --anchor 0 --scrolls 1   # explicit scroll to the end only
  sweep swiftui $w --anchor 0 --scrolls 3
  sweep swiftui $w --comp id --start 1 --anchor 0   # scrollPosition(id: last, anchor: .bottom)
  sweep swiftui $w --comp id --start 1 --anchor 1
  sweep appkit $w
done
for w in 20 30 50; do sweep swiftui $w --lazy 0; done   # a plain VStack of the last rows
echo "# done: $(date), load average $(uptime | sed 's/.*load averages*: //')" >> "$OUT"
