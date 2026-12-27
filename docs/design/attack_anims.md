# Attack animations (side branch `feature/attack-anims`, 2026-12-27)

Owner request (2026-12-27): the attacks look **stiff** (a bite only nods the
head and opens the jaw, a claw only swings the right fore leg) and have **no
impact**. Wanted:

- bite and claw get a **wind-up**, a **body lunge** and a **follow-through**;
- claw swipes **alternate left and right**;
- on a hit: a short **forward lunge**, **hit-stop**, **camera shake**, and the
  **target flinching**.

Everything here is looks. What a bite or claw hits, how much it hurts and its
cooldown are decided by the server at the press, as before (`CombatService`).
Nothing in the movement changes: the lunges move the drawn body (the model's
pivot), not the dragon, so client prediction and the move check are untouched.

## The strike curve (`AttackPose`, plain rules)

A strike runs on its own clock from the moment the animator sees `biting` or
`clawing` switch on, to its end, whatever the networked flag does meanwhile
(the flag is a bool sent 20 times a second and is on for 0.3 s). It blends
between three poses: *rest*, *cocked* (wound back) and *through* (past the
point of contact).

| Phase | Time | Weights (cocked, through) |
|---|---|---|
| Wind-up | 0 → `wind` | cocked eases in 0 → 1 (fast start, soft stop) |
| Strike | `wind` → `strike` | cocked → through, accelerating (ease-in: the snap) |
| Follow-through | `strike` → `seconds` | through holds a moment, then eases back to rest |

| Strike | Length | Wind-up ends | Contact |
|---|---|---|---|
| Bite | 0.42 s | 0.07 s | 0.12 s |
| Claw | 0.50 s | 0.10 s | 0.17 s |

The wind-up is short on purpose: the server has already decided the hit at the
press, so a long wind-up would show the blow landing before the strike does.
The impact effects (below) are held back until the contact time, so the
flinch and shake land on the snap.

### Bite

| Part | Cocked | Through |
|---|---|---|
| Head | pitched up 0.35 rad, drawn back | down 0.5 rad |
| Jaw | wide open (0.9) | shuts at contact |
| Neck | raised (0.15 rad per segment) | forward, down (−0.12) |
| Body | leans back 0.12 m, nose up 0.08 rad | lunges forward 0.35 m × size, nose down 0.1 rad |

Holding Mouse 1 after the bite (gripping) keeps the jaw shut and the head low
as before.

### Claw

Each new swipe uses the other fore leg (`claw_side` flips on every start; the
first is the right). Each peer flips on its own, so two players may see
opposite paws on a remote dragon; that is fine for a look.

| Part | Cocked | Through |
|---|---|---|
| Striking upper leg | raised high and forward (1.9 rad), out to its side (0.55) | swept down past the chest (0.2), across under it (−0.35) |
| Striking lower leg | folded (−1.2) | almost straight (−0.2) |
| Chest | turned away from the swipe (0.22 rad) | turned into it (0.3) |
| Body | rolled up on the swiping side (0.12), back 0.1 m | rolled down on it (0.06), forward 0.3 m × size |

## Impact

The server sends one **impact** event per melee blow that took health (a
player's or NPC dragon's bite or claw on an animal, a dragon or a human):
attacker's net id, the target (a body's net id or an animal's id), and the
health it lost. It goes to the peers within the blood range (`BloodRules`),
unreliable, like blood. Breath, fire and falls send none. `ImpactRules`
(plain) turns the health lost and the sizes into the numbers; `ImpactFx` (a
node under the session, every machine) shows them.

| Effect | On | How |
|---|---|---|
| Lunge | the attacker's drawn body | an extra 0.25–0.5 m forward (by damage, × size), decaying in 0.2 s |
| Hit-stop | the attacker's and the target dragon's animators | their clocks run at 5% for 0.05–0.11 s (by damage). Only the poses: the world, the server and movement go on |
| Camera shake | this machine's camera, when its own body struck or was struck | trauma 0.25–0.6 struck, 0.15–0.35 striking; the shake is trauma² × 0.6 m, decaying 2.5 a second; added to the storm shake |
| Flinch | the target: a dragon's animator, or an animal's view | a jolt away from the attacker (body shoved 0.25 m × size, rolled and pitched away 0.25 rad, head thrown back), easing out in 0.35 s |

The event is held back until the attacker's contact time (bite 0.12 s, claw
0.17 s after the press), less the time it took to arrive, so in singleplayer
the effects land on the snap and in multiplayer they are no later than the
event.

Human player bodies take no flinch yet (their view is drawn by the human
pose); they get the camera shake.

## Testing

- Unit `test_attack_pose`: the weights at the phase edges, continuity, side
  alternation, bite and claw poses; the animator's lunge forward at contact,
  hit-stop slowing its clock, flinch shoving away from the blow.
- Unit `test_impact_rules`: numbers grow with damage and stay within bounds;
  the delay to contact.
- Scenario `attack_anims`: a dragon bites and claws an animal and another
  dragon; impact events arrive, the effects fire (flinch, hit-stop, shake
  trauma, alternating sides); with the renderer, screenshots of wind-up,
  contact and follow-through.
