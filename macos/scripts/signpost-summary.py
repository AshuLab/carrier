#!/usr/bin/env python3
"""Reads the signposts of one app out of an `xctrace` recording (os_signpost instrument) and prints them as plain text.

  signpost-summary.py <trace> [--process "Carrier Dev"] [--from "session open" | --after "session open"]

Without --from: one line per interval name with its count and the total, median, 95th percentile and longest time in ms, then the events (name and count).
With --after NAME: the same, of what starts after the end of the first interval called NAME (what happens once a session is open: the rounds that follow).
With --from NAME: the timeline of the first interval called NAME, every interval and event of the process that starts inside it, in order, with the
offset from its start, the duration and the message. Nothing leaves the machine and no message holds what a session says (see Signposts.swift).
"""
import statistics
import subprocess
import sys
import xml.etree.ElementTree as ET


def export(trace, schema):
    out = subprocess.run(["xcrun", "xctrace", "export", "--input", trace, "--xpath", f'/trace-toc/run/data/table[@schema="{schema}"]'], capture_output=True, check=True)
    return ET.fromstring(out.stdout)


def rows(root):
    """Each row as its cells' `fmt`, a `ref` cell being the `fmt` of the cell it points at."""
    known = {}
    for row in root.iter("row"):
        for any_cell in row.iter():
            if "id" in any_cell.attrib:
                known[any_cell.attrib["id"]] = any_cell
        cells = []
        for cell in row:
            target = known.get(cell.attrib["ref"], cell) if "ref" in cell.attrib else cell
            cells.append((target.attrib.get("fmt", ""), target.text or ""))
        yield cells


def main():
    args = sys.argv[1:]
    trace = args[0]
    process = args[args.index("--process") + 1] if "--process" in args else "Carrier"
    origin = args[args.index("--from") + 1] if "--from" in args else None
    after = args[args.index("--after") + 1] if "--after" in args else None
    intervals = []  # (start ns, duration ns, category, name, message)
    for cells in rows(export(trace, "OSSignpostIntervals")):
        if process not in cells[7][0] or cells[5][0].startswith("dev.ashulab.carrier") is False:
            continue
        intervals.append((int(cells[0][1]), int(cells[1][1]), cells[4][0], cells[3][0], cells[12][0] or cells[11][0]))
    events = []  # (time ns, category, name, message)
    for cells in rows(export(trace, "os-signpost")):
        # time, thread, process, event type, scope, identifier, name, format, backtrace, subsystem, category, message
        if cells[3][0] != "Event" or process not in cells[2][0] or cells[9][0].startswith("dev.ashulab.carrier") is False:
            continue
        events.append((int(cells[0][1]), cells[10][0], cells[6][0], cells[11][0]))
    if after is not None:
        first = next(i for i in sorted(intervals) if i[3] == after)
        limit = first[0] + first[1]
        intervals = [i for i in intervals if i[0] > limit]
        events = [e for e in events if e[0] > limit]
    if origin is None:
        by_name = {}
        for _, duration, category, name, _ in intervals:
            by_name.setdefault((category, name), []).append(duration / 1e6)
        for (category, name), times in sorted(by_name.items()):
            times.sort()
            p95 = times[min(len(times) - 1, int(0.95 * len(times)))]
            print(f"{category:7} {name:24} n={len(times):5}  total {sum(times):9.1f}  median {statistics.median(times):8.2f}  p95 {p95:8.2f}  max {times[-1]:8.2f}  ms")
        counts = {}
        for _, category, name, _ in events:
            counts[(category, name)] = counts.get((category, name), 0) + 1
        for (category, name), n in sorted(counts.items()):
            print(f"{category:7} {name:24} n={n:5}  (event)")
        return
    start, length, *_ = next(i for i in sorted(intervals) if i[3] == origin)
    end = start + length
    lines = [(s, d, c, n, m) for s, d, c, n, m in intervals if start <= s <= end and n != origin] + [(t, 0, c, n, m) for t, c, n, m in events if start <= t <= end]
    print(f"{origin}: {length / 1e6:.1f} ms")
    for s, d, c, n, m in sorted(lines):
        print(f"  +{(s - start) / 1e6:8.1f}  {d / 1e6:8.2f} ms  {c:7} {n:24} {m}")


main()
