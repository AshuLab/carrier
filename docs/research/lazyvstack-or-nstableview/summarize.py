#!/usr/bin/env python3
"""Reads results.txt (bench.sh) and prints the medians the document's tables hold."""
import re, sys, statistics as st
from collections import defaultdict
rows = []
for line in open(sys.argv[1] if len(sys.argv) > 1 else "results.txt"):
    if not line.startswith("RESULT"): continue
    d = dict(kv.split("=", 1) for kv in line.split()[1:] if "=" in kv)
    rows.append(d)
def num(x):
    try: return float(x)
    except: return None
def cfg(d):
    return (d["list"], "lazy" if d["lazy"] == "1" else "vstack", "scrolls%s" % d["scrolls"], "remember" if d["remember"] == "1" else "-", "win%s" % d["window"], d["comp"])
groups = defaultdict(list)
for d in rows: groups[(d["scenario"], d["rows"], d["profile"] if d["scenario"] != "open" else d["profile"]) + cfg(d)].append(d)
print("OPEN: scenario rows profile list stack scrolls remember window | runs, end in place (runs), endFirst median, endStable median, busy median, out-after-first max, realized, footprint, finalGap")
for k, v in sorted(groups.items()):
    if k[0] != "open": continue
    ok = [d for d in v if num(d["endFirstMs"]) is not None and num(d["endFirstMs"]) >= 0]
    def med(f, items): 
        xs = [num(d[f]) for d in items if num(d[f]) is not None]; return round(st.median(xs), 1) if xs else None
    print(k[1:], "| n=%d ok=%d" % (len(v), len(ok)), "first", med("endFirstMs", ok), "stable", med("endStableMs", ok), "busy", med("busyToStableMs", v), "out", max(int(d["outAfterFirst"]) for d in v), "realized", med("realized", v), "MB", med("footprintMB", v), "gap", [num(d["finalGap"]) for d in v if num(d["finalGap"]) != 0] or 0)
print()
print("STREAM / SCROLLUP / MEASURE / AX raw")
for d in rows:
    if d["scenario"] != "open":
        keep = {k: v for k, v in d.items() if k not in ("profile", "seed", "lazy", "anchor", "remember", "scrolls", "rows") or k == "rows"}
        print(" ".join("%s=%s" % kv for kv in keep.items()))
