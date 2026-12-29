#!/usr/bin/env bash
# Frees disk space taken by local output (all of it gitignored and made again on demand):
# out/ (scenario results, screenshots, logs, the live game's logs) except out/check_times.csv and
# out/unit_test_times.tsv (kept: check.sh and test.sh use them to schedule), and every release
# build under build/ but the newest. `--all` also removes the newest build and the .godot/
# import cache (the next run re-imports, ~1 min).
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
all=0
[[ "${1:-}" == "--all" ]] && all=1
before="$(du -sh "$ROOT" 2>/dev/null | cut -f1)"
find "$OUT" -mindepth 1 -maxdepth 1 ! -name check_times.csv ! -name unit_test_times.tsv -exec rm -rf {} +
if [[ -d "$ROOT/build" ]]; then
	mapfile -t builds < <(ls -1dt "$ROOT"/build/*/ 2>/dev/null)
	keep=1
	((all)) && keep=0
	for b in "${builds[@]:$keep}"; do
		rm -rf "$b"
	done
fi
((all)) && rm -rf "$ROOT/.godot"
echo "Project folder: $before -> $(du -sh "$ROOT" 2>/dev/null | cut -f1)"
