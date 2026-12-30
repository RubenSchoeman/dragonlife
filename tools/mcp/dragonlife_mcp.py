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
import re
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, HERE)
import game_bridge  # noqa: E402
import probe_scenario  # noqa: E402

PROTOCOL = "2025-06-18"
SERVER_INFO = {"name": "dragonlife", "version": "1.1.0"}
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
                    "Default level: the flat test level. Prefer fast=true on test levels. Use game_stop when done.",
     "inputSchema": _schema({
         "level": {"type": "string", "description": "'testlevel' (default), 'cavelevel=<n>' or 'seed=<n>' (full world)"},
         "windowed": {"type": "boolean", "description": "Real renderer in a window (needed for game_shot)"},
         "fast": {"type": "boolean", "description": "Fast game time (--fixed-fps 60, as FAST scenarios) in lockstep: "
                  "the game stands paused between calls and runs only for game_step/game_input, many times "
                  "faster than real time. Test and cave levels only (the full world streams in real time)."},
         "lockstep": {"type": "boolean", "description": "Paused between calls, real-time speed (implied by fast)"},
         "args": {"type": "array", "items": {"type": "string"},
                  "description": "More game arguments, e.g. ['--start=adult', '--dragon=water']"},
         "role": {"type": "string", "enum": ["single", "server", "client"],
                  "description": "single (default); server: a dedicated server, no player of its own; client: "
                  "joins the server on 127.0.0.1:net_port (give each game its own port). Not with fast/lockstep. "
                  "game_start_mp starts a server and its clients in one call"},
         "net_port": {"type": "integer", "description": "Server's network port (default 24565)"}})},
    {"name": "game_start_mp",
     "description": "Start a live multiplayer game to probe: a headless dedicated server (bridge port `port`, "
                    "default 24610) and `clients` headless clients (ports port+1...) named Bot1.., in real time. "
                    "Drive each with the game_* tools and its port; game_state on the server lists every "
                    "player (players). Stop them all with game_stop all=true.",
     "inputSchema": _schema({
         "clients": {"type": "integer", "minimum": 1, "maximum": 4, "description": "Default 2"},
         "level": {"type": "string", "description": "As game_start (default testlevel)"},
         "net_port": {"type": "integer", "description": "Server's network port (default 24565)"},
         "args": {"type": "array", "items": {"type": "string"},
                  "description": "Server arguments, e.g. ['--start=adult']"},
         "client_args": {"type": "array", "items": {"type": "string"},
                         "description": "Arguments for every client, e.g. ['--dragon=ice'] or ['--body=human']"}})},
    {"name": "game_cmd",
     "description": "Run one debug-console command in the game and return its answer ('help' lists them).",
     "inputSchema": _schema({"line": {"type": "string"}}, ["line"])},
    {"name": "game_state",
     "description": "The game as JSON: player position/velocity/heading, mode (ground/air/swim/cling), stage, "
                    "vitals, cooldowns, clock, tick, and entities within radius metres.",
     "inputSchema": _schema({"radius": {"type": "number", "description": "Metres (default 60)"}})},
    {"name": "game_step",
     "description": "Let the game run up to n physics ticks (60 per game second), then answer. With `until`, "
                    "stop as soon as that Godot Expression is true (inputs as game_eval), e.g. "
                    "'dragon.is_grounded()'; the answer says until_met. state=true adds game_state.",
     "inputSchema": _schema({"n": {"type": "integer", "minimum": 1, "maximum": 36000},
                             "until": {"type": "string", "description": "Stop early when this is true"},
                             "state": {"type": ["boolean", "number"],
                                       "description": "Also return game_state (true: 60 m, or a radius)"}}, ["n"])},
    {"name": "game_input",
     "description": "Press and let go of keys as the player (InputMap actions such as move_forward, move_back, "
                    "move_left, move_right, sprint, flap, descend, tuck_wings, bite, claw, tail, gust, ability, "
                    "dig, eat, nest, target, hunt; see project.godot [input]) and turn the camera. With n > 0 "
                    "the pressed keys are held n ticks, then let go; without n they stay held until released. "
                    "state=true adds game_state after.",
     "inputSchema": _schema({"press": {"type": "array", "items": {"type": "string"}},
                             "release": {"type": "array", "items": {"type": "string"}},
                             "release_all": {"type": "boolean", "description": "Let go of every held key first"},
                             "look": {"type": "array", "items": {"type": "number"}, "minItems": 2, "maxItems": 2,
                                      "description": "Camera [yaw, pitch] in radians (pitch 0 = level)"},
                             "n": {"type": "integer", "minimum": 0, "maximum": 36000},
                             "state": {"type": ["boolean", "number"]}})},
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
     "description": "Stop the game started with game_start (all=true: every game, e.g. a server and its clients).",
     "inputSchema": _schema({"all": {"type": "boolean"}})},
    {"name": "game_save_scenario",
     "description": "Save what was done to the live game since game_start (its cmd, input, step and eval "
                    "requests) as tests/scenarios/<name>.gd, a ProbeScenario that replays them: an `until` the "
                    "probe met and true/false evals become checks, other evals notes; `checks` are more "
                    "Expressions that must be true at the end. Then run it with run_scenario and tidy it.",
     "inputSchema": _schema({
         "name": {"type": "string", "description": "lower_snake_case scenario name"},
         "description": {"type": "string", "description": "The doc comment: what the scenario shows"},
         "checks": {"type": "array", "items": {"type": "string"}},
         "overwrite": {"type": "boolean"}}, ["name"])},
    {"name": "run_scenario",
     "description": "Run one scripted scenario headless (tools/run_scenario.sh, its own game process) "
                    "and return out/<name>.json (passed, checks, failures, notes).",
     "inputSchema": {"type": "object", "properties": {
         "name": {"type": "string", "description": "Scenario name in tests/scenarios/"},
         "args": {"type": "array", "items": {"type": "string"}, "description": "Extra game arguments"},
         "brief": {"type": "boolean", "description": "Only passed, failures and exit code (no checks or notes)"},
         "visual": {"type": "boolean", "description": "Real renderer in a window with screenshots "
                    "(tools/screenshot.sh; out/<name>_<label>.png, listed in the result)"}},
         "required": ["name"]}},
    {"name": "run_unit_tests",
     "description": "Run the GUT unit tests headless (tools/test.sh; ~10 s for all). Returns passing/failing "
                    "counts and only the failing tests' lines and script errors, not the whole log.",
     "inputSchema": {"type": "object", "properties": {
         "select": {"type": "string", "description": "Only scripts matching this, e.g. 'test_bridge_request'"},
         "reimport": {"type": "boolean", "description": "Rebuild Godot's class cache first (after adding a "
                      "class_name script; REIMPORT=1)"}}}},
    {"name": "run_check",
     "description": "Run tools/check.sh: unit tests plus the named scenarios side by side (the quick check after "
                    "a task), or a tag ('smoke' = the core check, ~40 s); add 'mp' to scenarios for the "
                    "multiplayer test. Returns the summary (failed / flaky / hung parts, their logs). "
                    "The full check (no scenarios, no tag) needs full=true and the owner's yes.",
     "inputSchema": {"type": "object", "properties": {
         "scenarios": {"type": "array", "items": {"type": "string"}},
         "tag": {"type": "string", "description": "smoke or world (visual scenarios: run_scenario visual=true)"},
         "jobs": {"type": "integer", "minimum": 1, "maximum": 32},
         "full": {"type": "boolean", "description": "Everything (only when the owner asked for a full check)"}}}},
    {"name": "run_perf",
     "description": "Server performance pass (tools/run_perf_server.sh, ~1.5 min): a headless dedicated server "
                    "and `bots` spread-out bot clients; returns out/perf_server/perf.json and each part's "
                    "PASS/FAIL.",
     "inputSchema": {"type": "object", "properties": {
         "bots": {"type": "integer", "minimum": 1, "maximum": 8, "description": "Default 4"}}}},
    {"name": "run_export",
     "description": "Release builds for Linux and Windows plus the smoke test (tools/export.sh; minutes; needs "
                    "the export templates). smoke_only: only the smoke test on the last Linux build; no_smoke: "
                    "only build. Returns the [export] lines.",
     "inputSchema": {"type": "object", "properties": {
         "smoke_only": {"type": "boolean"}, "no_smoke": {"type": "boolean"}}}},
    {"name": "wiki_check",
     "description": "tools/wiki.sh --check: whether the player wiki's tables match content/ (run tools/wiki.sh "
                    "to refresh them after content changes).",
     "inputSchema": {"type": "object", "properties": {}}},
]
CHECK_TIMEOUT = 7200
PERF_TIMEOUT = 600
EXPORT_TIMEOUT = 3600
MP_PORT = 24610
NET_PORT = 24565
UNIT_TIMEOUT = 900
SUMMARY_LINES = 60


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


def _run(cmd, timeout, env=None):
    try:
        return subprocess.run(cmd, cwd=ROOT, capture_output=True, text=True, timeout=timeout,
                              env=dict(os.environ, **env) if env else None)
    except subprocess.TimeoutExpired:
        raise ToolError("%s ran over %d s" % (os.path.basename(cmd[0]), timeout))


_ANSI = re.compile(r"\x1b\[[0-9;]*m")


def _plain(text):
    return _ANSI.sub("", text)


def _tail(text, n):
    return "\n".join(text.strip().splitlines()[-n:])


def _number_after(text, label):
    for line in text.splitlines():
        if line.strip().startswith(label):
            parts = line.split()
            if parts and parts[-1].isdigit():
                return int(parts[-1])
            if parts and parts[-1] == "none":
                return 0
    return None


def unit_summary(text, code):
    """Counts and only the failing lines of a tools/test.sh run."""
    lines = text.splitlines()
    keep = []
    for i, line in enumerate(lines):
        low = line.lower()
        if "[failed]" in low or "script error" in low or "parse error" in low or line.startswith("ERROR:") \
                or "shard(s) failed" in low or line.startswith("==== shard"):
            if "[failed]" in low:
                keep.extend(lines[max(0, i - 2):i + 2])  # the script and test names come just above
            elif "error" in low:
                keep.extend(lines[i:i + 3])
            else:
                keep.append(line)
    seen = []
    for line in keep:
        if line not in seen:
            seen.append(line)
    return {"passed": code == 0, "exit_code": code,
            "passing": _number_after(text, "Passing Tests"), "failing": _number_after(text, "Failing Tests") or 0,
            "problems": seen[:SUMMARY_LINES], "more": max(0, len(seen) - SUMMARY_LINES),
            "tail": _tail(text, 4) if code == 0 else _tail(text, 12)}


PASS_LINES_LISTED = 20  # a quick check lists its passing parts; a bigger run only counts them


def check_summary(text, code):
    """A tools/check.sh run: the verdict lines (FAILED, FLAKY, HUNG, Total, the re-runs) always,
    then the failures seen beside others; passing parts are only counted on a big run, so a full
    check (150+ parts) cannot push the verdict out of the summary."""
    lines = text.splitlines()
    verdict, problems, passes, slowest, rerun = [], [], [], [], []
    in_slowest = in_rerun = False
    for l in lines:
        if l.startswith("Slowest parts:"):
            in_slowest, in_rerun = True, False
            continue
        if l.startswith("Running ") and "again, one at a time" in l:
            in_rerun = True
            verdict.append(l)
            continue
        if in_slowest and l.startswith("  "):
            slowest.append(l.strip())
            continue
        in_slowest = False
        if in_rerun and l.startswith("  ") and (": passed alone" in l or ": failed again" in l):
            rerun.append(l.strip())
            continue
        if l.startswith(("FAILED", "FLAKY", "HUNG", "Total:", "All checks passed", "export: skipped")):
            verdict.append(l)
        elif "[scenario] FAIL" in l or "Failing Tests" in l or (l.startswith("[mp]") and "FAIL" in l) \
                or "(hung at quit" in l or (l.startswith("[export]") and "FAIL" in l.upper()):
            problems.append(l)
        elif "[scenario] PASS" in l or "Passing Tests" in l:
            passes.append(l)
    out = {"passed": code == 0, "exit_code": code, "verdict": verdict + rerun,
           "problems": problems[:SUMMARY_LINES], "parts_passed": len(passes),
           "times_csv": "out/check_times.csv", "logs": "out/run/<part>.log"}
    if len(problems) > SUMMARY_LINES:
        out["problems_more"] = len(problems) - SUMMARY_LINES
    if len(passes) <= PASS_LINES_LISTED:
        out["passes"] = passes
    if slowest:
        out["slowest"] = slowest
    if not verdict and not problems:
        out["tail"] = lines[-20:]  # check.sh stopped before its summary (timeout, crash)
    return out


def _start_argv(args):
    """tools/game.sh start arguments for a game_start call."""
    argv = ["start"]
    if "port" in args:
        argv.append("--port=%d" % int(args["port"]))
    level = str(args.get("level", "testlevel")).lstrip("-")
    if not (level == "testlevel" or level.startswith("cavelevel") or level.startswith("seed=")):
        raise ToolError("level must be 'testlevel', 'cavelevel=<n>' or 'seed=<n>'")
    argv.append("--" + level)
    role = str(args.get("role", "single"))
    net_port = int(args.get("net_port", NET_PORT))
    if role not in ("single", "server", "client"):
        raise ToolError("role is single, server or client")
    if role != "single" and (args.get("fast") or args.get("lockstep")):
        raise ToolError("fast and lockstep are for a single game (a server and its clients run in real time)")
    if role == "server":
        argv.append("--server=%d" % net_port)
    elif role == "client":
        argv.append("--connect=%d" % net_port)
    if args.get("windowed"):
        argv.append("--windowed")
    if args.get("fast"):
        if level.startswith("seed="):
            raise ToolError("fast is for the test and cave levels (the full world streams in real time)")
        argv.append("--fast")
    elif args.get("lockstep"):
        argv.append("--lockstep")
    if args.get("args"):
        argv += ["--"] + [str(a) for a in args["args"]]
    return argv


def _started(out):
    try:
        return json.loads(out.splitlines()[-1]).get("result", out)
    except (ValueError, IndexError, AttributeError):
        return out


def start_mp(args):
    """A server and its clients; stops the ones started when one fails."""
    base = int(args.get("port", MP_PORT))
    net_port = int(args.get("net_port", NET_PORT))
    level = args.get("level", "testlevel")
    clients = int(args.get("clients", 2))
    if not 1 <= clients <= 4:
        raise ToolError("clients is 1 to 4")
    started = []
    try:
        out = _game_sh(_start_argv({"port": base, "level": level, "role": "server", "net_port": net_port,
                                    "args": args.get("args", [])}), 200)
        started.append(base)
        result = {"server": {"port": base, "net_port": net_port, "ping": _started(out)}, "clients": []}
        for i in range(1, clients + 1):
            cargs = ["--name=Bot%d" % i] + [str(a) for a in args.get("client_args", [])]
            out = _game_sh(_start_argv({"port": base + i, "role": "client", "net_port": net_port,
                                        "args": cargs}), 200)
            started.append(base + i)
            result["clients"].append({"port": base + i, "name": "Bot%d" % i, "ping": _started(out)})
    except (ToolError, subprocess.TimeoutExpired) as e:
        for port in started:
            try:
                _game_sh(["--port=%d" % port, "stop"], 30)
            except (ToolError, subprocess.TimeoutExpired):
                pass
        raise ToolError("could not start the multiplayer game (stopped what had started): %s" % e)
    return result


def perf_summary(text, code):
    path = os.path.join(ROOT, "out", "perf_server", "perf.json")
    try:
        with open(path) as f:
            perf = json.load(f)
    except (OSError, ValueError):
        perf = None
    if isinstance(perf, dict) and isinstance(perf.get("notes"), dict):
        perf["notes"].pop("parts", None)  # the same numbers as the table in `lines`
        perf.pop("screenshots", None)
    lines = [l for l in text.splitlines() if l.startswith("[perf]") or "ms/s" in l or "measured" in l]
    return {"passed": code == 0, "exit_code": code, "perf": perf, "lines": lines[:SUMMARY_LINES],
            "logs": "out/perf_server/log.txt, out/perf_bot<n>/log.txt"}


def export_summary(text, code):
    lines = [l for l in text.splitlines() if l.startswith("[export]") or l.startswith("  ")]
    return {"passed": code == 0, "exit_code": code, "lines": lines[:SUMMARY_LINES] or _tail(text, 20).splitlines(),
            "logs": "out/export/"}


def call_tool(name, args):
    """MCP content list for one tool call; raises ToolError."""
    if name == "game_start":
        return _text(_game_sh(_start_argv(args), 200))
    if name == "game_start_mp":
        return _text(start_mp(args))
    if name == "game_save_scenario":
        try:
            path, source, n = probe_scenario.save(_port(args), str(args.get("name", "")),
                                                  str(args.get("description", "")),
                                                  [str(c) for c in args.get("checks", [])],
                                                  bool(args.get("overwrite")))
        except probe_scenario.ProbeError as e:
            raise ToolError(str(e))
        return _text({"path": os.path.relpath(path, ROOT), "requests": n, "source": source})
    if name == "run_perf":
        bots = int(args.get("bots", 4))
        if not 1 <= bots <= 8:
            raise ToolError("bots is 1 to 8")
        p = _run([os.path.join(ROOT, "tools", "run_perf_server.sh")], PERF_TIMEOUT, {"PERF_BOTS": str(bots)})
        return _text(perf_summary(_plain(p.stdout + p.stderr), p.returncode))
    if name == "run_export":
        if args.get("smoke_only") and args.get("no_smoke"):
            raise ToolError("smoke_only and no_smoke together leave nothing to do")
        cmd = [os.path.join(ROOT, "tools", "export.sh")]
        if args.get("smoke_only"):
            cmd.append("--smoke-only")
        if args.get("no_smoke"):
            cmd.append("--no-smoke")
        p = _run(cmd, EXPORT_TIMEOUT)
        return _text(export_summary(_plain(p.stdout + p.stderr), p.returncode))
    if name == "game_cmd":
        return _text(_bridge(args, {"op": "cmd", "line": str(args.get("line", ""))}))
    if name == "game_state":
        req = {"op": "state"}
        if "radius" in args:
            req["radius"] = float(args["radius"])
        return _text(_bridge(args, req))
    if name == "game_step":
        n = int(args.get("n", 1))
        req = {"op": "step", "n": n}
        for key in ("until", "state"):
            if key in args:
                req[key] = args[key]
        return _text(_bridge(args, req, game_bridge.step_timeout(n)))
    if name == "game_input":
        req = {"op": "input"}
        for key in ("press", "release", "release_all", "look", "n", "state"):
            if key in args:
                req[key] = args[key]
        return _text(_bridge(args, req, game_bridge.step_timeout(int(args.get("n", 0)))))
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
        if args.get("all"):
            return _text(_game_sh(["stop-all"], 120) or "stopped all")
        argv = ["--port=%d" % _port(args), "stop"]
        return _text(_game_sh(argv, 30) or "stopped")
    if name == "run_scenario":
        scenario = str(args.get("name", ""))
        if not scenario or scenario.startswith("-") or ".." in scenario:
            raise ToolError("a scenario name is needed")
        script = "screenshot.sh" if args.get("visual") else "run_scenario.sh"
        cmd = [os.path.join(ROOT, "tools", script), scenario] + [str(a) for a in args.get("args", [])]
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
        if args.get("brief"):
            result = {k: result[k] for k in ("scenario", "passed", "failures", "exit_code") if k in result}
        return _text(result)
    if name == "run_unit_tests":
        cmd = [os.path.join(ROOT, "tools", "test.sh")]
        select = str(args.get("select", "")).strip()
        if select:
            if select.startswith("-") or "/" in select:
                raise ToolError("select is a script name pattern, e.g. test_bridge_request")
            cmd.append("-gselect=" + select)
        p = _run(cmd, UNIT_TIMEOUT, {"REIMPORT": "1"} if args.get("reimport") else None)
        return _text(unit_summary(_plain(p.stdout + p.stderr), p.returncode))
    if name == "run_check":
        cmd = [os.path.join(ROOT, "tools", "check.sh")]
        if "jobs" in args:
            cmd += ["-j", str(int(args["jobs"]))]
        scen = [str(x) for x in args.get("scenarios", [])]
        if any(x.startswith("-") or "/" in x or ".." in x for x in scen):
            raise ToolError("scenario names only")
        tag = str(args.get("tag", "")).strip()
        if tag:
            if tag not in ("smoke", "world"):
                raise ToolError("tag is smoke or world (visual scenarios: run_scenario with visual=true)")
            cmd += ["--tag", tag]
        cmd += scen
        if not scen and not tag and not args.get("full"):
            raise ToolError("name scenarios or a tag; the full check needs full=true (only when the owner asked)")
        p = _run(cmd, CHECK_TIMEOUT)
        return _text(check_summary(_plain(p.stdout + p.stderr), p.returncode))
    if name == "wiki_check":
        p = _run([os.path.join(ROOT, "tools", "wiki.sh"), "--check"], 300)
        return _text({"up_to_date": p.returncode == 0, "exit_code": p.returncode,
                      "output": _tail(p.stdout + p.stderr, 30)})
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


def selftest():
    """check_summary on a full run shaped like 2026-12-30's (158 parts, 4 flaky, mp failing)
    and on a quick check that passed."""
    bad = []
    full = ["Passing Tests 1600 (unit tests: 15.5 s)"]
    full += ["[scenario] PASS: s%d (3 checks, 0 failures) (9.0 s)" % i for i in range(150)]
    full += ["[scenario] PASS: slow (1 checks, 0 failures) (hung at quit, killed) (99.0 s)",
             "[scenario] FAIL: Terrain should load [scenario] FAIL: flythrough (2 checks, 1 failures) (57.2 s)",
             "[mp] server FAIL (see out/mp_server/log.txt)", "(mp test: 390.1 s)",
             "Running 1 failed scenario(s) again, one at a time:",
             "  flythrough: passed alone (30.3 s), flaky under load (log: out/run/flythrough.parallel.log)",
             "", "Slowest parts:", "    390.1 s  mp_test", "    101.6 s  perf_full",
             "Total: 585.2 s (9m 45s) with -j 8; times kept in out/check_times.csv",
             "HUNG AT QUIT (passed, then killed by the time limit): slow",
             "FLAKY (failed beside others, passed alone): flythrough",
             "FAILED: multiplayer test (see out/mp_test.txt)"]
    s = check_summary("\n".join(full), 1)
    joined = "\n".join(s["verdict"])
    for want in ("Total: 585.2", "FLAKY (", "HUNG AT QUIT", "FAILED: multiplayer", "flythrough: passed alone"):
        if want not in joined:
            bad.append("full: verdict lacks %r" % want)
    if not any("[mp] server FAIL" in l for l in s["problems"]):
        bad.append("full: mp failure not in problems")
    if not any("hung at quit" in l for l in s["problems"]):
        bad.append("full: hung part not in problems")
    if s["parts_passed"] != 151 or "passes" in s:
        bad.append("full: passes should be counted (151), not listed: %r" % s.get("parts_passed"))
    if s["slowest"][:1] != ["390.1 s  mp_test"]:
        bad.append("full: slowest %r" % s.get("slowest"))
    quick = ["Passing Tests 1600 (unit tests: 15.0 s)", "[scenario] PASS: xp (4 checks, 0 failures) (8.0 s)",
             "Total: 20.1 s (0m 20s) with -j 8; times kept in out/check_times.csv", "All checks passed."]
    q = check_summary("\n".join(quick), 0)
    if len(q.get("passes", [])) != 2 or q["problems"] or "All checks passed." not in q["verdict"]:
        bad.append("quick: %r" % q)
    cut = check_summary("some error\nkilled", 124)
    if "tail" not in cut:
        bad.append("no summary: tail missing")
    if bad:
        print("selftest FAIL:\n" + "\n".join(bad))
        return 1
    print("selftest ok")
    return 0


if __name__ == "__main__":
    if sys.argv[1:] == ["--selftest"]:
        sys.exit(selftest())
    main()
