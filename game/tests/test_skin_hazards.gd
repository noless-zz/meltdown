extends RefCounted

## The `hazards` skin target (#1988, part 3e of #1945; SKN-1, SKN-2, SKN-3,
## proposed SKN-6, RUN-4, PRF-4, ARC-3): one target dresses the fallen rock
## and slabs of cave-ins and debris and puts a brightness pattern on a burning
## fire, live; under `default` nothing changes and no material is added; the
## picture lies by `SkinObjectUV` in each piece's own space, the arrow up and
## the F unmirrored on every side of a stretched slab and a rock; a fire keeps
## its colour and never glows below its flicker's floor; the warnings, the
## held shell and the particle flames never read the pack. The pack checks are
## `test_skin_hazards_pack.gd` and the preview's view
## `test_skin_hazards_preview.gd`. Every test that applies a pack puts
## `default` back.

const ObjectUVTest := preload("res://tests/test_skin_object_uv.gd")
const ROOT: String = "user://skin_tests_hazards"
const ROCK_SHADER: String = "res://view/skin_hazard.gdshader"
const FLAME_SHADER: String = "res://view/skin_flame.gdshader"
const PX: int = 16
## A slab stretched differently on every axis, so a picture laid by one
## axis's scale would show at the wrong size on the others.
const BLOCK_SIZE: Vector3 = Vector3(2.0, 1.5, 3.0)
const ROCK_RADIUS: float = 0.8
const SIDES: Dictionary = {"front": Vector3.FORWARD, "back": Vector3.BACK, "left": Vector3.LEFT,
		"right": Vector3.RIGHT, "top": Vector3.UP}
## Entries: a fallen rock, a fallen slab, a burning fire sphere, a rock about to
## fall, a held rock, a slab about to fall, and a second fallen rock and slab.
const FALLEN_ROCK: int = 0
const FALLEN_SLAB: int = 1
const FIRE: int = 2


## A debris view drawing an entry of every state at `tick`.
func _debris(tick: int = 0) -> DebrisView:
	var view: DebrisView = DebrisView.new()
	var at: Array[Vector3] = []
	for index: int in 8:
		at.append(Vector3(4.0 * index, 0.0, 0.0))
	var radii: Array[float] = [ROCK_RADIUS, 1.0, 0.7, 0.6, 0.6, 1.0, 0.5, 1.0]
	var solid: Array[bool] = [true, true, false, false, false, false, true, true]
	var held: Array[bool] = [false, false, false, false, true, false, false, false]
	var falls: Array[float] = [0.0, 0.0, 0.0, 0.5, 0.0, 0.5, 0.0, 0.0]
	var sizes: Array[Vector3] = [Vector3.ZERO, BLOCK_SIZE, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO,
			Vector3(1.0, 2.0, 1.0), Vector3.ZERO, Vector3(1.0, 1.0, 1.0)]
	var kinds: Array[String] = ["", "", MeltdownFire.KIND_FIRE, "", "", "", "", ""]
	view.show_debris(at, radii, solid, held, falls, sizes, kinds, tick)
	return view


## Writes pack `id` into `ROOT` with every `hazards` slot filled by `colour`
## (or the test picture), and `extra` merged into the manifest.
func _write_pack(id: String, colour: Variant, extra: Dictionary = {}) -> String:
	var dir: String = ROOT.path_join(id)
	DirAccess.make_dir_recursive_absolute(dir)
	var picture: Image = SkinTestImage.image(PX * 4) if colour == null else Image.create_empty(PX, PX, false, Image.FORMAT_RGBA8)
	if colour != null:
		picture.fill(colour)
	var slots: Dictionary = {}
	for kind: String in SkinSlots.TEXTURE_KINDS:
		var file: String = "hazards.%s.png" % kind
		picture.save_png(dir.path_join(file))
		slots["hazards.%s" % kind] = {"file": file, "source": "test", "generator": "none", "licence": "CC0-1.0"}
	var manifest: Dictionary = {"id": id, "name": id, "slots": slots}
	manifest.merge(extra, true)
	var out: FileAccess = FileAccess.open(dir.path_join(SkinPack.MANIFEST), FileAccess.WRITE)
	out.store_string(JSON.stringify(manifest))
	out.close()
	return dir


## The three materials the pack dresses: the fallen rock's, the fallen slab's
## and the fire's.
func _dressed(view: DebrisView) -> Array[HazardSkin]:
	return [view.material_for(DebrisView.EntryState.SOLID) as HazardSkin,
			view.slab_material_for(DebrisView.EntryState.SOLID) as HazardSkin,
			view.fire_material_for(DebrisView.EntryState.BURNING) as HazardSkin]


func test_the_hazards_slot_is_one_target_with_four_textures() -> String:
	var spec: Dictionary = Skins.slot_list()["targets"].get(Skins.HAZARDS_TARGET, {})
	if spec.get("material") != "hazard" or not is_equal_approx(float(spec.get("tile_m", 0.0)), 1.0) \
			or int(spec.get("texture_px", 0)) != 256 or spec.get("textures") != SkinSlots.TEXTURE_KINDS:
		return "the hazards target is %s" % spec
	return "" if SkinSlots.TEXTURES_ONLY.has("hazard") else "the hazards target may take colour values"


## Under `default` no debris material reads a texture, each holds the look's
## values, and every entry in a state shares that state's one material (PRF-4).
func test_under_default_debris_reads_no_skin_and_gains_no_material() -> String:
	Skins.apply(Skins.DEFAULT_ID)
	var view: DebrisView = _debris()
	var problem: String = ""
	if view.entry(FALLEN_ROCK).material_override != view.entry(6).material_override \
			or view.entry(FALLEN_SLAB).material_override != view.entry(7).material_override:
		problem = "two fallen pieces in one state draw with two materials"
	var look: Dictionary = view.look()
	var fire: HazardSkin = _dressed(view)[2]
	if problem == "" and ((fire.get_shader_parameter("emission_color") as Color) != look["fire_color"] \
			or not is_equal_approx(float(fire.get_shader_parameter("emission_energy")), DebrisLook.fire_energy_at(look, 0)) \
			or not is_equal_approx((fire.get_shader_parameter("albedo_color") as Color).a, float(look["fire_alpha"]))):
		problem = "the fire's shader does not hold the look's colour, glow and alpha"
	var rock: HazardSkin = _dressed(view)[0]
	if problem == "" and ((rock.get_shader_parameter("albedo_color") as Color) != rock.albedo_color \
			or not is_equal_approx(float(rock.get_shader_parameter("roughness")), rock.roughness) \
			or (rock.get_shader_parameter("emission_color") as Color) != look["solid_color"]):
		problem = "the rock's shader does not hold the values it was painted with"
	for material: HazardSkin in _dressed(view):
		for kind: String in SkinSlots.TEXTURE_KINDS:
			if problem == "" and (material.get_shader_parameter("skin_use_%s" % kind) == true \
					or material.get_shader_parameter("skin_%s" % kind) != null):
				problem = "debris reads skin_%s under default" % kind
	view.free()
	return problem


## A pack applied after the debris is drawn dresses it with the pack's
## textures and the slot's tile; `default` takes them off again.
func test_a_pack_dresses_the_debris_live_and_default_takes_it_off() -> String:
	Skins.apply(Skins.DEFAULT_ID)
	var view: DebrisView = _debris()
	_write_pack("grey", Color(0.4, 0.4, 0.4))
	var problem: String = Skins.apply("grey", ROOT)
	for material: HazardSkin in _dressed(view):
		for kind: String in SkinSlots.TEXTURE_KINDS:
			if problem == "" and (material.get_shader_parameter("skin_use_%s" % kind) != true \
					or material.get_shader_parameter("skin_%s" % kind) != Skins.texture("hazards.%s" % kind)):
				problem = "debris does not read the pack's hazards.%s" % kind
		if problem == "" and not is_equal_approx(float(material.get_shader_parameter("skin_tile")), 1.0):
			problem = "skin_tile %s, the slot's is 1.0" % material.get_shader_parameter("skin_tile")
	Skins.apply(Skins.DEFAULT_ID)
	for material: HazardSkin in _dressed(view):
		if problem == "" and material.get_shader_parameter("skin_use_albedo") == true:
			problem = "debris still reads the pack under default"
	view.free()
	return problem


## Everything the pack may not touch: the warnings, the held shell, the
## fire's colour, alpha and floor, and its particle flames' colours.
func _tells(view: DebrisView) -> Dictionary:
	var shown: Dictionary = {}
	var plain: Dictionary = {"warn": view.material_for(DebrisView.EntryState.WARNING),
			"held": view.material_for(DebrisView.EntryState.HELD),
			"slab_warn": view.slab_material_for(DebrisView.EntryState.WARNING)}
	for what: String in plain:
		var material: StandardMaterial3D = plain[what]
		shown[what] = [material.albedo_color, material.emission, material.emission_energy_multiplier,
				material.albedo_texture, material.emission_texture, material.transparency]
	var fire: HazardSkin = _dressed(view)[2]
	shown["fire"] = [fire.get_shader_parameter("albedo_color"), fire.get_shader_parameter("emission_color"),
			fire.get_shader_parameter("emission_energy"), fire.get_shader_parameter("energy_floor"),
			fire.get_shader_parameter("skin_floor")]
	for particles: GPUParticles3D in [DebrisEffects.flames_of(view.entry(FIRE)), DebrisEffects.embers_of(view.entry(FIRE))]:
		var ramp: Gradient = ((particles.process_material as ParticleProcessMaterial).color_ramp as GradientTexture1D).gradient
		shown[particles.name] = [ramp.get_color(0), ramp.get_color(1),
				((particles.draw_pass_1 as QuadMesh).material as StandardMaterial3D).albedo_color]
	for index: int in [3, 4, 5]:
		shown["entry %d" % index] = view.entry(index).material_override
	return shown


## SKN-2, RUN-4: under a pack that is all black, all white or the test
## picture, a rock or slab about to fall keeps its warning tint, a held shell
## its look, and a fire its colour, alpha, floor and particle flames.
func test_warnings_and_fire_colours_are_the_same_under_any_pack() -> String:
	Skins.apply(Skins.DEFAULT_ID)
	var view: DebrisView = _debris()
	var before: Dictionary = _tells(view)
	var problem: String = ""
	var packs: Dictionary = {"black": Color.BLACK, "white": Color.WHITE, "picture": null}
	for id: String in packs:
		_write_pack(id, packs[id])
		var reason: String = Skins.apply(id, ROOT)
		problem = reason if problem == "" else problem
		var after: Dictionary = _tells(view)
		for key: String in before:
			if problem == "" and str(after.get(key)) != str(before[key]):
				problem = "under %s, %s is %s, under default %s" % [id, key, after.get(key), before[key]]
	Skins.apply(Skins.DEFAULT_ID)
	view.free()
	return problem


## SKN-2: whatever the picture shows, a fire's glow stays within its look's
## range: never below the lowest its flicker reaches (`fire_energy_floor`,
## from `debris_look.json`) and never above the tick's own glow.
func test_a_pack_cannot_lower_the_flame_below_its_data_floor() -> String:
	var look: Dictionary = DebrisLook.parse(FileAccess.get_file_as_string(DebrisLook.DEFAULT_FILE))
	var least: float = DebrisLook.fire_energy_floor(look)
	if not least > 0.0:
		return "the fire's floor is %s; it must glow" % least
	var seen: Array[Color] = [Color.BLACK, Color.WHITE, SkinTestImage.ARROW, SkinTestImage.LETTER, SkinTestImage.GROUND]
	for tick: int in range(0, 1200, 7):
		var energy: float = DebrisLook.fire_energy_at(look, tick)
		if energy < least - 1e-5:
			return "at tick %d the look's own glow %s is below its floor %s" % [tick, energy, least]
		for colour: Color in seen:
			var drawn: float = HazardSkin.flame_energy(energy, least, colour)
			if drawn < least - 1e-5 or drawn > energy + 1e-5:
				return "at tick %d under %s the fire glows %s, outside %s..%s" % [tick, colour, drawn, least, energy]
	if not is_equal_approx(HazardSkin.flame_energy(2.0, 0.1, Color.BLACK), 2.0 * HazardSkin.FLOOR):
		return "black does not dim the fire to FLOOR of its glow"
	Skins.apply(Skins.DEFAULT_ID)
	var view: DebrisView = _debris(90)
	var fire: HazardSkin = _dressed(view)[2]
	_write_pack("black", Color.BLACK)
	var problem: String = Skins.apply("black", ROOT)
	if problem == "" and not is_equal_approx(float(fire.get_shader_parameter("energy_floor")), least):
		problem = "the fire's shader floor is %s, the look's %s" % [fire.get_shader_parameter("energy_floor"), least]
	if problem == "" and fire.get_shader_parameter("skin_use_albedo") != true:
		problem = "the black pack does not reach the fire"
	Skins.apply(Skins.DEFAULT_ID)
	view.free()
	return problem


## The flame shader holds the same rule: the pattern scales the glow, floored,
## and the colour, the alpha and the glow's colour never come from the pack.
func test_the_flame_shader_keeps_its_colour_and_floor() -> String:
	var shader: String = FileAccess.get_file_as_string(FLAME_SHADER)
	for line: String in ["#include \"%s\"" % SkinObjectUV.SHADER_INCLUDE,
			"vec2 skin_uv = skin_object_uv(piece_metres, normalize(piece_normal)) / skin_tile;",
			"float luma = clamp(dot(seen, vec3(0.2126, 0.7152, 0.0722)), 0.0, 1.0);",
			"energy = max(emission_energy * mix(skin_floor, 1.0, luma), energy_floor);",
			"ALBEDO = albedo_color.rgb;", "ALPHA = albedo_color.a;", "EMISSION = emission_color * energy;"]:
		if not shader.contains(line):
			return "the flame shader lacks \"%s\"" % line
	for banned: String in ["texture(skin_emission", "texture(skin_normal", "texture(skin_roughness", "ALBEDO = seen",
			"ALBEDO = texture", "emission_color *=", "EMISSION +="]:
		if shader.contains(banned):
			return "the flame shader uses \"%s\"; a pack may only pattern the fire's glow" % banned
	if HazardSkin.FLOOR < 0.5:
		return "a pack may dim the fire to %s; it must stay urgent" % HazardSkin.FLOOR
	return ""


## The rock shader lays the pack by the object rule in metres of the piece's
## own space, its scale taken per axis, and keeps the look's own glow.
func test_the_rock_shader_lays_the_pack_by_the_object_rule() -> String:
	var shader: String = FileAccess.get_file_as_string(ROCK_SHADER)
	for line: String in ["#include \"%s\"" % SkinObjectUV.SHADER_INCLUDE,
			"vec3 piece_scale = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));",
			"piece_metres = VERTEX * piece_scale;", "piece_normal = NORMAL / piece_scale;",
			"vec2 skin_uv = skin_object_uv(piece_metres, outward) / skin_tile;",
			"EMISSION = emission_color * emission_energy;"]:
		if not shader.contains(line):
			return "the rock shader lacks \"%s\"" % line
	if not FileAccess.get_file_as_string(FLAME_SHADER).contains("piece_metres = VERTEX * piece_scale;"):
		return "the flame shader lays the pack in another space"
	return ""


## The test picture as a viewer at each side of a stretched slab and of a rock
## sees it, where the shader lays it: the point facing that way, in metres of
## the piece's own space. The arrow is up and the F reads unmirrored on the
## front, back, both sides and the top, at the slot's size on every axis.
func test_the_test_picture_reads_right_on_every_side_of_a_block_and_a_rock() -> String:
	Skins.apply(Skins.DEFAULT_ID)
	var view: DebrisView = _debris()
	var checker: ObjectUVTest = ObjectUVTest.new()
	var tile: float = float(Skins.slot_list()["targets"][Skins.HAZARDS_TARGET]["tile_m"])
	var picture: Image = SkinTestImage.image()
	var problem: String = ""
	if not view.entry_size(FALLEN_SLAB).is_equal_approx(BLOCK_SIZE):
		problem = "the slab is drawn %s, not %s" % [view.entry_size(FALLEN_SLAB), BLOCK_SIZE]
	for index: int in [FALLEN_SLAB, FALLEN_ROCK]:
		var node: MeshInstance3D = view.entry(index)
		var arrays: Array = (node.mesh as PrimitiveMesh).get_mesh_arrays()
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		for what: String in SIDES:
			var facing: Vector3 = SIDES[what]
			var best: Dictionary = {}
			for vertex: int in normals.size():
				var normal: Vector3 = HazardSkin.piece_normal(normals[vertex], node.scale)
				if best.is_empty() or normal.dot(facing) > float(best["dot"]):
					best = {"dot": normal.dot(facing), "normal": normal, "at": points[vertex] * node.scale}
			var label: String = "%s %s" % ["slab" if index == FALLEN_SLAB else "rock", what]
			# A rock's facets need not point square; the rule must still take the side.
			if problem == "" and (SkinObjectUV.axes(best["normal"])["face"] != facing or float(best["dot"]) < 0.9):
				problem = "%s: no face of it is laid as the side looking %s" % [label, facing]
			if problem == "":
				problem = checker._seen_reads_right(picture, best["at"], best["normal"], checker._viewer(facing), tile, label)
	view.free()
	return problem
