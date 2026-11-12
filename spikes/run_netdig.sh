#!/usr/bin/env bash
# Spike (d): one headless server + one headless client replicating a dig op.
source "$(dirname "${BASH_SOURCE[0]}")/../tools/common.sh"
ensure_import
mkdir -p "$OUT/netdig_server" "$OUT/netdig_client"
"$GODOT" --headless --path "$ROOT" -- --scenario=spikes/netdig --role=server --out="$OUT/netdig_server" >"$OUT/netdig_server/log.txt" 2>&1 &
SERVER=$!
sleep 1
"$GODOT" --headless --path "$ROOT" -- --scenario=spikes/netdig --role=client --out="$OUT/netdig_client" >"$OUT/netdig_client/log.txt" 2>&1
CLIENT_RC=$?
wait $SERVER; SERVER_RC=$?
echo "server exit=$SERVER_RC client exit=$CLIENT_RC"
cat "$OUT/netdig_server/spikes_netdig.json"
[[ $SERVER_RC -eq 0 && $CLIENT_RC -eq 0 ]]
