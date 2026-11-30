#!/usr/bin/env bash
# Runs the unit tests, every scenario and the multiplayer test headless. Exit code 0 only if all pass.
# With scenario names (`tools/check.sh xp upgrade`) runs the unit tests and only those scenarios
# (no multiplayer test, unless `mp` is one of the names): the quick check after each task.
# `export` as a name builds the release and runs its smoke test (tools/export.sh).
# The full check (no names) is not routine: it is run only when asked for (see CONTRIBUTING.md,
# "When to ask for a full check"); it includes the export when the export templates are
# installed (tools/setup.sh --templates).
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

names=()
run_mp=1
run_export=1
if (($#)); then
	run_mp=0
	run_export=0
	for n in "$@"; do
		if [[ "$n" == "mp" ]]; then
			run_mp=1
		elif [[ "$n" == "export" ]]; then
			run_export=2
		elif [[ -f "$ROOT/tests/scenarios/$n.gd" ]]; then
			names+=("$n")
		else
			echo "No scenario '$n' (tests/scenarios/$n.gd)" >&2
			exit 2
		fi
	done
else
	for file in "$ROOT"/tests/scenarios/*.gd; do
		names+=("$(basename "$file" .gd)")
	done
fi

start_all="$(now)"
t="$(now)"
ensure_import
took import "$t"
failed=()
t="$(now)"
"$ROOT/tools/test.sh" >"$OUT/unit_tests.txt" 2>&1 || failed+=("unit tests (see out/unit_tests.txt)")
grep -E "Passing Tests|Failing Tests" "$OUT/unit_tests.txt" || true
took unit_tests "$t"
for name in "${names[@]}"; do
	t="$(now)"
	"$ROOT/tools/run_scenario.sh" "$name" 2>&1 | grep -E "^\[scenario\] (PASS|FAIL)" || true
	grep -q '"passed": true' "$OUT/$name.json" 2>/dev/null || failed+=("scenario $name")
	took "$name" "$t"
done
if ((run_mp)); then
	t="$(now)"
	"$ROOT/tools/run_mp_test.sh" >"$OUT/mp_test.txt" 2>&1 || failed+=("multiplayer test (see out/mp_test.txt)")
	grep -E "^\[mp\]" "$OUT/mp_test.txt" || true
	took mp_test "$t"
fi

if ((run_export)); then
	godot_version="$("$GODOT" --version | head -1 | cut -d. -f1-4)"
	if ((run_export == 1)) && [[ ! -f "${XDG_DATA_HOME:-$HOME/.local/share}/godot/export_templates/$godot_version/linux_release.x86_64" ]]; then
		echo "export: skipped (no export templates; tools/setup.sh --templates)"
	else
		t="$(now)"
		"$ROOT/tools/export.sh" >"$OUT/export.txt" 2>&1 || failed+=("export (see out/export.txt)")
		grep -E "^\[export\]" "$OUT/export.txt" | grep -v "^\[export\] built\|^  " || true
		took export "$t"
	fi
fi

total="$(since "$start_all")"
label="total"
(($#)) && label="total ($*)"
echo "$run_id,$label,$total" >>"$OUT/check_times.csv"
echo
echo "Slowest parts:"
printf '%s\n' "${times[@]}" | sort -rn | head -10 | awk '{ printf "  %7.1f s  %s\n", $1, $2 }'
awk -v t="$total" 'BEGIN { printf "Total: %.1f s (%dm %02ds); times kept in out/check_times.csv\n", t, t / 60, t % 60 }'

if ((${#failed[@]})); then
	printf 'FAILED: %s\n' "${failed[@]}"
	exit 1
fi
echo "All checks passed."
