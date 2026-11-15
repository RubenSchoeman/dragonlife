#!/usr/bin/env bash
# Runs the unit tests, every scenario and the multiplayer test headless. Exit code 0 only if all pass.
# Prints how long each part took, the slowest parts and the total; each run's times are added to
# out/check_times.csv (one line per part, plus a "total" line).
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

now() { date +%s.%N; }
since() { awk -v a="$1" -v b="$(now)" 'BEGIN { printf "%.1f", b - a }'; }
run_id="$(date '+%Y-%m-%d %H:%M:%S')"
times=()
# Records how long part `$1` took since `$2`, prints it after the part's own lines.
took() {
	local secs
	secs="$(since "$2")"
	times+=("$secs $1")
	echo "  ($1: ${secs} s)"
	echo "$run_id,$1,$secs" >>"$OUT/check_times.csv"
}

start_all="$(now)"
t="$(now)"
ensure_import
took import "$t"
failed=()
t="$(now)"
"$ROOT/tools/test.sh" >"$OUT/unit_tests.txt" 2>&1 || failed+=("unit tests (see out/unit_tests.txt)")
grep -E "Passing Tests|Failing Tests" "$OUT/unit_tests.txt" || true
took unit_tests "$t"
for file in "$ROOT"/tests/scenarios/*.gd; do
	name="$(basename "$file" .gd)"
	t="$(now)"
	"$ROOT/tools/run_scenario.sh" "$name" 2>&1 | grep -E "^\[scenario\] (PASS|FAIL)" || true
	grep -q '"passed": true' "$OUT/$name.json" 2>/dev/null || failed+=("scenario $name")
	took "$name" "$t"
done
t="$(now)"
"$ROOT/tools/run_mp_test.sh" >"$OUT/mp_test.txt" 2>&1 || failed+=("multiplayer test (see out/mp_test.txt)")
grep -E "^\[mp\]" "$OUT/mp_test.txt" || true
took mp_test "$t"

total="$(since "$start_all")"
echo "$run_id,total,$total" >>"$OUT/check_times.csv"
echo
echo "Slowest parts:"
printf '%s\n' "${times[@]}" | sort -rn | head -10 | awk '{ printf "  %7.1f s  %s\n", $1, $2 }'
awk -v t="$total" 'BEGIN { printf "Total: %.1f s (%dm %02ds); times kept in out/check_times.csv\n", t, t / 60, t % 60 }'

if ((${#failed[@]})); then
	printf 'FAILED: %s\n' "${failed[@]}"
	exit 1
fi
echo "All checks passed."
