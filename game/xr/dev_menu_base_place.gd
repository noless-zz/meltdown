class_name DevMenuBasePlace
extends RefCounted

## Where the dev menu opens at the home base (#1548, CRW-2, CMF-8, ARC-4). In
## the mine, at the shaft choice and on the end screens the menu opens where the
## head looks (`DevMenu.placement`). At the base that put it over the station
## screens, which sit in an arc below the eye, so there it opens `distance_m`
## ahead of the seat's eye point, moved by `offset_m` (`[right, up]`), facing
## that point upright. Since the owner asked for the menu to follow his view,
## "ahead" is the head's heading, not the seat's (`DevMenu.target`): the
## height keeps it above the station screens whichever way he turns. Looking
## straight ahead from the seat, the shipped place keeps the plate above every
## station screen, the one in use included, at its tallest list, with every
## corner within `max_view_deg` of straight ahead, so it reads without
## turning the head.
##
## Data, not code (ARC-4): `res://xr/dev_menu_base_place.json`. A bad file
## names its field and the built-in place is used. The seat is the home base
## room's transform (`HubRoom`, whose origin is the seated eye point), read from
## the menu's parent; nothing here reads a comfort setting or writes the
## simulation (ARC-3, MP-2), and the place moves nothing but the menu (CMF-8).

const DEFAULT_FILE: String = "res://xr/dev_menu_base_place.json"
const KEYS: Array[String] = ["distance_m", "offset_m", "max_view_deg"]

var distance_m: float = 1.2
var offset_m: Vector2 = Vector2(0.0, 0.4)
var max_view_deg: float = 40.0
## Set when the file was rejected; the built-in place is kept then.
var error: String = ""


## Parses a place file's text. On failure `error` names the field and the
## built-in values stand.
static func parse(text: String) -> DevMenuBasePlace:
	var place: DevMenuBasePlace = DevMenuBasePlace.new()
	var json: JSON = JSON.new()
	if json.parse(text) != OK:
		place.error = "invalid JSON at line %d: %s" % [json.get_error_line(), json.get_error_message()]
		return place
	if typeof(json.data) != TYPE_DICTIONARY:
		place.error = "top level must be a JSON object"
		return place
	var data: Dictionary = json.data
	for key: Variant in data:
		if not KEYS.has(str(key)):
			place.error = "unknown key \"%s\"" % str(key)
			return place
	var read: DevMenuBasePlace = DevMenuBasePlace.new()
	read.error = read._read(data)
	return read if read.error == "" else _kept_with(read.error)


## Reads the file at `path`; a missing or bad file warns and keeps the built-in place.
static func load_file(path: String = DEFAULT_FILE) -> DevMenuBasePlace:
	if not FileAccess.file_exists(path):
		return _kept_with("file %s not found" % path)
	var place: DevMenuBasePlace = parse(FileAccess.get_file_as_string(path))
	if place.error != "":
		place.error = "%s: %s" % [path, place.error]
		push_warning("Meltdown: dev menu base place %s; using the built-in place" % place.error)
	return place


## The seat's transform in `rig`'s space: its built, shown home base room, or
## null when there is none (the menu then opens where the head looks).
static func seat_in(rig: Node) -> Variant:
	var room: HubRoom = rig.get_node_or_null(HubRoom.NODE_NAME) as HubRoom if rig != null else null
	if room == null or not room.is_built() or not room.visible:
		return null
	return room.transform


## The menu's transform for `seat`, a pose in the menu's parent space.
func placement(seat: Transform3D) -> Transform3D:
	return seat * DevMenu.placement(Transform3D.IDENTITY, distance_m, offset_m)


func _read(data: Dictionary) -> String:
	if data.has("distance_m"):
		var distance: Variant = data["distance_m"]
		if not (typeof(distance) in [TYPE_INT, TYPE_FLOAT]) or float(distance) <= 0.0:
			return "\"distance_m\" must be a number over 0"
		distance_m = float(distance)
	if data.has("offset_m"):
		var offset: Variant = data["offset_m"]
		if typeof(offset) != TYPE_ARRAY or (offset as Array).size() != 2 \
				or not (typeof(offset[0]) in [TYPE_INT, TYPE_FLOAT]) or not (typeof(offset[1]) in [TYPE_INT, TYPE_FLOAT]):
			return "\"offset_m\" must be [right, up] in metres"
		offset_m = Vector2(float(offset[0]), float(offset[1]))
	if data.has("max_view_deg"):
		var view: Variant = data["max_view_deg"]
		if not (typeof(view) in [TYPE_INT, TYPE_FLOAT]) or float(view) <= 0.0 or float(view) > 90.0:
			return "\"max_view_deg\" must be a number over 0 and at most 90"
		max_view_deg = float(view)
	return ""


static func _kept_with(message: String) -> DevMenuBasePlace:
	var kept: DevMenuBasePlace = DevMenuBasePlace.new()
	kept.error = message
	return kept
