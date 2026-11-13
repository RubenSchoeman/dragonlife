#!/usr/bin/env bash
# Runs a headless dedicated server (no window, no local player).
# tools/server.sh [--port=24555] [--seed=1]   Stop with Ctrl+C.
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
ensure_import
port=""
args=()
for a in "$@"; do
	case "$a" in
		--port=*) port="${a#--port=}" ;;
		*) args+=("$a") ;;
	esac
done
exec "$GODOT" --headless --path "$ROOT" -- --server${port:+=$port} "${args[@]}"
