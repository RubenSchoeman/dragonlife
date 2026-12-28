class_name AttackPose
extends RefCounted
## The shape of a bite, claw, tail strike or wing gust in time: a wind-up, an accelerating
## snap to past the point of contact, and a follow-through back to rest.
## Plain rules, no nodes. See docs/design/attack_anims.md.
##
## A strike blends three poses: rest, *cocked* (wound back) and *through*
## (past contact). `weights` gives how much of cocked and through to use.

const BITE_SECONDS := 0.42
const BITE_WIND := 0.07
const BITE_CONTACT := 0.12
const CLAW_SECONDS := 0.5
const CLAW_WIND := 0.1
const CLAW_CONTACT := 0.17
const TAIL_SECONDS := 0.6
const TAIL_WIND := 0.12
const TAIL_CONTACT := 0.25
const GUST_SECONDS := 0.9
const GUST_WIND := 0.35
const GUST_CONTACT := 0.5
## Of the follow-through, the share spent holding the through pose.
const HOLD := 0.2

enum Kind { BITE, CLAW, TAIL, GUST }

## By Kind: whole strike, wind-up, contact (s).
const SECONDS := [BITE_SECONDS, CLAW_SECONDS, TAIL_SECONDS, GUST_SECONDS]
const WINDS := [BITE_WIND, CLAW_WIND, TAIL_WIND, GUST_WIND]
const CONTACTS := [BITE_CONTACT, CLAW_CONTACT, TAIL_CONTACT, GUST_CONTACT]

# Bite poses: [cocked, through].
## Head pitch (rad, + up), each neck bone's pitch (rad), body forward (m, ×
## size; + forward), body pitch (rad, + nose up).
const BITE_HEAD := [0.35, -0.5]
const BITE_NECK := [0.15, -0.12]
const BITE_LUNGE := [-0.12, 0.35]
const BITE_PITCH := [0.08, -0.1]
## Jaw open (0..1) cocked; it shuts at contact.
const BITE_JAW := 0.9

# Claw poses: [cocked, through]; sides are for the right leg (mirrored for
## the left).
## Striking upper leg: swing (rad, + forward/up) and out (rad, + away from
## the body); lower leg bend (rad).
const CLAW_SWING := [1.9, 0.2]
const CLAW_OUT := [0.55, -0.35]
const CLAW_BEND := [-1.2, -0.2]
## Chest yaw (rad, + into the swipe), body roll (rad, + the swiping side
## up), body forward (m, × size).
const CLAW_CHEST := [-0.22, 0.3]
const CLAW_ROLL := [0.12, -0.06]
const CLAW_LUNGE := [-0.1, 0.3]

# Tail poses: [cocked, through]; sides are for a sweep cocked to the right
## (mirrored for the left).
## Each tail bone's yaw (rad, + to the right), times its place along the
## tail (1/5 at the root .. 1 at the tip), so the tip whips furthest.
const TAIL_SWING := [0.5, -0.6]
## Hips yaw (rad, + toward the tail's side) and chest yaw against it (rad,
## + the other way), head yaw looking back (rad, + toward the tail's side),
## body roll (rad).
const TAIL_HIPS := [0.18, -0.2]
const TAIL_CHEST := [0.12, -0.1]
const TAIL_HEAD := [0.55, -0.2]
const TAIL_ROLL := [-0.06, 0.08]

# Wing gust poses: [cocked, through].
## Each wing joint raised (rad, + up; arm, forearm, hand): cocked high over
## the back, through swept down past level, the hand trailing the arm.
const GUST_ARM := [1.15, -0.55]
const GUST_FORE := [0.45, -0.35]
const GUST_HAND := [0.25, -0.6]
## Body pitch (rad, + nose up: rears into the wind-up, drives forward with
## the stroke), head pitch (rad, + up).
const GUST_PITCH := [0.22, -0.1]
const GUST_HEAD := [0.3, -0.15]


static func seconds(kind: int) -> float:
	return SECONDS[kind]


static func wind(kind: int) -> float:
	return WINDS[kind]


## Seconds from the start of a strike to the moment it lands.
static func contact(kind: int) -> float:
	return CONTACTS[kind]


## Vector2(cocked, through) weights `t` seconds into a strike of `kind`;
## (0, 0) before it starts and once it is over.
static func weights(kind: int, t: float) -> Vector2:
	var total := seconds(kind)
	var w := wind(kind)
	var hit := contact(kind)
	if t <= 0.0 or t >= total:
		return Vector2.ZERO
	if t < w:
		# Wind-up: a fast start that slows into the cocked pose.
		var u := t / w
		return Vector2(1.0 - (1.0 - u) * (1.0 - u), 0.0)
	if t < hit:
		# The snap speeds up all the way to contact.
		var k := (t - w) / (hit - w)
		k *= k
		return Vector2(1.0 - k, k)
	# Follow-through: holds past contact, then eases back to rest.
	var r := (t - hit) / (total - hit)
	if r < HOLD:
		return Vector2(0.0, 1.0)
	return Vector2(0.0, 1.0 - smoothstep(HOLD, 1.0, r))


## A pose value from its [cocked, through] pair and the weights.
static func mix(pair: Array, w: Vector2) -> float:
	return float(pair[0]) * w.x + float(pair[1]) * w.y


## How far open the jaw is in a bite: opens in the wind-up, held open
## through the snap, shut at contact.
static func bite_jaw(t: float) -> float:
	if t <= 0.0 or t >= BITE_CONTACT:
		return 0.0
	if t < BITE_WIND:
		return BITE_JAW * t / BITE_WIND
	return BITE_JAW * (1.0 - pow((t - BITE_WIND) / (BITE_CONTACT - BITE_WIND), 4.0))
