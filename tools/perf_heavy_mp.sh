#!/usr/bin/env bash
# Multiplayer at the highest video options (docs/PERFORMANCE.md): a 1920x1080
# window that hosts (or joins a dedicated server) and PERF_BOTS (default 3)
# headless players, all on this computer (the bots at a low priority).
#   tools/perf_heavy_mp.sh <label> host|client [--spread=60|1500] [heavy.gd options]
# Results: out/perf/<label>/heavy_mp.json, log.txt, usage.csv.
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
LABEL="${1:?usage: perf_heavy_mp.sh <label> host|client [options]}"; ROLE="${2:?host or client}"; shift 2
if pgrep -f "$(basename "$GODOT") .*--path" >/dev/null || pgrep -x DragonLife >/dev/null; then
	echo "Another game or test is running: a measurement now would mean nothing." >&2
	exit 3
fi
ensure_import
python3 "$ROOT/tools/perf_usage.py" --cool  # a pause between runs, so the computer never stays hot
export PERF_BOTS="${PERF_BOTS:-3}"
PORT="${PERF_PORT:-24559}"
DIR="$OUT/perf/$LABEL"
rm -rf "$DIR"; mkdir -p "$DIR" "$OUT/perf/userdata"
export XDG_DATA_HOME="$OUT/perf/userdata"
GAME=(--scenario=tests/perf/heavy_mp --nosave --seed="${PERF_SEED:-235925812}" --start=adult "$@")
pids=()
trap 'kill "${pids[@]}" 2>/dev/null || true' EXIT
if [[ "$ROLE" == client ]]; then
	mkdir -p "$DIR/server"
	"$GODOT" --headless --path "$ROOT" -- "${GAME[@]}" --server="$PORT" --out="$DIR/server" >"$DIR/server/log.txt" 2>&1 &
	pids+=($!)
	JOIN=(--connect="127.0.0.1:$PORT" --name=Window)
	sleep 4
else
	JOIN=(--host="$PORT" --name=Window)
fi
"$GODOT" --path "$ROOT" --windowed --resolution 1920x1080 --audio-driver Dummy -- "${GAME[@]}" "${JOIN[@]}" --measure --out="$DIR" >"$DIR/log.txt" 2>&1 &
PID=$!; pids+=($PID)
python3 "$ROOT/tools/perf_usage.py" "$PID" >"$DIR/usage.csv" 2>"$DIR/guard.txt" &
sleep 6
SPECIES=(water ice earth fire)
for ((i = 1; i <= PERF_BOTS; i++)); do
	mkdir -p "$DIR/bot$i"
	nice -n 15 "$GODOT" --headless --path "$ROOT" -- "${GAME[@]}" --connect="127.0.0.1:$PORT" --name="Bot$i" \
		--dragon="${SPECIES[$(((i - 1) % 4))]}" --out="$DIR/bot$i" >"$DIR/bot$i/log.txt" 2>&1 &
	pids+=($!)
done
rc=0; wait $PID || rc=$?
sleep 2
cat "$DIR/guard.txt"
grep -E '^\[perf\]|FAIL|SCRIPT ERROR|PASS' "$DIR/log.txt" || true
exit $rc
