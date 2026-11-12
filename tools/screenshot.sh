#!/usr/bin/env bash
# Runs a scenario with a real renderer so its screenshot() calls produce PNGs
# in out/<name>_<label>.png. Needs a display (opens a window briefly).
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
NAME="${1:?usage: screenshot.sh <name>}"; shift
ensure_import
exec "$GODOT" --path "$ROOT" --windowed --resolution 1280x720 -- --scenario="$NAME" --out="$OUT" "$@"
