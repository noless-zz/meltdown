extends RefCounted

## How the secondaries' sight is drawn (#3157, ARC-4, ARC-3, CMF-8): its look
## file, a shape and colour the round green ring does not share, one apparent
## size facing the pilot, no shadow, and covered by the dev menu as the ring is.


static func _corners(sight: SecondarySight) -> Array[Vector2]:
	var outer: float = float(sight.look["radius_m"])
	var found: Array[Vector2] = []
	var at: Transform3D = sight.outline().transform
	for vertex: Vector3 in (sight.outline().mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array):
		var seen: Vector3 = at * vertex
		var flat: Vector2 = Vector2(seen.x, seen.y)
		if absf(flat.length() - outer) < 0.001 \
				and not found.any(func(other: Vector2) -> bool: return other.distance_to(flat) < 0.01):
			found.append(flat)
	return found


func test_the_shipped_look_parses_and_matches_the_fallback() -> String:
	var look: Dictionary = SecondarySightLook.parse(FileAccess.get_file_as_string(SecondarySightLook.DEFAULT_FILE))
	if look != SecondarySightLook.FALLBACK:
		return "the file gives %s, the fallback is %s" % [look, SecondarySightLook.FALLBACK]
	return ""


func test_a_bad_look_is_rejected_by_name() -> String:
	var text: String = FileAccess.get_file_as_string(SecondarySightLook.DEFAULT_FILE)
	var cases: Dictionary[String, String] = {
		"\"shape\": \"diamond\"": "\"shape\": \"circle\"",
		"\"distance_m\": 25.0": "\"distance_m\": 1.0",
		"\"radius_m\": 0.8": "\"radius_m\": true",
		"\"thickness_m\": 0.05": "\"thickness_m\": 0.9",
		"\"dim_alpha\": 0.35": "\"dim_alpha\": 0",
		"\"color\": [1.0,": "\"color\": [2.0,",
	}
	for good: String in cases:
		if not text.contains(good):
			return "the shipped file has no %s" % good
		var look: Dictionary = SecondarySightLook.parse(text.replace(good, cases[good]))
		if not str(look.get("error", "")).contains(good.get_slice("\"", 1)):
			return "%s gave %s" % [cases[good], look]
	for bad: String in ["{\"blink\": 1}", "{}", "[]", "{"]:
		if not SecondarySightLook.parse(bad).has("error"):
			return "%s was accepted" % bad
	return ""


func test_the_shape_is_the_one_in_the_look() -> String:
	for shape: String in SecondarySightLook.SHAPES:
		var look: Dictionary = SecondarySightLook.FALLBACK.duplicate()
		look["shape"] = shape
		var sight: SecondarySight = SecondarySight.new(look)
		var corners: Array[Vector2] = _corners(sight)
		sight.free()
		if corners.size() != 4:
			return "a %s has %d corners" % [shape, corners.size()]
		for corner: Vector2 in corners:
			var on_axis: bool = minf(absf(corner.x), absf(corner.y)) < 0.001
			if on_axis != (shape == "diamond"):
				return "a %s has a corner at %s" % [shape, corner]
	return ""


## Both in one place, as without look-aim: the ring fits inside the outline.
func test_the_ring_and_the_sight_never_share_a_line_or_a_colour() -> String:
	var ring: Dictionary = AimReticleLook.load_file()
	var look: Dictionary = SecondarySightLook.load_file()
	var inner: float = (float(look["radius_m"]) - float(look["thickness_m"])) * cos(PI / 4.0) / float(look["distance_m"])
	var outer: float = float(ring["radius_m"]) / float(ring["distance_m"])
	if inner <= outer:
		return "the outline comes to %.4f of the distance, the ring reaches %.4f" % [inner, outer]
	var apart: float = absf((look["color"] as Color).h - (ring["color"] as Color).h)
	if minf(apart, 1.0 - apart) < 0.25:
		return "the hues are only %.2f apart" % apart
	return ""


func test_one_apparent_size_facing_the_pilot_at_any_depth() -> String:
	var sight: SecondarySight = SecondarySight.new()
	var sim: Sim = Sim.new(3, 1, null)
	var ship: ShipState = sim.ships[0]
	ship.secondary_slots[0] = WeaponDef.parse_json(FileAccess.get_file_as_string("res://data/weapons/breaker_charge.json"))
	ship.secondary.fill(ship.secondary_slots)
	var pose: Transform3D = Transform3D(Basis.from_euler(Vector3(0.4, 1.1, -0.7)), Vector3(1.0, 0.5, -1.0))
	var want: float = 1.0 / float(sight.look["distance_m"])
	var problem: String = ""
	for half_m: float in [3.0, 20.0, 90.0]:
		sim.set_walls(BoxUnion.new([BoxBounds.new(Vector3.ONE * -half_m, Vector3.ONE * half_m)] as Array[BoxBounds]))
		sight.show_sight(pose, ship, sim, sim.robots)
		var away: Vector3 = sight.position - pose.origin
		if absf(sight.basis.x.length() / away.length() - want) > 1e-5:
			problem = "%.1f m away it is scaled %.4f" % [away.length(), sight.basis.x.length()]
		elif absf(sight.basis.z.normalized().dot(away.normalized())) < 0.9999:
			problem = "%.1f m away it is turned from the pilot" % away.length()
	sight.free()
	return problem


func test_it_casts_no_shadow_and_the_dev_menu_covers_it() -> String:
	var sight: SecondarySight = SecondarySight.new()
	var hidden: bool = not sight.visible
	var shadow: int = sight.outline().cast_shadow
	var covered: bool = DevMenuCover.draws_over(sight.outline())
	sight.free()
	if not hidden or shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF or not covered:
		return "hidden at first %s, shadow %d, found by the menu's cover %s" % [hidden, shadow, covered]
	return ""
