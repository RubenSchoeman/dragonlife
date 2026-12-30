#!/usr/bin/env bash
# Measures the heaviest situations at the highest video options, 1920x1080,
# real renderer (docs/PERFORMANCE.md). Opens a window; nobody should use the
# computer meanwhile.
#   tools/perf_heavy.sh <label> [--only=flight,storm] [--off=shadows] [--vsync] ...
# Results: out/perf/<label>/heavy.json, log.txt, and usage.csv (each second:
# processor share of the busiest thread and of all, graphics card use and clock).
# PERF_SCENARIO=stress runs tests/perf/stress.gd instead (how much the game can take).
# It keeps its own user folder (out/perf/userdata), so no save or option of
# the player's is read or written.
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
LABEL="${1:?usage: perf_heavy.sh <label> [scenario options]}"; shift
if pgrep -f "$(basename "$GODOT") .*--path" >/dev/null || pgrep -x DragonLife >/dev/null; then
	echo "Another game or test is running: a measurement now would mean nothing." >&2
	exit 3
fi
ensure_import
python3 "$ROOT/tools/perf_usage.py" --cool  # a pause between runs, so the computer never stays hot
DIR="$OUT/perf/$LABEL"
rm -rf "$DIR"; mkdir -p "$DIR" "$OUT/perf/userdata"
export XDG_DATA_HOME="$OUT/perf/userdata"
"$GODOT" --path "$ROOT" --windowed --resolution 1920x1080 --audio-driver Dummy -- --scenario="tests/perf/${PERF_SCENARIO:-heavy}" \
	--seed="${PERF_SEED:-235925812}" --nosave --out="$DIR" "$@" >"$DIR/log.txt" 2>&1 &
PID=$!
trap 'kill $PID 2>/dev/null || true' EXIT
python3 "$ROOT/tools/perf_usage.py" "$PID" >"$DIR/usage.csv" 2>"$DIR/guard.txt" &
rc=0; wait $PID || rc=$?
trap - EXIT
cat "$DIR/guard.txt"
grep -E '^\[perf\]|FAIL|SCRIPT ERROR|PASS' "$DIR/log.txt" || true
exit $rc
