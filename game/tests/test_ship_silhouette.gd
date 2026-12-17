extends RefCounted

## `ShipLookSilhouette` (#2372, GFX-2, NAM-3, ARC-4, PRF-5): the shipped ship
## is compact, wide and low with a pod on each side, within its triangle
## budget, for every cockpit style's canopy; the limits come from its data
## file and a bad limit is named.

const STYLES: Array[String] = ["anchored", "guided", "open", "glass"]


static func shipped_raw() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(ShipLook.PATH))


func test_the_shipped_look_has_a_silhouette() -> String:
	var look: ShipLook = ShipLook.load_file()
	if look.error != "":
		return "the shipped look was refused: %s" % look.error
	if (look.look[ShipLook.SILHOUETTE] as Dictionary).is_empty():
		return "view/ship_look.json gives no \"silhouette\" to hold the ship to"
	return ""


func test_the_shipped_ship_is_wide_low_and_podded_in_every_canopy() -> String:
	var look: ShipLook = ShipLook.load_file()
	var silhouette: Dictionary = look.look[ShipLook.SILHOUETTE]
	if silhouette.is_empty():
		return "no silhouette"
	for style: String in STYLES:
		var model: ShipModel = ShipModel.create(look)
		model.use_canopy(style)
		var problem: String = ShipLookSilhouette.check(model, silhouette)
		model.free()
		if problem != "":
			return "%s canopy: %s" % [style, problem]
	return ""


func test_the_ship_is_wider_than_long_and_pods_sit_at_both_sides() -> String:
	var model: ShipModel = ShipModel.create(ShipLook.load_file())
	var size: Dictionary = ShipLookSilhouette.measure(model, 0.7)
	model.free()
	if size["span"] < size["length"]:
		return "span %.2f m, length %.2f m: not wider than long" % [size["span"], size["length"]]
	if size["left_pods"] != size["right_pods"]:
		return "%d pods on the left, %d on the right" % [size["left_pods"], size["right_pods"]]
	return ""


func test_a_long_narrow_hull_fails_its_silhouette() -> String:
	var narrow: Dictionary = shipped_raw().duplicate(true)
	narrow["pieces"] = (ShipLook.PLAIN["pieces"] as Array).duplicate(true)
	narrow.erase(ShipLook.CANOPIES)
	narrow.erase(ShipLook.MOUNTS)
	narrow.erase(ShipLook.GEAR)
	narrow["materials"] = ShipLook.PLAIN["materials"]
	var look: ShipLook = ShipLook.new()
	look.use(narrow)
	if look.error != "":
		return "the narrow test look was refused: %s" % look.error
	var model: ShipModel = ShipModel.create(look)
	var problem: String = ShipLookSilhouette.check(model, look.look[ShipLook.SILHOUETTE])
	model.free()
	if not problem.contains("span"):
		return "the plain capsule passes as wide: \"%s\"" % problem
	return ""


func test_the_triangle_budget_comes_from_the_file() -> String:
	var raw: Dictionary = shipped_raw().duplicate(true)
	raw["silhouette"]["max_triangles"] = 20
	var look: ShipLook = ShipLook.new()
	look.use(raw)
	var model: ShipModel = ShipModel.create(look)
	var problem: String = ShipLookSilhouette.check(model, look.look[ShipLook.SILHOUETTE])
	model.free()
	if not problem.contains("triangles"):
		return "a budget of 20 triangles passes: \"%s\"" % problem
	return ""


func test_bad_silhouette_fields_are_named() -> String:
	var cases: Dictionary = {
		"\"silhouette\" must be an object": func(raw: Dictionary) -> void: raw["silhouette"] = 3,
		"\"silhouette.pod_at\"": func(raw: Dictionary) -> void: raw["silhouette"]["pod_at"] = 2.0,
		"\"silhouette.max_triangles\"": func(raw: Dictionary) -> void: raw["silhouette"]["max_triangles"] = "many",
		"\"silhouette\" is missing": func(raw: Dictionary) -> void: (raw["silhouette"] as Dictionary).erase("span_per_length"),
	}
	for wanted: String in cases:
		var raw: Dictionary = shipped_raw().duplicate(true)
		(cases[wanted] as Callable).call(raw)
		var look: ShipLook = ShipLook.new()
		look.use(raw)
		if not look.error.contains(wanted):
			return "want an error naming %s, got \"%s\"" % [wanted, look.error]
	return ""
