extends RefCounted

## The skin preview's `pickups` view (#1987, part 3d of #1945; SKN-1, SKN-2,
## SKN-5): a mine view of the target under both lightings with a heap of every
## component kind, a cell salts heap turned to show each side, and a ring out
## of reach and one within it; component and ring props only of known ids; and
## the test picture on the heaps and the rings under `--test-image`, their
## glows kept.

const KINDS: Array[String] = ["cell_salts", "circuit_shards", "core_glass", "hull_patch", "scrap_alloy"]


func test_the_preview_has_a_pickups_view_with_every_kind_both_sides_and_both_rings() -> String:
	var views: Dictionary = SkinPreviewViews.load_file()
	if views.has("error"):
		return views["error"]
	for view: Dictionary in views["views"]:
		if not view["targets"].has(Skins.PICKUPS_TARGET):
			continue
		if view["place"] != SkinPreviewViews.PLACE_MINE or view["lightings"] != SkinPreviewViews.LIGHTINGS:
			return "the pickups view is %s under %s" % [view["place"], view["lightings"]]
		if not SkinTestImage.shows_on(view):
			return "the test picture does not show on the pickups view"
		var kinds: Array[String] = []
		var turns: Array[float] = []
		var rings: Array[String] = []
		for prop: Dictionary in view["props"]:
			if prop["kind"] == "component":
				kinds.append(String(prop["id"]))
				if prop["id"] == "cell_salts":
					turns.append(float(prop["turn_deg"]))
			if prop["kind"] == "ring":
				rings.append(String(prop["id"]))
		for kind: String in KINDS:
			if not kinds.has(kind):
				return "the pickups view has no %s heap" % kind
		if not (turns.has(90.0) and turns.has(-90.0)):
			return "the pickups view does not show both sides of a cell salts heap: %s" % [turns]
		return "" if rings.has("far") and rings.has("near") else "the pickups view shows rings %s" % [rings]
	return "no preview view shows the pickups target"


func test_component_and_ring_props_are_known_ids() -> String:
	var bad: Variant = SkinPreviewProps.parse([{"kind": "component", "id": "gold", "position": [0, 0, 0]}])
	if not (bad is String and String(bad).contains("\"gold\" is not a kind of")):
		return "an unknown component was taken: %s" % [bad]
	bad = SkinPreviewProps.parse([{"kind": "ring", "id": "middle", "position": [0, 0, 0]}])
	if not (bad is String and String(bad).contains("ring \"middle\" is not one of")):
		return "an unknown ring was taken: %s" % [bad]
	bad = SkinPreviewProps.parse([{"kind": "ring", "id": "near", "position": [0, 0, 0], "turn_deg": 90}])
	if not (bad is String and String(bad).contains("\"turn_deg\" is only for a robot, a pickup or a component")):
		return "a turned ring was taken: %s" % [bad]
	var good: Variant = SkinPreviewProps.parse([{"kind": "component", "id": "core_glass", "position": [0, 0, 0],
			"turn_deg": 90}, {"kind": "ring", "id": "far", "position": [1, 0, 0]}])
	return "" if good is Array else "a core glass heap and a ring were refused: %s" % [good]


## `--test-image` puts the test picture on the heaps' bodies and the rings in
## the preview's pickups view, under both lightings; each ring keeps its glow.
func test_the_preview_shows_the_test_image_on_the_heaps_and_rings() -> String:
	var preview: SkinPreview = (load("res://view/skin_preview.tscn") as PackedScene).instantiate() as SkinPreview
	var problem: String = preview.open(PackedStringArray([SkinPreview.TEST_IMAGE_ARG]))
	var shown: int = 0
	for index: int in preview.views().size():
		if problem != "" or not preview.views()[index]["targets"].has(Skins.PICKUPS_TARGET):
			continue
		for lighting: String in SkinPreviewViews.LIGHTINGS:
			problem = preview.show_view(index, lighting) if problem == "" else problem
		var bodies: int = 0
		var energies: Array[float] = []
		for node: Node in preview.find_children("*", "MeshInstance3D", true, false):
			var material: ShaderMaterial = (node as MeshInstance3D).material_override as ShaderMaterial
			if material == null or not (material.shader == WeaponSkin.SHADER or material.shader == RingSkin.SHADER):
				continue
			if material.shader == WeaponSkin.SHADER:
				bodies += 1
			else:
				energies.append(RingSkin.energy_of(node as MeshInstance3D))
			if problem == "" and material.get_shader_parameter("skin_albedo") != Skins.texture("pickups.albedo"):
				problem = "a heap or ring in the preview does not wear the test picture"
		var look: Dictionary = SalvageRing.parse_look(FileAccess.get_file_as_string(SalvageView.DEFAULT_LOOK_FILE))
		if problem == "" and not (energies.has(float(look["far_energy"])) and energies.has(float(look["near_energy"]))):
			problem = "the preview's rings glow %s, not far %s and near %s" % [energies, look["far_energy"], look["near_energy"]]
		if problem == "" and bodies == 0:
			problem = "the pickups view shows no heap body pieces"
		shown += 1
	preview.free()
	Skins.apply(Skins.DEFAULT_ID)
	return problem if problem != "" or shown > 0 else "the preview shows no pickups view"
