#!/usr/bin/env bash
# Runs the game. `tools/run.sh --editor` opens the Godot editor instead.
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
ensure_import
if [[ "${1:-}" == "--editor" ]]; then
	exec "$GODOT" --path "$ROOT" --editor
fi
exec "$GODOT" --path "$ROOT" "$@"
