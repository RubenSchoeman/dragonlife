#!/usr/bin/env bash
# Runs the unit tests, every scenario and the multiplayer test headless. Exit code 0 only if all pass.
# With scenario names (`tools/check.sh xp upgrade`) runs the unit tests and only those scenarios
# (no multiplayer test, unless `mp` is one of the names): the quick check after each task.
# `export` as a name builds the release and runs its smoke test (tools/export.sh).
# The full check (no names) is not routine: it is run only when asked for (see CONTRIBUTING.md,
# "When to ask for a full check"); it includes the export when the export templates are
# installed (tools/setup.sh --templates).
#
# Parts run side by side: `-j N` games at once (default: half the CPU cores, at most 8; `-j 1`
# runs them one after another). The slowest parts (by their last time in out/check_times.csv)
# start first. Each game gets its own user:// folder (out/run/<part>/data; the ancient tree
# cache is shared), so saves and options never clash; its log is out/run/<part>.log.
# A scenario that fails beside others runs once more alone; passing then, it is reported FLAKY.
# A scenario with `const ALONE := true` (one that times the CPU, such as perf_full) runs on its own
# after the side-by-side parts: its numbers mean nothing while other games share the CPU.
# The unit tests' shards (TEST_SHARDS, default 4) count as that many games. The export runs last.
# `--tag <t>` adds every scenario tagged t (`const TAGS := ["smoke", ...]`); `tools/check.sh --tag
# smoke` is the fixed core check.
#
# Prints how long each part took, the slowest parts and the total; each run's times are added to
# out/check_times.csv (one line per part, plus a "total" line).
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

now() { date +%s.%N; }
since() { awk -v a="$1" -v b="$(now)" 'BEGIN { printf "%.1f", b - a }'; }
run_id="$(date '+%Y-%m-%d %H:%M:%S')"
RUN="$OUT/run"

cores="$(nproc 2>/dev/null || echo 2)"
jobs=$((cores / 2))
((jobs > 8)) && jobs=8
((jobs < 1)) && jobs=1

names=()
args=()
tags=()
while (($#)); do
	case "$1" in
	-j) jobs="${2:?-j needs a number}"; shift 2 ;;
	-j*) jobs="${1#-j}"; shift ;;
	--tag) tags+=("${2:?--tag needs a tag}"); args+=("--tag=$2"); shift 2 ;;
	--tag=*) tags+=("${1#--tag=}"); args+=("$1"); shift ;;
	*) args+=("$1"); shift ;;
	esac
done
[[ "$jobs" =~ ^[0-9]+$ ]] && ((jobs >= 1)) || { echo "-j needs a number >= 1" >&2; exit 2; }

run_mp=1
run_export=1
if ((${#args[@]})); then
	run_mp=0
	run_export=0
	for n in "${args[@]}"; do
		if [[ "$n" == --tag=* ]]; then
			continue
		elif [[ "$n" == "mp" ]]; then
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
# `--tag <t>`: every scenario whose `const TAGS := [...]` line names "t".
for tag in "${tags[@]}"; do
	found=0
	for file in "$ROOT"/tests/scenarios/*.gd; do
		if grep -qE "^const TAGS := \[.*\"$tag\"" "$file"; then
			n="$(basename "$file" .gd)"
			[[ " ${names[*]} " == *" $n "* ]] || names+=("$n")
			found=1
		fi
	done
	((found)) || { echo "No scenario has the tag '$tag'" >&2; exit 2; }
done

# The real user:// folder; each game's own folder links its cache here.
USER_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/godot/app_userdata/DragonLife"
mkdir -p "$USER_DIR/cache"
rm -rf "$RUN"
mkdir -p "$RUN"

# Runs part `$1` (unit_tests, mp_test or a scenario name) in its own user:// folder and writes
# its result to out/run/<part>.result: "<seconds> <pass|fail>".
run_part() {
	local part="$1" t ok=1 data="$RUN/$1/data"
	mkdir -p "$data/godot/app_userdata/DragonLife"
	ln -s "$USER_DIR/cache" "$data/godot/app_userdata/DragonLife/cache"
	t="$(now)"
	case "$part" in
	unit_tests)
		XDG_DATA_HOME="$data" timeout --kill-after=10 600 "$ROOT/tools/test.sh" >"$RUN/$part.log" 2>&1 || ok=0
		cp "$RUN/$part.log" "$OUT/unit_tests.txt"
		;;
	mp_test)
		XDG_DATA_HOME="$data" timeout --kill-after=10 600 "$ROOT/tools/run_mp_test.sh" >"$RUN/$part.log" 2>&1 || ok=0
		cp "$RUN/$part.log" "$OUT/mp_test.txt"
		;;
	*)
		rm -f "$OUT/$part.json"  # a stale result from an earlier run must not pass
		XDG_DATA_HOME="$data" "$ROOT/tools/run_scenario.sh" "$part" >"$RUN/$part.log" 2>&1 || true
		grep -q '"passed": true' "$OUT/$part.json" 2>/dev/null || ok=0
		;;
	esac
	echo "$(since "$t") $([[ $ok == 1 ]] && echo pass || echo fail)" >"$RUN/$part.result"
}

# The last recorded seconds of each part, to start the slowest first.
declare -A last_secs=()
if [[ -f "$OUT/check_times.csv" ]]; then
	while IFS=, read -r _ part secs; do
		[[ "$part" == total* ]] || last_secs["$part"]="$secs"
	done <"$OUT/check_times.csv"
fi

# Scenarios that must run alone (`const ALONE := true`) wait until the others are done.
alone_parts=()
side_names=()
for n in "${names[@]}"; do
	if ((jobs > 1)) && grep -qE "^const ALONE := true" "$ROOT/tests/scenarios/$n.gd"; then
		alone_parts+=("$n")
	else
		side_names+=("$n")
	fi
done

parts=(unit_tests)
((run_mp)) && parts+=(mp_test)
parts+=("${side_names[@]}")
mapfile -t parts < <(for p in "${parts[@]}"; do echo "${last_secs[$p]:-60} $p"; done | sort -rn | awk '{ print $2 }')

# Prints a finished part's line and records its time.
times=()
failed=()
failed_scenarios=()
flaky=()
hung=()
report() {
	local part="$1" secs verdict
	read -r secs verdict <"$RUN/$part.result"
	times+=("$secs $part")
	echo "$run_id,$part,$secs" >>"$OUT/check_times.csv"
	case "$part" in
	unit_tests)
		grep -E "Passing Tests|Failing Tests" "$RUN/$part.log" | tr -s ' ' | tr '\n' ' ' || true
		echo "(unit tests: $secs s)"
		[[ $verdict == pass ]] || failed+=("unit tests (see out/unit_tests.txt)")
		;;
	mp_test)
		grep -E "^\[mp\]" "$RUN/$part.log" || true
		echo "(mp test: $secs s)"
		[[ $verdict == pass ]] || failed+=("multiplayer test (see out/mp_test.txt)")
		;;
	*)
		if [[ $verdict == pass ]]; then
			grep -E "^\[scenario\] PASS" "$RUN/$part.log" | tr '\n' ' ' || echo -n "[scenario] PASS: $part "
			grep -q "^\[scenario\] HUNG" "$RUN/$part.log" && { echo -n "(hung at quit, killed) "; hung+=("$part"); }
		else
			grep -E "^\[scenario\] FAIL" "$RUN/$part.log" | tr '\n' ' ' || echo -n "[scenario] FAIL: $part (no result; see out/run/$part.log) "
			failed_scenarios+=("$part")
		fi
		echo "($secs s)"
		;;
	esac
}

start_all="$(now)"
t="$(now)"
ensure_import
echo "$run_id,import,$(since "$t")" >>"$OUT/check_times.csv"
echo "Running ${#parts[@]} parts, $jobs at a time."

# The unit tests run as TEST_SHARDS games (tools/test.sh), so they take that many slots.
slots_of() {
	local n=1
	[[ "$1" == unit_tests ]] && n="${TEST_SHARDS:-4}"
	((n > jobs)) && n=$jobs
	echo "$n"
}
declare -A pid_part=()
running=0
reap() {
	local pid
	for pid in "${!pid_part[@]}"; do
		if ! kill -0 "$pid" 2>/dev/null; then
			wait "$pid" 2>/dev/null || true
			report "${pid_part[$pid]}"
			running=$((running - $(slots_of "${pid_part[$pid]}")))
			unset "pid_part[$pid]"
		fi
	done
}
for part in "${parts[@]}"; do
	while ((running > 0 && running + $(slots_of "$part") > jobs)); do
		wait -n 2>/dev/null || true
		reap
	done
	run_part "$part" &
	pid_part[$!]="$part"
	running=$((running + $(slots_of "$part")))
done
while ((running > 0)); do
	wait -n 2>/dev/null || true
	reap
done

# A scenario that failed beside others gets one more run on its own (real-time scenarios on the
# full world can lose time when many games share the CPU): passing then = flaky, not failed.
if ((jobs > 1)) && ((${#failed_scenarios[@]})); then
	echo "Running ${#failed_scenarios[@]} failed scenario(s) again, one at a time:"
	for part in "${failed_scenarios[@]}"; do
		mv "$RUN/$part.log" "$RUN/$part.parallel.log"
		rm -rf "$RUN/$part"
		run_part "$part"
		read -r secs verdict <"$RUN/$part.result"
		if [[ $verdict == pass ]]; then
			echo "  $part: passed alone ($secs s), flaky under load (log: out/run/$part.parallel.log)"
			flaky+=("$part")
		else
			echo "  $part: failed again ($secs s)"
			failed+=("scenario $part (log: out/run/$part.log)")
		fi
	done
else
	for part in "${failed_scenarios[@]}"; do
		failed+=("scenario $part (log: out/run/$part.log)")
	done
fi

# The scenarios that must run alone, one after another (a failure here is a failure, not flaky).
if ((${#alone_parts[@]})); then
	echo "Running ${#alone_parts[@]} scenario(s) that must run alone (const ALONE):"
	failed_scenarios=()
	for part in "${alone_parts[@]}"; do
		run_part "$part"
		report "$part"
	done
	for part in "${failed_scenarios[@]}"; do
		failed+=("scenario $part (log: out/run/$part.log)")
	done
fi

if ((run_export)); then
	godot_version="$("$GODOT" --version | head -1 | cut -d. -f1-4)"
	if ((run_export == 1)) && [[ ! -f "${XDG_DATA_HOME:-$HOME/.local/share}/godot/export_templates/$godot_version/linux_release.x86_64" ]]; then
		echo "export: skipped (no export templates; tools/setup.sh --templates)"
	else
		t="$(now)"
		"$ROOT/tools/export.sh" >"$OUT/export.txt" 2>&1 || failed+=("export (see out/export.txt)")
		grep -E "^\[export\]" "$OUT/export.txt" | grep -v "^\[export\] built\|^  " || true
		secs="$(since "$t")"
		times+=("$secs export")
		echo "  (export: $secs s)"
		echo "$run_id,export,$secs" >>"$OUT/check_times.csv"
	fi
fi

total="$(since "$start_all")"
label="total"
((${#args[@]})) && label="total (${args[*]})"
echo "$run_id,$label,$total" >>"$OUT/check_times.csv"
echo
echo "Slowest parts:"
printf '%s\n' "${times[@]}" | sort -rn | head -10 | awk '{ printf "  %7.1f s  %s\n", $1, $2 }'
awk -v t="$total" -v j="$jobs" 'BEGIN { printf "Total: %.1f s (%dm %02ds) with -j %d; times kept in out/check_times.csv\n", t, t / 60, t % 60, j }'

((${#hung[@]})) && printf 'HUNG AT QUIT (passed, then killed by the time limit): %s\n' "${hung[*]}"
((${#flaky[@]})) && printf 'FLAKY (failed beside others, passed alone): %s\n' "${flaky[*]}"
if ((${#failed[@]})); then
	printf 'FAILED: %s\n' "${failed[@]}"
	exit 1
fi
echo "All checks passed."
