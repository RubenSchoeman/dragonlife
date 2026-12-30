#!/usr/bin/env python3
"""Each second, what process <pid> uses: CSV on stdout (for perf_heavy.sh).
main = share of a processor core of its main thread, busiest = its busiest
other thread, all = every thread together (100 = one core); the graphics card
from nvidia-smi (empty without one)."""
import os
import subprocess
import sys
import time

PID = int(sys.argv[1])
TICK = os.sysconf("SC_CLK_TCK")


def times() -> dict:
    out = {}
    try:
        tids = os.listdir(f"/proc/{PID}/task")
    except OSError:
        return out
    for tid in tids:
        try:
            with open(f"/proc/{PID}/task/{tid}/stat") as f:
                rest = f.read().rsplit(")", 1)[1].split()
            out[tid] = int(rest[11]) + int(rest[12])
        except OSError:
            pass
    return out


def card() -> str:
    try:
        return subprocess.run(["nvidia-smi", "--query-gpu=utilization.gpu,clocks.gr,power.draw,memory.used",
                               "--format=csv,noheader,nounits"], capture_output=True, text=True, timeout=5).stdout.strip().replace(" ", "")
    except (OSError, subprocess.TimeoutExpired):
        return ",,,"


print("time,main,busiest,all,gpu_percent,gpu_mhz,gpu_watt,gpu_mb", flush=True)
before, t0 = times(), time.time()
while True:
    time.sleep(1.0)
    now, t1 = times(), time.time()
    if not now:
        break
    share = {k: 100.0 * (v - before.get(k, 0)) / TICK / (t1 - t0) for k, v in now.items()}
    main = share.pop(str(PID), 0.0)
    print(f"{time.strftime('%H:%M:%S')},{main:.0f},{max(share.values(), default=0):.0f},{main + sum(share.values()):.0f},{card()}", flush=True)
    before, t0 = now, t1
