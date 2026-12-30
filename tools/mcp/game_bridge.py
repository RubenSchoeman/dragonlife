#!/usr/bin/env python3
"""Client for the live-game bridge (src/testing/test_bridge.gd).

Standard library only. Used by tools/game.sh and tools/mcp/dragonlife_mcp.py.

    game_bridge.py [--port=N] ping|state [radius]|cmd <line>|step <n> [until-expr]
                   |input '<json fields>'|eval <expr>|shot [w h]|log|quit

`input` takes the request's fields as JSON, e.g.
    input '{"press": ["move_forward"], "n": 120, "state": true}'

Prints the reply JSON line; exit 0 when the reply has "ok": true, 1 when the
game answered with an error, 3 when it could not be reached.
"""
import itertools
import json
import os
import socket
import sys

DEFAULT_PORT = 24600
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
GAME_DIR = os.path.join(ROOT, "out", "game")
# Requests worth replaying when a probe is saved as a scenario (probe_scenario.py).
RECORDED_OPS = ("cmd", "input", "step", "eval")
_ids = itertools.count(1)


class BridgeError(Exception):
    """The game could not be reached or answered nonsense."""


def request(port, req, timeout=30.0):
    """Sends one request dict, returns the reply dict."""
    req = dict(req)
    req.setdefault("id", next(_ids))
    try:
        with socket.create_connection(("127.0.0.1", port), timeout=5.0) as s:
            s.settimeout(timeout)
            s.sendall((json.dumps(req) + "\n").encode("utf-8"))
            buf = b""
            while b"\n" not in buf:
                chunk = s.recv(65536)
                if not chunk:
                    raise BridgeError("the game closed the connection")
                buf += chunk
    except OSError as e:
        raise BridgeError("no game on 127.0.0.1:%d (%s)" % (port, e)) from e
    try:
        reply = json.loads(buf.split(b"\n", 1)[0].decode("utf-8"))
    except ValueError as e:
        raise BridgeError("bad reply: %r" % buf[:200]) from e
    record(port, req, reply)
    return reply


def probe_path(port):
    return os.path.join(GAME_DIR, "%d.probe.jsonl" % port)


def record(port, req, reply):
    """Appends a successful replayable request (and what it answered) to the
    game's probe journal, which tools/game.sh start empties."""
    if req.get("op") not in RECORDED_OPS or not reply.get("ok"):
        return
    if not os.path.exists(os.path.join(GAME_DIR, "%d.pid" % port)):
        return
    result = reply.get("result")
    if isinstance(result, dict):
        result = {k: v for k, v in result.items() if k != "state"}
    entry = {k: v for k, v in req.items() if k not in ("id", "state")}
    try:
        with open(probe_path(port), "a") as f:
            f.write(json.dumps({"req": entry, "result": result}) + "\n")
    except OSError:
        pass


def step_timeout(ticks):
    """Wall seconds to allow for `ticks` physics ticks (60/s, slow machines)."""
    return 30.0 + ticks / 60.0 * 2.0


def build(op, args):
    """A request dict from a command-line style op and its arguments."""
    if op in ("ping", "log", "quit"):
        return {"op": op}
    if op == "state":
        return {"op": op, "radius": float(args[0])} if args else {"op": op}
    if op == "cmd":
        return {"op": op, "line": " ".join(args)}
    if op == "eval":
        return {"op": op, "expr": " ".join(args)}
    if op == "step":
        req = {"op": op, "n": int(args[0]) if args else 1}
        if len(args) > 1:
            req["until"] = " ".join(args[1:])
        return req
    if op == "input":
        fields = json.loads(" ".join(args)) if args else {}
        if not isinstance(fields, dict):
            raise ValueError("input takes a JSON object of fields")
        return dict(fields, op=op)
    if op == "shot":
        return {"op": op, "w": int(args[0]), "h": int(args[1])} if len(args) >= 2 else {"op": op}
    raise ValueError("unknown op %s" % op)


def main(argv):
    port = DEFAULT_PORT
    while argv and argv[0].startswith("--port="):
        port = int(argv.pop(0).split("=", 1)[1])
    if not argv:
        print(__doc__, file=sys.stderr)
        return 2
    try:
        req = build(argv[0], argv[1:])
    except (ValueError, IndexError) as e:
        print(e, file=sys.stderr)
        return 2
    timeout = step_timeout(int(req.get("n", 0))) if req["op"] in ("step", "input") else 30.0
    try:
        reply = request(port, req, timeout)
    except BridgeError as e:
        print(json.dumps({"ok": False, "error": str(e)}))
        return 3
    print(json.dumps(reply))
    return 0 if reply.get("ok") else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
