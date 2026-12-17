class_name ShipLookMounts
extends RefCounted

## Where each fitting slot sits on the ship model (#1776, CRF-4, CRF-5, CMB-1,
## ARC-4): the optional `mounts` object of `view/ship_look.json`,
##
##     "mounts": {"mark": "<material>", "mark_m": m, "pick_radius_m": m,
##                "lift_max_m": m (optional),
##                "kinds": {"primary" | "secondary" | "utility" | "shield" | "hull" | "engine": {
##                    "at": [[x, y, z], ...], "shape", "size": [x, y, z],
##                    "turn": [x, y, z] degrees, "material": "<material>",
##                    "items": {"<upgrade id>": {"shape", "size", "turn", "material"}} (optional),
##                    "model_m": m, "model_at_m": [x, y, z] (both optional)}}}
##
## Every kind lists one point per slot, in ship space as the look's pieces: two
## for each weapon kind (`ShipLoadout.SLOTS_PER_KIND`), as many utility
## points as a ship may have utility slots (`ShipTuning.UTILITY_SLOTS_MAX`) and
## one for each part slot (`PARTS`: shield, hull or armour, engine; #2532), so
## any ship file's slots all have a mount. A slot's mark is a ring of `mark_m`
## across in the `mark` material; what is fitted there is one piece of the
## kind's shape, size, turn and material. A kind's `items` may give an upgrade
## its own piece, any of those four keys replacing the kind's, so fitting a
## different armour, shield, engine or module changes what the ship shows
## (#2532: the owner saw no sign of the middle parts on the model). `pick_radius_m` is how far, in ship
## metres, the aim may pass a mount and still point at it. `lift_max_m` (0 when
## absent) is how high, in ship metres, a mark the hull hides from the Fitting
## Bay may stand on a stalk so it can be seen and pointed at (#2531,
## `ShipLookSight`). `model_m` (0 when absent) is the size, in ship metres,
## at which a fitted gun of that kind is drawn as the model of the gun dropped
## in the mine (#2565, `HubShipGuns`); the owner saw a grey box where a gun was.
## `model_at_m` (zero when absent) moves that model off the mount's point, so a
## gun whose mount sits inside a pod can stand at the pod's front; the mark,
## and so what the aim picks, stays at the point.
##
## The base reads it to put the Fitting Bay on the ship itself; the slots and
## what they hold stay the fitting's (`meta/`), never this file's.

const KEYS: Array[String] = ["mark", "mark_m", "pick_radius_m", "kinds"]
const LIFT_MAX: String = "lift_max_m"
const KIND_KEYS: Array[String] = ["at", "shape", "size", "turn", "material"]
const ITEMS: String = "items"
const MODEL_M: String = "model_m"
const MODEL_RANGE: Array[float] = [0.0, 1.0]
const MODEL_AT: String = "model_at_m"
const MODEL_AT_RANGE: Array[float] = [-1.0, 1.0]
const PIECE_KEYS: Array[String] = ["shape", "size", "turn", "material"]
const UTILITY: String = "utility"
## The part slots, one mount each; the fitting's own names (`Fitting.PART_KEYS`),
## kept here because the view does not read `meta/`.
const PARTS: Array[String] = ["shield", "hull", "engine"]
## The kinds in slot order, and how many points each must list.
const KINDS: Array[String] = ["primary", "secondary", UTILITY, "shield", "hull", "engine"]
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
	if PARTS.has(kind):
		return 1
	return ShipTuning.UTILITY_SLOTS_MAX if kind == UTILITY else ShipLoadout.SLOTS_PER_KIND


## The point of slot `index` of `kind` in `mounts` (ship space), or null for
## none (no mounts, an unknown kind, or an index past the list).
static func point(mounts: Dictionary, kind: String, index: int) -> Variant:
	if mounts.is_empty() or not (mounts["kinds"] as Dictionary).has(kind):
		return null
	var points: Array = mounts["kinds"][kind]["at"]
	return points[index] if index >= 0 and index < points.size() else null


## The piece drawn at a mount of `kind` that holds upgrade `item`, in
## `ShipLook`'s piece form with its offset at that mount: the item's own piece
## where the kind lists one, else the kind's; {} for no such mount.
static func fitted_piece(mounts: Dictionary, kind: String, index: int, item: String = "") -> Dictionary:
	var at: Variant = point(mounts, kind, index)
	if at == null:
		return {}
	var spec: Dictionary = mounts["kinds"][kind]
	var own: Dictionary = (spec[ITEMS] as Dictionary).get(item, {})
	var piece: Dictionary = {"offset": at}
	for key: String in PIECE_KEYS:
		piece[key] = own.get(key, spec[key])
	return piece


## Every shape a fitted piece of `mounts` may take, for meshes made up front.
static func shapes(mounts: Dictionary) -> Array[String]:
	var found: Array[String] = []
	for kind: String in mounts.get("kinds", {}):
		var spec: Dictionary = mounts["kinds"][kind]
		for piece: Dictionary in [spec] + (spec[ITEMS] as Dictionary).values():
			if piece.has("shape") and not found.has(piece["shape"]):
				found.append(piece["shape"])
	return found


static func _parse_kind(field: String, value: Variant, count: int, materials: Dictionary) -> Variant:
	if typeof(value) != TYPE_DICTIONARY:
		return "\"%s\" must be an object" % field
	var data: Dictionary = value
	var problem: String = PickupModel._keys(field, data, KIND_KEYS, [ITEMS, MODEL_M, MODEL_AT])
	if problem == "" and data.has(MODEL_M):
		problem = MinerLook.check_number("%s.%s" % [field, MODEL_M], data[MODEL_M], MODEL_RANGE)
	if problem != "":
		return problem
	var piece: Variant = _parse_piece(field, data, materials, true)
	if typeof(piece) == TYPE_STRING:
		return piece
	if typeof(data["at"]) != TYPE_ARRAY or (data["at"] as Array).size() != count:
		return "\"%s.at\" must list %d points, one per slot" % [field, count]
	var points: Array[Vector3] = []
	for index: int in count:
		var at: Variant = PickupModel._vector("%s.at[%d]" % [field, index], data["at"][index], ShipLook.OFFSET_RANGE)
		if typeof(at) == TYPE_STRING:
			return at
		points.append(at)
	var items: Dictionary = {}
	var raw_items: Variant = data.get(ITEMS, {})
	if typeof(raw_items) != TYPE_DICTIONARY:
		return "\"%s.%s\" must be an object" % [field, ITEMS]
	for id: Variant in raw_items:
		var own: Variant = _parse_piece("%s.%s.%s" % [field, ITEMS, id], raw_items[id], materials, false)
		if typeof(own) == TYPE_STRING:
			return own
		items[str(id)] = own
	var parsed: Dictionary = piece
	parsed["at"] = points
	parsed[ITEMS] = items
	parsed[MODEL_M] = float(data.get(MODEL_M, 0.0))
	parsed[MODEL_AT] = Vector3.ZERO
	if data.has(MODEL_AT):
		var moved: Variant = PickupModel._vector("%s.%s" % [field, MODEL_AT], data[MODEL_AT], MODEL_AT_RANGE)
		if typeof(moved) == TYPE_STRING:
			return moved
		parsed[MODEL_AT] = moved
	return parsed


## The piece keys of `value` that it has, checked: a kind's (`whole`, whose
## keys `_parse_kind` checked) has all four, an item's any of them. A String
## names a bad field.
static func _parse_piece(field: String, value: Variant, materials: Dictionary, whole: bool) -> Variant:
	if typeof(value) != TYPE_DICTIONARY:
		return "\"%s\" must be an object" % field
	var data: Dictionary = value
	if not whole:
		var problem: String = PickupModel._keys(field, data, [], PIECE_KEYS)
		if problem != "":
			return problem
	var piece: Dictionary = {}
	if data.has("shape"):
		if typeof(data["shape"]) != TYPE_STRING or not PickupModel.SHAPES.has(data["shape"]):
			return "\"%s.shape\" must be one of %s" % [field, ", ".join(PackedStringArray(PickupModel.SHAPES))]
		piece["shape"] = data["shape"]
	if data.has("material"):
		if typeof(data["material"]) != TYPE_STRING or not materials.has(data["material"]):
			return "\"%s.material\" must be a name under \"materials\"" % field
		piece["material"] = data["material"]
	for key: String in ["size", "turn"]:
		if data.has(key):
			var made: Variant = PickupModel._vector("%s.%s" % [field, key], data[key],
				ShipLook.SIZE_RANGE if key == "size" else ShipLook.TURN_RANGE)
			if typeof(made) == TYPE_STRING:
				return made
			piece[key] = made
	return piece
