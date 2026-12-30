#!/usr/bin/env python3
"""Saves a live-game probe as a scenario (tests/scenarios/<name>.gd).

Standard library only. Reads out/game/<port>.start.json (how tools/game.sh
started the game) and out/game/<port>.probe.jsonl (every successful cmd,
input, step and eval request with its answer, kept by game_bridge.py) and
writes a ProbeScenario (src/testing/probe_scenario.gd) that replays them:

  cmd    -> cmd("<line>")
  input  -> await keys([...], [...], release_all, [yaw, pitch], n)
  step   -> await step(n[, "<until>"]); an `until` the probe met becomes a check
  eval   -> a true/false answer becomes a check that it comes out the same;
            any other answer becomes a note (with the probe's value beside it)

plus the extra `checks` (Expressions that must be true at the end).

    probe_scenario.py [--port=N] [--overwrite] <name> [description]
    probe_scenario.py --selftest

Used by the MCP tool game_save_scenario. See docs/design/test_bridge.md.
"""
import json
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import game_bridge  # noqa: E402

ROOT = game_bridge.ROOT
NAME = re.compile(r"^[a-z][a-z0-9_]*$")


class ProbeError(Exception):
    pass


def gd(value):
    """A GDScript literal for a JSON value (strings, numbers, bools, arrays)."""
    if isinstance(value, bool):
        return "true" if value else "false"
    if isinstance(value, str):
        return json.dumps(value, ensure_ascii=False)
    if isinstance(value, (int, float)):
        return repr(value)
    if isinstance(value, list):
        return "[" + ", ".join(gd(v) for v in value) + "]"
    raise ProbeError("cannot write %r as GDScript" % (value,))


def header(start):
    """The scenario's constants from how the game was started, and notes on
    what could not be carried over."""
    if start.get("role", "single") != "single":
        raise ProbeError("only a single game can be saved as a scenario (this one is a %s)" % start["role"])
    consts, notes = [], []
    level = (start.get("level") or ["--testlevel"])[0]
    if level == "--testlevel":
        consts.append("const TEST_LEVEL := true")
    elif level.startswith("--cavelevel"):
        n = level.split("=", 1)[1] if "=" in level else "1"
        consts.append("const CAVE_LEVEL := %d" % int(n))
    else:
        notes.append("The probe ran on the full world (%s): run_scenario needs args=[\"%s\"] for the same seed."
                     % (level, level))
    if start.get("fast"):
        if start.get("lockstep") is False:
            notes.append("The probe was fast but not lockstep.")
        consts.append("## Fast game time (tools/run_scenario.sh: --fixed-fps 60); see Scenario.game_seconds().")
        consts.append("const FAST := true")
    elif not start.get("lockstep"):
        notes.append("The probe ran in real time without lockstep: game time passed between its requests, "
                     "which this replay leaves out.")
    stage = "egg"  # a bridge game starts at the game's default stage
    for a in start.get("args", []):
        key, _, val = a.lstrip("-").partition("=")
        if key == "start":
            stage = val
        elif key == "dragon":
            consts.append("const DRAGON_TYPE := &%s" % gd(val))
        elif key == "body":
            consts.append("const BODY := %s" % gd(val))
        else:
            notes.append("Game argument %s is not carried over (pass it with run_scenario args)." % a)
    consts.append("const START_STAGE := &%s" % gd(stage))
    return consts, notes


def body(entries, checks):
    lines = []
    evals = 0
    for e in entries:
        req, result = e.get("req", {}), e.get("result")
        op = req.get("op")
        if op == "cmd":
            lines.append("cmd(%s)" % gd(req.get("line", "")))
        elif op == "input":
            look = req.get("look") or []
            lines.append("await keys(%s, %s, %s, %s, %d)" % (
                gd(list(req.get("press", []))), gd(list(req.get("release", []))),
                gd(bool(req.get("release_all", False))), gd(list(look)), int(req.get("n", 0))))
        elif op == "step":
            n = int(req.get("n", 1))
            until = req.get("until")
            if not until:
                lines.append("await step(%d)" % n)
            elif isinstance(result, dict) and result.get("until_met"):
                ticks = result.get("physics_frames")
                lines.append("check(await step(%d, %s), %s)" % (
                    n, gd(until), gd("%s within %d ticks (the probe: %s)" % (until, n, ticks))))
            else:
                lines.append("await step(%d, %s)  # not met in the probe" % (n, gd(until)))
        elif op == "eval":
            expr = req.get("expr", "")
            if isinstance(result, bool):
                lines.append("check(bool(eval_expr(%s)) == %s, %s)" % (
                    gd(expr), gd(result), gd("%s is %s" % (expr, gd(result)))))
            else:
                evals += 1
                shown = json.dumps(result, ensure_ascii=False)
                if len(shown) > 80:
                    shown = shown[:77] + "..."
                lines.append("note(\"eval_%d\", eval_expr(%s))  # the probe: %s" % (evals, gd(expr), shown))
    for c in checks or []:
        lines.append("check(bool(eval_expr(%s)), %s)" % (gd(c), gd(c)))
    lines.append("release_keys()")
    return lines


def generate(name, start, entries, description="", checks=None):
    """The GDScript source of the scenario."""
    if not NAME.match(name):
        raise ProbeError("a scenario name is lower_snake_case, e.g. flap_takeoff")
    consts, notes = header(start)
    if not entries and not checks:
        raise ProbeError("the probe has no requests to replay (cmd, input, step, eval) and no checks were given")
    doc = description.strip() or "Saved from a live-game probe."
    out = ["extends ProbeScenario"]
    out += ["## " + l if l else "##" for l in doc.splitlines()]
    out.append("## Saved from a live-game probe (game_save_scenario); edit freely.")
    out += ["## Note: " + n for n in notes]
    out.append("")
    out += consts
    out += ["", "", "func run() -> void:", "\tif not await wait_until_ready():", "\t\treturn"]
    out += ["\t" + l for l in body(entries, checks)]
    return "\n".join(out) + "\n"


def load(port):
    def read_json(path):
        try:
            with open(path) as f:
                return json.load(f)
        except (OSError, ValueError):
            raise ProbeError("no %s: start the game with game_start (tools/game.sh start)" % path)
    start = read_json(os.path.join(game_bridge.GAME_DIR, "%d.start.json" % port))
    entries = []
    try:
        with open(game_bridge.probe_path(port)) as f:
            entries = [json.loads(l) for l in f if l.strip()]
    except OSError:
        pass
    return start, entries


def save(port, name, description="", checks=None, overwrite=False):
    """Writes tests/scenarios/<name>.gd; returns (path, source, requests replayed)."""
    start, entries = load(port)
    source = generate(name, start, entries, description, checks)
    path = os.path.join(ROOT, "tests", "scenarios", name + ".gd")
    if os.path.exists(path) and not overwrite:
        raise ProbeError("tests/scenarios/%s.gd exists (overwrite=true to replace it)" % name)
    with open(path, "w") as f:
        f.write(source)
    return path, source, len(entries)


def selftest():
    start = {"role": "single", "fast": True, "lockstep": True, "level": ["--testlevel"],
             "args": ["--start=adult", "--dragon=water", "--weird"]}
    entries = [
        {"req": {"op": "cmd", "line": "tp 0 20 \"x\""}, "result": "ok"},
        {"req": {"op": "input", "press": ["move_forward"], "n": 120}, "result": {"held": []}},
        {"req": {"op": "input", "press": ["flap"]}, "result": {"held": ["flap"]}},
        {"req": {"op": "step", "n": 600, "until": "dragon.motion.mode == 1"},
         "result": {"until_met": True, "physics_frames": 3}},
        {"req": {"op": "step", "n": 10, "until": "false"}, "result": {"until_met": False}},
        {"req": {"op": "step", "n": 5}, "result": {}},
        {"req": {"op": "eval", "expr": "dragon.is_grounded()"}, "result": False},
        {"req": {"op": "eval", "expr": "dragon.motion.velocity.length()"}, "result": 4.5},
    ]
    src = generate("probe_selftest", start, entries, "A test.", ["dragon != null"])
    expect = [
        "extends ProbeScenario", "const TEST_LEVEL := true", "const FAST := true",
        "const DRAGON_TYPE := &\"water\"", "const START_STAGE := &\"adult\"",
        "Game argument --weird is not carried over",
        "\tcmd(\"tp 0 20 \\\"x\\\"\")",
        "\tawait keys([\"move_forward\"], [], false, [], 120)",
        "\tawait keys([\"flap\"], [], false, [], 0)",
        "\tcheck(await step(600, \"dragon.motion.mode == 1\"), ",
        "\tawait step(10, \"false\")  # not met in the probe",
        "\tawait step(5)",
        "\tcheck(bool(eval_expr(\"dragon.is_grounded()\")) == false, ",
        "\tnote(\"eval_1\", eval_expr(\"dragon.motion.velocity.length()\"))  # the probe: 4.5",
        "\tcheck(bool(eval_expr(\"dragon != null\")), \"dragon != null\")",
        "\trelease_keys()",
    ]
    bad = [e for e in expect if e not in src]
    for case, fn in (("server", lambda: generate("x", dict(start, role="server"), entries)),
                     ("bad name", lambda: generate("Bad-Name", start, entries)),
                     ("empty", lambda: generate("x", start, []))):
        try:
            fn()
            bad.append("no error for " + case)
        except ProbeError:
            pass
    if "CAVE_LEVEL := 3" not in generate("x", dict(start, level=["--cavelevel=3"]), entries):
        bad.append("cave level")
    if bad:
        print("selftest FAIL:\n" + "\n".join(bad) + "\n---\n" + src)
        return 1
    print("selftest ok")
    return 0


def main(argv):
    if argv == ["--selftest"]:
        return selftest()
    port, overwrite = None, False
    while argv and argv[0].startswith("--"):
        a = argv.pop(0)
        if a.startswith("--port="):
            port = int(a.split("=", 1)[1])
        elif a == "--overwrite":
            overwrite = True
        else:
            print(__doc__, file=sys.stderr)
            return 2
    if not argv:
        print(__doc__, file=sys.stderr)
        return 2
    if port is None:
        try:
            with open(os.path.join(game_bridge.GAME_DIR, "port")) as f:
                port = int(f.read().strip())
        except (OSError, ValueError):
            port = game_bridge.DEFAULT_PORT
    try:
        path, _, n = save(port, argv[0], " ".join(argv[1:]), None, overwrite)
    except ProbeError as e:
        print(e, file=sys.stderr)
        return 1
    print("%s (%d requests replayed)" % (os.path.relpath(path, ROOT), n))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
