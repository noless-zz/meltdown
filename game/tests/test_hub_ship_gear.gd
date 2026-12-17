extends RefCounted

## The ship at the base stands on landing gear on the cradle (#2565, CRW-2,
## GFX-2, ARC-4): the gear is the look's data, each foot's bottom is within
## 2 cm of the cradle pad's top, no leg overlaps a cradle block, the gear is
## one draw, and a flown ship has none (CMF-8). The cradle is read from the
## shipped `data/hub/room.json`, so a moved pad or block fails here.

const ROOM_FILE: String = "res://data/hub/room.json"
const PAD: String = "cradle_pad"
const BLOCKS: Array[String] = ["cradle_left", "cradle_right"]
const FOOT_TOLERANCE_M: float = 0.02


## The room file's entry with id `id`, from any of its lists; {} for none.
static func _room_entry(id: String) -> Dictionary:
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ROOM_FILE))
	for key: String in raw:
		if typeof(raw[key]) != TYPE_ARRAY:
			continue
		for entry: Variant in raw[key]:
			if typeof(entry) == TYPE_DICTIONARY and str((entry as Dictionary).get("id", "")) == id:
				return entry
	return {}


## The room entry `id`'s box as a transform taking the unit cube (-1..1) to it.
static func _box_of(id: String) -> Transform3D:
	var entry: Dictionary = _room_entry(id)
	var turn: Array = entry.get("rotation_deg", [0.0, 0.0, 0.0])
	var basis: Basis = Basis.from_euler(Vector3(deg_to_rad(turn[0]), deg_to_rad(turn[1]), deg_to_rad(turn[2])))
	var size: Array = entry["size_m"]
	var at: Array = entry["position_m"]
	return Transform3D(basis * Basis.from_scale(Vector3(size[0], size[1], size[2]) * 0.5), Vector3(at[0], at[1], at[2]))


## Whether two boxes (unit cubes under `a` and `b`) overlap, by the separating
## axis test over both boxes' face normals and their edges' cross products.
static func _boxes_overlap(a: Transform3D, b: Transform3D) -> bool:
	var axes: Array[Vector3] = [a.basis.x, a.basis.y, a.basis.z, b.basis.x, b.basis.y, b.basis.z]
	for i: int in 3:
		for j: int in 3:
			axes.append(a.basis[i].cross(b.basis[j]))
	for axis: Vector3 in axes:
		if axis.length_squared() < 1e-10:
			continue
		var n: Vector3 = axis.normalized()
		var reach_a: float = absf(a.basis.x.dot(n)) + absf(a.basis.y.dot(n)) + absf(a.basis.z.dot(n))
		var reach_b: float = absf(b.basis.x.dot(n)) + absf(b.basis.y.dot(n)) + absf(b.basis.z.dot(n))
		if absf((b.origin - a.origin).dot(n)) > reach_a + reach_b:
			return false
	return true


static func _base_ship() -> ShipModel:
	return HubRoomShip.build(HubRoomSpec.load_shipped().ship, 1)


func test_the_base_ship_has_its_gear_from_data_as_one_draw() -> String:
	var look: ShipLook = ShipLook.load_file()
	var gear: Dictionary = look.gear()
	if gear.is_empty():
		return "the shipped look has no gear"
	if (gear["legs"] as Array).size() < 3:
		return "%d legs; a ship stands on at least three" % (gear["legs"] as Array).size()
	var model: ShipModel = _base_ship()
	var drawn: Array[MeshInstance3D] = HubRoomShip.gear_of(model)
	var problem: String = ""
	if drawn.size() != 1:
		problem = "the base ship draws its gear as %d nodes, want one" % drawn.size()
	elif not (drawn[0].material_override is StandardMaterial3D) or (drawn[0].material_override as StandardMaterial3D).albedo_color \
			!= look.material(gear["material"]).albedo_color:
		problem = "the gear does not draw in the look's %s" % gear["material"]
	elif drawn[0].layers != 1:
		problem = "the gear is on layers %d, not the ship's" % drawn[0].layers
	if problem == "":
		var want: AABB = AABB()
		var first: bool = true
		for spec: Dictionary in ShipLookGear.pieces(gear):
			var box: AABB = Transform3D(Basis.from_scale(spec["size"]), spec["offset"]) * ShipModel.mesh_for(spec["shape"]).get_aabb()
			want = box if first else want.merge(box)
			first = false
		var got: AABB = drawn[0].mesh.get_aabb()
		if not (got.position.is_equal_approx(want.position) and got.size.is_equal_approx(want.size)):
			problem = "the drawn gear spans %s, its data %s" % [got, want]
	model.free()
	return problem


func test_each_foot_stands_on_the_cradle_pad() -> String:
	var spec: HubRoomSpec = HubRoomSpec.load_shipped()
	var pose: Transform3D = HubRoomShip.pose(spec.ship)
	var pad: Transform3D = _box_of(PAD)
	if _room_entry(PAD).is_empty():
		return "the room has no %s" % PAD
	var pad_top: float = (pad * Vector3(0.0, 1.0, 0.0)).y
	var specs: Array[Dictionary] = ShipLookGear.pieces(ShipLook.load_file().gear())
	for index: int in range(1, specs.size(), 2):
		var foot: Dictionary = specs[index]
		var bottom: Vector3 = pose * ((foot["offset"] as Vector3) - Vector3(0.0, (foot["size"] as Vector3).y, 0.0))
		if absf(bottom.y - pad_top) > FOOT_TOLERANCE_M:
			return "foot %d's bottom is at %.3f m, the pad's top at %.3f m" % [index / 2, bottom.y, pad_top]
		var on_pad: Vector3 = pad.affine_inverse() * bottom
		if absf(on_pad.x) > 1.0 or absf(on_pad.z) > 1.0:
			return "foot %d stands off the pad, at %s" % [index / 2, bottom]
	return ""


func test_no_leg_overlaps_a_cradle_block() -> String:
	var spec: HubRoomSpec = HubRoomSpec.load_shipped()
	var pose: Transform3D = HubRoomShip.pose(spec.ship)
	var unit: AABB = ShipModel.mesh_for("cylinder").get_aabb()
	for id: String in BLOCKS:
		if _room_entry(id).is_empty():
			return "the room has no %s" % id
		var block: Transform3D = _box_of(id)
		for piece: Dictionary in ShipLookGear.pieces(ShipLook.load_file().gear()):
			var local: Transform3D = Transform3D(Basis.from_scale(piece["size"]), piece["offset"])
			var box: Transform3D = pose * local * Transform3D(Basis.from_scale(unit.size * 0.5), unit.get_center())
			if _boxes_overlap(box, block):
				return "a gear piece at %s overlaps %s" % [pose * (piece["offset"] as Vector3), id]
	return ""


func test_a_flown_ship_has_no_gear() -> String:
	var flown: ShipModel = ShipModel.create()
	var problem: String = "" if HubRoomShip.gear_of(flown).is_empty() else "a ship built for flight stands on gear"
	flown.free()
	return problem


func test_a_new_canopy_keeps_the_gear() -> String:
	var model: ShipModel = _base_ship()
	HubRoomShip.follow(model, "res://xr/cockpits/anchored.json", 1)
	HubRoomShip.follow(model, "res://xr/cockpits/glass.json", 1)
	var problem: String = "" if HubRoomShip.gear_of(model).size() == 1 else "changing the canopy lost or doubled the gear"
	model.free()
	return problem


func test_bad_gear_fields_are_named() -> String:
	var cases: Dictionary = {
		"\"gear.material\"": func(gear: Dictionary) -> void: gear["material"] = "paint",
		"\"gear.strut_m\"": func(gear: Dictionary) -> void: gear["strut_m"] = 2.0,
		"\"gear.foot_m\"": func(gear: Dictionary) -> void: gear["foot_m"] = [0.1],
		"\"gear.legs\"": func(gear: Dictionary) -> void: gear["legs"] = [],
		"\"gear.legs[0]\"": func(gear: Dictionary) -> void: gear["legs"][0] = [0.0, -0.9, 0.0],
		"unknown key": func(gear: Dictionary) -> void: gear["wheels"] = true,
	}
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ShipLook.PATH))
	for want: String in cases:
		var copy: Dictionary = raw.duplicate(true)
		(cases[want] as Callable).call(copy[ShipLook.GEAR])
		var parsed: Dictionary = ShipLook.parse(copy)
		if not str(parsed.get("error", "")).contains(want):
			return "a bad gear gave %s, want an error naming %s" % [parsed.get("error", "no error"), want]
	return ""
