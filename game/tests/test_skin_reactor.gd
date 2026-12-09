extends RefCounted

## The `reactor` skin target (#1985, part 3b of #1945; SKN-1, SKN-2, SKN-3,
## proposed SKN-6, PRF-4, PRF-6, ARC-3, RUN-2): one target dresses the reactor
## machine and its wreck, live; under `default` nothing changes and no material
## is added; the picture lies by `SkinObjectUV` in the reactor's own space, the
## arrow up and the F unmirrored on every side; the core, its pulse, glow and
## light, and the wreck's flames never read the pack and the wreck stays dark
## under it; a broken, oversized or colour-giving pack is refused with the
## reason; a full pack fits the budget. The skin preview's reactor view is
## `test_skin_reactor_preview.gd`. Every test that applies a pack puts
## `default` back.

const ObjectUVTest := preload("res://tests/test_skin_object_uv.gd")
const ROOT: String = "user://skin_tests_reactor"
const SHADER: String = "res://view/skin_object.gdshader"
const PX: int = 16
const RADIUS_M: float = 2.5


## A reactor view of the shipped look, placed and shown live or wrecked.
func _view(wreck: bool) -> ReactorView:
	var view: ReactorView = ReactorView.new()
	view.show_state(Vector3(1.0, 2.0, 3.0), RADIUS_M, 0.0 if wreck else 1.0, wreck, 60.0)
	return view


## Every distinct material the machine's parts draw with.
func _materials(machine: ReactorMachine) -> Array[ShaderMaterial]:
	var found: Array[ShaderMaterial] = []
	for node: Node in machine.get_children():
		if node is MeshInstance3D and (node as MeshInstance3D).visible:
			var material: ShaderMaterial = (node as MeshInstance3D).material_override as ShaderMaterial
			if material != null and not found.has(material):
				found.append(material)
	return found


## Writes pack `id` into `ROOT` with every `reactor` slot filled by `colour`
## (or the test picture), and `extra` merged into the manifest.
func _write_pack(id: String, colour: Variant, extra: Dictionary = {}) -> String:
	var dir: String = ROOT.path_join(id)
	DirAccess.make_dir_recursive_absolute(dir)
	var picture: Image = SkinTestImage.image(PX * 4) if colour == null else Image.create_empty(PX, PX, false, Image.FORMAT_RGBA8)
	if colour != null:
		picture.fill(colour)
	var slots: Dictionary = {}
	for kind: String in SkinSlots.TEXTURE_KINDS:
		var file: String = "reactor.%s.png" % kind
		picture.save_png(dir.path_join(file))
		slots["reactor.%s" % kind] = {"file": file, "source": "test", "generator": "none", "licence": "CC0-1.0"}
	var manifest: Dictionary = {"id": id, "name": id, "slots": slots}
	manifest.merge(extra, true)
	var out: FileAccess = FileAccess.open(dir.path_join(SkinPack.MANIFEST), FileAccess.WRITE)
	out.store_string(JSON.stringify(manifest))
	out.close()
	return dir


func test_the_reactor_slot_is_one_target_with_four_textures() -> String:
	var spec: Dictionary = Skins.slot_list()["targets"].get(Skins.REACTOR_TARGET, {})
	if spec.get("material") != "reactor" or not is_equal_approx(float(spec.get("tile_m", 0.0)), 1.0) \
			or int(spec.get("texture_px", 0)) != 256 or spec.get("textures") != SkinSlots.TEXTURE_KINDS:
		return "the reactor target is %s" % spec
	return "" if SkinSlots.TEXTURES_ONLY.has("reactor") else "the reactor target may take colour values"


## Under `default` no part reads a texture, the materials hold the look file's
## values, and the machine draws with the same two materials as before, live
## or wrecked, shared by every part (PRF-4).
func test_under_default_the_machine_reads_no_skin_and_gains_no_material() -> String:
	Skins.apply(Skins.DEFAULT_ID)
	var problem: String = ""
	for wreck: bool in [false, true]:
		var view: ReactorView = _view(wreck)
		var found: Array[ShaderMaterial] = _materials(view.machine())
		if problem == "" and found.size() != 2:
			problem = "the %s machine draws with %d materials, not 2" % ["wrecked" if wreck else "live", found.size()]
		for material: ShaderMaterial in found:
			for kind: String in SkinSlots.TEXTURE_KINDS:
				if problem == "" and (material.get_shader_parameter("skin_use_%s" % kind) == true \
						or material.get_shader_parameter("skin_%s" % kind) != null):
					problem = "a part reads skin_%s under default" % kind
		var look: Dictionary = view.machine().look()
		var want: Dictionary = look["scorched_material" if wreck else "housing_material"]
		var ribs: Dictionary = ReactorSkin.values_of(view.machine().ribs()[-1].material_override as ShaderMaterial)
		if problem == "" and str(ribs) != str(want):
			problem = "the ribs draw %s, the look says %s" % [ribs, want]
		view.free()
	return problem


## A pack applied after the reactor is built dresses its housing, pipes and
## scorched metal with the pack's textures and the slot's tile; `default`
## takes them off again.
func test_a_pack_dresses_the_machine_and_wreck_live_and_default_takes_it_off() -> String:
	Skins.apply(Skins.DEFAULT_ID)
	var live: ReactorView = _view(false)
	var wreck: ReactorView = _view(true)
	var materials: Array[ShaderMaterial] = _materials(live.machine())
	materials.append_array(_materials(wreck.machine()))
	_write_pack("grey", Color(0.4, 0.4, 0.4))
	var problem: String = Skins.apply("grey", ROOT)
	for material: ShaderMaterial in materials:
		for kind: String in SkinSlots.TEXTURE_KINDS:
			if problem == "" and (material.get_shader_parameter("skin_use_%s" % kind) != true \
					or material.get_shader_parameter("skin_%s" % kind) != Skins.texture("reactor.%s" % kind)):
				problem = "a part does not read the pack's reactor.%s" % kind
		if problem == "" and not is_equal_approx(float(material.get_shader_parameter("skin_tile")), 1.0):
			problem = "skin_tile %s, the slot's is 1.0" % material.get_shader_parameter("skin_tile")
	Skins.apply(Skins.DEFAULT_ID)
	for material: ShaderMaterial in materials:
		if problem == "" and material.get_shader_parameter("skin_use_albedo") == true:
			problem = "a part still reads the pack under default"
	live.free()
	wreck.free()
	return problem


## Everything the pack may not touch: the core, the light, the flames and the
## machine's own values.
func _tells(view: ReactorView) -> Dictionary:
	var core: StandardMaterial3D = view.material()
	var shown: Dictionary = {
		"core": [core.albedo_color, core.emission, core.emission_energy_multiplier, core.albedo_texture,
				core.emission_texture],
		"light": [view.light().light_color, LightBudget.wanted_of(view.light())],
	}
	for particles: GPUParticles3D in [view.machine().flames(), view.machine().embers()]:
		var process: ParticleProcessMaterial = particles.process_material
		var drawn: StandardMaterial3D = (particles.draw_pass_1 as QuadMesh).material
		shown[particles.name] = [particles.emitting, particles.amount, process.color_ramp, drawn.albedo_texture]
	for material: ShaderMaterial in _materials(view.machine()):
		shown["values %d" % shown.size()] = ReactorSkin.values_of(material)
	return shown


## SKN-2, RUN-2: under a pack that is all black, all white or the test
## picture, the core's colour and pulse, the light and the flames are what they
## are under `default`, live and wrecked; and the wreck's metal shows at most a
## quarter of the pack where the live housing shows all of it.
func test_the_core_glow_and_flames_are_the_same_under_any_pack() -> String:
	Skins.apply(Skins.DEFAULT_ID)
	var views: Array[ReactorView] = [_view(false), _view(true)]
	var before: Array[Dictionary] = [_tells(views[0]), _tells(views[1])]
	var problem: String = ""
	var packs: Dictionary = {"black": Color.BLACK, "white": Color.WHITE, "picture": null}
	for id: String in packs:
		_write_pack(id, packs[id])
		var reason: String = Skins.apply(id, ROOT)
		problem = reason if problem == "" else problem
		for index: int in views.size():
			var after: Dictionary = _tells(views[index])
			for key: String in before[index]:
				if problem == "" and str(after.get(key)) != str(before[index][key]):
					problem = "under %s, %s is %s, under default %s" % [id, key, after.get(key), before[index][key]]
	Skins.apply(Skins.DEFAULT_ID)
	var live: float = float(ReactorSkin.values_of(views[0].machine().ribs()[-1].material_override as ShaderMaterial)["skin_shade"])
	var dead: float = float(ReactorSkin.values_of(views[1].machine().ribs()[-1].material_override as ShaderMaterial)["skin_shade"])
	if problem == "" and not (is_equal_approx(live, 1.0) and dead <= 0.25):
		problem = "the live housing shows %s of a pack and the wreck %s; the wreck must stay dark" % [live, dead]
	for view: ReactorView in views:
		view.free()
	return problem


## The shader lays the pack by the object rule in metres of the reactor's own
## space and darkens it by `skin_shade`; the core and flames use no skin.
func test_the_shader_lays_the_pack_by_the_object_rule_and_shades_the_wreck() -> String:
	var shader: String = FileAccess.get_file_as_string(SHADER)
	for line: String in ["#include \"%s\"" % SkinObjectUV.SHADER_INCLUDE,
			"object_metres = (part * VERTEX + rest_origin) * length(world_x);",
			"object_normal = transpose(to_part) * NORMAL;",
			"vec2 skin_uv = skin_object_uv(object_metres, outward) / skin_tile;",
			"texture(skin_albedo, skin_uv).rgb * skin_shade : albedo_color;",
			"EMISSION = texture(skin_emission, skin_uv).rgb * skin_shade;",
			"mix(roughness, texture(skin_roughness, skin_uv).g, skin_shade)"]:
		if not shader.contains(line):
			return "the reactor shader lacks \"%s\"" % line
	for file: String in ["res://view/reactor_view.gd", "res://view/reactor_flames.gd"]:
		if FileAccess.get_file_as_string(file).contains("Skins."):
			return "%s reads the skin pack" % file
	return ""


## The test picture as a viewer outside each side of the machine sees it,
## where the shader lays it: the rib facing that way, its outer face in metres
## of the reactor's own space. The arrow is up and the F reads unmirrored on
## every side; on the top cap the arrow points to the reactor's -Z.
func test_the_test_picture_reads_right_on_every_side_of_the_reactor() -> String:
	var view: ReactorView = _view(false)
	var machine: ReactorMachine = view.machine()
	var checker: ObjectUVTest = ObjectUVTest.new()
	var tile: float = float(Skins.slot_list()["targets"][Skins.REACTOR_TARGET]["tile_m"])
	var picture: Image = SkinTestImage.image()
	var parts: Array[MeshInstance3D] = machine.ribs().duplicate()
	parts.append(machine.top_cap())
	var sides: Dictionary = ObjectUVTest.SIDES.duplicate()
	sides["top"] = Vector3.UP
	var problem: String = ""
	for what: String in sides:
		var facing: Vector3 = sides[what]
		var best: Dictionary = {}
		for part: MeshInstance3D in parts:
			var rest: Transform3D = ReactorSkin.rest_of(part)
			var arrays: Array = (part.mesh as PrimitiveMesh).get_mesh_arrays()
			var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			for index: int in normals.size():
				var normal: Vector3 = (rest.basis.inverse().transposed() * normals[index]).normalized()
				if best.is_empty() or normal.dot(facing) > float(best["dot"]):
					best = {"dot": normal.dot(facing), "normal": normal, "at": rest * points[index] * RADIUS_M}
		if problem == "" and float(best["dot"]) < 0.99:
			problem = "%s: no part of the reactor faces %s" % [what, facing]
		if problem == "":
			problem = checker._seen_reads_right(picture, best["at"], best["normal"], checker._viewer(facing), tile, what)
	view.free()
	return problem


## The parts are laid where they rest in the reactor's space: the ribs and
## pipes where they are drawn, and the wreck's knocked cap where it sat, so
## its picture tilts with it rather than sliding over it.
func test_each_part_is_laid_where_it_rests_and_the_knocked_cap_keeps_its_picture() -> String:
	var view: ReactorView = _view(false)
	var machine: ReactorMachine = view.machine()
	var problem: String = ""
	var parts: Array[MeshInstance3D] = machine.ribs().duplicate()
	parts.append_array(machine.pipes())
	for part: MeshInstance3D in parts:
		if problem == "" and not ReactorSkin.rest_of(part).is_equal_approx(part.transform):
			problem = "%s is laid at %s, drawn at %s" % [part.name, ReactorSkin.rest_of(part), part.transform]
	var intact: Transform3D = machine.top_cap().transform
	if problem == "" and not ReactorSkin.rest_of(machine.top_cap()).is_equal_approx(intact):
		problem = "the intact top cap is laid away from where it is drawn"
	view.show_state(view.position, RADIUS_M, 0.0, true, 60.0)
	if problem == "" and machine.top_cap().transform.is_equal_approx(intact):
		problem = "the wreck's cap did not move"
	if problem == "" and not ReactorSkin.rest_of(machine.top_cap()).is_equal_approx(intact):
		problem = "the knocked cap's picture did not stay with it"
	view.free()
	return problem


func test_a_pack_giving_the_reactor_colours_is_refused() -> String:
	_write_pack("painted", Color.GRAY, {"values": {"reactor": {"albedo": [1.0, 0.5, 0.0]}}})
	var pack: Dictionary = Skins.check("painted", ROOT)
	if not String(pack.get("error", "")).contains("values for \"reactor\" must be {}"):
		return "the pack was not refused for its reactor colours: %s" % pack.get("error", "taken")
	if pack.get("check") != SkinPack.CHECK_SURFACES:
		return "the refusal is not the surfaces check: %s" % pack.get("check")
	_write_pack("unpainted", Color.GRAY, {"values": {"reactor": {}}})
	var taken: Dictionary = Skins.check("unpainted", ROOT)
	return "an empty reactor value was refused: %s" % taken["error"] if taken.has("error") else ""


## SKN-3: a broken image, an image over the size limit and a pack over the
## budget are refused, each naming the reactor slot or the budget.
func test_a_broken_or_oversized_reactor_texture_is_refused() -> String:
	var dir: String = _write_pack("broken", Color.GRAY)
	var file: FileAccess = FileAccess.open(dir.path_join("reactor.roughness.png"), FileAccess.WRITE)
	file.store_string("not a png")
	file.close()
	var reason: String = String(Skins.check("broken", ROOT).get("error", ""))
	if not reason.contains("slot \"reactor.roughness\": file \"reactor.roughness.png\" is not a readable PNG"):
		return "a broken reactor image: \"%s\"" % reason
	_write_pack("big", Color.GRAY)
	var list: Dictionary = Skins.slot_list().duplicate(true)
	list["max_texture_px"] = PX / 2
	reason = String(SkinPack.load_dir(ROOT.path_join("big"), list).get("error", ""))
	if not reason.contains("slot \"reactor.albedo\": \"reactor.albedo.png\" is %dx%d, must be square" % [PX, PX]):
		return "an oversized reactor image: \"%s\"" % reason
	list = Skins.slot_list().duplicate(true)
	list["max_pack_bytes"] = SkinPack.texture_bytes(PX) * 3
	var refused: Dictionary = SkinPack.load_dir(ROOT.path_join("big"), list)
	if refused.get("check") != SkinPack.CHECK_BUDGET or not String(refused["error"]).contains("over the budget"):
		return "four reactor images over a three-image budget: %s" % refused.get("error", "taken")
	return ""


## PRF-6: every slot filled at the pack script's sizes, the reactor's four
## included, stays within `max_pack_bytes`, with room left (pinned here so a
## later target that would break it shows).
func test_a_full_pack_with_the_reactor_fits_the_budget() -> String:
	var list: Dictionary = Skins.slot_list()
	var total: int = 0
	for slot: String in list["slots"]:
		total += SkinPack.texture_bytes(int(list["targets"][slot.get_slice(".", 0)]["texture_px"]))
	var reactor: int = SkinPack.texture_bytes(256) * 4
	if total > int(list["max_pack_bytes"]):
		return "a full pack needs %d bytes, over %d" % [total, list["max_pack_bytes"]]
	# 57.3 MiB of the 64 MiB budget with the guns (#1986), the other pickups
	# (#1987), the hazards (#1988) and the exit (#1989); the reactor's four
	# 256 px images are 1.3 MiB.
	return "" if total == 60118340 and reactor == 1398100 \
			else "a full pack needs %d bytes (reactor %d); update the pinned figures and docs/skins.md" % [total, reactor]
