extends RefCounted

## The fitting slots' mounts in the ship look (#1776, CRF-4, CRF-5, CMB-1,
## ARC-4): the shipped look places every weapon slot and as many utility slots
## as any ship may have, each on the hull and apart from the others; the
## piece drawn on a filled mount sits at it; and a look that lists the wrong
## number of points, an unknown material or an unknown kind is refused,
## naming the field, while the hull is kept.

const SHIP_PATH: String = "res://data/ships/default_ship.json"
## How far off the hull's pieces a mount may sit, metres in ship space.
const ON_HULL_M: float = 0.08


static func _shipped_raw() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(ShipLook.PATH))


func test_the_shipped_look_has_a_mount_for_every_slot_a_ship_can_have() -> String:
	var look: ShipLook = ShipLook.load_file()
	if look.error != "":
		return "the shipped look is refused: %s" % look.error
	var mounts: Dictionary = look.mounts()
	if mounts.is_empty():
		return "the shipped look has no mounts"
	for kind: String in ShipLookMounts.KINDS:
		for index: int in ShipLookMounts.count_of(kind):
			if ShipLookMounts.point(mounts, kind, index) == null:
				return "%s[%d] has no mount" % [kind, index]
	if ShipLookMounts.point(mounts, "utility", ShipTuning.UTILITY_SLOTS_MAX) != null:
		return "a mount past the most utility slots a ship may have"
	return ""


## The shipped ship's own slots, as the hub lists them, each have a mount.
func test_every_slot_of_the_shipped_ship_has_a_mount() -> String:
	var ship: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SHIP_PATH))
	var mounts: Dictionary = ShipLook.load_file().mounts()
	var counts: Dictionary = {"primary": ShipLoadout.SLOTS_PER_KIND, "secondary": ShipLoadout.SLOTS_PER_KIND,
		"utility": int(ship.get(ShipTuning.UTILITY_SLOTS_KEY, 0))}
	for kind: String in counts:
		for index: int in counts[kind]:
			if ShipLookMounts.point(mounts, kind, index) == null:
				return "the ship's %s[%d] has no mount" % [kind, index]
	return ""


func test_every_mount_is_on_the_hull_and_apart_from_the_others() -> String:
	var look: ShipLook = ShipLook.load_file()
	var model: ShipModel = ShipModel.create(look)
	var mounts: Dictionary = look.mounts()
	var hull: Array[AABB] = []
	for piece: MeshInstance3D in model.pieces():
		hull.append(piece.transform * piece.mesh.get_aabb())
	var placed: Array[Vector3] = []
	var problem: String = ""
	for kind: String in ShipLookMounts.KINDS:
		for index: int in ShipLookMounts.count_of(kind):
			var at: Vector3 = ShipLookMounts.point(mounts, kind, index)
			var near: bool = false
			for box: AABB in hull:
				near = near or box.grow(ON_HULL_M).has_point(at)
			if not near and problem == "":
				problem = "%s[%d] at %s is off the hull" % [kind, index, at]
			for other: Vector3 in placed:
				if other.distance_to(at) < float(mounts["mark_m"]) and problem == "":
					problem = "%s[%d] at %s overlaps a mount at %s" % [kind, index, at, other]
			placed.append(at)
	model.free()
	return problem


func test_the_fitted_piece_sits_at_its_mount() -> String:
	var mounts: Dictionary = ShipLook.load_file().mounts()
	for kind: String in ShipLookMounts.KINDS:
		var piece: Dictionary = ShipLookMounts.fitted_piece(mounts, kind, 1)
		if piece.is_empty() or piece["offset"] != ShipLookMounts.point(mounts, kind, 1):
			return "%s[1]'s piece is %s" % [kind, piece]
		if not PickupModel.SHAPES.has(piece["shape"]):
			return "%s's piece has shape %s" % [kind, piece["shape"]]
	if not ShipLookMounts.fitted_piece(mounts, "shield", 0).is_empty():
		return "a part slot has a mount"
	return ""


func test_a_bad_mounts_object_is_refused_naming_the_field() -> String:
	var cases: Dictionary = {
		"mounts.kinds.primary.at": func(m: Dictionary) -> void: (m["kinds"]["primary"]["at"] as Array).pop_back(),
		"mounts.mark": func(m: Dictionary) -> void: m["mark"] = "chrome",
		"mounts.kinds.secondary.material": func(m: Dictionary) -> void: m["kinds"]["secondary"]["material"] = "engine",
		"mounts.kinds": func(m: Dictionary) -> void: m["kinds"]["shield"] = m["kinds"]["primary"],
		"mounts.pick_radius_m": func(m: Dictionary) -> void: m["pick_radius_m"] = 5.0,
		"mounts.kinds.utility.at[2]": func(m: Dictionary) -> void: m["kinds"]["utility"]["at"][2] = [0.0, 9.0, 0.0],
	}
	for field: String in cases:
		var raw: Dictionary = _shipped_raw()
		(cases[field] as Callable).call(raw["mounts"])
		var look: ShipLook = ShipLook.new()
		look.use(raw)
		if not look.error.contains(field):
			return "breaking %s gave \"%s\"" % [field, look.error]
		if not look.mounts().is_empty() or (look.look["pieces"] as Array).is_empty():
			return "breaking %s did not keep the plain hull without mounts" % field
	return ""


func test_a_look_without_mounts_is_still_read() -> String:
	var raw: Dictionary = _shipped_raw()
	raw.erase("mounts")
	var look: ShipLook = ShipLook.new()
	look.use(raw)
	if look.error != "" or not look.mounts().is_empty():
		return "a look without mounts: error \"%s\", mounts %s" % [look.error, look.mounts()]
	return ""
