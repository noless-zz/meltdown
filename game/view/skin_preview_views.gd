class_name SkinPreviewViews
extends RefCounted

## Parses `res://data/skins/preview_views.json`, the views of the skin preview
## scene (#1815, SKN-5, ARC-4): where its camera stands for each skin target
## and under which lights each view can be shown, so a view is added or moved
## by editing data, not code.
##
##     {"emergency_seconds": float,
##      "mine_boxes": [{"low": [x, y, z], "high": [x, y, z]}, ...],
##      "views": [{"id": "<name>", "place": "mine" | "base" | "scene",
##        "scene": "dig" | "end_screen" | "launch",
##        "targets": ["<slot list target>", ...],
##        "camera": {"position": [x, y, z], "look_at": [x, y, z], "fov_deg": float},
##        "cockpit_preset": 1..4,
##        "lightings": ["normal", "emergency"],
##        "props": [<a SkinPreviewProps prop>, ...],
##        "room_modules": ["<room_props.json module id>" | "", ...]}]}
##
## `mine` views stand in a level drawn from `mine_boxes` (a tunnel and a room),
## `base` views in the home base room, in the room's own space (its origin is
## the seated eye). `scene` views (#2726) show one of the painted rooms between
## flights, named by `scene`: the carrier's hangar as it digs, the end screens'
## room or the wall round the launch iris. They are painted for the pilot's head
## at their origin, with no depth to sort them from elsewhere, so that is where
## their camera must stand. `cockpit_preset` seats the cockpit of that comfort preset at
## the camera; only a mine view may have one, since the cockpit flies there.
## `emergency_seconds` is how long after the reactor's death the emergency look
## is shown (`MeltdownWalls.amount`). The emergency look lives in the mine's
## wall shader only: nothing else shows it in the game, so any other view may
## list only `normal`. `fov_deg` is optional. `props` (optional, mine views
## only, #1816) places a hazard, a pickup or a robot, drawn as in the game, so
## their readability under a pack can be judged (SKN-2, `SkinPreviewProps`).
## `room_modules` (optional, mine views only, #2451) names, for each of
## `mine_boxes` in order, the room module of `view/room_props.json` whose
## first part dresses that box, or "" for none: the game's own `LevelView`
## then draws the room's large props there, shrunk to fit as in a run.

const DEFAULT_FILE: String = "res://data/skins/preview_views.json"
const PLACE_MINE: String = "mine"
const PLACE_BASE: String = "base"
const PLACE_SCENE: String = "scene"
const PLACES: Array[String] = [PLACE_MINE, PLACE_BASE, PLACE_SCENE]
const SCENE_DIG: String = "dig"
const SCENE_END_SCREEN: String = "end_screen"
const SCENE_LAUNCH: String = "launch"
const SCENES: Array[String] = [SCENE_DIG, SCENE_END_SCREEN, SCENE_LAUNCH]
const NORMAL: String = "normal"
const EMERGENCY: String = "emergency"
const LIGHTINGS: Array[String] = [NORMAL, EMERGENCY]
const DEFAULT_FOV_DEG: float = 70.0
const VIEW_KEYS: Array[String] = ["id", "place", "targets", "camera", "cockpit_preset", "lightings", "props",
		"room_modules", "scene"]
const MAX_COCKPIT_PRESET: int = 4


## The parsed file: {"emergency_seconds": float, "mine_boxes": Array[BoxBounds],
## "views": [{"id", "place", "scene" ("" for none), "targets": Array[String], "camera": Transform3D,
## "fov_deg", "cockpit_preset" (0 for none), "lightings": Array[String],
## "props": Array[Dictionary], "room_modules": Array[String]}]}, or
## {"error"} naming the field. `targets` must name targets of `slots_list`
## (`SkinSlots.parse`).
static func parse(text: String, slots_list: Dictionary) -> Dictionary:
	var json: JSON = JSON.new()
	if json.parse(text) != OK:
		return {"error": "invalid JSON at line %d: %s" % [json.get_error_line(), json.get_error_message()]}
	if typeof(json.data) != TYPE_DICTIONARY:
		return {"error": "top level must be a JSON object"}
	var data: Dictionary = json.data
	var seconds: Variant = data.get("emergency_seconds")
	if not _is_number(seconds) or float(seconds) < 0.0:
		return {"error": "\"emergency_seconds\" must be a number of at least 0"}
	var boxes: Variant = _boxes(data.get("mine_boxes"))
	if boxes is String:
		return {"error": boxes}
	if typeof(data.get("views")) != TYPE_ARRAY or (data["views"] as Array).is_empty():
		return {"error": "\"views\" must be a list of at least one view"}
	var known: Dictionary = slots_list.get("targets", {})
	var views: Array[Dictionary] = []
	var ids: Array[String] = []
	for index: int in (data["views"] as Array).size():
		var view: Variant = _view(data["views"][index], known)
		if view is String:
			return {"error": "views[%d]: %s" % [index, view]}
		if ids.has(view["id"]):
			return {"error": "views[%d]: id \"%s\" is used twice" % [index, view["id"]]}
		if (view["room_modules"] as Array).size() > (boxes as Array).size():
			return {"error": "views[%d]: \"room_modules\" names more rooms than \"mine_boxes\" has boxes" % index}
		ids.append(view["id"])
		views.append(view)
	return {"emergency_seconds": float(seconds), "mine_boxes": boxes, "views": views}


## The shipped file checked against the shipped slot list, or {"error"}.
static func load_file(path: String = DEFAULT_FILE, slots_list: Dictionary = Skins.slot_list()) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"error": "%s not found" % path}
	var parsed: Dictionary = parse(FileAccess.get_file_as_string(path), slots_list)
	if parsed.has("error"):
		parsed["error"] = "%s: %s" % [path, parsed["error"]]
	return parsed


static func _view(raw: Variant, known: Dictionary) -> Variant:
	if typeof(raw) != TYPE_DICTIONARY:
		return "must be an object"
	var data: Dictionary = raw
	for key: Variant in data:
		if not VIEW_KEYS.has(key):
			return "unknown key \"%s\"" % str(key)
	if typeof(data.get("id")) != TYPE_STRING or String(data["id"]) == "":
		return "\"id\" must be a name"
	if not PLACES.has(data.get("place")):
		return "\"place\" must be one of %s" % [PLACES]
	if typeof(data.get("targets")) != TYPE_ARRAY or (data["targets"] as Array).is_empty():
		return "\"targets\" must be a list of at least one slot list target"
	var targets: Array[String] = []
	for target: Variant in data["targets"]:
		if typeof(target) != TYPE_STRING or not known.has(target):
			return "\"targets\": \"%s\" is not a target of the slot list" % str(target)
		targets.append(String(target))
	var camera: Variant = _camera(data.get("camera"))
	if camera is String:
		return camera
	if data["place"] == PLACE_SCENE:
		if not SCENES.has(data.get("scene")):
			return "\"scene\" must be one of %s" % [SCENES]
		if not (camera["transform"] as Transform3D).origin.is_zero_approx():
			return "\"camera\": a scene view is seen from its origin, [0, 0, 0]"
	elif data.has("scene"):
		return "\"scene\" is only for a scene view"
	var preset: int = 0
	if data.has("cockpit_preset"):
		var value: Variant = data["cockpit_preset"]
		if not _is_number(value) or float(value) != floorf(float(value)) \
				or int(value) < 1 or int(value) > MAX_COCKPIT_PRESET:
			return "\"cockpit_preset\" must be a whole number from 1 to %d" % MAX_COCKPIT_PRESET
		if data["place"] != PLACE_MINE:
			return "\"cockpit_preset\" is only for a mine view"
		preset = int(value)
	var lightings: Variant = _lightings(data.get("lightings"), String(data["place"]))
	if lightings is String:
		return lightings
	if data.has("props") and data["place"] != PLACE_MINE:
		return "\"props\" are only for a mine view"
	var props: Variant = SkinPreviewProps.parse(data.get("props"))
	if props is String:
		return props
	if data.has("room_modules") and data["place"] != PLACE_MINE:
		return "\"room_modules\" are only for a mine view"
	var modules: Variant = _room_modules(data.get("room_modules"))
	if modules is String:
		return modules
	return {"id": String(data["id"]), "place": String(data["place"]), "scene": String(data.get("scene", "")),
		"targets": targets,
		"camera": camera["transform"], "fov_deg": camera["fov_deg"], "cockpit_preset": preset,
		"lightings": lightings, "props": props, "room_modules": modules}


## The module ids of `raw` (a view's "room_modules", or null for none), each
## "" or a module of the shipped `RoomProps` file; or a String naming the problem.
static func _room_modules(raw: Variant) -> Variant:
	var modules: Array[String] = []
	if raw == null:
		return modules
	if typeof(raw) != TYPE_ARRAY:
		return "\"room_modules\" must be a list"
	var known: RoomProps = RoomProps.load_file()
	for id: Variant in raw:
		if typeof(id) != TYPE_STRING or (id != "" and not known.modules.has(id)):
			return "\"room_modules\": \"%s\" is not a module of %s" % [str(id), RoomProps.DEFAULT_FILE]
		modules.append(String(id))
	return modules


static func _camera(raw: Variant) -> Variant:
	if typeof(raw) != TYPE_DICTIONARY:
		return "\"camera\" must be an object"
	var position: Variant = _vector(raw.get("position"))
	var target: Variant = _vector(raw.get("look_at"))
	if position == null or target == null:
		return "\"camera\" needs \"position\" and \"look_at\", three numbers each"
	if (target as Vector3).is_equal_approx(position as Vector3):
		return "\"camera\": \"look_at\" must differ from \"position\""
	var fov: float = DEFAULT_FOV_DEG
	if raw.has("fov_deg"):
		if not _is_number(raw["fov_deg"]) or float(raw["fov_deg"]) < 20.0 or float(raw["fov_deg"]) > 120.0:
			return "\"camera\": \"fov_deg\" must be a number from 20 to 120"
		fov = float(raw["fov_deg"])
	var direction: Vector3 = ((target as Vector3) - (position as Vector3)).normalized()
	# Straight up or down has no "up" to keep; tilt the up vector out of the way.
	var up: Vector3 = Vector3.FORWARD if absf(direction.dot(Vector3.UP)) > 0.99 else Vector3.UP
	var transform: Transform3D = Transform3D(Basis.looking_at(direction, up), position as Vector3)
	return {"transform": transform, "fov_deg": fov}


static func _lightings(raw: Variant, place: String) -> Variant:
	if typeof(raw) != TYPE_ARRAY or (raw as Array).is_empty():
		return "\"lightings\" must list at least one of %s" % [LIGHTINGS]
	var lightings: Array[String] = []
	for lighting: Variant in raw:
		if not LIGHTINGS.has(lighting) or lightings.has(lighting):
			return "\"lightings\": \"%s\" is not one of %s or is listed twice" % [str(lighting), LIGHTINGS]
		if lighting == EMERGENCY and place != PLACE_MINE:
			return "\"lightings\": the emergency look is only drawn in the mine"
		lightings.append(String(lighting))
	return lightings


static func _boxes(raw: Variant) -> Variant:
	if typeof(raw) != TYPE_ARRAY or (raw as Array).is_empty():
		return "\"mine_boxes\" must be a list of at least one box"
	var boxes: Array[BoxBounds] = []
	for index: int in (raw as Array).size():
		var box: Variant = raw[index]
		if typeof(box) != TYPE_DICTIONARY:
			return "mine_boxes[%d] must be an object" % index
		var low: Variant = _vector(box.get("low"))
		var high: Variant = _vector(box.get("high"))
		if low == null or high == null:
			return "mine_boxes[%d] needs \"low\" and \"high\", three numbers each" % index
		var size: Vector3 = (high as Vector3) - (low as Vector3)
		if size.x <= 0.0 or size.y <= 0.0 or size.z <= 0.0:
			return "mine_boxes[%d]: \"high\" must be above \"low\" on every axis" % index
		boxes.append(BoxBounds.new(low as Vector3, high as Vector3))
	return boxes


static func _vector(raw: Variant) -> Variant:
	if typeof(raw) != TYPE_ARRAY or (raw as Array).size() != 3:
		return null
	for part: Variant in raw:
		if not _is_number(part):
			return null
	return Vector3(float(raw[0]), float(raw[1]), float(raw[2]))


static func _is_number(value: Variant) -> bool:
	return typeof(value) == TYPE_FLOAT or typeof(value) == TYPE_INT
