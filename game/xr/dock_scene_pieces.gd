class_name DockScenePieces
extends RefCounted

## The docking scene's own shapes as data (#2545, CRW-2, NAM-3, ARC-4): in the
## carrier's hangar (`DigSceneHangar`, #2543) the cradle the ship settles on,
## the clamps that grip it and the bay doors that seal the port behind the
## rock, each a box named in `dock_scene.json` under `"pieces"`:
##
##     {"name": "Bay door left", "role": "bay_door", "material": "door", "order": 0,
##      "size_m": [x, y, z], "at_m": [x, y, z], "moves": "clamps", "from_m": [x, y, z]}
##
## `material` names one of the home base room's materials (`data/hub/room.json`),
## so the bay is drawn in the base's own colours; the room file is read, never
## written. A piece that `moves` sits at `at_m` once its movement is done and
## `from_m` away from there before it starts: `clamps` with the clamps closing
## (the clamps themselves and the doors sealing the port), `settle` with the
## cradle rising under the ship.
##
## `order` is the draw order among the pieces. The scene draws without the
## depth test, so only the back-to-front sort on each box's centre orders it,
## and a big near box (the cradle) would paint over a small one on it (its
## pad) (#2545 review). A piece that sits on or in front of another takes a
## higher `order`; `DockScene` turns it into a sort offset.

const ROLES: Array[String] = ["bay_door", "door_frame", "cradle", "clamp"]
const MOVES: Array[String] = ["", "clamps", "settle"]
## Every arrival shows these; the issue asks for each (#2545).
const REQUIRED_ROLES: Array[String] = ["bay_door", "cradle", "clamp"]
const MAX_PIECES: int = 48
const MAX_ORDER: int = 7


## The pieces in `raw`, each with its room material's shown colour under
## `"color"`, or why they are rejected. `materials` is the room's, by name.
static func parse(raw: Variant, materials: Dictionary) -> Variant:
	if not raw is Array or (raw as Array).is_empty() or (raw as Array).size() > MAX_PIECES:
		return "pieces must be a list of 1..%d boxes" % MAX_PIECES
	var pieces: Array[Dictionary] = []
	for i: int in (raw as Array).size():
		var read: Variant = _parse_one(raw[i], "pieces[%d]" % i, materials)
		if read is String:
			return read
		pieces.append(read)
	for role: String in REQUIRED_ROLES:
		if not pieces.any(func(piece: Dictionary) -> bool: return piece["role"] == role):
			return "pieces: no %s" % role
	return pieces


static func _parse_one(raw: Variant, field: String, materials: Dictionary) -> Variant:
	if not raw is Dictionary:
		return "%s must be an object" % field
	var piece: Dictionary = raw
	if not piece.get("name") is String or str(piece["name"]).is_empty():
		return "%s: name is missing" % field
	if not ROLES.has(str(piece.get("role", ""))):
		return "%s: role must be one of %s" % [field, ", ".join(ROLES)]
	var material: String = str(piece.get("material", ""))
	if not materials.has(material):
		return "%s: material \"%s\" is not one of the room's" % [field, material]
	if not HubRoomValues.is_vector(piece.get("size_m"), 3, 0.01, 10.0):
		return "%s: size_m must be [x, y, z], each 0.01..10" % field
	if not HubRoomValues.is_vector(piece.get("at_m"), 3, -10.0, 10.0):
		return "%s: at_m must be [x, y, z], each -10..10" % field
	var order: Variant = piece.get("order", 0)
	if not (order is float or order is int) or float(order) != floorf(float(order)) \
			or int(order) < 0 or int(order) > MAX_ORDER:
		return "%s: order must be a whole number 0..%d" % [field, MAX_ORDER]
	var moves: String = str(piece.get("moves", ""))
	if not MOVES.has(moves):
		return "%s: moves must be one of %s" % [field, ", ".join(MOVES)]
	if moves != "" and not HubRoomValues.is_vector(piece.get("from_m"), 3, -10.0, 10.0):
		return "%s: from_m must be [x, y, z], each -10..10" % field
	return {"name": str(piece["name"]), "role": str(piece["role"]), "material": material,
		"color": shown_color(materials[material]), "size_m": HubRoomValues.vector3(piece["size_m"]),
		"at_m": HubRoomValues.vector3(piece["at_m"]), "order": int(order), "moves": moves,
		"from_m": HubRoomValues.vector3(piece["from_m"]) if moves != "" else Vector3.ZERO}


## The colour an unshaded box shows for a room material: its albedo with its
## glow added, as the lit room shows a glowing pad brighter than its paint.
static func shown_color(material: Dictionary) -> Color:
	var base: Color = material.get("color", Color(0.3, 0.3, 0.3))
	var glow: Color = material.get("emission", Color(0.0, 0.0, 0.0))
	var energy: float = float(material.get("emission_energy", 0.0))
	return Color(minf(base.r + glow.r * energy, 1.0), minf(base.g + glow.g * energy, 1.0),
		minf(base.b + glow.b * energy, 1.0))


## Where `piece` stands once its movement is `done` (0 not started, 1 finished).
static func position(piece: Dictionary, done: float) -> Vector3:
	return (piece["at_m"] as Vector3) + (piece["from_m"] as Vector3) * (1.0 - clampf(done, 0.0, 1.0))


## The names of the pieces with `role`.
static func named(pieces: Array, role: String) -> Array[String]:
	var names: Array[String] = []
	for piece: Dictionary in pieces:
		if piece["role"] == role:
			names.append(str(piece["name"]))
	return names
