#!/usr/bin/env bash
# One persistent game for Claude (or you) to drive through the live-game
# bridge (docs/design/test_bridge.md). Every request prints one JSON line.
#
#   tools/game.sh start [--testlevel|--cavelevel=<n>|--seed=<n>] [--windowed] [--fast|--lockstep] [--port=<p>] [-- <more game args>]
#       Starts the game in the background (headless unless --windowed; the
#       flat test level by default; never saves) and waits until the player
#       is in a loaded world. Log: out/game/<port>.log.
#       --lockstep: once ready, the game stands paused between requests and
#       runs only for `step` and held `input`. --fast: lockstep with fast
#       game time (--fixed-fps 60, as a FAST scenario); test levels only.
#       --server[=<net port>]: a dedicated server (no player of its own;
#       default net port 24565) on the chosen level. --connect=<net port>: a
#       client of the server on 127.0.0.1:<net port> (its level comes from
#       the server). Neither takes --fast or --lockstep (several processes
#       cannot stand still together). Use one --port per game.
#       Every request is kept in out/game/<port>.probe.jsonl (game_bridge.py;
#       start.json: how the game was started) for tools/mcp/probe_scenario.py.
#   tools/game.sh [--port=<p>] cmd "<console line>" | state [radius] | step <n> [until]
#       | input '<json fields>' | eval "<expression>" | shot [w h] | log | ping | stop
#   tools/game.sh stop-all     stops every game started here (a server and its clients)
# Without --port the port of the last `start` is used (else 24600).
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
DIR="$OUT/game"
mkdir -p "$DIR"
CLIENT=(python3 "$ROOT/tools/mcp/game_bridge.py")
PORT=""
if [[ "${1:-}" == --port=* ]]; then PORT="${1#--port=}"; shift; fi
OP="${1:?usage: tools/game.sh start|cmd|state|step|input|eval|shot|log|ping|stop ...}"; shift

alive() { [[ -f "$DIR/$1.pid" ]] && kill -0 "$(cat "$DIR/$1.pid")" 2>/dev/null; }

if [[ "$OP" == "start" ]]; then
	PORT="${PORT:-24600}"
	LEVEL=(--testlevel)
	HEADLESS=(--headless)
	EXTRA=()
	ENGINE=()
	LOCK=()
	ROLE=()
	ROLE_NAME=single
	while [[ $# -gt 0 ]]; do
		case "$1" in
			--testlevel|--cavelevel*|--seed=*) LEVEL=("$1") ;;
			--windowed) HEADLESS=() ;;
			--fast) ENGINE=(--fixed-fps 60); LOCK=(--lockstep) ;;
			--lockstep) LOCK=(--lockstep) ;;
			--port=*) PORT="${1#--port=}" ;;
			--server) ROLE=(--server=24565); ROLE_NAME=server ;;
			--server=*) ROLE=("$1"); ROLE_NAME=server ;;
			--connect=*) ROLE=(--connect="127.0.0.1:${1#--connect=}"); ROLE_NAME=client ;;
			--) shift; EXTRA=("$@"); break ;;
			*) echo "unknown start option: $1" >&2; exit 2 ;;
		esac
		shift
	done
	if [[ "$ROLE_NAME" != single && ${#LOCK[@]} -gt 0 ]]; then
		echo '{"ok": false, "error": "--fast and --lockstep are for a single game, not a server or client"}'
		exit 2
	fi
	[[ "$ROLE_NAME" == client ]] && LEVEL=()
	if alive "$PORT"; then
		echo "{\"ok\": false, \"error\": \"a game is already running on port $PORT (pid $(cat "$DIR/$PORT.pid")); tools/game.sh stop first\"}"
		exit 1
	fi
	ensure_import
	LOG="$DIR/$PORT.log"
	rm -f "$DIR/$PORT.probe.jsonl"
	python3 - "$DIR/$PORT.start.json" "$ROLE_NAME" "${#ENGINE[@]}" "${#LOCK[@]}" "${LEVEL[@]}" -- "${EXTRA[@]}" <<'PY'
import json, sys
path, role, fast, lock, rest = sys.argv[1], sys.argv[2], sys.argv[3] != "0", sys.argv[4] != "0", sys.argv[5:]
cut = rest.index("--")
json.dump({"role": role, "fast": fast, "lockstep": lock, "level": rest[:cut], "args": rest[cut + 1:]}, open(path, "w"))
PY
	nohup "$GODOT" "${HEADLESS[@]}" "${ENGINE[@]}" --path "$ROOT" -- --bridge="$PORT" "${LOCK[@]}" "${ROLE[@]}" "${LEVEL[@]}" --nosave "${EXTRA[@]}" \
		>"$LOG" 2>&1 </dev/null &
	echo $! >"$DIR/$PORT.pid"
	echo "$PORT" >"$DIR/port"
	for _ in $(seq 1 240); do
		if ! alive "$PORT"; then
			echo "{\"ok\": false, \"error\": \"the game stopped while starting; see $LOG\"}"
			tail -n 20 "$LOG" >&2
			rm -f "$DIR/$PORT.pid"
			exit 1
		fi
		if reply=$("${CLIENT[@]}" --port="$PORT" ping 2>/dev/null) && [[ "$reply" == *'"ready": true'* ]]; then
			echo "$reply"
			exit 0
		fi
		sleep 0.5
	done
	echo "{\"ok\": false, \"error\": \"no ready answer after 120 s; see $LOG\"}"
	exit 1
fi

if [[ "$OP" == "stop-all" ]]; then
	for f in "$DIR"/*.pid; do
		[[ -e "$f" ]] || continue
		"${BASH_SOURCE[0]}" --port="$(basename "$f" .pid)" stop
	done
	exit 0
fi

PORT="${PORT:-$(cat "$DIR/port" 2>/dev/null || echo 24600)}"
case "$OP" in
	stop)
		"${CLIENT[@]}" --port="$PORT" quit || true
		for _ in $(seq 1 40); do alive "$PORT" || break; sleep 0.25; done
		if alive "$PORT"; then kill "$(cat "$DIR/$PORT.pid")" 2>/dev/null || true; fi
		rm -f "$DIR/$PORT.pid"
		;;
	cmd|state|step|input|eval|shot|log|ping)
		exec "${CLIENT[@]}" --port="$PORT" "$OP" "$@"
		;;
	*) echo "unknown op: $OP" >&2; exit 2 ;;
esac
