extends RefCounted

## The skin preview's `weapons` view (#1986, part 3c of #1945; SKN-1, SKN-2,
## SKN-5): a mine view of the target under both lightings with dropped guns,
## a pulse cannon turned to show each side, and shots of several guns; shot
## props only of known weapon rows; and the test picture on the guns and the
## shots under `--test-image`, the shots keeping their colours.


func test_the_preview_has_a_weapons_view_with_both_sides_of_a_gun_and_shots() -> String:
	var views: Dictionary = SkinPreviewViews.load_file()
	if views.has("error"):
		return views["error"]
	for view: Dictionary in views["views"]:
		if not view["targets"].has(Skins.WEAPONS_TARGET):
			continue
		if view["place"] != SkinPreviewViews.PLACE_MINE or view["lightings"] != SkinPreviewViews.LIGHTINGS:
			return "the weapons view is %s under %s" % [view["place"], view["lightings"]]
		if not SkinTestImage.shows_on(view):
			return "the test picture does not show on the weapons view"
		var turns: Array[float] = []
		var shots: int = 0
		for prop: Dictionary in view["props"]:
			if prop["kind"] == "pickup" and prop["id"] == "pulse_cannon":
				turns.append(float(prop["turn_deg"]))
			shots += 1 if prop["kind"] == "shot" else 0
		if not (turns.has(90.0) and turns.has(-90.0)):
			return "the weapons view does not show both sides of a pulse cannon: %s" % [turns]
		return "" if shots >= 3 else "the weapons view shows %d shots" % shots
	return "no preview view shows the weapons target"


func test_a_shot_prop_is_a_known_weapon_row() -> String:
	var bad: Variant = SkinPreviewProps.parse([{"kind": "shot", "id": "laser", "position": [0, 0, 0]}])
	if not (bad is String and String(bad).contains("\"laser\" is not a weapon row of")):
		return "an unknown shot was taken: %s" % [bad]
	var good: Variant = SkinPreviewProps.parse([{"kind": "shot", "id": "needle_gun", "position": [0, 0, 0]}])
	return "" if good is Array else "a needle gun shot was refused: %s" % [good]


## `--test-image` puts the test picture on the guns' bodies and the shots'
## cores in the preview's weapons view, under both lightings, and every shot
## keeps its weapon's colour.
func test_the_preview_shows_the_test_image_on_the_guns_and_shots() -> String:
	var preview: SkinPreview = (load("res://view/skin_preview.tscn") as PackedScene).instantiate() as SkinPreview
	var problem: String = preview.open(PackedStringArray([SkinPreview.TEST_IMAGE_ARG]))
	var shown: int = 0
	for index: int in preview.views().size():
		if problem != "" or not preview.views()[index]["targets"].has(Skins.WEAPONS_TARGET):
			continue
		for lighting: String in SkinPreviewViews.LIGHTINGS:
			problem = preview.show_view(index, lighting) if problem == "" else problem
		var bodies: int = 0
		for node: Node in preview.find_children("*", "MeshInstance3D", true, false):
			var material: ShaderMaterial = (node as MeshInstance3D).material_override as ShaderMaterial
			if material != null and material.shader == WeaponSkin.SHADER:
				bodies += 1
				if problem == "" and material.get_shader_parameter("skin_albedo") != Skins.texture("weapons.albedo"):
					problem = "a gun in the preview does not wear the test picture"
		var shots: Array[Node] = preview.find_children("Shot_*", "MeshInstance3D", true, false)
		var looks: ProjectileView = ProjectileView.new()
		for node: Node in shots:
			var core: ShaderMaterial = (node as MeshInstance3D).mesh.material as ShaderMaterial
			var id: String = String(node.name).trim_prefix("Shot_")
			if problem == "" and core.get_shader_parameter("skin_albedo") != Skins.texture("weapons.albedo"):
				problem = "the %s shot in the preview does not take the test picture" % id
			if problem == "" and ShotSkin.color_of(core) != (looks.meshes.look(id)["emission_color"] as Color):
				problem = "the %s shot in the preview changed colour" % id
		looks.free()
		if problem == "" and (bodies == 0 or shots.size() < 3):
			problem = "the weapons view shows %d gun body pieces and %d shots" % [bodies, shots.size()]
		shown += 1
	preview.free()
	Skins.apply(Skins.DEFAULT_ID)
	return problem if problem != "" or shown > 0 else "the preview shows no weapons view"
