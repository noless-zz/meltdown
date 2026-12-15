extends RefCounted

## The cockpit in the base's plating and wear (#2374, GFX-2, CRW-2, SKN-1,
## CMF-6, ARC-4): every preset's file gives its structure the base's worn
## patches and bare edges; those values come from the file and reach the built
## surfaces; a skin pack still replaces the colour, roughness and metalness
## under them, and `default` puts them back; the cockpit shader works them out
## the way the base's does, with no texture; and the comfort limits stay put.

const FrameTests := preload("res://tests/test_cockpit_frame.gd")
const BASE_WEAR: String = "res://view/hub_room_wear.gdshaderinc"
const PLATING_INCLUDE: String = "res://xr/cockpit_plating.gdshaderinc"
const FIXTURES: String = "res://tests/fixtures/skins"
const KEYS: Array[String] = ["plating_wear", "plating_edge"]
## Each structure part and the finish surface that covers it.
const STRUCTURE: Dictionary[String, String] = {
	"Solid": "frame", "Ledge": "ledge", "Pillars": "pillars", "Rim": "rim",
}
## The base's own worn-surface lines the cockpit must repeat (`hub_room_wear.gdshaderinc`).
const BASE_LINES: Array[String] = [
	"p = fract(p * 0.3183099 + 0.1);",
	"return fract(p.x * p.y * p.z * (p.x + p.y + p.z));",
	"noise(p * 2.1) * 0.7 + noise(p * 8.3) * 0.3",
	"smoothstep(1.0 - wear - 0.12, 1.0 - wear + 0.12, n)",
	"mix(1.0, 0.8, worn)",
	"max(colour * 1.7, vec3(0.55))",
	"mix(metallic, 0.85, bare)",
	"mix(rough + 0.18 * worn, 0.3, bare), 0.05, 1.0)",
	"const float EDGE_M = 0.025;",
]


static func _material(frame: CockpitFrame, part_name: String) -> ShaderMaterial:
	var node: MultiMeshInstance3D = frame.part(part_name)
	return node.material_override as ShaderMaterial if node != null else null


static func _spec_with_finish(finish: Dictionary) -> CockpitSpec:
	var data: Dictionary = FrameTests.valid_data()
	data["finish"] = finish
	return CockpitSpec.parse_json(JSON.stringify(data))


## Every preset gives its shell worn patches and its ledge, pillars and rim
## worn patches and bare edges, as the base's walls and beams have.
func test_every_preset_ships_the_bases_plating() -> String:
	for number: int in range(1, 5):
		var spec: CockpitSpec = FrameTests.spec_for(number)
		if spec.error != "":
			return "preset %d: %s" % [number, spec.error]
		for surface: String in CockpitFinish.SURFACES:
			var values: Dictionary = spec.finish.surfaces[surface]
			if float(values["plating_wear"]) <= 0.0:
				return "preset %d %s has no worn patches" % [number, surface]
			if surface != "frame" and float(values["plating_edge"]) <= 0.0:
				return "preset %d %s has no bare edges" % [number, surface]
	return ""


## Criterion 1: the built structure takes each value from its data file.
func test_structure_uses_the_files_plating() -> String:
	Skins.apply(Skins.DEFAULT_ID)
	for number: int in range(1, 5):
		var spec: CockpitSpec = FrameTests.spec_for(number)
		var frame: CockpitFrame = CockpitFrame.new(spec)
		var problem: String = ""
		for part_name: String in STRUCTURE:
			var material: ShaderMaterial = _material(frame, part_name)
			if material == null:
				continue  # Not every cockpit has pillars.
			for key: String in KEYS:
				var built: float = float(material.get_shader_parameter(key))
				var own: float = float(spec.finish.surfaces[STRUCTURE[part_name]][key])
				if problem == "" and not is_equal_approx(built, own):
					problem = "preset %d %s %s is %s, its file has %s" % [number, part_name, key, built, own]
		frame.free()
		if problem != "":
			return problem
	return ""


## A value written in the file moves the built surface, and without one the
## surface has no plating: it draws as before #2374.
func test_the_file_tunes_it_and_its_absence_draws_as_before() -> String:
	var tuned: CockpitSpec = _spec_with_finish({"rim": {"plating_wear": 0.7, "plating_edge": 0.25}})
	if tuned.error != "":
		return tuned.error
	var frame: CockpitFrame = CockpitFrame.new(tuned)
	var rim: ShaderMaterial = _material(frame, "Rim")
	var ledge: ShaderMaterial = _material(frame, "Ledge")
	var problem: String = ""
	if not is_equal_approx(float(rim.get_shader_parameter("plating_wear")), 0.7) \
			or not is_equal_approx(float(rim.get_shader_parameter("plating_edge")), 0.25):
		problem = "the rim's plating did not follow its file"
	for key: String in KEYS:
		if problem == "" and float(ledge.get_shader_parameter(key)) != 0.0:
			problem = "the ledge took %s %s without a value in its file" % [key, ledge.get_shader_parameter(key)]
	frame.free()
	if problem == "" and _spec_with_finish({"rim": {"plating_edge": 1.5}}).error.find("rim.plating_edge") < 0:
		problem = "an out-of-range plating_edge was not rejected by name"
	return problem


## The cockpit skin slot still replaces the colour, roughness and metalness,
## live; the plating stays the file's under it, as on the base; `default`
## gives the file's values back.
func test_the_skin_slot_still_replaces_the_surface_under_the_plating() -> String:
	Skins.apply(Skins.DEFAULT_ID)
	var spec: CockpitSpec = FrameTests.spec_for(1)
	var frame: CockpitFrame = CockpitFrame.new(spec)
	var ledge: ShaderMaterial = _material(frame, "Ledge")
	var problem: String = Skins.apply("tint", FIXTURES)
	if problem == "":
		if not is_equal_approx(float(ledge.get_shader_parameter("roughness")), 0.33) \
				or not is_equal_approx(float(ledge.get_shader_parameter("metallic")), 0.6) \
				or not (ledge.get_shader_parameter("base_color") as Color).is_equal_approx(Color(0.1, 0.2, 0.9)):
			problem = "under tint the ledge kept its own surface"
	for key: String in KEYS:
		var own: float = float(spec.finish.surfaces["ledge"][key])
		if problem == "" and not is_equal_approx(float(ledge.get_shader_parameter(key)), own):
			problem = "under tint the ledge's %s is %s, its file has %s" % [key, ledge.get_shader_parameter(key), own]
	Skins.apply(Skins.DEFAULT_ID)
	if problem == "" and not is_equal_approx(float(ledge.get_shader_parameter("roughness")),
			spec.finish.value("Ledge", "roughness")):
		problem = "default did not give the ledge its roughness back"
	frame.free()
	return problem


## The cockpit works the plating out as the base does: the same noise, patch
## sizes, darkening, bare metal and band width, and no texture of its own.
func test_the_shader_wears_as_the_base_does() -> String:
	var base: String = FileAccess.get_file_as_string(BASE_WEAR)
	var cockpit: String = FileAccess.get_file_as_string(PLATING_INCLUDE) \
			+ FileAccess.get_file_as_string(CockpitMaterials.SURFACE_SHADER)
	if not FileAccess.get_file_as_string(CockpitMaterials.SURFACE_SHADER).contains("#include \"%s\"" % PLATING_INCLUDE):
		return "the surface shader does not include the plating noise"
	var as_cockpit: Dictionary[String, String] = {
		"noise(": "plating_noise(", "1.0 - wear": "1.0 - plating_wear", "colour *": "color *",
		"(metallic,": "(metal,", "EDGE_M = 0.025": "PLATING_EDGE_M = 0.025",
	}
	for line: String in BASE_LINES:
		if not base.contains(line):
			return "the base's shader no longer has \"%s\"; bring the cockpit's plating along" % line
		var expected: String = line
		for from: String in as_cockpit:
			expected = expected.replace(from, as_cockpit[from])
		if not cockpit.contains(expected):
			return "the cockpit's plating lacks the base's \"%s\"" % expected
	if cockpit.contains("texture(plating") or cockpit.contains("sampler2D plating"):
		return "the plating samples a texture; it must stay computed"
	return ""


## View only (CMF-6, ARC-3): the plating moves no comfort limit.
func test_plating_leaves_comfort_alone() -> String:
	var plain: CockpitSpec = _spec_with_finish({})
	var worn: CockpitSpec = _spec_with_finish({"frame": {"plating_wear": 1.0}, "rim": {"plating_edge": 1.0}})
	for key: String in ["window_half_angle_h_deg", "window_half_angle_v_deg", "guard_margin_deg", "guard_after_s",
			"guard_distance_m"]:
		if not is_equal_approx(float(plain.get(key)), float(worn.get(key))):
			return "the plating moved %s" % key
	return ""
