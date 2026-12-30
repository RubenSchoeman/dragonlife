#!/usr/bin/env bash
# Shared setup for tool scripts. Source this file.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
GODOT="${GODOT:-$ROOT/.tools/godot/godot}"
OUT="$ROOT/out"

if [[ ! -x "$GODOT" || ! -d "$ROOT/addons/zylann.voxel" ]]; then
	echo "Godot or the voxel add-on is missing. Run tools/setup.sh first." >&2
	exit 2
fi
mkdir -p "$OUT"

# Godot needs an import pass to build its class cache before scripts run.
ensure_import() {
	if [[ ! -d "$ROOT/.godot" || "${REIMPORT:-0}" == "1" ]]; then
		"$GODOT" --headless --path "$ROOT" --import >"$OUT/import.log" 2>&1 || true
	fi
}

# Hard wall-clock limit in seconds for one game running scenario `$1`: its own
# `timeout_seconds()` (default 60) plus 90 s for loading and quitting. A game that
# finished but hangs at quit (the voxel add-on's worker threads) is killed at this.
# SCENARIO_LIMIT=<s> overrides it.
scenario_limit() {
	if [[ -n "${SCENARIO_LIMIT:-}" ]]; then echo "$SCENARIO_LIMIT"; return; fi
	local file="$ROOT/tests/scenarios/$1.gd" own=60
	[[ "$1" == */* ]] && file="$ROOT/$1.gd"
	if [[ -f "$file" ]]; then
		own="$(grep -A2 '^func timeout_seconds' "$file" | grep -oE 'return [0-9]+' | grep -oE '[0-9]+' || true)"
		[[ -n "$own" ]] || own=60
	fi
	echo $((own + 90))
}

# Runs a game (`$3...`) under a hard limit of `$1` s; `$2` is its result JSON.
# If the game had to be killed, the JSON decides the exit code (a pass that hung at
# quit still passes, with a "[scenario] HUNG" line so it is seen).
run_limited() {
	local limit="$1" json="$2" code=0
	shift 2
	timeout --kill-after=10 "$limit" "$@" || code=$?
	if ((code == 124 || code == 137)); then
		if grep -q '"passed": true' "$json" 2>/dev/null; then
			echo "[scenario] HUNG: the game passed but did not quit; killed after $limit s"
			return 0
		fi
		echo "[scenario] HUNG: killed after $limit s (no passing result)"
		return 1
	fi
	return "$code"
}
