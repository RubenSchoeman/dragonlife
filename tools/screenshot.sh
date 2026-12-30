#!/usr/bin/env bash
# Runs a scenario with a real renderer so its screenshot() calls produce PNGs
# in out/<name>_<label>.png. Needs a display (opens a window briefly).
#   tools/screenshot.sh <name> [extra game args]
#   tools/screenshot.sh --tag visual   every scenario tagged visual, one after another
# Always in real time (no --fixed-fps), so what is drawn matches play.
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
ensure_import
if [[ "${1:-}" == "--tag" ]]; then
	TAG="${2:?usage: screenshot.sh --tag <tag>}"
	failed=()
	for file in "$ROOT"/tests/scenarios/*.gd; do
		grep -qE "^const TAGS := \[.*\"$TAG\"" "$file" || continue
		name="$(basename "$file" .gd)"
		run_limited "$(scenario_limit "$name")" "$OUT/$name.json" \
			"$GODOT" --path "$ROOT" --windowed --resolution 1280x720 -- --scenario="$name" --out="$OUT" \
			>"$OUT/screenshot_$name.log" 2>&1 || failed+=("$name")
		echo "$name: $(grep -c "screenshot: " "$OUT/screenshot_$name.log") shots"
	done
	((${#failed[@]} == 0)) || { printf 'FAILED: %s\n' "${failed[@]}"; exit 1; }
	exit 0
fi
NAME="${1:?usage: screenshot.sh <name> | --tag <tag>}"; shift
run_limited "$(scenario_limit "$NAME")" "$OUT/${NAME##*/}.json" \
	"$GODOT" --path "$ROOT" --windowed --resolution 1280x720 -- --scenario="$NAME" --out="$OUT" "$@"
