# Contributing to DragonLife

## Branches

| Branch | What it is | Who writes to it |
|---|---|---|
| `main` | The stable game. Always plays and passes the tests. | Only merges from `staging`, by pull request |
| `staging` | Where finished features meet and are tested together. | Only merges from feature branches, by pull request |
| `feature/<name>`, `fix/<name>` | One feature or fix each, branched from `staging`. | The person working on it |

```
feature/trade ──┐
fix/fauna-spawn ┼──► staging ──(tested, plays well)──► main
feature/...    ─┘
```

Never commit straight to `main` or `staging`.

## Working on a feature

1. Start from an up-to-date `staging`:
   ```bash
   git switch staging
   git pull
   git switch -c feature/trade
   ```
2. Name the branch `feature/<short-name>` for new things, or `fix/<short-name>` for bugs, in lowercase with dashes. Keep each branch to one feature or fix, so it can be reviewed and merged on its own.
3. Commit in small steps, one commit per finished task, with a message that says what changed. Push the branch often:
   ```bash
   git push -u origin feature/trade
   ```
4. Run the quick check before opening a pull request:
   - the unit tests and the scenarios of the systems you touched: `tools/check.sh <scenario>...`
   - scenarios run on a test level (`TEST_LEVEL` or `CAVE_LEVEL`) whenever they can; the full world only when the scenario needs it, with the reason in its doc comment (see CLAUDE.md, "Test levels first")
   - add `mp` if you changed networking: `tools/check.sh <scenario>... mp`
   - Claude Code runs the same checks through the project's MCP tools (`run_check`, `run_unit_tests`, `run_scenario`; `.mcp.json`), not the scripts: a hook in `.claude/settings.json` stops it running them in Bash. If Claude says the `dragonlife` MCP server is not connected, run `/mcp` in Claude Code.

   You don't need the full check (see below) for a normal pull request.
5. If `staging` has moved on while you worked, bring it into your branch and test again:
   ```bash
   git fetch
   git merge origin/staging
   ```
6. Open a pull request **into `staging`** (not `main`). Say what it does, how to try it in the game (console commands help), and which tests you ran.
7. Once it's merged, delete the branch.

## From staging to main

When `staging` holds one or more finished features:

1. Play-test it, multiplayer too if networking changed. If a full check is due (see below), run it on `staging` first.
2. Open a pull request from `staging` into `main` and merge it. Use a merge commit, not squash, so the two branches keep the same history.

If something broken reaches `main`, fix it on a `fix/` branch from `staging`, merge that into `staging`, and then bring `staging` into `main` again.

## When to ask for a full check

`tools/check.sh` with no names runs every unit test and scenario, the multiplayer test and the export. It runs 8 games side by side but still takes a while, mostly in the scenarios that need the full world. `tools/check.sh --tag smoke` is a core check of about 40 s in between. Nobody runs it by default: not for each pull request, not at the end of each phase, and not every time `staging` goes into `main`. The quick check is the default.

Ask for a full check, in the pull request or to the owner, when there's a reason to expect breakage beyond the systems the quick check covered:

- shared core code that many systems use changed: `Session`, the network protocol, save formats and migrations, world or terrain generation, fauna spawning, `ContentRegistry`, the stat system;
- content changed in a way that shifts the world everywhere, such as new animal kinds, biomes or rebalanced numbers that many scenarios depend on;
- several features have landed on `staging` since the last full check, especially from different people;
- a release build is about to go out;
- a quick check passed but something else (a play-test, an odd failure) suggests wider trouble.

Claude follows the same rule: it tells you when it thinks a full check is needed and why, and only runs it when you agree.

## Shared docs and merge conflicts

Several people editing the same lines of `docs/PROGRESS.md`, `docs/ROADMAP.md` or `docs/DECISIONS.md` will clash. To avoid it:

- Add new entries at the end of a section instead of rewriting other people's entries.
- In `PROGRESS.md`, keep your branch's status in its own paragraph that starts with the branch name while you work; play-test checklists go in `docs/PLAYTEST.md`.
- The docs come with the work, never in a pull request of their own. Before you open your pull request, make its last commit write `PROGRESS.md` and `docs/progress_archive.md` as they will read once it is merged: your branch's paragraph moves to the top of the archive ("merged into `staging` by PR #N"), and `PROGRESS.md` shows the state after the merge. Once the pull request is open, add its number on the same branch. If the pull request changes before it is merged, update these docs on its branch too.
- Save files that come with a format version (see rule 7 in `CLAUDE.md`) are a hot spot. If two branches both bump the same format version, the second one to merge takes the next number and adds its own migration.
- Network protocol numbers work the same way: the second branch to merge takes the next number.

## Code rules

See [CLAUDE.md](CLAUDE.md) for the architecture rules and conventions, and [docs/ADDING_CONTENT.md](docs/ADDING_CONTENT.md) for adding dragons, foods, animals, abilities and so on. In short: typed GDScript, game rules in plain classes with a unit test, a scenario for every feature players can see, and content as resources under `content/`.
