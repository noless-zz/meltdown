class_name HubTavernLayouts
extends RefCounted

## The tavern's named layouts (#2535, for #2520; CRW-1, CRW-2, ARC-4):
## `res://data/hub/tavern_layouts.json`, read into the room file before it is
## parsed. A side room of `data/hub/room.json` may name a layout instead of
## giving its own size:
##
##     {"id": "tavern", "wall": "left", "layout": "hall", "doorway": "tavern_doorway"}
##
## and the layout file holds, under "layouts", each layout by name:
##
##     {"along_m", "size_m", "floor_areas": [area], "lights": [light],
##      "props": [prop], "details": [detail]}
##
## `along_m` and `size_m` become the side room's own; the lists are added to the
## room file's lists of the same name, so every check the room file passes
## (ids, materials, light count, walkable floor, sight lines) is passed by the
## room with that layout in it. The doorway stays in the room file: it belongs
## to the main room's wall, which no layout moves. The shipped room names
## "hall", the large hall the owner asked for; "snug" is the tavern as it was
## before, kept for the base's upgrade path (#2521).

const DEFAULT_FILE: String = "res://data/hub/tavern_layouts.json"
const KEYS: Array[String] = ["along_m", "size_m", "floor_areas", "lights", "props", "details"]
## The room file's lists a layout adds to.
const LISTS: Array[String] = ["floor_areas", "lights", "props", "details"]


## The layout names in `path`, or an empty list when it cannot be read.
static func names(path: String = DEFAULT_FILE) -> Array[String]:
	var found: Array[String] = []
	var layouts: Variant = _layouts(path)
	if typeof(layouts) == TYPE_DICTIONARY:
		for name: Variant in layouts:
			found.append(str(name))
	return found


## Puts the layout each side room of `data` names into `data` (a room file
## already merged with its defaults, changed in place). "" when every named
## layout is found and well formed, otherwise the field at fault. A room file
## whose side rooms name no layout is left as it is and needs no layout file.
static func apply(data: Dictionary, path: String = DEFAULT_FILE) -> String:
	if typeof(data.get("side_rooms")) != TYPE_ARRAY:
		return ""  # HubRoomSide names the fault.
	var layouts: Variant = null
	for i: int in (data["side_rooms"] as Array).size():
		var room: Variant = data["side_rooms"][i]
		if typeof(room) != TYPE_DICTIONARY or not (room as Dictionary).has("layout"):
			continue
		var field: String = "side_rooms[%d].layout" % i
		if room.has("along_m") or room.has("size_m"):
			return "%s: a room with a layout takes its \"along_m\" and \"size_m\" from it" % field
		if layouts == null:
			layouts = _layouts(path)
		if typeof(layouts) == TYPE_STRING:
			return "%s: %s" % [field, layouts]
		var name: String = str(room["layout"])
		if typeof(room["layout"]) != TYPE_STRING or not (layouts as Dictionary).has(name):
			return "%s: \"%s\" is not one of the layouts %s" % [field, name, (layouts as Dictionary).keys()]
		var problem: String = _add((layouts as Dictionary)[name], "%s \"%s\"" % [field, name], room, data)
		if problem != "":
			return problem
	return ""


static func _add(layout: Variant, field: String, room: Dictionary, data: Dictionary) -> String:
	if typeof(layout) != TYPE_DICTIONARY:
		return "%s must be an object" % field
	for key: Variant in layout:
		if not KEYS.has(key):
			return "%s: unknown key \"%s\"" % [field, str(key)]
	if not layout.has("along_m") or not layout.has("size_m"):
		return "%s: \"along_m\" and \"size_m\" must be given" % field
	room["along_m"] = layout["along_m"]
	room["size_m"] = layout["size_m"]
	for key: String in LISTS:
		var more: Variant = layout.get(key, [])
		if typeof(more) != TYPE_ARRAY or typeof(data.get(key)) != TYPE_ARRAY:
			return "%s: \"%s\" must be a list" % [field, key]
		(data[key] as Array).append_array((more as Array).duplicate(true))
	return ""


## The "layouts" object of `path`, or a String saying why there is none.
static func _layouts(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		return "no tavern layout file at %s" % path
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(parsed) != TYPE_DICTIONARY or typeof((parsed as Dictionary).get("layouts")) != TYPE_DICTIONARY:
		return "the tavern layout file %s has no \"layouts\" object" % path
	return parsed["layouts"]
