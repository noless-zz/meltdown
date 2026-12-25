class_name HubLogBillboardReading
extends RefCounted

## Whether the Logbook billboard reads from where the pilot can be (#2589,
## after #2529 removed the Logbook's station; CRW-2, CMF-6, #1359): its
## smallest letters must reach #1359's `min_text_deg` and `min_text_px`
## (`hub_screen.json`) from the seat and from every place in
## `xr/hub_places.json` in the main room, which are the spots preset 1 hops to
## (the tavern's bar, #3065, is behind a wall, and the board's own
## reading spot is only walked to). And from the seat the board, which grew
## past its prop to hold those letters, must not cover a station's console, a
## station's sign or the tavern doorway. Shared by the unit tests and the m6
## `log_billboard_reading` step, so both hold the board to one measure.
## Presentation only (ARC-3): it reads nodes and writes nothing.

const SEAT: String = "seat"
const DOORWAY_PROP: String = "tavern_doorway"
## How far past a covered point's line the board's edge must keep, metres.
const COVER_CLEARANCE_M: float = 0.02


## Every eye the board is held to (room space): the seat, then each place of the
## main room in hop order, keyed by "seat" or the place's station id.
static func eyes(places: HubPlaces) -> Dictionary[String, Vector3]:
	var out: Dictionary[String, Vector3] = {SEAT: Vector3.ZERO}
	for i: int in places.places.size():
		if places.places[i]["room"] == HubRoomFloor.MAIN:
			out[str(places.places[i]["station"])] = places.eye(i).origin
	return out


## The board's label that reads smallest from `eye`: {"text", "deg", "px", "distance_m"}, or {}.
static func smallest(board: HubLogBillboard, room: HubRoom, eye: Vector3) -> Dictionary:
	var found: Dictionary = {}
	for size: Dictionary in board.label_sizes(room, eye):
		if found.is_empty() or float(size["deg"]) < float(found["deg"]):
			found = size
	return found


## Each eye's smallest letters: {eye name: {"text", "deg", "px", "distance_m"}}.
static func table(board: HubLogBillboard, room: HubRoom, places: HubPlaces) -> Dictionary:
	var out: Dictionary = {}
	var all: Dictionary[String, Vector3] = eyes(places)
	for name: String in all:
		out[name] = smallest(board, room, all[name])
	return out


## The first eye from which a letter reads under #1359's limits in `screen`
## (`HubScreenLook`), or "".
static func problem(board: HubLogBillboard, room: HubRoom, places: HubPlaces, screen: Dictionary) -> String:
	var all: Dictionary[String, Vector3] = eyes(places)
	for name: String in all:
		for size: Dictionary in board.label_sizes(room, all[name]):
			if float(size["deg"]) < float(screen["min_text_deg"]) or float(size["px"]) < float(screen["min_text_px"]):
				return "\"%s\" reads %.2f° and %.1f px from the %s at %.2f m; #1359 asks %.2f° and %d px" % [
					size["text"], size["deg"], size["px"], name, size["distance_m"], screen["min_text_deg"],
					int(screen["min_text_px"])]
	return ""


## The points the board must not cover from the seat (room space), by name:
## each station's console and sign, and the tavern doorway's corners and centre.
static func kept_in_sight(room: HubRoom) -> Dictionary[String, Vector3]:
	var out: Dictionary[String, Vector3] = {}
	for child: Node in room.get_children():
		if child is Node3D and str(child.name).begins_with("Station_"):
			out[str(child.name)] = HubScreenMeasure.in_space_of(child as Node3D, room).origin
			var sign: Node3D = child.get_node_or_null(HubStationSigns.SIGN_NAME) as Node3D
			if sign != null:
				out["%s sign" % child.name] = HubScreenMeasure.in_space_of(sign, room).origin
	for prop: Dictionary in room.spec.props:
		if prop["id"] != DOORWAY_PROP:
			continue
		var placed: Transform3D = HubRoomDetails.placed(prop)
		var half: Vector3 = (prop["size"] as Vector3) * 0.5
		out["doorway"] = placed.origin
		for corner: Vector3 in [Vector3(-1, -1, 0), Vector3(1, -1, 0), Vector3(-1, 1, 0), Vector3(1, 1, 0)]:
			out["doorway corner %s" % corner] = placed * (half * corner)
	return out


## What the board covers from the seat, or "": a point of `kept_in_sight`
## whose line from the seat crosses the board's face.
static func covered(board: HubLogBillboard, room: HubRoom) -> String:
	var face: Node3D = board.get_node_or_null(HubLogBillboard.FACE) as Node3D
	if face == null:
		return "the board has no face"
	var to_face: Transform3D = HubScreenMeasure.in_space_of(face, room).affine_inverse()
	var half: Vector3 = Vector3(board.face_m.x * 0.5 + COVER_CLEARANCE_M, board.face_m.y * 0.5 + COVER_CLEARANCE_M,
		0.02)
	var points: Dictionary[String, Vector3] = kept_in_sight(room)
	for name: String in points:
		if HubRoomSight.segment_hits_box(to_face * Vector3.ZERO, to_face * points[name], half):
			return "from the seat the board covers %s at %s" % [name, points[name]]
	return ""
