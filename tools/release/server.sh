#!/usr/bin/env bash
# Starts a DragonLife dedicated server: no window, no player of its own.
#   ./server.sh [--port=24555] [--seed=1] [--save=<name>] [--start=<stage>]
# Type `quit` and Enter to save and stop (`help` lists the other commands).
# Saves go to ~/.local/share/godot/app_userdata/DragonLife/saves/<name>
# (default seed<n>). Players join with Join game, or
#   ./DragonLife.x86_64 -- --connect=<this machine's address>[:port]
cd "$(dirname "${BASH_SOURCE[0]}")"
exec ./DragonLife.x86_64 --headless -- --server "$@"
