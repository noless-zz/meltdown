extends RefCounted

## The `weapons` skin target (#1986, part 3c of #1945; SKN-1, SKN-2, SKN-3,
## proposed SKN-6, PRF-4, PRF-6, ARC-3, CMB-1, SLV-1): one target dresses the
## dropped guns' bodies and the pattern along the shots' cores, live; under
## `default` nothing changes and no material is added; the picture lies by
## `SkinObjectUV` in the gun's own space, the arrow up and the F unmirrored on
## both sides; a shot takes the pack as brightness only and keeps its colour,
## trail and flash; a gun's glow never reads the pack; a broken, oversized or
## colour-giving pack is refused with the reason and a full pack fits the
## budget (`test_skin_weapons_pack.gd`). The skin preview's weapons view is
## `test_skin_weapons_preview.gd`. Every
## test that applies a pack puts `default` back.

const ObjectUVTest := preload("res://tests/test_skin_object_uv.gd")
const ROOT: String = "user://skin_tests_weapons"
const SHOT_SHADER: String = "res://view/skin_shot.gdshader"
const PX: int = 16
const GUN: String = "pulse_cannon"
const SHOTS: Array[String] = ["pulse_cannon", "needle_gun", "slug_thrower", "arc_lance"]


## A salvage view drawing two dropped pulse cannons and a needle gun.
func _drops() -> SalvageView:
	var view: SalvageView = SalvageView.new()
	var items: Array[SalvageItem] = [SalvageItem.new(GUN, Vector3.ZERO),
			SalvageItem.new(GUN, Vector3(3.0, 0.0, 0.0)), SalvageItem.new("needle_gun", Vector3(6.0, 0.0, 0.0))]
	view.show_salvage(items, items, 1.0)
	return view


## The pieces of the gun drawn by pooled node `index`, split into its body
## pieces and its glowing ones.
func _pieces(view: SalvageView, index: int) -> Dictionary:
	var found: Dictionary = {"body": [], "glow": []}
	for piece: Node in PickupModel.model_of(view.node(index)).get_children():
		var part: MeshInstance3D = piece as MeshInstance3D
		(found["body" if part.material_override is ShaderMaterial else "glow"] as Array).append(part)
	return found


## Each weapon's shot core material, from a projectile view of the shipped look.
func _cores(bolts: ProjectileView) -> Dictionary:
	var cores: Dictionary = {}
	for id: String in SHOTS:
		cores[id] = bolts.meshes.head(id).material
	return cores


## Writes pack `id` into `ROOT` with every `weapons` slot filled by `colour`
## (or the test picture), and `extra` merged into the manifest.
func _write_pack(id: String, colour: Variant, extra: Dictionary = {}) -> String:
	var dir: String = ROOT.path_join(id)
	DirAccess.make_dir_recursive_absolute(dir)
	var picture: Image = SkinTestImage.image(PX * 4) if colour == null else Image.create_empty(PX, PX, false, Image.FORMAT_RGBA8)
	if colour != null:
		picture.fill(colour)
	var slots: Dictionary = {}
	for kind: String in SkinSlots.TEXTURE_KINDS:
		var file: String = "weapons.%s.png" % kind
		picture.save_png(dir.path_join(file))
		slots["weapons.%s" % kind] = {"file": file, "source": "test", "generator": "none", "licence": "CC0-1.0"}
	var manifest: Dictionary = {"id": id, "name": id, "slots": slots}
	manifest.merge(extra, true)
	var out: FileAccess = FileAccess.open(dir.path_join(SkinPack.MANIFEST), FileAccess.WRITE)
	out.store_string(JSON.stringify(manifest))
	out.close()
	return dir


func test_the_weapons_slot_is_one_target_with_four_textures() -> String:
	var spec: Dictionary = Skins.slot_list()["targets"].get(Skins.WEAPONS_TARGET, {})
	if spec.get("material") != "weapon" or not is_equal_approx(float(spec.get("tile_m", 0.0)), 0.25) \
			or int(spec.get("texture_px", 0)) != 256 or spec.get("textures") != SkinSlots.TEXTURE_KINDS:
		return "the weapons target is %s" % spec
	return "" if SkinSlots.TEXTURES_ONLY.has("weapon") else "the weapons target may take colour values"


## Under `default` no gun body or shot core reads a texture, the bodies hold
## the salvage look's values, a shot core is its weapon's colour, and every
## copy of a gun shares one body material, as before (PRF-4).
func test_under_default_guns_and_shots_read_no_skin_and_gain_no_material() -> String:
	Skins.apply(Skins.DEFAULT_ID)
	var view: SalvageView = _drops()
	var problem: String = ""
	var first: Array = _pieces(view, 0)["body"]
	var second: Array = _pieces(view, 1)["body"]
	var shared: Material = (first[0] as MeshInstance3D).material_override
	for part: MeshInstance3D in first + second:
		if problem == "" and part.material_override != shared:
			problem = "the pulse cannons' bodies draw with more than one material"
	var body: Dictionary = view.look_for(GUN)["model"]["body"]
	if problem == "" and str(WeaponSkin.values_of(shared as ShaderMaterial)) != str(body):
		problem = "a pulse cannon's body draws %s, the look says %s" % [WeaponSkin.values_of(shared as ShaderMaterial), body]
	var bolts: ProjectileView = ProjectileView.new()
	var cores: Dictionary = _cores(bolts)
	var materials: Array = [shared, (_pieces(view, 2)["body"][0] as MeshInstance3D).material_override]
	materials.append_array(cores.values())
	for material: ShaderMaterial in materials:
		for kind: String in SkinSlots.TEXTURE_KINDS:
			if problem == "" and (material.get_shader_parameter("skin_use_%s" % kind) == true \
					or material.get_shader_parameter("skin_%s" % kind) != null):
				problem = "a gun or shot reads skin_%s under default" % kind
	for id: String in cores:
		var want: Color = bolts.meshes.look(id)["emission_color"]
		if problem == "" and ShotSkin.color_of(cores[id]) != want:
			problem = "the %s core glows %s, its look says %s" % [id, ShotSkin.color_of(cores[id]), want]
	if problem == "" and bolts.meshes.head(GUN).material != bolts.meshes.head(GUN).material:
		problem = "a weapon's shots do not share one core material"
	view.free()
	bolts.free()
	return problem


## A pack applied after the guns and shots are drawn dresses the gun bodies
## and the shot cores with the pack's textures and the slot's tile; `default`
## takes them off again.
func test_a_pack_dresses_the_guns_and_shots_live_and_default_takes_it_off() -> String:
	Skins.apply(Skins.DEFAULT_ID)
	var view: SalvageView = _drops()
	var bolts: ProjectileView = ProjectileView.new()
	var materials: Array = [(_pieces(view, 0)["body"][0] as MeshInstance3D).material_override,
			(_pieces(view, 2)["body"][0] as MeshInstance3D).material_override]
	materials.append_array(_cores(bolts).values())
	_write_pack("grey", Color(0.4, 0.4, 0.4))
	var problem: String = Skins.apply("grey", ROOT)
	for material: ShaderMaterial in materials:
		for kind: String in SkinSlots.TEXTURE_KINDS:
			if problem == "" and (material.get_shader_parameter("skin_use_%s" % kind) != true \
					or material.get_shader_parameter("skin_%s" % kind) != Skins.texture("weapons.%s" % kind)):
				problem = "a gun or shot does not read the pack's weapons.%s" % kind
		if problem == "" and not is_equal_approx(float(material.get_shader_parameter("skin_tile")), 0.25):
			problem = "skin_tile %s, the slot's is 0.25" % material.get_shader_parameter("skin_tile")
	Skins.apply(Skins.DEFAULT_ID)
	for material: ShaderMaterial in materials:
		if problem == "" and material.get_shader_parameter("skin_use_albedo") == true:
			problem = "a gun or shot still reads the pack under default"
	view.free()
	bolts.free()
	return problem


## Everything the pack may not touch: each gun's glow pieces and body values,
## and each shot's core colour, trail, muzzle flash and sparks.
func _tells(view: SalvageView, bolts: ProjectileView) -> Dictionary:
	var shown: Dictionary = {}
	for index: int in 3:
		var pieces: Dictionary = _pieces(view, index)
		for glow: MeshInstance3D in pieces["glow"]:
			var material: StandardMaterial3D = glow.material_override as StandardMaterial3D
			shown["glow %d %s" % [index, glow.get_index()]] = [material.albedo_color, material.emission,
					material.emission_energy_multiplier, material.albedo_texture, material.emission_texture]
		shown["body %d" % index] = WeaponSkin.values_of((pieces["body"][0] as MeshInstance3D).material_override as ShaderMaterial)
	for id: String in SHOTS:
		var look: Dictionary = bolts.meshes.look(id)
		var trail: StandardMaterial3D = bolts.meshes.trail(id).material as StandardMaterial3D
		shown["shot %s" % id] = [ShotSkin.color_of(bolts.meshes.head(id).material as ShaderMaterial),
				trail.albedo_color, trail.emission, trail.albedo_texture, look["muzzle_flash_radius_m"],
				look["spark_color"], look["trail_length_m"]]
	shown["flash"] = [bolts.muzzle_flashes.material().emission, bolts.muzzle_flashes.material().albedo_texture]
	return shown


## SKN-2, CMB-1, SLV-1: under a pack that is all black, all white or the test
## picture, every gun's glow and every shot's colour, trail and flash are what
## they are under `default`, so each gun and its shot is still known.
func test_gun_glows_and_shot_colours_trails_and_flashes_are_the_same_under_any_pack() -> String:
	Skins.apply(Skins.DEFAULT_ID)
	var view: SalvageView = _drops()
	var bolts: ProjectileView = ProjectileView.new()
	var before: Dictionary = _tells(view, bolts)
	var problem: String = ""
	var packs: Dictionary = {"black": Color.BLACK, "white": Color.WHITE, "picture": null}
	for id: String in packs:
		_write_pack(id, packs[id])
		var reason: String = Skins.apply(id, ROOT)
		problem = reason if problem == "" else problem
		var after: Dictionary = _tells(view, bolts)
		for key: String in before:
			if problem == "" and str(after.get(key)) != str(before[key]):
				problem = "under %s, %s is %s, under default %s" % [id, key, after.get(key), before[key]]
	Skins.apply(Skins.DEFAULT_ID)
	view.free()
	bolts.free()
	return problem


## On a shot the pack only scales the core's brightness, from `FLOOR` at
## black to full at white, the same on every channel, so the hue stays the
## weapon's; the shader says the same, and the trail and flashes never read
## the pack.
func test_a_shot_takes_the_pack_as_brightness_only() -> String:
	if not is_equal_approx(ShotSkin.brightness(Color.BLACK), ShotSkin.FLOOR) \
			or not is_equal_approx(ShotSkin.brightness(Color.WHITE), 1.0):
		return "brightness runs %s to %s, not %s to 1" % [ShotSkin.brightness(Color.BLACK),
				ShotSkin.brightness(Color.WHITE), ShotSkin.FLOOR]
	if ShotSkin.FLOOR < 0.5:
		return "a pack may dim a shot to %s; it must stay readable" % ShotSkin.FLOOR
	var shader: String = FileAccess.get_file_as_string(SHOT_SHADER)
	for line: String in ["render_mode unshaded", "float luma = dot(seen, vec3(0.2126, 0.7152, 0.0722));",
			"brightness = mix(skin_floor, 1.0, clamp(luma, 0.0, 1.0));", "ALBEDO = core_color * brightness;"]:
		if not shader.contains(line):
			return "the shot shader lacks \"%s\"" % line
	for banned: String in ["EMISSION", "ALBEDO = seen", "texture(skin_emission", "texture(skin_normal"]:
		if shader.contains(banned):
			return "the shot shader uses \"%s\"; a pack may only change its brightness" % banned
	for file: String in ["res://view/bolt_flashes.gd", "res://view/bolt_impacts.gd", "res://view/bolt_lights.gd",
			"res://view/projectile_view.gd"]:
		if FileAccess.get_file_as_string(file).contains("Skins."):
			return "%s reads the skin pack" % file
	return ""


## Every body piece of a dropped gun is laid where it rests in the gun's
## space; the glow pieces carry no laying.
func test_each_body_piece_is_laid_where_it_rests() -> String:
	var view: SalvageView = _drops()
	var problem: String = ""
	for part: MeshInstance3D in _pieces(view, 0)["body"]:
		if problem == "" and not WeaponSkin.rest_of(part).is_equal_approx(part.transform):
			problem = "%s is laid at %s, drawn at %s" % [part.name, WeaponSkin.rest_of(part), part.transform]
	view.free()
	return problem


## The test picture as a viewer at each side of a dropped pulse cannon sees
## it, where the shader lays it: the body point facing that way, in metres of
## the gun's own space. The arrow is up and the F reads unmirrored on both
## sides and on top; seen from the gun's left the picture runs muzzle to
## breech, from its right breech to muzzle.
func test_the_test_picture_reads_right_on_both_sides_of_a_dropped_pulse_cannon() -> String:
	var view: SalvageView = _drops()
	var size: float = SalvageItem.RADIUS * float(view.look_for(GUN)["scale"])
	var checker: ObjectUVTest = ObjectUVTest.new()
	var tile: float = float(Skins.slot_list()["targets"][Skins.WEAPONS_TARGET]["tile_m"])
	var picture: Image = SkinTestImage.image()
	var sides: Dictionary = {"left": Vector3.LEFT, "right": Vector3.RIGHT, "top": Vector3.UP}
	var problem: String = ""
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
			problem = "%s: no body piece of the gun faces %s" % [what, facing]
		if problem == "":
			problem = checker._seen_reads_right(picture, best["at"], best["normal"], checker._viewer(facing), tile, what)
		if problem == "" and what != "top":
			var here: float = SkinObjectUV.uv(best["at"], best["normal"]).x
			var breechward: float = SkinObjectUV.uv(best["at"] - WeaponSkin.MUZZLE * 0.01, best["normal"]).x
			if (breechward > here) != (what == "left"):
				problem = "%s: the picture's left-to-right runs %s the muzzle" % [what, "from" if breechward > here else "to"]
	view.free()
	return problem


## A model given no skin target (the miners' pods) keeps a plain material no
## pack reaches; the component heaps take the `pickups` target (#1987,
## `test_skin_pickups.gd`), never the guns'.
func test_a_model_without_a_skin_target_takes_no_pack() -> String:
	var models: PickupModel = PickupModel.new()
	var holder: Node3D = Node3D.new()
	var model: Dictionary = PickupModel.parse("m", {"body": {"albedo": [0.3, 0.3, 0.3], "roughness": 0.5,
			"metallic": 0.5}, "pieces": [{"shape": "box", "size": [1, 1, 1], "offset": [0, 0, 0]}]})
	models.dress(holder, "heap", model, StandardMaterial3D.new())
	var body: Material = (PickupModel.model_of(holder).get_child(0) as MeshInstance3D).material_override
	holder.free()
	return "" if body is StandardMaterial3D else "a pickup that is not a gun draws with %s" % body
