#!/usr/bin/env bash
# Runs all GUT unit and integration tests headless. Extra args go to GUT
# (e.g. tools/test.sh -gselect=test_cmdline).
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
ensure_import
exec "$GODOT" --headless --path "$ROOT" -s addons/gut/gut_cmdln.gd -gconfig=res://.gutconfig.json "$@"
