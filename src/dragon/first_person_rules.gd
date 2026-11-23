class_name FirstPersonRules
extends RefCounted
## First-person view from a dragon's head: the view can turn only as far as
## the head turns on its neck (DragonAnimator's look limits). Plain class.
## See docs/design/dragon.md, "First-person view".


## The yaw the first-person view shows (rad, world): the look yaw held to
## within the head's reach of the body's heading. Looking further round than
## the head gives up on (a dragon turning to walk back) faces forward, like
## the drawn head.
static func view_yaw(body_yaw: float, look_yaw: float) -> float:
	var off := angle_difference(body_yaw, look_yaw)
	if absf(off) > DragonAnimator.LOOK_GIVE_UP:
		return body_yaw
	return wrapf(body_yaw + clampf(off, -DragonAnimator.LOOK_YAW_MAX, DragonAnimator.LOOK_YAW_MAX), -PI, PI)


## The look yaw to send after the view: the view itself, except while backing
## up (S), when the dragon is turning round toward a direction behind the
## look and the look must stay put (or it would chase the body round).
static func look_yaw(body_yaw: float, look_yaw_now: float, backing: bool) -> float:
	if backing:
		return look_yaw_now
	return view_yaw(body_yaw, look_yaw_now)


## The look yaw after the mouse turns the view by `turn` (rad, + left): from
## what the view shows, held at the head's reach.
static func turned(body_yaw: float, look_yaw_now: float, turn: float) -> float:
	var off := angle_difference(body_yaw, view_yaw(body_yaw, look_yaw_now)) + turn
	return wrapf(body_yaw + clampf(off, -DragonAnimator.LOOK_YAW_MAX, DragonAnimator.LOOK_YAW_MAX), -PI, PI)
