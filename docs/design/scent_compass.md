# Scent compass

Owner request 2027-01-01; played as a prototype the same day ("The markers are ok for now. Get it in staging"; no text by the markers). A thin arched line at the top of the screen stands for what the dragon smells in each direction. No N/E/S/W lines: **north** is the only fixed mark (a small brass diamond with an N).

- **Line:** a shallow parabola open at the bottom, for the 180° in front of the view. What is behind sits faint at the nearer end, so turning that way brings it in.
- **Markers:** each dragon smelled is a small parabola open at the bottom, standing on the line in its direction: tall and narrow when near, low and wide when far.
- **Colours:** owner's: red = aggressive toward you, green = might show interest, grey = always a player. Chosen: orange = warns you off, yellow = afraid of you, blue = family (a mother of your kind too), cream = takes no notice.
- **Smell range:** `ScentRules.RANGE`, 1000 m, the same for every dragon and not an upgrade (owner 2027-01-01; the prototype had 300 m).
- **Lairs:** a wild dragon comes into the game only within 600 m of a player (`Territories.SPAWN_RADIUS`) and leaves past 900 m. Further off the compass shows its lair, where it rests, from the seed (`ScentService.lairs_for`), coloured by how the dragon would take the player. Not for a dragon killed lately, a player's mate, or with wild dragons off.

## How

- `ScentRules` (plain): the moods and the range. A wild dragon that is not busy with the player is judged by how it *would* take it in its territory (`AggressionRules.stance`); one that would attack is red even when it could be courted.
- `ScentService` (`Session.scents`): twice a second the server works out each dragon player's smells and sends them when they changed (`scents_smelled`, `PROTOCOL_VERSION` 45). Nothing is saved.
- `ScentCompass`: geometry and drawing, called by `Hud`. Not shown to eggs, the dead or human players.
- Console: `scent` lists what you smell, `scent range <m>`, `scent arch <px>` (0 = a straight line).

- Tests: `test_scent_compass`, scenario `scent_compass`, a check in the multiplayer test (two players smell each other).
- Cost (`perf`, headless, 2027-01-01): `scents` on the server 0.2 ms a second, 0.4 ms at worst; drawing (`later_scent_draw`) 0.09 ms a frame with two markers.

## Left

Perhaps an option to hide the compass.
