extends RefCounted

## Place colours (#2368, GFX-5, GEN-2, LGT-1, ARC-4): each room module bakes a
## colour of its own picked from the level seed, joined places differ, boxes of
## no module keep their size's ambient, and the mine gets no brighter.

const LOOK_FILE: String = "res://view/level_look.json"
const SEEDS: Array[int] = [7, 29, 43]


func _rules() -> Dictionary:
	return AmbientRules.parse(LevelLook.load_file()[AmbientRules.KEY])


func _level(level_seed: int) -> LevelDef:
	return SeedLevel.load_level(level_seed)


func _colors(level: LevelDef) -> Array[int]:
	var count: int = (_rules()["places"]["colors"] as Array).size()
	return PlaceColors.assign(level.union, level.view_box_modules(), count)


func test_the_same_seed_gives_the_same_colours_and_rings() -> String:
	for level_seed: int in SEEDS:
		var first: LevelView = LevelSwitch.show_level(Node3D.new(), _level(level_seed))
		var second: LevelView = LevelSwitch.show_level(Node3D.new(), _level(level_seed))
		var result: String = ""
		if first.ambient_bake().place_colors != second.ambient_bake().place_colors:
			result = "seed %d coloured its places differently the second time" % level_seed
		elif first.ambient_bake().ambients != second.ambient_bake().ambients:
			result = "seed %d baked other ambients the second time" % level_seed
		elif first.tunnel_rings.rings.is_empty() or first.tunnel_rings.rings != second.tunnel_rings.rings:
			result = "seed %d gave %d rings, then %d, or other places" % [level_seed,
				first.tunnel_rings.rings.size(), second.tunnel_rings.rings.size()]
		first.get_parent().free()
		second.get_parent().free()
		if result != "":
			return result
	return ""


func test_a_different_seed_changes_the_colours() -> String:
	var keys: Dictionary = {}
	var seen: Dictionary = {}
	for level_seed: int in SEEDS:
		var level: LevelDef = _level(level_seed)
		keys[PlaceColors.level_key(level.union)] = true
		# In place order, so levels with other boxes can be compared.
		var by_place: Dictionary = {}
		var colors: Array[int] = _colors(level)
		for index: int in colors.size():
			if colors[index] >= 0:
				by_place[level.view_box_modules()[index]] = colors[index]
		seen[str(by_place.values())] = true
	if keys.size() != SEEDS.size() or seen.size() != SEEDS.size():
		return "%d seeds gave %d keys and %d sets of colours: %s" % [SEEDS.size(), keys.size(), seen.size(), seen.keys()]
	return ""


func test_the_colours_come_from_the_seed_not_only_the_layout() -> String:
	# The same three rooms in a row, moved a millimetre at a time: the joins are
	# the same, so only the draw can differ.
	var seen: Dictionary = {}
	for step: int in 20:
		var boxes: Array[BoxBounds] = []
		var modules: Array[int] = [0, 1, 2]
		for room: int in 3:
			var z: float = room * -18.0 + step * 0.001
			boxes.append(BoxBounds.new(Vector3(-10, -8, z - 20.0), Vector3(10, 8, z)))
		seen[str(PlaceColors.assign(BoxUnion.new(boxes), modules, 6))] = true
	return "" if seen.size() > 3 else "20 levels gave only %d sets of colours" % seen.size()


func test_one_place_one_colour_and_joined_places_differ() -> String:
	for level_seed: int in SEEDS:
		var level: LevelDef = _level(level_seed)
		var modules: Array[int] = level.view_box_modules()
		var colors: Array[int] = _colors(level)
		var by_place: Dictionary = {}
		for index: int in modules.size():
			if modules[index] < 0:
				if colors[index] != -1:
					return "seed %d: box %d of no place took colour %d" % [level_seed, index, colors[index]]
				continue
			if int(by_place.get(modules[index], colors[index])) != colors[index] or colors[index] < 0:
				return "seed %d: place %d has boxes of two colours" % [level_seed, modules[index]]
			by_place[modules[index]] = colors[index]
		var joined: Dictionary[int, Dictionary] = PlaceColors.joined_places(level.union, modules)
		var joins: int = 0
		for place: int in joined:
			for other: int in joined[place]:
				joins += 1
				if by_place[place] == by_place[other]:
					return "seed %d: joined places %d and %d share colour %d" % [level_seed, place, other, by_place[place]]
		if joins < by_place.size():
			return "seed %d: only %d joins found between %d places" % [level_seed, joins, by_place.size()]
	return ""


func test_a_level_that_names_no_places_keeps_its_ambient() -> String:
	var level: LevelDef = LevelSwitch.load_level("res://data/levels/g2_level.json")
	var plain: AmbientBake = AmbientBake.make(level.union, _rules(), null)
	var colored: AmbientBake = AmbientBake.make(level.union, _rules(), null, level.view_box_modules())
	for index: int in plain.ambients.size():
		if plain.place_colors[index] != -1:
			return "box %d took a colour in a level that names no places" % index
		var changed: bool = not plain.ambients[index].is_equal_approx(colored.ambients[index])
		if changed != (level.view_box_modules()[index] >= 0):
			return "box %d of place %d changed its ambient: %s" % [index, level.view_box_modules()[index], changed]
	if PlaceColors.assign(level.union, [0, 1], 3) != plain.place_colors:
		return "a module list that does not fit the boxes coloured some"
	return ""


func test_a_colour_turns_the_hue_and_not_the_brightness() -> String:
	var rules: Dictionary = _rules()
	var colors: Array = rules["places"]["colors"]
	for size: Dictionary in rules["sizes"]:
		var side: float = minf(float(size["up_to_width_m"]), 60.0)
		var box: BoxBounds = BoxBounds.new(Vector3.ZERO, Vector3(side, side, side))
		var plain: Color = AmbientBake.box_ambient(rules, box, {}, null)
		for index: int in colors.size():
			var tinted: Color = AmbientBake.box_ambient(rules, box, {}, null, index)
			if absf(tinted.get_luminance() - plain.get_luminance()) > 1e-4:
				return "%s changes a %s's brightness from %f to %f" % [colors[index]["name"], size["name"],
					plain.get_luminance(), tinted.get_luminance()]
			if tinted.is_equal_approx(plain):
				return "%s leaves a %s as it was" % [colors[index]["name"], size["name"]]
			# As `test_ambient_bake` holds for G2: dark until lit (LGT-1).
			for kind: String in ["wall_color", "floor_color", "ceiling_color"]:
				var albedo: Color = (LevelLook.load_file()[kind] as Color).srgb_to_linear()
				var lit: Color = Color(albedo.r * tinted.r, albedo.g * tinted.g, albedo.b * tinted.b).linear_to_srgb()
				if maxf(lit.r, maxf(lit.g, lit.b)) * 255.0 > 60.0:
					return "%s in a %s lights the %s to %s under ambient alone" % [colors[index]["name"], size["name"], kind, lit]
	return ""


func test_a_bad_place_rule_names_its_field() -> String:
	var shipped: Dictionary = (JSON.parse_string(FileAccess.get_file_as_string(LOOK_FILE)) as Dictionary)[AmbientRules.KEY]
	var cases: Dictionary[String, Callable] = {
		"ambient_rules.places.strength": func(places: Dictionary) -> void: places["strength"] = 1.5,
		"ambient_rules.places is missing \"colors\"": func(places: Dictionary) -> void: places.erase("colors"),
		"ambient_rules.places.colors must be": func(places: Dictionary) -> void: places["colors"] = [],
		"ambient_rules.places.colors[1].color must not be black": func(places: Dictionary) -> void:
			places["colors"][1]["color"] = [0, 0, 0],
		"ambient_rules.places.colors[0].name": func(places: Dictionary) -> void: places["colors"][0]["name"] = 3,
		"ambient_rules.places has unknown key \"glow\"": func(places: Dictionary) -> void: places["glow"] = 1,
	}
	for expected: String in cases:
		var data: Dictionary = shipped.duplicate(true)
		cases[expected].call(data["places"])
		var parsed: Dictionary = AmbientRules.parse(data)
		if not String(parsed.get("error", "")).contains(expected):
			return "expected \"%s\", got %s" % [expected, parsed.get("error", "no error")]
	var without: Dictionary = shipped.duplicate(true)
	without.erase("places")
	return "" if not AmbientRules.parse(without).has("error") else "rules without places were rejected"
