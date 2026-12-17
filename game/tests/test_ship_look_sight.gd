extends RefCounted

## The hull's sight lines (#2531, CRF-4, CRW-2, ARC-4): a box or a ball
## between an eye and a mark hides it, a mark inside a piece is hidden, a
## hidden mark gets the shortest stalk that clears it, and the look's
## `lift_max_m` is read and checked as data.

const EYE: Vector3 = Vector3(0.0, 0.0, -3.0)
## The tallest stalk the lift tests allow, metres.
const MOST: float = 2.0


## A wall half a metre each way across the line from `EYE` to the origin.
static func _wall() -> Array[Transform3D]:
	return [Transform3D(Basis.from_scale(Vector3(0.5, 0.5, 0.05)), Vector3(0.0, 0.0, -1.5))]


static func _none() -> Array[Transform3D]:
	return []


func test_a_box_or_a_ball_between_hides_and_one_aside_does_not() -> String:
	if not ShipLookSight.blocked(_wall(), _none(), EYE, Vector3.ZERO):
		return "a wall across the line does not block it"
	if ShipLookSight.blocked(_wall(), _none(), EYE, Vector3(2.0, 0.0, 0.0)):
		return "a line passing beside the wall is blocked"
	var ball: Array[Transform3D] = [Transform3D(Basis.from_scale(Vector3.ONE * 0.4), Vector3(0.0, 0.0, -1.5))]
	if not ShipLookSight.blocked(_none(), ball, EYE, Vector3.ZERO):
		return "a ball on the line does not block it"
	# The ball's box corner lies on this line; the ball itself does not.
	var corner: Vector3 = Vector3(0.38, 0.38, -1.5)
	if ShipLookSight.blocked(_none(), ball, EYE, EYE + (corner - EYE) * 2.0):
		return "a line past the ball through its box's corner is blocked"
	return ""


func test_a_mark_inside_a_piece_is_hidden_and_one_in_the_open_is_seen() -> String:
	var pod: Array[Transform3D] = [Transform3D(Basis.from_scale(Vector3(0.2, 0.2, 0.6)), Vector3.ZERO)]
	if ShipLookSight.seen(pod, _none(), EYE, Vector3(0.0, 0.0, 0.1), 0.06):
		return "a mark inside the pod is seen"
	if not ShipLookSight.seen(pod, _none(), EYE, Vector3(0.0, 0.5, 0.1), 0.06):
		return "a mark above the pod is hidden"
	return ""


func test_a_hidden_mark_gets_the_shortest_stalk_that_clears_it() -> String:
	if ShipLookSight.lift(_none(), _none(), EYE, Vector3.ZERO, 0.06, 1.0) != Vector3.ZERO:
		return "a mark in the open is lifted"
	var offset: Vector3 = ShipLookSight.lift(_wall(), _none(), EYE, Vector3.ZERO, 0.06, MOST)
	if offset == Vector3.ZERO or not ShipLookSight.seen(_wall(), _none(), EYE, offset, 0.06):
		return "the lift %s does not clear the wall" % offset
	var step: float = MOST / float(ShipLookSight.LIFT_STEPS)
	for lean: Vector3 in ShipLookSight.LEANS:
		if ShipLookSight.seen(_wall(), _none(), EYE, lean.normalized() * (offset.length() - step), 0.06):
			return "a stalk one step shorter, along %s, also clears the wall" % lean
	if ShipLookSight.lift(_wall(), _none(), EYE, Vector3.ZERO, 0.06, 0.0) != Vector3.ZERO:
		return "a look with no lift lifts"
	return ""


func test_the_look_reads_and_checks_lift_max() -> String:
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ShipLook.PATH))
	var parsed: Dictionary = ShipLook.parse(raw)
	if parsed.has("error") or float(parsed["mounts"][ShipLookMounts.LIFT_MAX]) <= 0.0:
		return "the shipped look gives no lift: %s" % parsed.get("error", parsed["mounts"].get(ShipLookMounts.LIFT_MAX))
	var bad: Dictionary = raw.duplicate(true)
	bad["mounts"][ShipLookMounts.LIFT_MAX] = 9.0
	var refused: Dictionary = ShipLook.parse(bad)
	if not str(refused.get("error", "")).contains(ShipLookMounts.LIFT_MAX):
		return "a lift of 9 m gives %s" % refused.get("error", "no error")
	var without: Dictionary = raw.duplicate(true)
	(without["mounts"] as Dictionary).erase(ShipLookMounts.LIFT_MAX)
	var plain: Dictionary = ShipLook.parse(without)
	if plain.has("error") or float(plain["mounts"][ShipLookMounts.LIFT_MAX]) != 0.0:
		return "a look without a lift gives %s" % plain
	return ""
