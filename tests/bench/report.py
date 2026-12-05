#!/usr/bin/env python3
"""Summarise benchmark logs (logs/bench-<label>-<ts>.txt) as a Markdown table: one column per label (median of runs).
Usage: python3 -I tests/bench/report.py logs/bench-*.txt > docs/BENCHMARK-table.md"""
import re, sys, statistics, collections

ORDER = ["cold_start_to_api", "warm_start_to_api", "api_connect", "part_open", "part_rebuild_avg", "part_fps",
         "asm100_open", "asm100_rebuild", "asm100_fps", "sldworks_rss", "idle_cpu"]
better_low = {"part_fps": False, "asm100_fps": False}
runs = collections.defaultdict(lambda: collections.defaultdict(list)); units = {}; labels = []
for path in sys.argv[1:]:
    text = open(path, encoding="utf-8", errors="replace").read()
    m = re.search(r"label=(\S+)", text)
    if not m: continue
    label = re.sub(r"-run\d+$", "", m.group(1))
    if label not in labels: labels.append(label)
    for name, val, unit in re.findall(r"METRIC (\S+) ([0-9.]+) (\S+)", text):
        runs[label][name].append(float(val)); units[name] = unit
print("| Metric | " + " | ".join(labels) + " |")
print("|---|" + "---|" * len(labels))
for name in ORDER:
    if name not in units: continue
    cells = []
    for l in labels:
        v = runs[l].get(name)
        cells.append(f"{statistics.median(v):.1f} {units[name]}" + (f" (n={len(v)})" if len(v) > 1 else "") if v else "—")
    print(f"| {name} | " + " | ".join(cells) + " |")
