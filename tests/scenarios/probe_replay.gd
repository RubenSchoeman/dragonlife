extends ProbeScenario
## feature/mcp-gaps (2026-12-30): a probe saved with the MCP tool
## game_save_scenario, kept so ProbeScenario (src/testing/probe_scenario.gd)
## stays working: the adult walks 2 s with move_forward held, flaps and takes
## off, then climbs. Made by game_start fast=true args=["--start=adult"],
## game_input, game_eval, game_step with until (docs/design/test_bridge.md).

const TEST_LEVEL := true
## Fast game time (tools/run_scenario.sh: --fixed-fps 60); see Scenario.game_seconds().
const FAST := true
const START_STAGE := &"adult"
const TAGS := ["smoke"]


func run() -> void:
	if not await wait_until_ready():
		return
	await keys(["move_forward"], [], false, [], 120)
	check(bool(eval_expr("dragon.is_grounded()")) == true, "dragon.is_grounded() is true")
	note("eval_1", eval_expr("dragon.global_position.length()"))  # the probe: 15.2801389694214
	await keys(["flap"], [], false, [], 0)
	check(await step(600, "dragon.motion.mode == 1"), "dragon.motion.mode == 1 within 600 ticks (the probe: 3)")
	await step(60)
	check(bool(eval_expr("dragon.global_position.y > 12.5")), "dragon.global_position.y > 12.5")
	release_keys()
