class_name HubRoomWallStation
extends RefCounted

## A home base station whose screen is a prop of the room rather than a console
## of its own (#2753, CRW-2, ARC-4): the launch station is the hangar door's
## wall. The owner: "we can depricate both lunch and resume screens for the
## single lunch wall". Its entry in `data/hub/room.json` is
##
##     {"id": one of STATION_IDS, "label": its sign's words, "on": a prop's id,
##      "screen": a material, for a station drawn on a screen, optional,
##      "open": true for a screen that always shows what it holds, optional,
##      "away": true for the prop's face turned from the seat, as on the far
##       side of a wall, optional}
##
## Its point is the middle of that prop's face towards the seat, so the file
## gives no place for it: moving the door moves the station. Nothing is drawn
## but its sign and, with "screen", an upright screen at that point (#3038: the
## Co-op board on the wall beside the door, "coop to be next to launch door"),
## and nothing of it stands on the floor. An "open" one is a board to read in
## passing (#3065: the crew's, inside the tavern). It may be behind the seat, since the
## pilot goes to it and never reads it from there.

const KEYS: Array[String] = ["id", "label", "on", "screen", "open", "away"]


## The station in `raw` (named `field` in the file) as `HubRoomSpec.stations`
## holds it, with "on", "basis" (+z out of the wall) and "screen" ("" for
## none, else one of `materials`), or what is wrong with it.
static func read(raw: Dictionary, field: String, props: Array[Dictionary], materials: Dictionary) -> Variant:
	for key: Variant in raw:
		if not KEYS.has(key):
			return "%s: unknown key \"%s\" for a station on a prop" % [field, str(key)]
	if raw.has("screen") and not materials.has(raw["screen"]):
		return "%s: \"screen\" must name a material in \"materials\"" % field
	if typeof(raw.get("open", false)) != TYPE_BOOL or (raw.get("open", false) and not raw.has("screen")):
		return "%s: \"open\" must be true or false, and needs a \"screen\"" % field
	if typeof(raw.get("away", false)) != TYPE_BOOL:
		return "%s: \"away\" must be true or false" % field
	for prop: Dictionary in props:
		if prop["id"] == str(raw["on"]) and prop["shape"] == "box":
			var at: Transform3D = face(prop["size"], HubRoomDetails.placed(prop), raw.get("away", false))
			return {"id": str(raw["id"]), "label": str(raw.get("label", str(raw["id"]).capitalize())),
				"position": at.origin, "basis": at.basis, "on": str(raw["on"]), "skin": false,
				"screen": str(raw.get("screen", "")), "open": raw.get("open", false)}
	return "%s: \"on\" must be one of the room's box props" % field


## Whether `station` (a row of `HubRoomSpec.stations`) is on a prop.
static func is_on(station: Dictionary) -> bool:
	return station.has("on")


## Whether `station` always shows what it holds, in use or not.
static func is_open(station: Dictionary) -> bool:
	return bool(station.get("open", false))


## The middle of the face towards the seat, or `away` from it, of a thin box of
## `size` standing at `prop_at` in the room, upright, its +z out of the face.
static func face(size: Vector3, prop_at: Transform3D, away: bool = false) -> Transform3D:
	var thin: int = 0 if size.x <= size.z else 2
	var normal: Vector3 = prop_at.basis * (Vector3.RIGHT if thin == 0 else Vector3.BACK)
	if (normal.dot(-prop_at.origin) < 0.0) != away:
		normal = -normal
	return Transform3D(Basis.looking_at(-normal, Vector3.UP), prop_at.origin + normal * size[thin] * 0.5)


## The station's node, `Station_<id>`, with its sign and any screen, whose
## material is in `looks`.
static func build(station: Dictionary, looks: Dictionary, layers: int) -> Node3D:
	var node: Node3D = Node3D.new()
	node.name = "Station_%s" % station["id"]
	node.transform = Transform3D(station["basis"], station["position"])
	if station["screen"] != "":  # Centred on the point, half let into the prop, as a console's is.
		node.add_child(HubRoomParts.part("Screen", "box", HubRoomParts.SCREEN_SIZE_M,
			Transform3D.IDENTITY, looks[station["screen"]], layers, HubRoomSkin.RULE_NONE))
	node.add_child(HubRoomParts.sign_label(station, layers))
	return node
