#!/bin/bash
# The figures of ../lazyvstack-or-nstableview.md. Needs a logged-in desktop (it opens a window of 1000 by 720 points that stays in front for each run, and the app
# that runs is its own process each time). Writes one line a run to results.txt, which the document's tables are read from. Takes about 20 minutes.
cd "$(dirname "$0")" && swift build -c release -q || exit 1
B=.build/release/SpikeList
OUT=${1:-results.txt}
: > "$OUT"
run() { timeout 150 $B "$@" 2>&1 | grep RESULT >> "$OUT" || echo "RESULT FAILED $*" >> "$OUT"; }
echo "# $(sysctl -n machdep.cpu.brand_string), macOS $(sw_vers -productVersion), $(date)" >> "$OUT"
echo "# load average at start: $(uptime | sed 's/.*load averages*: //')" >> "$OUT"

# opening: 2,000 rows are the long-transcript fixture's 3,500 events and 2,860 rows its 5,005 (the rows the app makes of them)
for rows in 2000 2860; do
  for data in "fixture 42" "varied 1" "varied 2" "varied 3"; do
    set -- $data; p=$1; s=$2
    run --list swiftui --scenario open --rows $rows --profile $p --seed $s
    run --list swiftui --scenario open --rows $rows --profile $p --seed $s --scrolls 3
    run --list swiftui --scenario open --rows $rows --profile $p --seed $s --remember 1
    run --list swiftui --scenario open --rows $rows --profile $p --seed $s --window 100
    run --list swiftui --scenario open --rows $rows --profile $p --seed $s --window 100 --remember 1
    run --list swiftui --scenario open --rows $rows --profile $p --seed $s --window 100 --lazy 0
    run --list appkit --scenario open --rows $rows --profile $p --seed $s
    run --list appkit --scenario open --rows $rows --profile $p --seed $s --window 100
  done
done
# does the end stay in place with every row in a lazy stack, whatever the rows are: ten more sets of rows of every length
for rows in 2000 2860; do
  for s in 4 5 6 7 8 9 10 11 12 13; do
    run --list swiftui --scenario open --rows $rows --profile varied --seed $s
    run --list swiftui --scenario open --rows $rows --profile varied --seed $s --window 100
  done
done
echo "# load average after opening: $(uptime | sed 's/.*load averages*: //')" >> "$OUT"

# a streamed message at the end
for rep in 1 2 3; do
  for w in 100 0; do
    run --list swiftui --scenario stream --rows 2860 --profile varied --seed 1 --window $w
    run --list swiftui --scenario stream --rows 2860 --profile varied --seed 1 --window $w --follow explicit
    run --list appkit --scenario stream --rows 2860 --profile varied --seed 1 --window $w
  done
done
echo "# load average after streaming: $(uptime | sed 's/.*load averages*: //')" >> "$OUT"

# scrolling up while older rows are put in front
for rep in 1 2; do
  for c in none app id; do run --list swiftui --scenario scrollup --rows 2860 --profile varied --seed 1 --window 100 --comp $c; done
  run --list appkit --scenario scrollup --rows 2860 --profile varied --seed 1 --window 100
done
echo "# load average after scrolling: $(uptime | sed 's/.*load averages*: //')" >> "$OUT"

# what it costs to know a height, and what the system sees
for p in fixture varied; do for rep in 1 2 3; do run --list appkit --scenario measure --rows 2860 --profile $p; done; done
for l in swiftui appkit; do for w in 100 0; do run --list $l --scenario ax --rows 2860 --profile varied --seed 1 --window $w; done; done
echo "# done: $(date)" >> "$OUT"
