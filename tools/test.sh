#!/usr/bin/env bash
# Runs all GUT unit and integration tests headless.
#
# With no arguments the test scripts are split over TEST_SHARDS Godot
# processes running side by side (default 4; TEST_SHARDS=1 runs one process
# as before). Shards are balanced by each script's time in the last run
# (out/unit_test_times.tsv, each script's wall time; file size when a script has no time yet), each
# has its own user:// (XDG_DATA_HOME), and one merged "Passing Tests N" /
# "Failing Tests M" summary is printed. Exit 1 if any shard fails; that
# shard's output is printed.
#
# Extra args go to GUT in one process, unchanged
# (e.g. tools/test.sh -gselect=test_cmdline).
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
shopt -s extglob
ensure_import

SHARDS="${TEST_SHARDS:-4}"
if (($# > 0)) || ((SHARDS <= 1)); then
	exec "$GODOT" --headless --path "$ROOT" -s addons/gut/gut_cmdln.gd -gconfig=res://.gutconfig.json "$@"
fi

DIR="$OUT/test_shards"
TIMES="$OUT/unit_test_times.tsv"
rm -rf "$DIR"
mkdir -p "$DIR"

# Every test script (the dirs in .gutconfig.json, with subdirs), weighted.
mapfile -t scripts < <(cd "$ROOT" && find tests/unit tests/integration -name 'test_*.gd' 2>/dev/null | sort)
if ((${#scripts[@]} == 0)); then
	echo "No test scripts found." >&2
	exit 1
fi
# "<weight> <script>" lines, heaviest first; then longest-processing-time
# first: each script goes to the shard with the least weight so far.
assign="$(
	for s in "${scripts[@]}"; do
		w=""
		[[ -f "$TIMES" ]] && w="$(awk -v s="$s" '$2 == s { print $1; exit }' "$TIMES")"
		# No time yet: about 1 ms a 100 bytes (seen 2026-12-29).
		[[ -z "$w" ]] && w="$(awk -v b="$(stat -c %s "$ROOT/$s")" 'BEGIN { printf "%.4f", b / 100000.0 }')"
		echo "$w $s"
	done | sort -k1,1 -g -r | awk -v n="$SHARDS" '
		BEGIN { for (i = 0; i < n; i++) load[i] = 0 }
		{
			best = 0
			for (i = 1; i < n; i++) if (load[i] < load[best]) best = i
			load[best] += $1 + 0.002
			print best, $2
		}'
)"

# One shard: GUT's output to output.txt, and each script's wall time (from
# its heading to the next one's, so before_all counts) to times.tsv.
run_shard() {
	local i="$1" code
	XDG_DATA_HOME="$DIR/$i/xdg" "$GODOT" --headless --path "$ROOT" -s addons/gut/gut_cmdln.gd \
		-gconfig="$DIR/$i/gutconfig.json" 2>&1 | {
		local line plain script="" since=""
		while IFS= read -r line; do
			printf '%s\n' "$line"
			plain="${line//$'\e'\[*([0-9;])m/}"
			if [[ "$plain" == res://tests/*.gd || "$plain" == "Time "* ]]; then
				[[ -n "$script" ]] && echo "$since $EPOCHREALTIME $script" >>"$DIR/$i/stamps"
				script=""
				[[ "$plain" == res://* ]] && script="${plain#res://}" && since="$EPOCHREALTIME"
			fi
		done
	} >"$DIR/$i/output.txt"
	code=${PIPESTATUS[0]}
	awk '{ printf "%.4f %s\n", $2 - $1, $3 }' "$DIR/$i/stamps" >"$DIR/$i/times.tsv" 2>/dev/null || true
	return "$code"
}

pids=()
for ((i = 0; i < SHARDS; i++)); do
	list="$(awk -v i="$i" '$1 == i { printf "%s\"res://%s\"", (n++ ? ", " : ""), $2 }' <<<"$assign")"
	[[ -z "$list" ]] && continue
	mkdir -p "$DIR/$i/xdg"
	cat >"$DIR/$i/gutconfig.json" <<-EOF
		{
		  "dirs": [],
		  "tests": [$list],
		  "should_exit": true,
		  "log_level": 1
		}
	EOF
	run_shard "$i" &
	pids[i]=$!
done

passing=0
failing=0
bad=()
for i in "${!pids[@]}"; do
	code=0
	wait "${pids[i]}" || code=$?
	log="$DIR/$i/output.txt"
	p="$(sed 's/\x1b\[[0-9;]*m//g' "$log" | awk '/^Passing Tests/ { print $3 }' | tail -1)"
	f="$(sed 's/\x1b\[[0-9;]*m//g' "$log" | awk '/^Failing Tests/ { print $3 }' | tail -1)"
	passing=$((passing + ${p:-0}))
	failing=$((failing + ${f:-0}))
	# A shard that ended badly or printed no summary (crash, parse error) fails.
	if ((code != 0)) || [[ -z "$p" && -z "$f" ]] || ((${f:-0} > 0)); then
		bad+=("$i")
	fi
done

# Keep each script's time for the next run's balancing.
cat "$DIR"/*/times.tsv >"$TIMES.new" 2>/dev/null || true
if [[ -s "$TIMES.new" ]]; then mv "$TIMES.new" "$TIMES"; else rm -f "$TIMES.new"; fi

for i in "${bad[@]}"; do
	echo "==== shard $i failed: $DIR/$i/output.txt ===="
	cat "$DIR/$i/output.txt"
done
echo "Shards           $SHARDS (out/test_shards/<n>/output.txt)"
echo "Passing Tests    $passing"
((failing > 0)) && echo "Failing Tests    $failing"
if ((${#bad[@]} > 0)); then
	echo "---- ${#bad[@]} shard(s) failed ----"
	exit 1
fi
echo "---- All tests passed! ----"
