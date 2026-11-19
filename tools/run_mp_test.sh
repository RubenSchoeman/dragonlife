#!/usr/bin/env bash
# Multiplayer test: one headless dedicated server and two headless bot
# clients run tests/multiplayer/mp.gd. BotB joins a few seconds after BotA
# (late join). A third bot, BotH, plays a human: it is started when the
# server writes out/mp_server/want_human (its section near the end).
# Results: out/mp_server/mp.json, out/mp_botA/, out/mp_botB/, out/mp_botH/
# (each with log.txt). Exit code 0 only if all pass.
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
ensure_import
PORT="${MP_PORT:-24556}"
SCENARIO="--scenario=tests/multiplayer/mp"
for role in server botA botB botH; do
	rm -rf "$OUT/mp_$role"
	mkdir -p "$OUT/mp_$role"
done
"$GODOT" --headless --path "$ROOT" -- $SCENARIO --out="$OUT/mp_server" --server="$PORT" --seed=1 >"$OUT/mp_server/log.txt" 2>&1 &
SERVER=$!
sleep 1
"$GODOT" --headless --path "$ROOT" -- $SCENARIO --out="$OUT/mp_botA" --connect="127.0.0.1:$PORT" --name=BotA >"$OUT/mp_botA/log.txt" 2>&1 &
BOT_A=$!
sleep 6
"$GODOT" --headless --path "$ROOT" -- $SCENARIO --out="$OUT/mp_botB" --connect="127.0.0.1:$PORT" --name=BotB >"$OUT/mp_botB/log.txt" 2>&1 &
BOT_B=$!
(
	# BotH (a human) joins once the server asks for it.
	while kill -0 "$SERVER" 2>/dev/null; do
		if [ -f "$OUT/mp_server/want_human" ]; then
			exec "$GODOT" --headless --path "$ROOT" -- $SCENARIO --out="$OUT/mp_botH" --connect="127.0.0.1:$PORT" --name=BotH --body=human >"$OUT/mp_botH/log.txt" 2>&1
		fi
		sleep 0.5
	done
	echo "[mp] botH never started (the server did not ask for it)" >"$OUT/mp_botH/log.txt"
	exit 1
) &
BOT_H=$!
rc=0
for pair in "server:$SERVER" "botA:$BOT_A" "botB:$BOT_B" "botH:$BOT_H"; do
	role="${pair%%:*}"
	if wait "${pair#*:}"; then
		echo "[mp] $role PASS"
	else
		echo "[mp] $role FAIL (see out/mp_$role/log.txt)"
		grep -h "FAIL" "$OUT/mp_$role/log.txt" | head -20 || true
		rc=1
	fi
done
grep -q '"passed": true' "$OUT/mp_server/mp.json" 2>/dev/null || rc=1
exit $rc
