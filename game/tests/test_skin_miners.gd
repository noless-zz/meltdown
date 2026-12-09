extends RefCounted

## The `miners` skin target (#1990, part 3g of #1945; SKN-1, SKN-2, proposed
## SKN-6, SLV-3, CRW-1, PRF-4, ARC-3): one target dresses the trapped miners'
## pods' bodies and the crew figures' suits, live; under `default` nothing
## changes and no material is added; the beacon, its ring, the pod's windows
## and the label never take the pack, so a trapped miner still reads as one;
## the test picture's arrow and F read the right way on a pod's sides and on a
## figure's front, back and sides. The pack checks are
## `test_skin_miners_pack.gd` and the preview's view `test_skin_miners_preview.gd`.
## Every test that applies a pack puts `default` back.

const ObjectUVTest := preload("res://tests/test_skin_object_uv.gd")
const ROOT: String = "user://skin_tests_miners"
const FIGURE_SHADER: String = "res://view/hub_tavern_figure.gdshader"
const PX: int = 16


## Writes pack `id` into `ROOT` with every `miners` slot filled by `colour` (or
## the test picture), and `extra` merged into the manifest.
func _write_pack(id: String, colour: Variant, extra: Dictionary = {}) -> String:
	var dir: String = ROOT.path_join(id)
	DirAccess.make_dir_recursive_absolute(dir)
	var picture: Image = SkinTestImage.image(PX * 4) if colour == null else Image.create_empty(PX, PX, false, Image.FORMAT_RGBA8)
	if colour != null:
		picture.fill(colour)
	var slots: Dictionary = {}
	for kind: String in SkinSlots.TEXTURE_KINDS:
		var file: String = "miners.%s.png" % kind
		picture.save_png(dir.path_join(file))
		slots["miners.%s" % kind] = {"file": file, "source": "test", "generator": "none", "licence": "CC0-1.0"}
	var manifest: Dictionary = {"id": id, "name": id, "slots": slots}
	manifest.merge(extra, true)
	var out: FileAccess = FileAccess.open(dir.path_join(SkinPack.MANIFEST), FileAccess.WRITE)
	out.store_string(JSON.stringify(manifest))
	out.close()
	return dir


## Two trapped miners drawn by the game's own view, with their pods.
func _miners() -> MinerView:
	var view: MinerView = MinerView.new()
	var rescue: MinerRescue = MinerRescue.new()
	rescue.trapped.assign([Vector3i(0, 0, 0), Vector3i(4000, 0, 0)])
	rescue.held.assign([0, 0])
	view.show_miners(rescue, null)
	return view


## The pod pieces under `marker`, split into its body and its glowing windows.
func _pod_pieces(marker: Node3D) -> Dictionary:
	var body: Array[MeshInstance3D] = []
	var glow: Array[MeshInstance3D] = []
	for child: Node in PickupModel.model_of(marker).get_children():
		var piece: MeshInstance3D = child as MeshInstance3D
		if piece.material_override is ShaderMaterial:
			body.append(piece)
		else:
			glow.append(piece)
	return {"body": body, "glow": glow}


func _figure_material() -> ShaderMaterial:
	return HubTavernFigureMesh.material(HubTavernCrowdSpec.load_shipped())


func test_the_miners_slot_is_one_target_with_four_textures() -> String:
	var spec: Dictionary = Skins.slot_list()["targets"].get(Skins.MINERS_TARGET, {})
	if spec.get("material") != "miner" or not is_equal_approx(float(spec.get("tile_m", 0.0)), 0.25) \
			or int(spec.get("texture_px", 0)) != 256 or spec.get("textures") != SkinSlots.TEXTURE_KINDS:
		return "the miners target is %s" % spec
	return "" if SkinSlots.TEXTURES_ONLY.has("miner") else "the miners target may take colour values"


## Under `default` the pods' bodies are the look's metal in one material shared
## by every pod, and neither they nor the figures read a texture (PRF-4).
func test_under_default_the_miners_read_no_skin_and_gain_no_material() -> String:
	Skins.apply(Skins.DEFAULT_ID)
	var view: MinerView = _miners()
	var look: Dictionary = MinerLook.parse(FileAccess.get_file_as_string(MinerView.DEFAULT_LOOK_FILE))
	var wanted: Dictionary = look["pod"]["model"]["body"]
	var problem: String = ""
	var materials: Array[Material] = []
	for index: int in 2:
		for piece: MeshInstance3D in _pod_pieces(view.marker(index))["body"]:
			if not materials.has(piece.material_override):
				materials.append(piece.material_override)
	if materials.size() != 1:
		problem = "two pods' bodies draw %d materials" % materials.size()
	var body: ShaderMaterial = materials[0] as ShaderMaterial if not materials.is_empty() else null
	var values: Dictionary = WeaponSkin.values_of(body) if body != null else {}
	if problem == "" and (body.shader != WeaponSkin.SHADER or values["albedo"] != wanted["albedo"] \
			or not is_equal_approx(float(values["roughness"]), float(wanted["roughness"])) \
			or not is_equal_approx(float(values["metallic"]), float(wanted["metallic"]))):
		problem = "the pod draws %s, not the look's body %s" % [values, wanted]
	var figure: ShaderMaterial = _figure_material()
	for material: ShaderMaterial in [body, figure]:
		for kind: String in SkinSlots.TEXTURE_KINDS:
			if problem == "" and material != null and (material.get_shader_parameter("skin_use_%s" % kind) == true \
					or material.get_shader_parameter("skin_%s" % kind) != null):
				problem = "%s reads skin_%s under default" % [material.shader.resource_path, kind]
	view.free()
	return problem


## A pack applied after the miners are drawn dresses the pods and the figures
## with the pack's textures and the slot's tile; `default` takes them off.
func test_a_pack_dresses_the_miners_live_and_default_takes_it_off() -> String:
	Skins.apply(Skins.DEFAULT_ID)
	var view: MinerView = _miners()
	var figure: ShaderMaterial = _figure_material()
	var pod: ShaderMaterial = _pod_pieces(view.marker(0))["body"][0].material_override as ShaderMaterial
	_write_pack("grey", Color(0.4, 0.4, 0.4))
	var problem: String = Skins.apply("grey", ROOT)
	for material: ShaderMaterial in [pod, figure]:
		for kind: String in SkinSlots.TEXTURE_KINDS:
			if problem == "" and (material.get_shader_parameter("skin_use_%s" % kind) != true \
					or material.get_shader_parameter("skin_%s" % kind) != Skins.texture("miners.%s" % kind)):
				problem = "%s does not read the pack's miners.%s" % [material.shader.resource_path, kind]
		if problem == "" and not is_equal_approx(float(material.get_shader_parameter("skin_tile")), 0.25):
			problem = "skin_tile %s, the slot's is 0.25" % material.get_shader_parameter("skin_tile")
	Skins.apply(Skins.DEFAULT_ID)
	for material: ShaderMaterial in [pod, figure]:
		if problem == "" and material.get_shader_parameter("skin_use_albedo") == true:
			problem = "default left the pack on %s" % material.shader.resource_path
	view.free()
	return problem


## What tells a trapped miner from anything else: the beacon's glow, the
## ring's, the windows' and the label (#1308, #1220).
func _tells(view: MinerView) -> Dictionary:
	var marker: Node3D = view.marker(0)
	var beacon: StandardMaterial3D = ((marker.get_node("Beacon") as MeshInstance3D).mesh as CylinderMesh).material as StandardMaterial3D
	var track: StandardMaterial3D = ((marker.get_node("Ring/Track") as MeshInstance3D).mesh as ArrayMesh).surface_get_material(0) as StandardMaterial3D
	var windows: Array[String] = []
	for piece: MeshInstance3D in _pod_pieces(marker)["glow"]:
		var glow: StandardMaterial3D = piece.material_override as StandardMaterial3D
		windows.append("%s %s %s" % [glow.albedo_color, glow.emission, glow.emission_energy_multiplier])
	var tells: Dictionary = {
		"beacon": [beacon.albedo_color, beacon.emission, beacon.emission_energy_multiplier, beacon.albedo_texture],
		"ring": [track.albedo_color, track.emission, track.albedo_texture],
		"windows": windows,
	}
	return tells


## SKN-2, SLV-3: under a pack that is all black, all white or the test
## picture, the beacon, its ring and the pod's windows glow as under
## `default`, and the windows are not drawn with the pack's material. The
## label (`MinerLabel`) is an unshaded `Label3D` no pack can reach.
func test_a_trapped_miner_reads_the_same_under_any_pack() -> String:
	Skins.apply(Skins.DEFAULT_ID)
	var view: MinerView = _miners()
	var before: Dictionary = _tells(view)
	var problem: String = ""
	if (before["windows"] as Array).is_empty():
		problem = "the pod has no lit windows"
	var packs: Dictionary = {"black": Color.BLACK, "white": Color.WHITE, "picture": null}
	for id: String in packs:
		_write_pack(id, packs[id])
		var reason: String = Skins.apply(id, ROOT)
		problem = reason if problem == "" else problem
		var after: Dictionary = _tells(view)
		for key: String in before:
			if problem == "" and str(after[key]) != str(before[key]):
				problem = "under %s the %s is %s, under default %s" % [id, key, after[key], before[key]]
	Skins.apply(Skins.DEFAULT_ID)
	view.free()
	if problem == "" and FileAccess.get_file_as_string("res://view/miner_label.gd").contains("material_override"):
		problem = "the miner's label takes a material a pack could reach"
	return problem


## The pod's body pieces are laid in the pod's own space, the miner's position
## as origin and unscaled, so the shader's metres are the look's; its lit
## windows are at its front (-Z, the object rule's forward). On the main box's
## left, right and top the test picture reads as drawn.
func test_the_test_picture_reads_right_on_a_pod() -> String:
	var view: MinerView = _miners()
	var marker: Node3D = view.marker(1)
	var pieces: Dictionary = _pod_pieces(marker)
	var problem: String = ""
	if not marker.transform.basis.is_equal_approx(Basis.IDENTITY) or not PickupModel.model_of(marker).transform.is_equal_approx(Transform3D.IDENTITY):
		problem = "the pod is drawn turned or scaled"
	for piece: MeshInstance3D in pieces["body"]:
		if problem == "" and not WeaponSkin.rest_of(piece).is_equal_approx(piece.transform):
			problem = "a pod piece is laid at %s, drawn at %s" % [WeaponSkin.rest_of(piece), piece.transform]
	var front: MeshInstance3D = null
	for piece: MeshInstance3D in pieces["glow"]:
		if front == null or piece.transform.origin.z < front.transform.origin.z:
			front = piece
	if problem == "" and (front == null or front.transform.origin.z > -0.5):
		problem = "the pod's window is not at its front (-Z)"
	var box: MeshInstance3D = pieces["body"][0]
	var size: Vector3 = box.transform.basis.get_scale()
	var checker: ObjectUVTest = ObjectUVTest.new()
	var tile: float = float(Skins.slot_list()["targets"][Skins.MINERS_TARGET]["tile_m"])
	var picture: Image = SkinTestImage.image()
	var sides: Dictionary = {"left": Vector3.LEFT, "right": Vector3.RIGHT, "top": Vector3.UP}
	for what: String in sides:
		var normal: Vector3 = sides[what]
		var at: Vector3 = box.transform.origin + normal * size / 2.0
		if problem == "":
			problem = checker._seen_reads_right(picture, at, normal, checker._viewer(normal), tile, "the pod's %s" % what)
	view.free()
	return problem


## The figure's mesh as drawn: on the role-coloured chest's front, back and
## sides, seen from outside, the test picture reads as drawn, in the figure's
## standing space (feet at the origin, facing -Z).
func test_the_test_picture_reads_right_on_a_crew_figure() -> String:
	var spec: HubTavernCrowdSpec = HubTavernCrowdSpec.load_shipped()
	var arrays: Array = HubTavernFigureMesh.build(spec).surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var codes: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var checker: ObjectUVTest = ObjectUVTest.new()
	var tile: float = float(Skins.slot_list()["targets"][Skins.MINERS_TARGET]["tile_m"])
	var picture: Image = SkinTestImage.image()
	for what: String in ObjectUVTest.SIDES:
		var facing: Vector3 = ObjectUVTest.SIDES[what]
		var best: int = -1
		for index: int in points.size():
			# The chest: role-coloured, upper body, near the middle across.
			if roundi(codes[index].x) != HubTavernCrowdSpec.MAX_PAINTS or absf(points[index].x) > 0.2:
				continue
			if best < 0 or normals[index].dot(facing) > normals[best].dot(facing):
				best = index
		if best < 0 or normals[best].dot(facing) < 0.9:
			return "%s: the figure's suit has no point facing %s" % [what, facing]
		var problem: String = checker._seen_reads_right(picture, points[best], normals[best].normalized(),
				checker._viewer(facing), tile, "the figure's %s" % what)
		if problem != "":
			return problem
	return ""


## The figure shader lays the pack by the object rule on the standing figure,
## before a seated figure is bent; only suit pieces take it, and a role piece
## keeps its role's colour, the pack setting its brightness (CRW-1).
func test_the_figure_shader_dresses_only_the_suit_and_keeps_the_role_colour() -> String:
	var shader: String = FileAccess.get_file_as_string(FIGURE_SHADER)
	for line: String in ["#include \"%s\"" % SkinObjectUV.SHADER_INCLUDE, "object_metres = VERTEX;",
			"object_normal = NORMAL;", "vec2 skin_uv = skin_object_uv(object_metres, outward) / skin_tile;",
			"ALBEDO = suit > 1.5 ? tint * mix(suit_floor, 1.0, light) : picture;", "if (suit > 0.5) {"]:
		if not shader.contains(line):
			return "the figure shader lacks \"%s\"" % line
	if shader.find("object_metres = VERTEX;") > shader.find("VERTEX.y -= hip_m - hip_line;"):
		return "the figure shader takes the picture's place after seating the figure"
	var spec: HubTavernCrowdSpec = HubTavernCrowdSpec.load_shipped()
	var mask: int = HubTavernFigureMesh.suit_mask(spec)
	for index: int in spec.paint_names.size():
		var suit: bool = (mask >> index) & 1 == 1
		if suit != HubTavernFigureMesh.SUIT_PAINTS.has(spec.paint_names[index]):
			return "paint %s is %s the suit" % [spec.paint_names[index], "in" if suit else "not in"]
	if (mask >> HubTavernCrowdSpec.MAX_PAINTS) & 1 != 1:
		return "the role colour is not part of the suit"
	if HubTavernFigureMesh.SUIT_FLOOR < 0.5:
		return "a dark pack may dim a role's suit to %s of its colour" % HubTavernFigureMesh.SUIT_FLOOR
	var material: ShaderMaterial = _figure_material()
	if int(material.get_shader_parameter("suit_paints")) != mask \
			or not is_equal_approx(float(material.get_shader_parameter("suit_floor")), HubTavernFigureMesh.SUIT_FLOOR):
		return "the figure material is not told the suit"
	return ""
