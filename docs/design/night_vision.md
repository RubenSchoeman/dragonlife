# Night vision and keeping the head out of walls

Owner request 2026-12-29 (branch `feature/night-vision-fp-clip`): "the player sees through the walls of the caves when playing first person as dragon ... keep the dragon's head from clipping through things. I also want to give the dragons night vision. It must be an ability that can be upgraded."

## Head out of the walls

**The bug.** The first-person camera sits on the drawn head (`DragonModel.eye_position`, on the nose). Only the torso has a collision capsule; neck and head do not collide. With the long neck and the wide head turn (gecko climb, about 120° each side), the snout easily goes into a cave wall or roof, and the camera then looks out from inside the rock (the voxel mesh's back faces are culled, so the cave shows from outside). Scenario `cave_view` measured this before the fix: in a narrow tunnel the eye was inside the rock in 1089 of 1090 frames, up to 1.6 m deep.

**The fix, two layers** (`HeadClearance`, plain rules; `DragonCamera` does the casts):

1. **The eye (a guarantee).** Each frame in first person a sphere (`EYE_RADIUS` 0.15 m, well over the 0.05 m near plane's corners) is swept against the terrain from the middle of the dragon's collision capsule (`DragonCamera.body_anchor`, always in the open because the body collides) toward the eye. The camera sits where the sweep stopped (`clear_eye`). Level and rolled (climbing) first person both use it. So the view can never start inside rock, however the head is posed.
2. **The head (looks).** For the local player's dragon the camera sweeps the same sphere from the capsule to the snout tip plus a margin (0.25 m × size). Blocked: the neck pulls in (`head_pull` up at 6/s); the animator shrinks the rest offsets of neck2, neck3 and the head by `neck_scale` (down to 35 % of the neck's length), so the head draws back toward the chest along the neck's own curve. It stretches out again (1.5/s) only once the snout would be clear with the neck fully out (`full_tip`), so it does not flicker at the edge. Other dragons are not checked (cost; their heads are seen from outside, where a little clipping matters less).

Cost: at most three sphere casts a frame, for the local player only. Headless (no model) only the eye sweep runs.

Not done: tree trunks (not in the physics world) and other dragons do not stop the eye; NPC dragons' heads may still poke into walls.

## Night vision

An ability every hatched dragon has: **G** (`night_vision` action, rebindable) turns it on and off. It is a **charge, like the hunt sense** (owner play-test 2026-12-29): a full charge lasts `DragonDef.night_seconds` (30 s), runs down while on and turns off when empty; while off it fills again, a full charge in `night_cooldown` (60 s); it may start once a quarter is back ("Your eyes need rest (n s)"). It is a view on this machine only: nothing is sent, other players see nothing, the server knows nothing about it (the upgrade's rank is server state as usual), and the charge is kept on the client (cheating it only changes your own picture). Eggs and dead dragons cannot use it.

What it does (`NightVisionRules`, applied by `NightVision` through `SkyRig`):
- The eyes adjust over 0.6 s (`level`). It shows only in the dark: strength = level × smoothstep of darkness, darkness = max(1 − daylight, how far in a cave the camera is). On a bright day it does nothing.
- The ambient light is raised to at least `AMBIENT` (1.4) in a neutral grey; colour saturation drops to 80 %. The brightness does not change with upgrades (owner: the first level is bright enough).
- Cave rock and cave decor take that ambient light again: their shaders cut sky light underground to 4 % (`AO`), and the `night_vision` shader global (set to the strength each frame) lifts that cut.
- The fog is thinned to the reach (`night_range` 60 m; density at most 0.7 / reach, about half faded at the reach).

**HUD:** an action bar slot after the display (`night`, an eye icon, the key from the InputMap): lit while on; the sweep is the charge used; the number is the seconds left while on, or the wait before it may start while resting.

**Upgrade "Night eyes"** (`content/upgrades/night_eyes.tres`, group `night`, +20 % a rank, 5 a tier): lengthens `night_seconds` (the U menu shows the time). The reach and the rest time stay. Like every upgrade it follows `UpgradeRules` (ratios, tiers).

Owner play-test 1 (2026-12-29): too green, only changed the colour of the dragon's glow and did not see further. Causes: the terrain shader's underground `AO` swallowed the ambient lift; at a 30 m reach the night-vision fog came out thicker than the cave fog; a tinted light round the head recoloured the glow. Fixed as above. Play-test 2: the brightness is enough, so the upgrade buys time instead; a charge that refills; a HUD slot; the dragons' cave glow removed.

## Glowing eyes

The light every dragon carried in caves (`DragonGlow`) is gone (owner: not needed with night vision). Instead its **eyes glow in the dark**: the eyes are a mesh of their own (`DragonMeshBuilder.build_eyes`, skinned to the head bone, no shadow) with an emissive material in `DragonDef.glow_color`; `DragonEyes` sets the emission each frame to `EYE_GLOW` (3) × `NightVisionRules.eye_glow(darkness)` (smoothstep 0.2–0.8 of the same darkness). Emission lights nothing round it, so it costs no light. Every dragon's eyes glow on every machine (seen by the darkness where this machine's camera is), not dead ones.

Console `nightvision [on|off|show|dark <0..1>]`. Scenario `cave_view` (also the charge running out, the rest, Night eyes lasting longer, the eyes glowing), `caves` (eyes glow in a cavern; the rock shot now under night vision). Unit tests `test_night_vision_rules`, `test_head_clearance`, `test_dragon_animator` (neck pull), `test_upgrade_rules` (Night eyes), `test_hud_layout` (the slot).
