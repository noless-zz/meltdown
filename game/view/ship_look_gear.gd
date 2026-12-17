class_name ShipLookGear
extends RefCounted

## The landing gear the ship stands on at the base (#2565, CRW-2, GFX-2,
## ARC-4): the optional `gear` object of `view/ship_look.json`,
##
##     "gear": {"material": "<material>", "strut_m": r, "foot_m": [r, half height], "floor_y": y,
##              "legs": [[x, top_y, z], ...]}
##
## Ship space and units, as the look's pieces. Each leg is a vertical strut of
## radius `strut_m` from `top_y` (inside the hull) down to a round foot of
## radius `foot_m[0]` whose bottom is at `floor_y`, the cradle pad's top under
## the ship as the base places it. The owner saw the ship floating on top of
## the cradle's two blocks (#2565); the legs are put clear of those blocks, so
## the blocks read as clamps beside the gear. The whole gear is one mesh in one
## material, so it costs the room one draw call (PRF-4).
##
## Only the base's ship stands on it (`HubRoomShip`): a flown ship never draws
## gear, so nothing changes in flight (CMF-8).

const KEYS: Array[String] = ["material", "strut_m", "foot_m", "floor_y", "legs"]
const RADIUS_RANGE: Array[float] = [0.005, 0.3]
const MAX_LEGS: int = 4
## A leg's strut must be at least this long, so a leg is never just a foot.
const MIN_STRUT: float = 0.02


## The gear in `raw` as {"material", "strut_m", "foot_m":
## Vector2, "floor_y", "legs": Array[Vector3]}, or a String naming the bad
## field. `materials` are the look's.
static func parse(raw: Variant, materials: Dictionary) -> Variant:
	if typeof(raw) != TYPE_DICTIONARY:
		return "\"gear\" must be an object"
	var data: Dictionary = raw
	var problem: String = PickupModel._keys("gear", data, KEYS, [])
	if problem == "" and (typeof(data["material"]) != TYPE_STRING or not materials.has(data["material"])):
		problem = "\"gear.material\" must be a name under \"materials\""
	if problem == "":
		problem = MinerLook.check_number("gear.strut_m", data["strut_m"], RADIUS_RANGE)
	if problem == "":
		problem = MinerLook.check_number("gear.floor_y", data["floor_y"], ShipLook.OFFSET_RANGE)
	var foot: Vector2 = Vector2.ZERO
	if problem == "" and (typeof(data["foot_m"]) != TYPE_ARRAY or (data["foot_m"] as Array).size() != 2):
		problem = "\"gear.foot_m\" must be [radius, half height]"
	if problem == "":
		problem = MinerLook.check_number("gear.foot_m", data["foot_m"][0], RADIUS_RANGE)
	if problem == "":
		problem = MinerLook.check_number("gear.foot_m", data["foot_m"][1], RADIUS_RANGE)
	if problem == "":
		foot = Vector2(float(data["foot_m"][0]), float(data["foot_m"][1]))
	if problem == "" and (typeof(data["legs"]) != TYPE_ARRAY or (data["legs"] as Array).is_empty()
			or (data["legs"] as Array).size() > MAX_LEGS):
		problem = "\"gear.legs\" must list 1 to %d legs" % MAX_LEGS
	if problem != "":
		return problem
	var legs: Array[Vector3] = []
	for index: int in (data["legs"] as Array).size():
		var leg: Variant = PickupModel._vector("gear.legs[%d]" % index, data["legs"][index], ShipLook.OFFSET_RANGE)
		if typeof(leg) == TYPE_STRING:
			return leg
		if (leg as Vector3).y - (float(data["floor_y"]) + foot.y * 2.0) < MIN_STRUT:
			return "\"gear.legs[%d]\" must start above its foot" % index
		legs.append(leg)
	return {"material": data["material"], "strut_m": float(data["strut_m"]),
		"foot_m": foot, "floor_y": float(data["floor_y"]), "legs": legs}


## The gear's pieces in `ShipLook`'s piece form: per leg its strut, then its
## foot. Empty for no gear.
static func pieces(gear: Dictionary) -> Array[Dictionary]:
	var made: Array[Dictionary] = []
	if gear.is_empty():
		return made
	var foot: Vector2 = gear["foot_m"]
	var floor_y: float = gear["floor_y"]
	var strut: float = gear["strut_m"]
	for leg: Vector3 in gear["legs"]:
		var low: float = floor_y + foot.y * 2.0
		made.append({"shape": "cylinder", "size": Vector3(strut, (leg.y - low) * 0.5, strut),
			"offset": Vector3(leg.x, (leg.y + low) * 0.5, leg.z), "turn": Vector3.ZERO, "material": gear["material"]})
		made.append({"shape": "cylinder", "size": Vector3(foot.x, foot.y, foot.x),
			"offset": Vector3(leg.x, floor_y + foot.y, leg.z), "turn": Vector3.ZERO, "material": gear["material"]})
	return made


## The whole gear as one mesh in ship space, built from `pieces` with the
## look's unit `shapes` (`ShipModel.mesh_for`); null for no gear.
static func mesh(gear: Dictionary) -> ArrayMesh:
	var specs: Array[Dictionary] = pieces(gear)
	if specs.is_empty():
		return null
	var tool: SurfaceTool = SurfaceTool.new()
	for spec: Dictionary in specs:
		tool.append_from(ShipModel.mesh_for(spec["shape"]), 0, Transform3D(Basis.from_scale(spec["size"]), spec["offset"]))
	return tool.commit()
