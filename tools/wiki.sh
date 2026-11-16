#!/usr/bin/env bash
# Fills the data tables of the player wiki (docs/wiki/) from content/.
# Run it after changing content. --check: change nothing, exit 1 if a page is
# out of date.
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
ensure_import
args=()
[[ "${1:-}" == "--check" ]] && args=(-- --check)
exec "$GODOT" --headless --path "$ROOT" -s res://tools/wiki/make_wiki.gd "${args[@]}"
