class_name HubRoomSkin
extends RefCounted

## Which pieces of the home base the skin pack's `base_props` target dresses
## (#1991, part 3h of #1945; SKN-1, SKN-2, proposed SKN-6, ARC-4): the props,
## details and station frames that `data/hub/room.json` marks `"skin": true`
## (the ship's cradle, the tool racks, the stations' pedestals and the shaft
## mouth's posts and lintel). The walls and floor are `base_walls` and
## `base_floor`; nothing else takes a pack.
##
## Pieces share their look's material with unmarked pieces (the shaft's posts
## are `beam`, as the wall ribs are), and a material is one draw call however
## many pieces use it (PRF-4). So the pack is not given to a piece by a
## material of its own but by its `skin_rule`, read by `hub_room_wear.gdshaderinc`:
## an instance uniform on a part, a vertex value on a merged detail. Every
## material a marked piece uses is dressed in `base_props`; on it, only the
## marked pieces read the pack. View only (ARC-3).

const TARGET: String = Skins.BASE_PROPS_TARGET
## The pack does not reach the piece.
const RULE_NONE: float = 0.0
## A room's inside (`SkinFaceUV`): the walls and floor, and the shader's default.
const RULE_FACE: float = 1.0
## An object seen from outside (`SkinObjectUV`), in the piece's own space.
const RULE_OBJECT: float = 2.0


## The rule a prop, detail or station `piece` of the room takes in a material
## that `dress_looks` may have dressed.
static func rule(piece: Dictionary) -> float:
	return RULE_OBJECT if bool(piece.get("skin", false)) else RULE_NONE


## "" or what is wrong with the marks in a parsed room: a marked piece must
## draw with the worn surface (a plain material has no `skin_rule`), and a
## frame prop takes no pack.
static func problem(materials: Dictionary, props: Array[Dictionary], details: Array[Dictionary],
		stations: Array[Dictionary]) -> String:
	for piece: Dictionary in props + details:
		if not bool(piece.get("skin", false)):
			continue
		if piece["shape"] == "frame":
			return "%s: a frame takes no skin" % piece["id"]
		if not worn(materials[piece["material"]]):
			return "%s: \"skin\" needs a material with wear, edge or panel_m" % piece["id"]
	for station: Dictionary in stations:
		if bool(station.get("skin", false)) and not worn(materials[station["console"]]):
			return "station %s: \"skin\" needs a console material with wear, edge or panel_m" % station["id"]
	return ""


## Whether `look` (a parsed room material) draws with the worn surface shader.
static func worn(look: Dictionary) -> bool:
	return float(look["wear"]) > 0.0 or float(look["edge"]) > 0.0 or float(look["panel_m"]) > 0.0


## Dresses in `TARGET` every look of `looks` (name to material) that a marked
## prop or station's console uses. Returns the names dressed.
static func dress_looks(spec: HubRoomSpec, looks: Dictionary) -> Array[String]:
	var names: Array[String] = []
	for prop: Dictionary in spec.props:
		if bool(prop.get("skin", false)) and not names.has(prop["material"]):
			names.append(prop["material"])
	for station: Dictionary in spec.stations:
		if bool(station.get("skin", false)) and not names.has(station["console"]):
			names.append(station["console"])
	for look_name: String in names:
		Skins.dress(looks[look_name], TARGET)
	return names


## Whether any of `pieces` is marked.
static func any_marked(pieces: Array) -> bool:
	for piece: Dictionary in pieces:
		if bool(piece.get("skin", false)):
			return true
	return false
