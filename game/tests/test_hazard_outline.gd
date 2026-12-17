extends RefCounted

## Hazards outlined in one reserved warning colour (#2442; RUN-4, LGT-1, SKN-2,
## ARC-4, GFX-4): every hazard piece the debris view draws (fallen rock, a
## fallen slab or shut blast door, a burning fire of either shape) glows at its
## edges in the colour of `hazard_look.json`, through the one material its state
## already shares, so more pieces never mean more materials, passes or lights;
## and that colour stays far in hue from every pickup, component and miner
## colour, by the distance the file itself names.

const SHADERS: Array[String] = ["res://view/skin_hazard.gdshader", "res://view/skin_flame.gdshader"]
const INCLUDE: String = "res://view/hazard_outline.gdshaderinc"
## The look files whose colours a pickup, component or miner is seen in.
const PICKUP_LOOKS: Array[String] = ["res://view/component_look.json", "res://view/salvage_look.json",
		"res://view/miner_look.json"]
## Keys whose three numbers are sizes, places or turns, not colours.
const NOT_COLOURS: Array[String] = ["size", "offset", "turn"]


func _look() -> Dictionary:
	return HazardLook.parse(FileAccess.get_file_as_string(HazardLook.DEFAULT_FILE))


## A view drawing `copies` of each hazard kind, plus a warning and a held rock:
## a fallen rock, a fallen slab, a shut door (a tall thin box), a burning fire
## sphere and a burning fire box.
func _debris(copies: int) -> DebrisView:
	var view: DebrisView = DebrisView.new()
	var at: Array[Vector3] = []
	var radii: Array[float] = []
	var solid: Array[bool] = []
	var held: Array[bool] = []
	var falls: Array[float] = []
	var sizes: Array[Vector3] = []
	var kinds: Array[String] = []
	var pieces: Array = [
		[1.0, true, false, 0.0, Vector3.ZERO, ""],
		[1.0, true, false, 0.0, Vector3(2.0, 1.5, 3.0), ""],
		[1.0, true, false, 0.0, Vector3(4.0, 3.0, 0.4), ""],
		[0.7, false, false, 0.0, Vector3.ZERO, MeltdownFire.KIND_FIRE],
		[0.7, false, false, 0.0, Vector3(2.0, 1.0, 2.0), MeltdownFire.KIND_FIRE],
	]
	for copy: int in copies:
		for piece: Array in pieces:
			at.append(Vector3(4.0 * at.size(), 0.0, 0.0))
			radii.append(piece[0])
			solid.append(piece[1])
			held.append(piece[2])
			falls.append(piece[3])
			sizes.append(piece[4])
			kinds.append(piece[5])
	for extra: Array in [[0.6, false, false, 0.5], [0.6, false, true, 0.0]]:
		at.append(Vector3(4.0 * at.size(), 0.0, 0.0))
		radii.append(extra[0])
		solid.append(extra[1])
		held.append(extra[2])
		falls.append(extra[3])
		sizes.append(Vector3.ZERO)
		kinds.append("")
	view.show_debris(at, radii, solid, held, falls, sizes, kinds, 0)
	return view


static func _is_hazard(view: DebrisView, index: int) -> bool:
	var state: DebrisView.EntryState = view.entry_state(index)
	return state == DebrisView.EntryState.SOLID or state == DebrisView.EntryState.BURNING


## Criterion 1: each hazard kind wears the outline in the file's colour and glow,
## a slab along its edges and a round piece at its silhouette; since #2564 a
## burning fire, which the ship can fly through, has no outline glow.
func test_every_hazard_kind_is_outlined_in_the_file_colour() -> String:
	var look: Dictionary = _look()
	if look.has("error"):
		return "hazard look rejected: %s" % look["error"]
	if not float(look["outline_energy"]) > 0.0:
		return "the outline glows %s; it must show" % look["outline_energy"]
	var view: DebrisView = _debris(1)
	var problem: String = ""
	var seen: Dictionary = {"rock": 0, "slab": 0, "fire": 0}
	for index: int in view.entry_count():
		if not _is_hazard(view, index):
			continue
		var material: HazardSkin = view.entry(index).material_override as HazardSkin
		var is_box: bool = view.entry_is_box(index)
		var is_fire: bool = view.entry_is_fire(index)
		seen["fire" if is_fire else ("slab" if is_box else "rock")] += 1
		if material == null:
			problem = "entry %d is drawn without the hazard material" % index
		elif material.get_shader_parameter("outline_color") != look["outline_color"] \
				or material.outline_color != look["outline_color"]:
			problem = "entry %d is outlined in %s, the file says %s" % [index,
					material.get_shader_parameter("outline_color"), look["outline_color"]]
		elif is_fire and float(material.get_shader_parameter("outline_energy")) != 0.0:
			# Outlined means it blocks you; a fire does not (#2564).
			problem = "fire entry %d is outlined; only what blocks the ship is" % index
		elif not is_fire and not is_equal_approx(float(material.get_shader_parameter("outline_energy")), float(look["outline_energy"])):
			problem = "entry %d's outline glows %s, the file says %s" % [index,
					material.get_shader_parameter("outline_energy"), look["outline_energy"]]
		elif not is_equal_approx(float(material.get_shader_parameter("outline_rim")), float(look["rim_width"])) \
				or not is_equal_approx(float(material.get_shader_parameter("outline_edge_m")), float(look["edge_width_m"])):
			problem = "entry %d's outline is not as wide as the file says" % index
		elif bool(material.get_shader_parameter("outline_box")) != (is_box and not is_fire):
			problem = "entry %d (box %s, fire %s) has outline_box %s" % [index, is_box, is_fire,
					material.get_shader_parameter("outline_box")]
		if problem != "":
			break
	view.free()
	if problem == "" and (seen["rock"] != 1 or seen["slab"] != 2 or seen["fire"] != 2):
		problem = "drew %s hazards, want a rock, a slab and a door, and two fires" % seen
	return problem


## Criterion 1: the hazards share one material per state however many fall,
## and the outline is no extra pass and no light.
func test_the_hazard_materials_do_not_grow_with_the_pieces() -> String:
	var counts: Array[int] = []
	for copies: int in [1, 12]:
		var view: DebrisView = _debris(copies)
		var materials: Dictionary = {}
		for index: int in view.entry_count():
			if _is_hazard(view, index):
				var material: Material = view.entry(index).material_override
				if material.next_pass != null:
					view.free()
					return "entry %d's material has a second pass" % index
				materials[material] = true
		var lights: int = view.find_children("*", "Light3D", true, false).size()
		view.free()
		if lights != 0:
			return "the debris adds %d lights (GFX-4)" % lights
		counts.append(materials.size())
	if counts[0] != counts[1] or counts[0] != 3:
		return "hazards use %d materials for 5 pieces and %d for 60; want 3 each" % [counts[0], counts[1]]
	return ""


## Every colour in a look file: each array of three numbers from 0 to 1 that is
## not under a size, offset or turn key.
static func _colours(data: Variant, path: String, found: Dictionary) -> void:
	if typeof(data) == TYPE_DICTIONARY:
		for key: Variant in data:
			if not NOT_COLOURS.has(str(key)):
				_colours(data[key], "%s/%s" % [path, key], found)
	elif typeof(data) == TYPE_ARRAY:
		var list: Array = data
		var numbers: bool = list.size() == 3
		for value: Variant in list:
			numbers = numbers and (typeof(value) == TYPE_FLOAT or typeof(value) == TYPE_INT) \
				and float(value) >= 0.0 and float(value) <= 1.0
		if numbers:
			found[path] = Color(float(list[0]), float(list[1]), float(list[2]))
		else:
			for index: int in list.size():
				_colours(list[index], "%s[%d]" % [path, index], found)


static func _hue_distance(a: Color, b: Color) -> float:
	var apart: float = absf(a.h - b.h) * 360.0
	return minf(apart, 360.0 - apart)


## Criterion 2: the warning colour is at least the file's `min_hue_degrees` of
## hue from every pickup, component and miner colour saturated enough to show one.
func test_the_warning_colour_is_far_in_hue_from_every_pickup() -> String:
	var look: Dictionary = _look()
	if look.has("error"):
		return "hazard look rejected: %s" % look["error"]
	var warning: Color = look["outline_color"]
	var least: float = float(look["min_hue_degrees"])
	var grey: float = float(look["min_saturation"])
	if warning.s < 0.6:
		return "the warning colour %s is too grey (saturation %.2f) to own a hue" % [warning, warning.s]
	if least < 30.0:
		return "the file asks for only %.0f degrees of hue; a twelfth of the wheel reads alike" % least
	var compared: int = 0
	for file: String in PICKUP_LOOKS:
		var json: JSON = JSON.new()
		if json.parse(FileAccess.get_file_as_string(file)) != OK:
			return "%s does not parse" % file
		var found: Dictionary = {}
		_colours(json.data, file.get_file(), found)
		for where: String in found:
			var colour: Color = found[where]
			if colour.s < grey:
				continue
			compared += 1
			var apart: float = _hue_distance(warning, colour)
			if apart < least:
				return "%s %s is %.0f degrees of hue from the warning colour %s, under %.0f" \
					% [where, colour, apart, warning, least]
	if compared < 15:
		return "only %d colours compared; the walk missed the look files' colours" % compared
	return ""


func test_the_look_file_parses_and_the_fallback_matches_it() -> String:
	var look: Dictionary = _look()
	if look.has("error"):
		return "hazard look rejected: %s" % look["error"]
	for key: String in HazardLook.FALLBACK:
		if str(look[key]) != str(HazardLook.FALLBACK[key]):
			return "the fallback's %s is %s, the file's %s" % [key, HazardLook.FALLBACK[key], look[key]]
	if HazardLook.load_or_fallback("res://view/no_such_hazard_look.json") != HazardLook.FALLBACK:
		return "a missing file does not fall back"
	return ""


func test_a_bad_look_is_rejected_naming_the_key() -> String:
	var good: Dictionary = {"outline_color": [1.0, 0.15, 0.7], "outline_energy": 3.0, "rim_width": 0.35,
			"edge_width_m": 0.12, "min_hue_degrees": 40.0, "min_saturation": 0.2}
	if HazardLook.parse(JSON.stringify(good)).has("error"):
		return "a good look was rejected: %s" % HazardLook.parse(JSON.stringify(good))["error"]
	var cases: Dictionary = {"outline_color": [1.0, 2.0, 0.0], "outline_energy": -1.0, "rim_width": 1.5,
			"edge_width_m": "wide", "min_hue_degrees": 200.0}
	for key: String in cases:
		var bad: Dictionary = good.duplicate()
		bad[key] = cases[key]
		var parsed: Dictionary = HazardLook.parse(JSON.stringify(bad))
		if not parsed.has("error") or not str(parsed["error"]).contains(key):
			return "a bad %s was not rejected by name: %s" % [key, parsed]
	var extra: Dictionary = good.duplicate()
	extra["blink"] = true
	if not HazardLook.parse(JSON.stringify(extra)).has("error"):
		return "an unknown key was accepted"
	var missing: Dictionary = good.duplicate()
	missing.erase("rim_width")
	if not HazardLook.parse(JSON.stringify(missing)).has("error"):
		return "a missing key was accepted"
	return ""


## The rim and edge rules: full at the silhouette or the edge, none past the width.
func test_the_outline_is_full_at_the_edge_and_gone_inside() -> String:
	if not is_equal_approx(HazardLook.rim_strength(0.0, 0.35), 1.0):
		return "a rock edge-on shows %s of the outline" % HazardLook.rim_strength(0.0, 0.35)
	if HazardLook.rim_strength(0.35, 0.35) != 0.0 or HazardLook.rim_strength(-1.0, 0.35) != 0.0:
		return "a rock seen square on still shows the outline"
	if not is_equal_approx(HazardLook.edge_strength(0.0, 0.12), 1.0) or HazardLook.edge_strength(0.12, 0.12) != 0.0:
		return "a slab's edge band is not full on the edge and gone at its width"
	var last: float = 2.0
	for step: int in 11:
		var strength: float = HazardLook.rim_strength(step * 0.05, 0.35)
		if strength > last:
			return "the rim grows again at facing %.2f" % (step * 0.05)
		last = strength
	return ""


## The shaders draw the outline from the shared include, in their own pass,
## over everything a pack lays, and the include holds the GDScript rules.
func test_both_hazard_shaders_draw_the_outline_last() -> String:
	var include: String = FileAccess.get_file_as_string(INCLUDE)
	for line: String in ["return 1.0 - smoothstep(outline_edge_m * 0.6, outline_edge_m, edge);",
			"return 1.0 - smoothstep(outline_rim * 0.6, outline_rim, facing);"]:
		if not include.contains(line):
			return "the outline include lacks \"%s\"" % line
	if include.contains("TIME"):
		return "the outline reads the clock; it must be steady (CMF-3)"
	for path: String in SHADERS:
		var shader: String = FileAccess.get_file_as_string(path)
		var drawn: int = shader.find("EMISSION = mix(EMISSION, outline_color * outline_energy, outline);")
		if not shader.contains("#include \"%s\"" % INCLUDE) or drawn < 0:
			return "%s does not draw the hazard outline" % path
		if shader.substr(drawn + 1).contains("EMISSION ="):
			return "%s sets its glow again after the outline" % path
		if shader.contains("next_pass") or shader.contains("render_mode unshaded"):
			return "%s draws the outline another way" % path
	return ""
