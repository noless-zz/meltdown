class_name ShipLookMounts
extends RefCounted

## Where each fitting slot sits on the ship model (#1776, CRF-4, CRF-5, CMB-1,
## ARC-4): the optional `mounts` object of `view/ship_look.json`,
##
##     "mounts": {"mark": "<material>", "mark_m": m, "pick_radius_m": m,
##                "lift_max_m": m (optional),
##                "kinds": {"primary" | "secondary" | "utility": {
##                    "at": [[x, y, z], ...], "shape", "size": [x, y, z],
##                    "turn": [x, y, z] degrees, "material": "<material>"}}}
##
## Every kind lists one point per slot, in ship space as the look's pieces: two
## for each weapon kind (`ShipLoadout.SLOTS_PER_KIND`) and as many utility
## points as a ship may have utility slots (`ShipTuning.UTILITY_SLOTS_MAX`), so
## any ship file's slots all have a mount. A slot's mark is a ring of `mark_m`
## across in the `mark` material; what is fitted there is one piece of the
## kind's shape, size, turn and material, the same for every item of the kind
## ("a simple shape per kind is enough"). `pick_radius_m` is how far, in ship
## metres, the aim may pass a mount and still point at it. `lift_max_m` (0 when
## absent) is how high, in ship metres, a mark the hull hides from the Fitting
## Bay may stand on a stalk so it can be seen and pointed at (#2531,
## `ShipLookSight`).
##
## The base reads it to put the Fitting Bay on the ship itself; the slots and
## what they hold stay the fitting's (`meta/`), never this file's.

const KEYS: Array[String] = ["mark", "mark_m", "pick_radius_m", "kinds"]
const LIFT_MAX: String = "lift_max_m"
const KIND_KEYS: Array[String] = ["at", "shape", "size", "turn", "material"]
const UTILITY: String = "utility"
## The kinds in slot order, and how many points each must list.
const KINDS: Array[String] = ["primary", "secondary", UTILITY]
const MARK_RANGE: Array[float] = [0.02, 0.5]
const PICK_RANGE: Array[float] = [0.02, 0.6]
const LIFT_RANGE: Array[float] = [0.0, 1.5]


## The mounts in `raw` as {"mark": material, "mark_m", "pick_radius_m",
## "lift_max_m", "kinds": {kind: {"at": Array[Vector3], "shape", "size": Vector3, "turn":
## Vector3, "material"}}}, or a String naming the bad field. `materials` are
## the look's.
static func parse(raw: Variant, materials: Dictionary) -> Variant:
	if typeof(raw) != TYPE_DICTIONARY:
		return "\"mounts\" must be an object"
	var data: Dictionary = raw
	var problem: String = PickupModel._keys("mounts", data, KEYS, [LIFT_MAX])
	if problem == "" and (typeof(data["mark"]) != TYPE_STRING or not materials.has(data["mark"])):
		problem = "\"mounts.mark\" must be a name under \"materials\""
	if problem == "":
		problem = MinerLook.check_number("mounts.mark_m", data["mark_m"], MARK_RANGE)
	if problem == "":
		problem = MinerLook.check_number("mounts.pick_radius_m", data["pick_radius_m"], PICK_RANGE)
	if problem == "" and data.has(LIFT_MAX):
		problem = MinerLook.check_number("mounts." + LIFT_MAX, data[LIFT_MAX], LIFT_RANGE)
	if problem == "" and typeof(data["kinds"]) != TYPE_DICTIONARY:
		problem = "\"mounts.kinds\" must be an object"
	if problem == "":
		problem = PickupModel._keys("mounts.kinds", data["kinds"], KINDS, [])
	if problem != "":
		return problem
	var kinds: Dictionary = {}
	for kind: String in KINDS:
		var parsed: Variant = _parse_kind("mounts.kinds.%s" % kind, data["kinds"][kind], count_of(kind), materials)
		if typeof(parsed) == TYPE_STRING:
			return parsed
		kinds[kind] = parsed
	return {"mark": data["mark"], "mark_m": float(data["mark_m"]), "pick_radius_m": float(data["pick_radius_m"]),
		LIFT_MAX: float(data.get(LIFT_MAX, 0.0)), "kinds": kinds}


## How many points kind `kind` must list.
static func count_of(kind: String) -> int:
	return ShipTuning.UTILITY_SLOTS_MAX if kind == UTILITY else ShipLoadout.SLOTS_PER_KIND


## The point of slot `index` of `kind` in `mounts` (ship space), or null for
## none (no mounts, an unknown kind, or an index past the list).
static func point(mounts: Dictionary, kind: String, index: int) -> Variant:
	if mounts.is_empty() or not (mounts["kinds"] as Dictionary).has(kind):
		return null
	var points: Array = mounts["kinds"][kind]["at"]
	return points[index] if index >= 0 and index < points.size() else null


## The piece drawn at a mount of `kind` that holds something, in `ShipLook`'s
## piece form with its offset at that mount; {} for no such mount.
static func fitted_piece(mounts: Dictionary, kind: String, index: int) -> Dictionary:
	var at: Variant = point(mounts, kind, index)
	if at == null:
		return {}
	var spec: Dictionary = mounts["kinds"][kind]
	return {"shape": spec["shape"], "size": spec["size"], "offset": at, "turn": spec["turn"], "material": spec["material"]}


static func _parse_kind(field: String, value: Variant, count: int, materials: Dictionary) -> Variant:
	if typeof(value) != TYPE_DICTIONARY:
		return "\"%s\" must be an object" % field
	var data: Dictionary = value
	var problem: String = PickupModel._keys(field, data, KIND_KEYS, [])
	if problem == "" and (typeof(data["shape"]) != TYPE_STRING or not PickupModel.SHAPES.has(data["shape"])):
		problem = "\"%s.shape\" must be one of %s" % [field, ", ".join(PackedStringArray(PickupModel.SHAPES))]
	if problem == "" and (typeof(data["material"]) != TYPE_STRING or not materials.has(data["material"])):
		problem = "\"%s.material\" must be a name under \"materials\"" % field
	if problem == "" and (typeof(data["at"]) != TYPE_ARRAY or (data["at"] as Array).size() != count):
		problem = "\"%s.at\" must list %d points, one per slot" % [field, count]
	if problem != "":
		return problem
	var points: Array[Vector3] = []
	for index: int in count:
		var at: Variant = PickupModel._vector("%s.at[%d]" % [field, index], data["at"][index], ShipLook.OFFSET_RANGE)
		if typeof(at) == TYPE_STRING:
			return at
		points.append(at)
	var size: Variant = PickupModel._vector(field + ".size", data["size"], ShipLook.SIZE_RANGE)
	if typeof(size) == TYPE_STRING:
		return size
	var turn: Variant = PickupModel._vector(field + ".turn", data["turn"], ShipLook.TURN_RANGE)
	if typeof(turn) == TYPE_STRING:
		return turn
	return {"at": points, "shape": data["shape"], "size": size, "turn": turn, "material": data["material"]}
