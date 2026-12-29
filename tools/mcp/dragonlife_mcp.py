#!/usr/bin/env python3
"""DragonLife MCP server: drives one live game through the test bridge.

Standard library only. Speaks MCP over stdio (JSON-RPC 2.0, one message per
line): initialize, ping, tools/list, tools/call. The game itself is started
and stopped by tools/game.sh; requests go through game_bridge.py.
See docs/design/test_bridge.md. Registered for Claude Code in .mcp.json.
"""
import base64
import json
import os
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, HERE)
import game_bridge  # noqa: E402

PROTOCOL = "2025-06-18"
SERVER_INFO = {"name": "dragonlife", "version": "1.0.0"}
SCENARIO_TIMEOUT = 1800

_PORT = {"port": {"type": "integer", "description": "Bridge port (default: the last game started, else 24600)"}}


def _schema(props=None, required=None):
    s = {"type": "object", "properties": dict(_PORT, **(props or {}))}
    if required:
        s["required"] = required
    return s


TOOLS = [
    {"name": "game_start",
     "description": "Start one persistent DragonLife game in the background (headless unless windowed; "
                    "never saves) with the test bridge, and wait until the player is in a loaded world. "
                    "Default level: the flat test level. Use game_stop when done.",
     "inputSchema": _schema({
         "level": {"type": "string", "description": "'testlevel' (default), 'cavelevel=<n>' or 'seed=<n>' (full world)"},
         "windowed": {"type": "boolean", "description": "Real renderer in a window (needed for game_shot)"},
         "args": {"type": "array", "items": {"type": "string"},
                  "description": "More game arguments, e.g. ['--start=adult', '--dragon=water']"}})},
    {"name": "game_cmd",
     "description": "Run one debug-console command in the game and return its answer ('help' lists them).",
     "inputSchema": _schema({"line": {"type": "string"}}, ["line"])},
    {"name": "game_state",
     "description": "The game as JSON: player position/velocity/heading, mode (ground/air/swim/cling), stage, "
                    "vitals, cooldowns, clock, tick, and entities within radius metres.",
     "inputSchema": _schema({"radius": {"type": "number", "description": "Metres (default 60)"}})},
    {"name": "game_step",
     "description": "Let the game run n physics ticks (60 per second), then answer.",
     "inputSchema": _schema({"n": {"type": "integer", "minimum": 1, "maximum": 36000}}, ["n"])},
    {"name": "game_eval",
     "description": "Evaluate a Godot Expression in the game (debug builds). Inputs: main, session, world, "
                    "dragon, body, tree. E.g. 'dragon.motion.velocity.length()'.",
     "inputSchema": _schema({"expr": {"type": "string"}}, ["expr"])},
    {"name": "game_shot",
     "description": "Screenshot of a windowed game, downscaled (default 640x360). Prefer game_state: "
                    "JSON is exact and far cheaper than an image.",
     "inputSchema": _schema({"w": {"type": "integer"}, "h": {"type": "integer"}})},
    {"name": "game_log",
     "description": "The game's printed lines (and errors) since the last game_log call.",
     "inputSchema": _schema()},
    {"name": "game_stop",
     "description": "Stop the game started with game_start.",
     "inputSchema": _schema()},
    {"name": "run_scenario",
     "description": "Run one scripted scenario headless (tools/run_scenario.sh, its own game process) "
                    "and return out/<name>.json (passed, checks, failures, notes).",
     "inputSchema": {"type": "object", "properties": {
         "name": {"type": "string", "description": "Scenario name in tests/scenarios/"},
         "args": {"type": "array", "items": {"type": "string"}, "description": "Extra game arguments"}},
         "required": ["name"]}},
]


class ToolError(Exception):
    pass


def _port(args):
    if "port" in args:
        return int(args["port"])
    try:
        with open(os.path.join(ROOT, "out", "game", "port")) as f:
            return int(f.read().strip())
    except (OSError, ValueError):
        return game_bridge.DEFAULT_PORT


def _game_sh(argv, timeout):
    p = subprocess.run([os.path.join(ROOT, "tools", "game.sh")] + argv, cwd=ROOT,
                       capture_output=True, text=True, timeout=timeout)
    out = p.stdout.strip()
    if p.returncode != 0:
        raise ToolError((out + "\n" + p.stderr.strip()).strip())
    return out


def _bridge(args, req, timeout=30.0):
    try:
        reply = game_bridge.request(_port(args), req, timeout)
    except game_bridge.BridgeError as e:
        raise ToolError(str(e) + " (start one with game_start)")
    if not reply.get("ok"):
        raise ToolError(reply.get("error", "error"))
    return reply.get("result")


def _text(value):
    if isinstance(value, str):
        return [{"type": "text", "text": value}]
    return [{"type": "text", "text": json.dumps(value, separators=(",", ":"))}]


def call_tool(name, args):
    """MCP content list for one tool call; raises ToolError."""
    if name == "game_start":
        argv = ["start"]
        if "port" in args:
            argv.append("--port=%d" % int(args["port"]))
        level = str(args.get("level", "testlevel")).lstrip("-")
        if not (level == "testlevel" or level.startswith("cavelevel") or level.startswith("seed=")):
            raise ToolError("level must be 'testlevel', 'cavelevel=<n>' or 'seed=<n>'")
        argv.append("--" + level)
        if args.get("windowed"):
            argv.append("--windowed")
        if args.get("args"):
            argv += ["--"] + [str(a) for a in args["args"]]
        return _text(_game_sh(argv, 200))
    if name == "game_cmd":
        return _text(_bridge(args, {"op": "cmd", "line": str(args.get("line", ""))}))
    if name == "game_state":
        req = {"op": "state"}
        if "radius" in args:
            req["radius"] = float(args["radius"])
        return _text(_bridge(args, req))
    if name == "game_step":
        n = int(args.get("n", 1))
        return _text(_bridge(args, {"op": "step", "n": n}, game_bridge.step_timeout(n)))
    if name == "game_eval":
        return _text(_bridge(args, {"op": "eval", "expr": str(args.get("expr", ""))}))
    if name == "game_shot":
        req = {"op": "shot"}
        for key in ("w", "h"):
            if key in args:
                req[key] = int(args[key])
        result = _bridge(args, req)
        with open(result["path"], "rb") as f:
            data = base64.b64encode(f.read()).decode("ascii")
        return [{"type": "image", "data": data, "mimeType": "image/png"},
                {"type": "text", "text": result["path"]}]
    if name == "game_log":
        result = _bridge(args, {"op": "log"})
        text = "\n".join(result.get("lines", []))
        if result.get("dropped"):
            text = "(%d older lines dropped)\n%s" % (result["dropped"], text)
        return _text(text if text else "(no new lines)")
    if name == "game_stop":
        argv = ["--port=%d" % _port(args), "stop"]
        return _text(_game_sh(argv, 30) or "stopped")
    if name == "run_scenario":
        scenario = str(args.get("name", ""))
        if not scenario or scenario.startswith("-") or ".." in scenario:
            raise ToolError("a scenario name is needed")
        cmd = [os.path.join(ROOT, "tools", "run_scenario.sh"), scenario] + [str(a) for a in args.get("args", [])]
        try:
            p = subprocess.run(cmd, cwd=ROOT, capture_output=True, text=True, timeout=SCENARIO_TIMEOUT)
        except subprocess.TimeoutExpired:
            raise ToolError("scenario %s ran over %d s" % (scenario, SCENARIO_TIMEOUT))
        path = os.path.join(ROOT, "out", os.path.basename(scenario) + ".json")
        try:
            with open(path) as f:
                result = json.load(f)
        except (OSError, ValueError):
            tail = "\n".join((p.stdout + p.stderr).strip().splitlines()[-30:])
            raise ToolError("no result %s (exit %d)\n%s" % (path, p.returncode, tail))
        result["exit_code"] = p.returncode
        return _text(result)
    raise ToolError("unknown tool %s" % name)


def handle(msg):
    """The reply dict for one JSON-RPC message, or None for a notification."""
    method = msg.get("method")
    mid = msg.get("id")
    if mid is None:
        return None  # notifications (notifications/initialized, cancelled...)
    if method == "initialize":
        version = (msg.get("params") or {}).get("protocolVersion") or PROTOCOL
        result = {"protocolVersion": version, "capabilities": {"tools": {}}, "serverInfo": SERVER_INFO}
    elif method == "ping":
        result = {}
    elif method == "tools/list":
        result = {"tools": TOOLS}
    elif method == "tools/call":
        params = msg.get("params") or {}
        try:
            result = {"content": call_tool(params.get("name"), params.get("arguments") or {}), "isError": False}
        except ToolError as e:
            result = {"content": _text(str(e)), "isError": True}
        except Exception as e:  # a bad argument type, a subprocess timeout...
            result = {"content": _text("%s: %s" % (type(e).__name__, e)), "isError": True}
    else:
        return {"jsonrpc": "2.0", "id": mid, "error": {"code": -32601, "message": "Method not found: %s" % method}}
    return {"jsonrpc": "2.0", "id": mid, "result": result}


def main():
    for line in sys.stdin:
        line = line.strip()
        if not line:
            continue
        try:
            msg = json.loads(line)
        except ValueError:
            reply = {"jsonrpc": "2.0", "id": None, "error": {"code": -32700, "message": "Parse error"}}
        else:
            reply = handle(msg) if isinstance(msg, dict) else \
                {"jsonrpc": "2.0", "id": None, "error": {"code": -32600, "message": "Invalid request"}}
        if reply is not None:
            sys.stdout.write(json.dumps(reply) + "\n")
            sys.stdout.flush()


if __name__ == "__main__":
    main()
