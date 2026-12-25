class_name HubStationSignLift
extends RefCounted

## Station name signs hung high over the room, turned to the seat (#2530,
## part of #2519, CRW-1, CRW-2, DEV-7, ARC-4), from `DEFAULT_FILE`:
##
##     {"lifted": {<station id>: {"floor_height_m": the sign's centre above the
##       floor, "pixel_size": the sign's `Label3D.pixel_size`, "flat": true for
##       one that stays flat on its station's wall instead of turning to the
##       seat, where a turned one would go into the wall (#2753), optional,
##       "at_m": [x, z] where it hangs when not over its station (#3065: the
##       Crew's, over the way into the tavern its board is in), optional}}}
##
## The owner, from the seat: "the miners I can't see because the miners are
## all around and I can't find it". A station's own sign rides just above its
## screen, at about the height of a miner's chest, so in a crowd it is lost.
## A lifted sign hangs above a standing miner's helmet and is turned to the
## seated eye (the room's origin) wherever its station was placed, so it is
## read from the seat whichever way the station faces its place.
##
## Presentation only (ARC-3, MP-2): it moves and sizes the room's own labels
## and writes no simulation state or comfort setting.

const DEFAULT_FILE: String = "res://xr/hub_station_signs.json"
const KEYS: Array[String] = ["floor_height_m", "pixel_size", "flat", "at_m"]
## The range a sign's height above the floor may take; the room is 3.2 m high.
const FLOOR_HEIGHT_RANGE_M: Vector2 = Vector2(1.0, 3.0)
const PIXEL_SIZE_RANGE: Vector2 = Vector2(0.0003, 0.005)

## Station id to {"floor_height_m": float, "pixel_size": float, "flat": bool,
## "at": Vector2 or null}.
var lifted: Dictionary[String, Dictionary] = {}
## "" when the file was read; otherwise the first fault, naming the field.
var error: String = ""


## Reads `path`; a missing or rejected file lifts nothing (check `error`).
static func load_file(path: String = DEFAULT_FILE) -> HubStationSignLift:
	var text: String = FileAccess.get_file_as_string(path) if FileAccess.file_exists(path) else ""
	return parse(text, path)


## Reads the file's `text`; `source` names it in a fault.
static func parse(text: String, source: String = DEFAULT_FILE) -> HubStationSignLift:
	var read: HubStationSignLift = HubStationSignLift.new()
	var data: Variant = JSON.parse_string(text) if text != "" else null
	if typeof(data) != TYPE_DICTIONARY or typeof((data as Dictionary).get("lifted")) != TYPE_DICTIONARY:
		read.error = "%s: must be an object with a \"lifted\" object" % source
		return read
	var raw: Dictionary = data["lifted"]
	for key: Variant in raw:
		read.error = read._read(str(key), raw[key])
		if read.error != "":
			read.lifted.clear()
			return read
	return read


func _read(id: String, raw: Variant) -> String:
	var field: String = "lifted.%s" % id
	if typeof(raw) != TYPE_DICTIONARY:
		return "%s must be an object" % field
	for key: Variant in raw:
		if not KEYS.has(key):
			return "%s: unknown key \"%s\"" % [field, str(key)]
	var height: Variant = (raw as Dictionary).get("floor_height_m")
	if not _within(height, FLOOR_HEIGHT_RANGE_M):
		return "%s.floor_height_m must be a number in %s m" % [field, FLOOR_HEIGHT_RANGE_M]
	var pixel: Variant = (raw as Dictionary).get("pixel_size")
	if not _within(pixel, PIXEL_SIZE_RANGE):
		return "%s.pixel_size must be a number in %s" % [field, PIXEL_SIZE_RANGE]
	var flat: Variant = (raw as Dictionary).get("flat", false)
	if typeof(flat) != TYPE_BOOL:
		return "%s.flat must be true or false" % field
	var over: Variant = (raw as Dictionary).get("at_m")
	if over != null and not HubRoomValues.is_vector(over, 2, -60.0, 60.0):
		return "%s.at_m must be [x, z]" % field
	lifted[id] = {"floor_height_m": float(height), "pixel_size": float(pixel), "flat": flat,
		"at": Vector2(float(over[0]), float(over[1])) if over != null else null}
	return ""


static func _within(value: Variant, range_of: Vector2) -> bool:
	return typeof(value) in [TYPE_INT, TYPE_FLOAT] and float(value) >= range_of.x and float(value) <= range_of.y


## Hangs `sign` (a child of `station`, itself a child of the room) at its
## lifted height over the station, turned to the seat; `floor_y` is the room's
## floor, below the eye. Call once the station stands at its place.
func lift(id: String, sign: Label3D, station: Node3D, floor_y: float) -> void:
	if not lifted.has(id) or sign == null or station == null:
		return
	var over: Vector2 = lifted[id]["at"] if lifted[id]["at"] != null else Vector2(station.position.x, station.position.z)
	var at: Vector3 = Vector3(over.x, floor_y + float(lifted[id]["floor_height_m"]), over.y)
	var to_seat: Vector3 = -at
	to_seat.y = 0.0
	var turns: bool = to_seat.length() > 0.001 and not bool(lifted[id]["flat"])
	var facing: Basis = Basis.looking_at(-to_seat) if turns else station.basis
	sign.transform = station.transform.affine_inverse() * Transform3D(facing, at)  # +z, its face, to the seat.
	sign.pixel_size = float(lifted[id]["pixel_size"])
