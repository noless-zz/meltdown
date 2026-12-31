class_name BasePilotPose
extends RefCounted

## Where each part of a teammate's body is for one place of the head and hands
## (#3298, MP-10). The head and gloves are exactly there. The torso hangs upright
## from the neck, turned by `yaw`; the legs reach from it to the floor, so a pilot
## who leans in or crouches bends nothing but gets lower. The arms reach from the
## shoulders to the hands with the elbows down and out, stretched when a hand is
## further off than they are long. No state and no node.

const HEAD: int = 0
const TORSO: int = 1
const LEGS: int = 2
const UPPER_RIGHT: int = 3
const UPPER_LEFT: int = 4
const FORE_RIGHT: int = 5
const FORE_LEFT: int = 6
const GLOVE_RIGHT: int = 7
const GLOVE_LEFT: int = 8
const BONES: int = 9
## The look file's bones: the one, or the right one and the left one.
const BONES_OF: Dictionary[String, Array] = {"head": [HEAD], "torso": [TORSO], "legs": [LEGS],
	"upper_arm": [UPPER_RIGHT, UPPER_LEFT], "forearm": [FORE_RIGHT, FORE_LEFT], "glove": [GLOVE_RIGHT, GLOVE_LEFT]}
## How short and long the legs get, as a share of their rest length.
const LEGS_SHARE: Vector2 = Vector2(0.15, 1.7)
## Which way an elbow goes, from the line between shoulder and hand: out, down, back.
const ELBOW: Vector3 = Vector3(0.5, -1.0, 0.35)


## The bones' places in the space `head`, `left` and `right` are in, with the floor
## at `floor_y`.
static func bones(look: BasePilotLook, head: Transform3D, left: Transform3D, right: Transform3D, yaw: float,
		floor_y: float) -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	out.resize(BONES)
	var upright: Basis = Basis(Vector3.UP, yaw)
	var neck: Vector3 = head * look.points["neck_m"]
	var hip: float = neck.y - look.lengths["torso_m"] - floor_y
	var share: float = clampf(hip / look.lengths["hip_rest_m"], LEGS_SHARE.x, LEGS_SHARE.y)
	out[HEAD] = head
	out[TORSO] = Transform3D(upright, neck)
	# From the hip down, so a pilot who is higher than his legs are long floats whole.
	var feet: float = neck.y - look.lengths["torso_m"] - share * look.lengths["hip_rest_m"]
	out[LEGS] = Transform3D(upright.scaled_local(Vector3(1.0, share, 1.0)), Vector3(neck.x, feet, neck.z))
	out[GLOVE_RIGHT] = right
	out[GLOVE_LEFT] = left
	_arm(look, out, 1.0, UPPER_RIGHT, FORE_RIGHT, GLOVE_RIGHT)
	_arm(look, out, -1.0, UPPER_LEFT, FORE_LEFT, GLOVE_LEFT)
	return out


## The bones of a pilot who stands at his full rest height at the origin, facing -z,
## arms down: where a skin pack's picture is laid (SKN-6).
static func rest(look: BasePilotLook) -> Array[Transform3D]:
	var neck: Vector3 = Vector3.UP * (look.lengths["hip_rest_m"] + look.lengths["torso_m"])
	var head: Transform3D = Transform3D(Basis.IDENTITY, neck - look.points["neck_m"])
	var reach: float = look.lengths["upper_arm_m"] + look.lengths["forearm_m"]
	var hands: Array[Transform3D] = []
	for side: float in [-1.0, 1.0]:
		var shoulder: Vector3 = neck + look.points["shoulder_m"] * Vector3(side, 1.0, 1.0)
		hands.append(Transform3D(Basis.IDENTITY, shoulder + Vector3.DOWN * reach - look.points["wrist_m"]))
	return bones(look, head, hands[0], hands[1], 0.0, 0.0)


## Which way a head faces in plan, also while it looks straight up or down.
static func yaw_of(head: Basis) -> float:
	return atan2(-head.x.z, head.x.x)


## Where the hand at `side` (1 the right, -1 the left) hangs when no controller says.
static func resting_hand(look: BasePilotLook, head: Transform3D, side: float) -> Transform3D:
	var upright: Basis = Basis(Vector3.UP, yaw_of(head.basis))
	return Transform3D(upright * Basis(Vector3.RIGHT, -PI * 0.4),
		head.origin + upright * (look.points["rest_hand_m"] * Vector3(side, 1.0, 1.0)))


static func _arm(look: BasePilotLook, out: Array[Transform3D], side: float, upper: int, fore: int, glove: int) -> void:
	var shoulder: Vector3 = out[TORSO] * (look.points["shoulder_m"] * Vector3(side, 1.0, 1.0))
	var wrist: Vector3 = out[glove] * look.points["wrist_m"]
	var span: float = maxf(shoulder.distance_to(wrist), 0.001)
	var a: float = look.lengths["upper_arm_m"]
	var b: float = look.lengths["forearm_m"]
	var along: Vector3 = (wrist - shoulder) / span if span > 0.001 else Vector3.DOWN
	var bent: Vector3 = out[TORSO].basis * (ELBOW * Vector3(side, 1.0, 1.0))
	bent -= along * bent.dot(along)
	bent = bent.normalized() if bent.length_squared() > 0.0001 else out[TORSO].basis.x * side
	var down_it: float = span * a / (a + b)
	var off: float = 0.0
	if span < a + b:
		down_it = (a * a - b * b + span * span) / (2.0 * span)
		off = sqrt(maxf(a * a - down_it * down_it, 0.0))
	var elbow: Vector3 = shoulder + along * down_it + bent * off
	out[upper] = _between(shoulder, elbow, out[TORSO].basis.z)
	out[fore] = _between(elbow, wrist, out[TORSO].basis.z)


## A bone that hangs one long down its own y, laid from `from` to `to`.
static func _between(from: Vector3, to: Vector3, back: Vector3) -> Transform3D:
	var up: Vector3 = from - to
	var long: float = maxf(up.length(), 0.001)
	up = up / long if long > 0.001 else Vector3.UP
	var side: Vector3 = up.cross(back)
	if side.length_squared() < 0.0001:
		side = up.cross(Vector3.RIGHT if absf(up.x) < 0.9 else Vector3.UP)
	side = side.normalized()
	return Transform3D(Basis(side, up * long, side.cross(up)), from)
