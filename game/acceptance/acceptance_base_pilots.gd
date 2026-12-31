class_name AcceptanceBasePilots
extends RefCounted

## Two pilots in one base, for the `base_visit` check (#3298; COOP-7, MP-10, PRF-4,
## DEV-6): the teammate stands before the pilot who visits, looks at him and points
## past him. He must be drawn there, whole, with his own number, and must hear where
## the visitor stands. In its own file, as the check's is another lane's.

## Where the teammate stands from the pilot's eye, and what he points at from his own.
const STANDS: Vector3 = Vector3(0.45, 0.0, -1.7)
const POINTS_AT: Vector3 = Vector3(1.2, 0.3, -3.0)
const HAND: Vector3 = Vector3(0.3, -0.12, -0.42)
const FRAMES_MAX: int = 3000
## How far from where he stands he may be drawn, and be heard: a pose is sent in
## steps of `CoopLobbyPose.STILL_M`.
const NEAR_M: float = 0.02


## The teammate's headset at the time of the pilot's station. A lobby sends a pose by
## its clock: one that stands still sends the first and never another, and whoever
## missed that one never sees him.
static func poll(base: AcceptanceDrawnBase, guest: CoopLobbyGuest) -> void:
	guest.poll(base.hub.coop._seconds)


## A step: `guest`, player 2, stands before the pilot, who is in his base; what is
## wrong with how the two see each other, or "".
static func meet(base: AcceptanceDrawnBase, guest: CoopLobbyGuest) -> String:
	var hub: HubWiring = base.hub
	var eye: Transform3D = hub.room.pilot_eye
	var at: Vector3 = eye * STANDS
	var head: Transform3D = Transform3D(Basis.looking_at(eye.origin - at), at)
	var right: Transform3D = Transform3D(head.basis * Basis.looking_at(POINTS_AT - HAND), head * HAND)
	var left: Transform3D = BasePilotPose.resting_hand(hub.pilots.view.look, head, -1.0)
	var body: BasePilot = null
	for frame: int in FRAMES_MAX:
		guest.lobby.poses.stand(guest.lobby.my_id, head, left, right)
		poll(base, guest)
		AcceptanceBaseWalk._frame(base.runner.main, {}, Vector2.ZERO)
		body = hub.pilots.view.body_of(guest.lobby.my_id)
		if body != null and body.opacity() >= 1.0 and guest.lobby.poses.present(guest.lobby) == [1]:
			break
		OS.delay_usec(300)
	if body == null or body.opacity() < 1.0:
		return "the teammate is not drawn in his base"
	if body.number != 2 or not body.is_visible_in_tree():
		return "the teammate is drawn as pilot %d" % body.number
	if body.drawn[0].origin.distance_to(at) > NEAR_M or body.drawn[2].origin.distance_to(right.origin) > NEAR_M:
		return "the teammate stands at %s, not at %s" % [body.drawn[0].origin, at]
	var heard: CoopLobbyPose = guest.lobby.poses.newest(1)
	if heard == null or heard.places[CoopLobbyPose.HEAD].distance_to(eye.origin) > NEAR_M:
		return "the teammate does not hear where the visitor stands"
	base.measured["pilots_drawn"] = hub.pilots.view.bodies.filter(func(each: BasePilot) -> bool: return each.visible).size()
	return "" if base.measured["pilots_drawn"] == 1 else "%d pilots are drawn, not the teammate alone" % base.measured["pilots_drawn"]


## A step: at home again, nobody is drawn.
static func parted(base: AcceptanceDrawnBase) -> String:
	for body: BasePilot in base.hub.pilots.view.bodies:
		if body.visible:
			return "pilot %d is drawn in a base he is not in" % body.number
	return ""
