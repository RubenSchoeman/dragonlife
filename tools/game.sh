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
#   tools/game.sh [--port=<p>] cmd "<console line>" | state [radius] | step <n> [until]
#       | input '<json fields>' | eval "<expression>" | shot [w h] | log | ping | stop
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
	while [[ $# -gt 0 ]]; do
		case "$1" in
			--testlevel|--cavelevel*|--seed=*) LEVEL=("$1") ;;
			--windowed) HEADLESS=() ;;
			--fast) ENGINE=(--fixed-fps 60); LOCK=(--lockstep) ;;
			--lockstep) LOCK=(--lockstep) ;;
			--port=*) PORT="${1#--port=}" ;;
			--) shift; EXTRA=("$@"); break ;;
			*) echo "unknown start option: $1" >&2; exit 2 ;;
		esac
		shift
	done
	if alive "$PORT"; then
		echo "{\"ok\": false, \"error\": \"a game is already running on port $PORT (pid $(cat "$DIR/$PORT.pid")); tools/game.sh stop first\"}"
		exit 1
	fi
	ensure_import
	LOG="$DIR/$PORT.log"
	nohup "$GODOT" "${HEADLESS[@]}" "${ENGINE[@]}" --path "$ROOT" -- --bridge="$PORT" "${LOCK[@]}" "${LEVEL[@]}" --nosave "${EXTRA[@]}" \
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
