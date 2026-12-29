#!/usr/bin/env bash
# Runs a scripted scenario headless: tools/run_scenario.sh <name> [extra game args]
# Result JSON: out/<name>.json. Exit code 0 = pass.
# FAST=1 forces fast game time (--fixed-fps 60), FAST=0 forces real time.
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
NAME="${1:?usage: run_scenario.sh <name>}"; shift
ensure_import
# `const FAST := true` in the scenario (or FAST=1): game time not tied to the clock.
FAST_ARGS=()
if [[ "${FAST:-}" == "1" ]] || grep -qE '^const FAST := true' "$ROOT/tests/scenarios/$NAME.gd" 2>/dev/null; then
	[[ "${FAST:-}" == "0" ]] || FAST_ARGS=(--fixed-fps 60)
fi
exec "$GODOT" --headless "${FAST_ARGS[@]}" --path "$ROOT" -- --scenario="$NAME" --out="$OUT" "$@"
