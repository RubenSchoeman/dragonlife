#!/usr/bin/env bash
# Runs a scripted scenario headless: tools/run_scenario.sh <name> [extra game args]
# Result JSON: out/<name>.json. Exit code 0 = pass.
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
NAME="${1:?usage: run_scenario.sh <name>}"; shift
ensure_import
exec "$GODOT" --headless --path "$ROOT" -- --scenario="$NAME" --out="$OUT" "$@"
