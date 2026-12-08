extends RefCounted

## The `pickups` skin target (#1987, part 3d of #1945; SKN-1, SKN-2, SKN-3,
## proposed SKN-6, PRF-4, ARC-3, CRF-1, SLV-1): one target dresses the
## component heaps' bodies and the salvage ring's metal, live; under `default`
## nothing changes and no material is added; the picture lies by `SkinObjectUV`
## in a heap's own space, the arrow up and the F unmirrored on every side; each
## kind's glowing pieces and the ring's glow never read the pack. The pack
## checks are `test_skin_pickups_pack.gd` and the preview's view
## `test_skin_pickups_preview.gd`. Every test that applies a pack puts
## `default` back.

const ObjectUVTest := preload("res://tests/test_skin_object_uv.gd")
const ROOT: String = "user://skin_tests_pickups"
const RING_SHADER: String = "res://view/skin_ring.gdshader"
const PX: int = 16
## A round heap, so a body face looks every way round it.
const ROUND: String = "cell_salts"
const KINDS: Array[String] = ["cell_salts", "circuit_shards", "core_glass", "hull_patch", "scrap_alloy"]


## A component view drawing one heap of every kind, and a second cell salts heap.
func _heaps() -> ComponentView:
	var view: ComponentView = ComponentView.new()
	var heaps: Array[ComponentItem] = []
	for index: int in KINDS.size():
		heaps.append(ComponentItem.new(KINDS[index], 1, Vector3(2.0 * index, 0.0, 0.0)))
	heaps.append(ComponentItem.new(ROUND, 1, Vector3(0.0, 0.0, 4.0)))
	view.draw_heaps(heaps)
	return view


## Two salvage rings, one out of reach and one within it.
func _rings() -> SalvageRing:
	var rings: SalvageRing = SalvageRing.new()
	var items: Array[SalvageItem] = [SalvageItem.new("a", Vector3.ZERO), SalvageItem.new("b", Vector3(3.0, 0.0, 0.0))]
	rings.show_rings(items, items, 1.0, null, null)
	RingSkin.set_energy(rings.node(1), float(rings.look()["near_energy"]))
	return rings


## The pieces of the heap drawn by pooled node `index`, split into its body
## pieces and its glowing ones.
func _pieces(view: ComponentView, index: int) -> Dictionary:
	var found: Dictionary = {"body": [], "glow": []}
	for piece: Node in PickupModel.model_of(view.node(index)).get_children():
		var part: MeshInstance3D = piece as MeshInstance3D
		(found["body" if part.material_override is ShaderMaterial else "glow"] as Array).append(part)
	return found


## Writes pack `id` into `ROOT` with every `pickups` slot filled by `colour`
## (or the test picture), and `extra` merged into the manifest.
func _write_pack(id: String, colour: Variant, extra: Dictionary = {}) -> String:
	var dir: String = ROOT.path_join(id)
	DirAccess.make_dir_recursive_absolute(dir)
	var picture: Image = SkinTestImage.image(PX * 4) if colour == null else Image.create_empty(PX, PX, false, Image.FORMAT_RGBA8)
	if colour != null:
		picture.fill(colour)
	var slots: Dictionary = {}
	for kind: String in SkinSlots.TEXTURE_KINDS:
		var file: String = "pickups.%s.png" % kind
		picture.save_png(dir.path_join(file))
		slots["pickups.%s" % kind] = {"file": file, "source": "test", "generator": "none", "licence": "CC0-1.0"}
	var manifest: Dictionary = {"id": id, "name": id, "slots": slots}
	manifest.merge(extra, true)
	var out: FileAccess = FileAccess.open(dir.path_join(SkinPack.MANIFEST), FileAccess.WRITE)
	out.store_string(JSON.stringify(manifest))
	out.close()
	return dir


## Every material the pack dresses: each kind's body and the rings'.
func _dressed(view: ComponentView, rings: SalvageRing) -> Array[ShaderMaterial]:
	var materials: Array[ShaderMaterial] = []
	for index: int in KINDS.size():
		materials.append((_pieces(view, index)["body"][0] as MeshInstance3D).material_override as ShaderMaterial)
	materials.append(rings.node(0).material_override as ShaderMaterial)
	return materials


func test_the_pickups_slot_is_one_target_with_four_textures() -> String:
	var spec: Dictionary = Skins.slot_list()["targets"].get(Skins.PICKUPS_TARGET, {})
	if spec.get("material") != "pickup" or not is_equal_approx(float(spec.get("tile_m", 0.0)), 0.25) \
			or int(spec.get("texture_px", 0)) != 256 or spec.get("textures") != SkinSlots.TEXTURE_KINDS:
		return "the pickups target is %s" % spec
	return "" if SkinSlots.TEXTURES_ONLY.has("pickup") else "the pickups target may take colour values"


## Under `default` no heap body or ring reads a texture, the bodies hold the
## component look's values and the ring its colour, every copy of a kind
## shares one body material and every ring one material (PRF-4).
func test_under_default_heaps_and_rings_read_no_skin_and_gain_no_material() -> String:
	Skins.apply(Skins.DEFAULT_ID)
	var view: ComponentView = _heaps()
	var rings: SalvageRing = _rings()
	var problem: String = ""
	var shared: Material = (_pieces(view, 0)["body"][0] as MeshInstance3D).material_override
	for part: MeshInstance3D in _pieces(view, 0)["body"] + _pieces(view, KINDS.size())["body"]:
		if problem == "" and part.material_override != shared:
			problem = "the cell salts heaps' bodies draw with more than one material"
	for index: int in KINDS.size():
		var body: Dictionary = view.model_for(KINDS[index])["body"]
		var drawn: Dictionary = WeaponSkin.values_of((_pieces(view, index)["body"][0] as MeshInstance3D).material_override as ShaderMaterial)
		if problem == "" and str(drawn) != str(body):
			problem = "a %s heap's body draws %s, the look says %s" % [KINDS[index], drawn, body]
	if problem == "" and rings.node(0).material_override != rings.node(1).material_override:
		problem = "each ring draws with its own material"
	var ring: Dictionary = RingSkin.values_of(rings.node(0).material_override as ShaderMaterial)
	var color: Color = rings.look()["color"]
	if problem == "" and (ring["color"] != color or ring["albedo"] != color or float(ring["metallic"]) != 0.0 \
			or float(ring["roughness"]) != 1.0):
		problem = "the ring draws %s, its look's colour is %s" % [ring, color]
	for material: ShaderMaterial in _dressed(view, rings):
		for kind: String in SkinSlots.TEXTURE_KINDS:
			if problem == "" and (material.get_shader_parameter("skin_use_%s" % kind) == true \
					or material.get_shader_parameter("skin_%s" % kind) != null):
				problem = "a heap or ring reads skin_%s under default" % kind
	view.free()
	rings.free()
	return problem


## A pack applied after the heaps and rings are drawn dresses them with the
## pack's textures and the slot's tile; `default` takes them off again.
func test_a_pack_dresses_the_heaps_and_rings_live_and_default_takes_it_off() -> String:
	Skins.apply(Skins.DEFAULT_ID)
	var view: ComponentView = _heaps()
	var rings: SalvageRing = _rings()
	var materials: Array[ShaderMaterial] = _dressed(view, rings)
	_write_pack("grey", Color(0.4, 0.4, 0.4))
	var problem: String = Skins.apply("grey", ROOT)
	for material: ShaderMaterial in materials:
		for kind: String in SkinSlots.TEXTURE_KINDS:
			if problem == "" and (material.get_shader_parameter("skin_use_%s" % kind) != true \
					or material.get_shader_parameter("skin_%s" % kind) != Skins.texture("pickups.%s" % kind)):
				problem = "a heap or ring does not read the pack's pickups.%s" % kind
		if problem == "" and not is_equal_approx(float(material.get_shader_parameter("skin_tile")), 0.25):
			problem = "skin_tile %s, the slot's is 0.25" % material.get_shader_parameter("skin_tile")
	Skins.apply(Skins.DEFAULT_ID)
	for material: ShaderMaterial in materials:
		if problem == "" and material.get_shader_parameter("skin_use_albedo") == true:
			problem = "a heap or ring still reads the pack under default"
	view.free()
	rings.free()
	return problem


## Everything the pack may not touch: each kind's glowing pieces and body
## values, and each ring's glow colour and brightness.
func _tells(view: ComponentView, rings: SalvageRing) -> Dictionary:
	var shown: Dictionary = {}
	for index: int in KINDS.size():
		var pieces: Dictionary = _pieces(view, index)
		for glow: MeshInstance3D in pieces["glow"]:
			var material: StandardMaterial3D = glow.material_override as StandardMaterial3D
			shown["glow %s %d" % [KINDS[index], glow.get_index()]] = [glow.mesh, glow.transform, material.albedo_color,
					material.emission, material.emission_energy_multiplier, material.albedo_texture, material.emission_texture]
		shown["body %s" % KINDS[index]] = WeaponSkin.values_of((pieces["body"][0] as MeshInstance3D).material_override as ShaderMaterial)
		shown["pieces %s" % KINDS[index]] = [(pieces["body"] as Array).size(), (pieces["glow"] as Array).size()]
	for index: int in 2:
		shown["ring %d" % index] = [RingSkin.values_of(rings.node(index).material_override as ShaderMaterial)["color"],
				RingSkin.energy_of(rings.node(index))]
	return shown


## SKN-2, CRF-1, SLV-1, the #1308 check: under a pack that is all black, all
## white or the test picture, every kind's glowing pieces (their shape, place
## and colour) and every ring's glow are what they are under `default`, so the
## kinds are told apart without reading and a ring still shows the reach.
func test_kind_glows_and_ring_glows_are_the_same_under_any_pack() -> String:
	Skins.apply(Skins.DEFAULT_ID)
	var view: ComponentView = _heaps()
	var rings: SalvageRing = _rings()
	var before: Dictionary = _tells(view, rings)
	var problem: String = ""
	var packs: Dictionary = {"black": Color.BLACK, "white": Color.WHITE, "picture": null}
	for id: String in packs:
		_write_pack(id, packs[id])
		var reason: String = Skins.apply(id, ROOT)
		problem = reason if problem == "" else problem
		var after: Dictionary = _tells(view, rings)
		for key: String in before:
			if problem == "" and str(after.get(key)) != str(before[key]):
				problem = "under %s, %s is %s, under default %s" % [id, key, after.get(key), before[key]]
	Skins.apply(Skins.DEFAULT_ID)
	view.free()
	rings.free()
	return problem


## The ring's glow is the look's colour at its brightness and no pack image
## reaches it; the pack's colour image only scales the ring's own colour
## between the floor and full, the same on every channel, so its hue stays.
func test_the_ring_shader_keeps_its_colour_and_glow_over_the_pack() -> String:
	var shader: String = FileAccess.get_file_as_string(RING_SHADER)
	for line: String in ["#include \"%s\"" % SkinObjectUV.SHADER_INCLUDE,
			"vec2 skin_uv = skin_object_uv(object_metres, outward) / skin_tile;",
			"float luma = dot(seen, vec3(0.2126, 0.7152, 0.0722));",
			"brightness = mix(skin_floor, 1.0, clamp(luma, 0.0, 1.0));", "ALBEDO = albedo_color * brightness;",
			"EMISSION = glow_color * glow_energy;", "instance uniform float glow_energy"]:
		if not shader.contains(line):
			return "the ring shader lacks \"%s\"" % line
	for banned: String in ["glow_color *=", "glow_color =", "EMISSION +=", "EMISSION *=", "texture(skin_emission",
			"ALBEDO = seen", "ALBEDO = texture"]:
		if shader.contains(banned):
			return "the ring shader uses \"%s\"; a pack may not change the ring's colour or glow" % banned
	if RingSkin.FLOOR < 0.5:
		return "a pack may dim the ring to %s; it must stay readable" % RingSkin.FLOOR
	var material: ShaderMaterial = RingSkin.make_material(Color.CYAN)
	if not is_equal_approx(float(material.get_shader_parameter("skin_floor")), RingSkin.FLOOR):
		return "the ring's floor is %s, not %s" % [material.get_shader_parameter("skin_floor"), RingSkin.FLOOR]
	if FileAccess.get_file_as_string("res://view/component_view.gd").contains("Skins.dress"):
		return "a heap's glowing material is dressed by the pack"
	return ""


## Every body piece of a heap is laid where it rests in the heap's space; the
## glow pieces keep their glowing material.
func test_each_body_piece_is_laid_where_it_rests() -> String:
	var view: ComponentView = _heaps()
	var problem: String = ""
	for index: int in KINDS.size():
		var pieces: Dictionary = _pieces(view, index)
		if problem == "" and ((pieces["body"] as Array).is_empty() or (pieces["glow"] as Array).is_empty()):
			problem = "a %s heap has %d body and %d glowing pieces" % [KINDS[index], (pieces["body"] as Array).size(),
					(pieces["glow"] as Array).size()]
		for part: MeshInstance3D in pieces["body"]:
			if problem == "" and not WeaponSkin.rest_of(part).is_equal_approx(part.transform):
				problem = "%s is laid at %s, drawn at %s" % [part.name, WeaponSkin.rest_of(part), part.transform]
	view.free()
	return problem


## The test picture as a viewer at each side of a cell salts heap sees it,
## where the shader lays it: the body point facing that way, in metres of the
## heap's own space. The arrow is up and the F reads unmirrored on its front,
## back, both sides and its top.
func test_the_test_picture_reads_right_on_every_side_of_a_heap() -> String:
	var view: ComponentView = _heaps()
	var size: float = view.node(0).transform.basis.get_scale().x
	var checker: ObjectUVTest = ObjectUVTest.new()
	var tile: float = float(Skins.slot_list()["targets"][Skins.PICKUPS_TARGET]["tile_m"])
	var picture: Image = SkinTestImage.image()
	var sides: Dictionary = {"front": Vector3.FORWARD, "back": Vector3.BACK, "left": Vector3.LEFT,
			"right": Vector3.RIGHT, "top": Vector3.UP}
	var problem: String = ""
	if not is_equal_approx(size, 0.35):
		problem = "the heap is drawn %s across, the look says 0.35" % size
	for what: String in sides:
		var facing: Vector3 = sides[what]
		var best: Dictionary = {}
		for part: MeshInstance3D in _pieces(view, 0)["body"]:
			var rest: Transform3D = WeaponSkin.rest_of(part)
			var arrays: Array = (part.mesh as PrimitiveMesh).get_mesh_arrays()
			var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			for index: int in normals.size():
				var normal: Vector3 = (rest.basis.inverse().transposed() * normals[index]).normalized()
				if best.is_empty() or normal.dot(facing) > float(best["dot"]):
					best = {"dot": normal.dot(facing), "normal": normal, "at": rest * points[index] * size}
		if problem == "" and float(best["dot"]) < 0.99:
			problem = "%s: no body piece of the heap faces %s" % [what, facing]
		if problem == "":
			problem = checker._seen_reads_right(picture, best["at"], best["normal"], checker._viewer(facing), tile, what)
	view.free()
	return problem
