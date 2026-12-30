#!/usr/bin/env python3
"""Each second, what process <pid> uses: CSV on stdout (for perf_heavy.sh).
main = share of a processor core of its main thread, busiest = its busiest
other thread, all = every thread together (100 = one core); the graphics card
from nvidia-smi (empty without one).

It also guards the computer: when the processor or the graphics card is over
its limit for HOT_SECONDS, or free memory is under MIN_FREE_MB, it stops the
game, writes why to stderr and exits with 4. `perf_usage.py --cool` only waits
until both are cool enough for the next run."""
import glob
import os
import signal
import subprocess
import sys
import time

CPU_LIMIT, GPU_LIMIT = 88.0, 82.0
CPU_COOL, GPU_COOL = 62.0, 60.0
HOT_SECONDS = 6
MIN_FREE_MB = 5000


def cpu_temp() -> float:
    for h in glob.glob("/sys/class/hwmon/hwmon*"):
        try:
            if open(h + "/name").read().strip() in ("k10temp", "coretemp"):
                return int(open(h + "/temp1_input").read()) / 1000.0
        except OSError:
            pass
    return 0.0


def free_mb() -> int:
    with open("/proc/meminfo") as f:
        return next(int(line.split()[1]) // 1024 for line in f if line.startswith("MemAvailable"))

PID = 0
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
        return subprocess.run(["nvidia-smi", "--query-gpu=utilization.gpu,clocks.gr,power.draw,memory.used,temperature.gpu",
                               "--format=csv,noheader,nounits"], capture_output=True, text=True, timeout=5).stdout.strip().replace(" ", "")
    except (OSError, subprocess.TimeoutExpired):
        return ",,,,"


def wait_cool() -> None:
    for _ in range(60):
        gpu = card().split(",")[-1]
        if cpu_temp() <= CPU_COOL and float(gpu or 0) <= GPU_COOL:
            return
        time.sleep(3.0)


if sys.argv[1] == "--cool":
    wait_cool()
    sys.exit(0)
PID = int(sys.argv[1])
print("time,main,busiest,all,gpu_percent,gpu_mhz,gpu_watt,gpu_mb,gpu_temp,cpu_temp,free_mb", flush=True)
before, t0, hot = times(), time.time(), 0
while True:
    time.sleep(1.0)
    now, t1 = times(), time.time()
    if not now:
        break
    share = {k: 100.0 * (v - before.get(k, 0)) / TICK / (t1 - t0) for k, v in now.items()}
    main = share.pop(str(PID), 0.0)
    gpu, cpu, free = card(), cpu_temp(), free_mb()
    print(f"{time.strftime('%H:%M:%S')},{main:.0f},{max(share.values(), default=0):.0f},{main + sum(share.values()):.0f},{gpu},{cpu:.0f},{free}", flush=True)
    before, t0 = now, t1
    hot = hot + 1 if cpu > CPU_LIMIT or float(gpu.split(",")[-1] or 0) > GPU_LIMIT else 0
    if hot >= HOT_SECONDS or free < MIN_FREE_MB:
        print(f"STOPPED by the guard: processor {cpu:.0f} C, graphics card {gpu.split(',')[-1]} C, {free} MB free", file=sys.stderr, flush=True)
        os.kill(PID, signal.SIGTERM)
        sys.exit(4)
