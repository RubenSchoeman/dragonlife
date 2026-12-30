#!/usr/bin/env python3
"""Claude Code PreToolUse hook (.claude/settings.json): Claude runs the tests
and drives the live game through the dragonlife MCP tools, not Bash.

Reads the hook's JSON on stdin; when a Bash command runs a test script (or
GUT or a scenario directly), answers "deny" with the MCP tool to use. People
running the scripts in their own terminal are not affected. Escape hatch,
only when the MCP server is not connected: put DRAGONLIFE_BASH_TESTS=1 in
the command and tell the owner why. See docs/design/test_bridge.md.
"""
import json
import re
import sys

ESCAPE = "DRAGONLIFE_BASH_TESTS=1"

# Where a command starts: the line's start, after ; & | or $(, after
# bash/sh/exec/nohup/time/timeout <s>/env, and after VAR=value words. So
# `grep tools/check.sh CLAUDE.md` is not running the script. Matched on the
# shell code only (`code_only`): heredoc bodies and quoted strings are text
# (Python scripts, commit messages, markdown), not commands.
START = r"(?:^|[;&|\n]|\$\()\s*(?:(?:bash|sh|exec|nohup|time|env|timeout\s+\S+)\s+|[A-Za-z_][A-Za-z0-9_]*=\S*\s+)*"

_HEREDOC = re.compile(r"<<-?\s*(['\"]?)(\w+)\1[^\n]*\n.*?\n\s*\2\s*(?=\n|$)", re.DOTALL)
_QUOTED = re.compile(r"'[^']*'|\"(?:[^\"\\\\]|\\\\.)*\"")


def code_only(command):
    """The command with heredoc bodies and quoted strings blanked out."""
    command = _HEREDOC.sub("<<HEREDOC", command)
    return _QUOTED.sub("''", command)


def _script(name):
    return START + r"(?:\S*/)?tools/" + name + r"(?:\s|$|[;&|)])"


# A Godot binary started on GUT or a scenario.
GODOT = r"(?:godot\S*|\$\{?GODOT\}?)\s[^;&|]*"

# (pattern, the MCP tool to use instead)
RULES = [
    (_script(r"test\.sh") + "|" + START + GODOT + r"gut_cmdln",
     "run_unit_tests (select=<script>, reimport=true after a new class_name)"),
    (_script(r"check\.sh"), "run_check (scenarios=[...] for the quick check, tag='smoke' for the core check; "
                             "add 'mp' to scenarios for the multiplayer test)"),
    (_script(r"run_scenario\.sh") + "|" + START + GODOT + r"--scenario=", "run_scenario (brief=true for just the verdict)"),
    (_script(r"screenshot\.sh"), "run_scenario with visual=true"),
    (_script(r"run_mp_test\.sh"), "run_check with scenarios=['mp']"),
    (_script(r"run_perf_server\.sh"), "run_perf (bots=<n>)"),
    (_script(r"export\.sh"), "run_export (smoke_only=true / no_smoke=true)"),
    (START + r"(?:\S*/)?tools/wiki\.sh\s+--check", "wiki_check"),
    (_script(r"game\.sh"), "game_start (fast=true on a test level), game_start_mp, game_input, game_step, "
                            "game_state, game_cmd, game_eval, game_log, game_stop, game_save_scenario"),
]


def verdict(command):
    """The deny reason for a Bash command, or None to let it run."""
    if ESCAPE in command:
        return None
    code = code_only(command)
    for pattern, tool in RULES:
        if re.search(pattern, code, re.IGNORECASE):
            return ("DragonLife: run tests and the live game through the dragonlife MCP tools, not Bash. "
                    "Use %s. Only if the MCP server is not connected (then ask the owner to run /mcp), "
                    "prefix the command with %s and say so." % (tool, ESCAPE))
    return None


# (command, denied?) for --selftest.
CASES = [
    ("tools/check.sh --tag smoke", True), ("cd /x && tools/test.sh -gselect=a", True),
    ("REIMPORT=1 tools/test.sh", True), ("./tools/run_scenario.sh raid", True),
    ("timeout 60 tools/screenshot.sh sky", True), ("/home/r/p/tools/game.sh state", True),
    ("x=$(tools/check.sh a)", True), ("tools/wiki.sh --check", True), ("tools/run_mp_test.sh", True),
    ("godot --headless -s addons/gut/gut_cmdln.gd", True), ("$GODOT --headless --path . -- --scenario=raid", True),
    ("tools/wiki.sh", False), ("grep -n tools/check.sh CLAUDE.md", False), ("sed -i s/a/b/ tools/test.sh", False),
    ("cat tools/game.sh", False), ("git commit -m 'run tools/check.sh'", False),
    ("grep -- --scenario= tools/run_scenario.sh", False), ("DRAGONLIFE_BASH_TESTS=1 tools/check.sh x", False),
    ("tools/export.sh --no-smoke", True), ("PERF_BOTS=2 tools/run_perf_server.sh", True),
    ("cat tools/export.sh", False), ("tools/clean.sh", False),
    ("python3 - <<'EOF'\ns = 'x'\ntools/check.sh <scenarios> | tools/test.sh\nEOF\necho done", False),
    ("cat > f.md <<EOF\n(MCP `run_check`, i.e. `tools/check.sh a`)\nEOF", False),
    ("python3 -c \"import x; print('| tools/test.sh')\"", False),
    ("python3 - <<'EOF'\nprint(1)\nEOF\ntools/check.sh a", True),
    ("echo a | tools/test.sh", True), ("cd x\ntools/check.sh a", True),
]


def selftest():
    bad = [(c, d) for c, d in CASES if (verdict(c) is not None) != d]
    for c, d in bad:
        print("WRONG: %r should be %s" % (c, "denied" if d else "allowed"))
    print("bash_guard: %d of %d cases right" % (len(CASES) - len(bad), len(CASES)))
    return 1 if bad else 0


def main():
    if sys.argv[1:] == ["--selftest"]:
        return selftest()
    try:
        data = json.load(sys.stdin)
    except ValueError:
        return 0
    if data.get("tool_name") != "Bash":
        return 0
    reason = verdict(str((data.get("tool_input") or {}).get("command", "")))
    if reason:
        print(json.dumps({"hookSpecificOutput": {"hookEventName": "PreToolUse",
                                                 "permissionDecision": "deny",
                                                 "permissionDecisionReason": reason}}))
    return 0


if __name__ == "__main__":
    sys.exit(main())
