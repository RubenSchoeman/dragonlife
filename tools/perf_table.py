#!/usr/bin/env python3
"""Prints runs of tools/perf_heavy.sh side by side: tools/perf_table.py <label...> [--parts]"""
import json
import pathlib
import sys

OUT = pathlib.Path(__file__).resolve().parent.parent / "out" / "perf"
COLS = ["avg_ms", "p50_ms", "p99_ms", "worst_ms", "over_16_7_per_s", "avg_scripts", "avg_native", "avg_deferred",
        "avg_draw", "avg_physics", "avg_gpu", "draw_calls"]
labels = [a for a in sys.argv[1:] if not a.startswith("--")]
print(f"{'situation':12} {'run':16}" + "".join(f"{c.replace('avg_', '').replace('_ms', '').replace('over_16_7_per_s', '>16.7/s'):>10}" for c in COLS))
runs = {}
for label in labels:
    runs[label] = json.loads(next((OUT / label).glob("*.json")).read_text())["notes"]
for name in dict.fromkeys(k for r in runs.values() for k, v in r.items() if isinstance(v, dict) and "avg_ms" in v):
    for label in labels:
        s = runs[label].get(name)
        if not s:
            continue
        print(f"{name:12} {label:16}" + "".join(f"{s.get(c, 0):>10}" for c in COLS))
        if "--parts" in sys.argv:
            print("    slow frames: " + "  ".join(f"{k[5:]} {v}" for k, v in s.items() if k.startswith("slow_")))
            print("    parts (ms a second, worst call): " + "  ".join(f"{k} {v[0]}/{v[1]}" for k, v in
                  sorted(s["parts"].items(), key=lambda kv: -kv[1][0])))
