class_name SkinSlots
extends RefCounted

## Parses `res://data/skins/slots.json`, the list of surfaces a skin pack may
## fill (SKN-1, ARC-4, #1561): the mine walls, the cockpit, the own ship's
## hull and the home base walls and floor (#1648), the robots' hulls
## (#1984, part 3a of #1945), the reactor machine (#1985, part 3b), the
## guns and shots (#1986, part 3c) and the other pickups, the component heaps
## and the salvage ring (#1987, part 3d), and the meltdown hazards, fallen
## debris and fire (#1988, part 3e), and the exit, the iris's blades and the
## sign's ring (#1989, part 3f), and the miners, their pods in the mine and
## the crew figures at the base (#1990, part 3g), and the home base's props
## (#1991, part 3h), and the mine rooms' large props (#2451).
##
##     {"max_pack_bytes": int, "min_texture_px": int, "max_texture_px": int,
##      "max_tile_seam_excess": float,
##      "targets": {"<target>": {"material": <one of MATERIALS>, "theme": "<name>",
##        "tile_m": float, "texture_px": int,
##        "textures": ["albedo" | "normal" | "roughness" | "emission", ...]}}}
##
## `texture_px` and `max_tile_seam_excess` are for the PC pack script
## (`tools/make_skin.py`, #1727): the size it resizes a target's images to, and
## how much more an image may change across its repeat than next to it. The
## game itself reads neither; a pack's own sizes are checked against the limits.
##
## `theme` is only for `mine_wall` targets, the theme of `level_wall_material.json`
## their values stand for. `mine_wall` targets take a whole wall theme from a
## pack; the others take value overrides on their own data files' values
## (`SkinValues`).
##
## A slot is "<target>.<texture>", for example `mine_wall_rock.albedo`. A `robot` target dresses only a robot's
## bare metal: each type's accent lines, face plate, eye, thrusters and tells
## are drawn over the pack and never taken from it, and a pack may give a
## robot target no values, so no pack can make one type look like another
## (SKN-2, CMB-3, GFX-5); tests pin both. The `reactor` target likewise
## dresses only the machine's housing and pipes: its core, glow, light and
## flames are never taken from the pack, its scorched wreck stays dark, and a
## pack may give it no values (#1985). The `weapons` target dresses only the
## guns' bodies and the brightness along a shot's core: each gun's glow, each
## shot's colour, trail and muzzle flash are its weapon's look data, so every
## gun's shot is still known under any pack, and a pack may give it no values
## (#1986). The `pickups` target dresses only the component heaps' bodies and
## the salvage ring's metal: each component kind's glowing pieces and the
## ring's glow are the look data's, so kinds are told apart without reading
## under any pack, and a pack may give it no values (#1987). The `hazards`
## target dresses only fallen rock and slabs, and a fire's glow as a brightness
## pattern no dimmer than its flicker's floor: the warnings, the held shell, a
## fire's colour and its particle flames are the look data's, so a hazard is
## still a hazard under any pack, and a pack may give it no values (#1988).
## The `exit` target dresses only the iris's blades and the brightness of the
## exit sign's ring: the ring's colour, the sign's text and how far the iris
## stands open are the look data's, so the way out reads open or shut under
## any pack, and a pack may give it no values (#1989).
## The `miners` target dresses only the trapped miners' pods' bodies and the
## crew figures' suits: the beacon, its ring, the pod's lit windows and the
## label are the look data's, so a trapped miner still reads as someone to
## rescue, and a role's suit keeps its role's colour, the pack setting only its
## brightness; a pack may give it no values (#1990).
## The `base_props` target dresses only the base pieces `data/hub/room.json`
## marks (the cradle, the tool racks, the stations' pedestals, the shaft
## mouth's frame): the station screens, their words, the shaft mouth's amber
## rim and every unmarked piece sharing a marked one's material are drawn as
## before, and a pack may give it no values, since a value would reach every
## piece of that material (#1991, `HubRoomSkin`).
## The `mine_props` target dresses the mine rooms' girders, pipes, machinery
## and rock outcrops (`RoomPropMeshes`, #2451), laid in each prop's own space:
## a pack may give it no values, since one value would paint the steel, the
## painted metal and the rock of `view/room_props.json` alike.

const DEFAULT_FILE: String = "res://data/skins/slots.json"

## The texture kinds a skinned surface can take, each with a `skin_<kind>`
## sampler and a `skin_use_<kind>` flag in its shader (`level_wall`,
## `cockpit_surface`, `hub_room_wear`, `robot_skin`, `skin_object`, `skin_shot`, `skin_ring`, `skin_hazard`, `skin_flame`, `skin_exit_ring`, `hub_tavern_figure`), or a texture of a plain material
## (`SkinStandard`).
const TEXTURE_KINDS: Array[String] = ["albedo", "normal", "roughness", "emission"]

## The materials a target may dress: the mine walls (#1561), the cockpit
## frame and console surfaces, the own ship's hull, the home base room's
## walls and floor (#1648), every robot type's body (#1984), the reactor
## machine's housing and pipes (#1985), the guns and shots (#1986) and the
## component heaps and the salvage ring (#1987), the meltdown debris and
## fire (#1988), the exit iris and sign (#1989), the miners' pods and the
## crew's suits (#1990), the home base's props (#1991) and the mine rooms'
## props (#2451).
const MATERIALS: Array[String] = ["mine_wall", "cockpit", "ship_hull", "base_room", "robot", "reactor", "weapon",
		"pickup", "hazard", "exit", "miner", "base_prop", "mine_prop"]
## The material whose targets take a whole wall theme as their values.
const VALUES_MATERIAL: String = "mine_wall"
## The materials whose targets take textures only, never values: their
## colours are what tells one kind of thing from another (SKN-2): a robot
## type's, the reactor's live metal against its scorched wreck, each gun's
## and its shot's own colours, each component kind's and the ring's glow, and
## a hazard's warning tint and a fire's colour, the exit sign's colour, a
## crew role's suit colour, and the unmarked base pieces that share a prop's
## material, and the mine props' three materials, which one value would merge.
const TEXTURES_ONLY: Array[String] = ["robot", "reactor", "weapon", "pickup", "hazard", "exit", "miner", "base_prop",
		"mine_prop"]

const LIMIT_KEYS: Array[String] = ["max_pack_bytes", "min_texture_px", "max_texture_px"]


## The parsed list: the three limits as ints, `targets` as given, and `slots`,
## every "<target>.<texture>" name. Or a dictionary holding only `"error"`.
static func parse(text: String) -> Dictionary:
	var json: JSON = JSON.new()
	if json.parse(text) != OK:
		return {"error": "invalid JSON at line %d: %s" % [json.get_error_line(), json.get_error_message()]}
	if typeof(json.data) != TYPE_DICTIONARY:
		return {"error": "top level must be a JSON object"}
	var data: Dictionary = json.data
	var result: Dictionary = {}
	for key: String in LIMIT_KEYS:
		var value: Variant = data.get(key)
		if typeof(value) != TYPE_FLOAT and typeof(value) != TYPE_INT or float(value) < 1.0:
			return {"error": "\"%s\" must be a positive number" % key}
		result[key] = int(value)
	if typeof(data.get("targets")) != TYPE_DICTIONARY:
		return {"error": "\"targets\" must be an object"}
	var slots: Array[String] = []
	for target: Variant in data["targets"]:
		var spec: Variant = data["targets"][target]
		var problem: String = _target_problem(str(target), spec)
		if problem != "":
			return {"error": problem}
		for kind: Variant in spec["textures"]:
			slots.append("%s.%s" % [target, kind])
	result["targets"] = data["targets"]
	result["slots"] = slots
	return result


## The shipped list, or an empty one (no slot, no budget) after a warning.
static func load_list(path: String = DEFAULT_FILE) -> Dictionary:
	var parsed: Dictionary = parse(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) \
			else {"error": "file not found"}
	if parsed.has("error"):
		push_warning("skin slots: %s: %s" % [path, parsed["error"]])
		return {"max_pack_bytes": 0, "min_texture_px": 1, "max_texture_px": 1, "targets": {}, "slots": []}
	return parsed


static func _target_problem(target: String, spec: Variant) -> String:
	if typeof(spec) != TYPE_DICTIONARY:
		return "target \"%s\" must be an object" % target
	if not MATERIALS.has(spec.get("material")):
		return "target \"%s\": \"material\" must be one of %s" % [target, MATERIALS]
	if spec["material"] == VALUES_MATERIAL and typeof(spec.get("theme")) != TYPE_STRING:
		return "target \"%s\": \"theme\" must be a string" % target
	var tile: Variant = spec.get("tile_m")
	if typeof(tile) != TYPE_FLOAT and typeof(tile) != TYPE_INT or float(tile) <= 0.0:
		return "target \"%s\": \"tile_m\" must be a positive number" % target
	if typeof(spec.get("textures")) != TYPE_ARRAY:
		return "target \"%s\": \"textures\" must be a list" % target
	for kind: Variant in spec["textures"]:
		if not TEXTURE_KINDS.has(kind):
			return "target \"%s\": unknown texture \"%s\"" % [target, str(kind)]
	return ""
