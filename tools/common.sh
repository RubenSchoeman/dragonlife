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
