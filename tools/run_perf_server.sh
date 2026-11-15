#!/usr/bin/env bash
# Performance pass: the dedicated server's tick with players spread out.
# One headless dedicated server and PERF_BOTS (default 4) headless bot
# clients, one of each species, run tests/multiplayer/perf.gd. The bots run
# at a low priority so they disturb the server's measured tick less.
# Results: out/perf_server/perf.json (+ log.txt), out/perf_bot<n>/.
# Exit code 0 only if all pass.
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
ensure_import
PORT="${PERF_PORT:-24557}"
BOTS="${PERF_BOTS:-4}"
export PERF_BOTS="$BOTS"
SCENARIO="--scenario=tests/multiplayer/perf"
SPECIES=(fire water ice earth)
rm -rf "$OUT/perf_server"
mkdir -p "$OUT/perf_server"
"$GODOT" --headless --path "$ROOT" -- $SCENARIO --out="$OUT/perf_server" --server="$PORT" --seed=1 --nosave >"$OUT/perf_server/log.txt" 2>&1 &
pids=("server:$!")
sleep 1
for ((i = 1; i <= BOTS; i++)); do
	dir="$OUT/perf_bot$i"
	rm -rf "$dir"
	mkdir -p "$dir"
	nice -n 15 "$GODOT" --headless --path "$ROOT" -- $SCENARIO --out="$dir" --connect="127.0.0.1:$PORT" --name="Bot$i" \
		--dragon="${SPECIES[$(((i - 1) % 4))]}" >"$dir/log.txt" 2>&1 &
	pids+=("bot$i:$!")
done
rc=0
for pair in "${pids[@]}"; do
	role="${pair%%:*}"
	if wait "${pair#*:}"; then
		echo "[perf] $role PASS"
	else
		echo "[perf] $role FAIL (see its log.txt)"
		rc=1
	fi
done
grep -q '"passed": true' "$OUT/perf_server/perf.json" 2>/dev/null || rc=1
grep -A40 '^\[perf\] server' "$OUT/perf_server/log.txt" | grep -E 'perf|ms/s|measured' || true
exit $rc
