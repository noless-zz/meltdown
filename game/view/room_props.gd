class_name RoomProps
extends RefCounted

## The large props each room module is dressed with (#2366, GFX-2): girders,
## pipes, machinery and rock outcrops, read from `res://view/room_props.json`
## by module id (ARC-4), so a room is re-dressed without code. Only the view
## draws them: they have no collision and the simulation never reads them
## (ARC-1, MP-2). `RoomPropMeshes` builds them into one surface per material
## per room (GFX-3).
##
##     {"shade_low": 0..1,
##      "materials": {"<name>": {"color": [r, g, b], "roughness": 0..1, "metallic": 0..1}},
##      "modules": {"<module id>": [
##          {"part": 0, "shape": "box"|"beam"|"cylinder"|"rock", "material": "<name>",
##           "at": [x, y, z], "size": [x, y, z], "axis": "x"|"y"|"z"}]}}
##
## `part` is the module's box the prop stands in, in the module's own box order.
## `at` is where its centre lies in that box, each axis from -1 (the box's low
## wall) to 1 (its high wall), in the level's frame: levels are drawn unrotated,
## so -1 on y is always the floor. `size` is in metres along the level's axes;
## a prop is shrunk to fit its box and pushed inside it, so a turned module
## never pokes one through a wall. `axis` is the long axis of a beam or
## cylinder. A prop is also left out where it would reach into another box (a
## doorway or the next module), so none blocks an opening.
##
## `shade_low` darkens each prop towards its base, baked into the vertices with
## the room's ambient (GFX-5): the shape reads in the dark with no light added.

const DEFAULT_FILE: String = "res://view/room_props.json"
const SHAPES: Array[String] = ["box", "beam", "cylinder", "rock"]
const AXES: Array[String] = ["x", "y", "z"]
const TOP_KEYS: Array[String] = ["shade_low", "materials", "modules"]
const MATERIAL_KEYS: Array[String] = ["color", "roughness", "metallic"]
const PROP_KEYS: Array[String] = ["part", "shape", "material", "at", "size", "axis"]
## Below this a prop is a small mark, not a big readable piece (#1715).
const MIN_SIZE_M: float = 0.3
const MAX_SIZE_M: float = 60.0

## Set when the file was rejected; empty otherwise. A rejected file dresses nothing.
var error: String = ""
var shade_low: float = 1.0
## Material name to {"color": Color, "roughness": float, "metallic": float}.
var materials: Dictionary = {}
## Module id to its props, each with "part": int, "shape": String,
## "material": String, "at": Vector3, "size": Vector3, "axis": int.
var modules: Dictionary = {}


static func load_file(path: String = DEFAULT_FILE) -> RoomProps:
	if not FileAccess.file_exists(path):
		return _rejected("%s not found" % path)
	return parse(FileAccess.get_file_as_string(path))


static func parse(text: String) -> RoomProps:
	var json: JSON = JSON.new()
	if json.parse(text) != OK:
		return _rejected("invalid JSON at line %d: %s" % [json.get_error_line(), json.get_error_message()])
	if typeof(json.data) != TYPE_DICTIONARY:
		return _rejected("top level must be a JSON object")
	var data: Dictionary = json.data
	var problem: String = _keys(data, TOP_KEYS, "the file")
	if problem != "":
		return _rejected(problem)
	var read: RoomProps = RoomProps.new()
	if not _is_number(data["shade_low"]) or float(data["shade_low"]) < 0.0 or float(data["shade_low"]) > 1.0:
		return _rejected("\"shade_low\" must be a number within 0..1")
	read.shade_low = float(data["shade_low"])
	if typeof(data["materials"]) != TYPE_DICTIONARY or (data["materials"] as Dictionary).is_empty():
		return _rejected("\"materials\" must be an object with at least one material")
	for name: Variant in data["materials"]:
		problem = read._read_material(str(name), data["materials"][name])
		if problem != "":
			return _rejected(problem)
	if typeof(data["modules"]) != TYPE_DICTIONARY:
		return _rejected("\"modules\" must be an object keyed by module id")
	for id: Variant in data["modules"]:
		var list: Variant = data["modules"][id]
		if typeof(list) != TYPE_ARRAY:
			return _rejected("module \"%s\" must hold a list of props" % id)
		var props: Array[Dictionary] = []
		for index: int in (list as Array).size():
			var prop: Dictionary = {}
			problem = read._read_prop(list[index], prop)
			if problem != "":
				return _rejected("module \"%s\" prop %d: %s" % [id, index, problem])
			props.append(prop)
		read.modules[str(id)] = props
	return read


## For each box of a level, which module part it is: {"module": id, "part": n},
## or an empty dictionary for a doorway, a loop bridge or a level read from a
## file (`LevelDef.box_modules`, `LevelDef.module_ids`).
static func box_slots(box_modules: Array[int], module_ids: Array[String]) -> Array[Dictionary]:
	var slots: Array[Dictionary] = []
	var seen: Dictionary[int, int] = {}
	for placement: int in box_modules:
		if placement < 0 or placement >= module_ids.size():
			slots.append({})
			continue
		var part: int = seen.get(placement, 0)
		seen[placement] = part + 1
		slots.append({"module": module_ids[placement], "part": part})
	return slots


## The props of part `part` of module `module_id`; none for a module not listed.
func props_for(module_id: String, part: int) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	for prop: Dictionary in modules.get(module_id, [] as Array[Dictionary]):
		if int(prop["part"]) == part:
			found.append(prop)
	return found


## Where `prop` stands in `box`: {"min": Vector3, "max": Vector3}, shrunk to fit
## and pushed inside the box.
static func placed(prop: Dictionary, box: BoxBounds) -> Dictionary:
	var centre: Vector3 = (box.min_corner + box.max_corner) * 0.5
	var half_box: Vector3 = (box.max_corner - box.min_corner) * 0.5
	var size: Vector3 = (prop["size"] as Vector3).min(half_box * 2.0)
	var half: Vector3 = size * 0.5
	var at: Vector3 = centre + half_box * (prop["at"] as Vector3)
	at = at.clamp(box.min_corner + half, box.max_corner - half)
	return {"min": at - half, "max": at + half}


## True when the space from `low` to `high` reaches into any box of `union` but `own`.
static func reaches_out(low: Vector3, high: Vector3, union: BoxUnion, own: int) -> bool:
	for index: int in union.boxes.size():
		if index == own:
			continue
		var other: BoxBounds = union.boxes[index]
		var inside: bool = true
		for axis: int in 3:
			if high[axis] <= other.min_corner[axis] or low[axis] >= other.max_corner[axis]:
				inside = false
				break
		if inside:
			return true
	return false


func _read_material(name: String, value: Variant) -> String:
	if typeof(value) != TYPE_DICTIONARY:
		return "material \"%s\" must be an object" % name
	var problem: String = _keys(value, MATERIAL_KEYS, "material \"%s\"" % name)
	if problem != "":
		return problem
	var color: Variant = _vector(value["color"], 0.0, 1.0)
	if color == null:
		return "material \"%s\" \"color\" must be [red, green, blue] within 0..1" % name
	for key: String in ["roughness", "metallic"]:
		if not _is_number(value[key]) or float(value[key]) < 0.0 or float(value[key]) > 1.0:
			return "material \"%s\" \"%s\" must be a number within 0..1" % [name, key]
	var rgb: Vector3 = color
	materials[name] = {"color": Color(rgb.x, rgb.y, rgb.z), "roughness": float(value["roughness"]),
			"metallic": float(value["metallic"])}
	return ""


func _read_prop(value: Variant, into: Dictionary) -> String:
	if typeof(value) != TYPE_DICTIONARY:
		return "must be an object"
	var problem: String = _keys(value, PROP_KEYS, "the prop")
	if problem != "":
		return problem
	if typeof(value["part"]) != TYPE_FLOAT or float(value["part"]) != floorf(float(value["part"])) \
			or float(value["part"]) < 0.0:
		return "\"part\" must be a whole number, 0 or more"
	if not SHAPES.has(value["shape"]):
		return "\"shape\" must be one of %s" % ", ".join(SHAPES)
	if not materials.has(value["material"]):
		return "\"material\" \"%s\" is not in \"materials\"" % str(value["material"])
	if not AXES.has(value["axis"]):
		return "\"axis\" must be x, y or z"
	var at: Variant = _vector(value["at"], -1.0, 1.0)
	if at == null:
		return "\"at\" must be [x, y, z] within -1..1"
	var size: Variant = _vector(value["size"], MIN_SIZE_M, MAX_SIZE_M)
	if size == null:
		return "\"size\" must be [x, y, z] metres within %s..%s" % [MIN_SIZE_M, MAX_SIZE_M]
	into["part"] = int(value["part"])
	into["shape"] = value["shape"]
	into["material"] = value["material"]
	into["at"] = at
	into["size"] = size
	into["axis"] = AXES.find(value["axis"])
	return ""


static func _keys(data: Dictionary, wanted: Array[String], what: String) -> String:
	for key: Variant in data:
		if not wanted.has(key):
			return "%s has unknown key \"%s\"" % [what, str(key)]
	for key: String in wanted:
		if not data.has(key):
			return "%s is missing \"%s\"" % [what, key]
	return ""


## `value` as a Vector3 when it is three numbers within `low`..`high`, else null.
static func _vector(value: Variant, low: float, high: float) -> Variant:
	if typeof(value) != TYPE_ARRAY or (value as Array).size() != 3:
		return null
	for part: Variant in value:
		if not _is_number(part) or float(part) < low or float(part) > high:
			return null
	return Vector3(float(value[0]), float(value[1]), float(value[2]))


## A bool must not pass as 0 or 1.
static func _is_number(value: Variant) -> bool:
	return typeof(value) == TYPE_FLOAT or typeof(value) == TYPE_INT


static func _rejected(message: String) -> RoomProps:
	var props: RoomProps = RoomProps.new()
	props.error = message
	return props
