extends RefCounted

## The skin preview's `hazards` view (#1988, part 3e of #1945; SKN-1, SKN-2,
## SKN-5, RUN-4): a mine view of the target under both lightings with a
## burning fire, a fallen rock and block and a rock and block about to fall;
## hazard props only of known ids; and the test picture on the fallen pieces
## and the fires under `--test-image`, the warnings kept plain.

const HAZARDS: Array[String] = ["fire", "rock", "block", "falling_rock", "falling_block"]


func test_the_preview_has_a_hazards_view_with_every_state() -> String:
	var views: Dictionary = SkinPreviewViews.load_file()
	if views.has("error"):
		return views["error"]
	for view: Dictionary in views["views"]:
		if not view["targets"].has(Skins.HAZARDS_TARGET):
			continue
		if view["place"] != SkinPreviewViews.PLACE_MINE or view["lightings"] != SkinPreviewViews.LIGHTINGS:
			return "the hazards view is %s under %s" % [view["place"], view["lightings"]]
		if not SkinTestImage.shows_on(view):
			return "the test picture does not show on the hazards view"
		var shown: Array[String] = []
		for prop: Dictionary in view["props"]:
			if prop["kind"] == "hazard":
				shown.append(String(prop["id"]))
		for id: String in HAZARDS:
			if not shown.has(id):
				return "the hazards view has no %s" % id
		return ""
	return "no preview view shows the hazards target"


## A hazard prop is one of `HAZARDS`; a block is a slab twice its radius on
## every side, fallen or about to fall.
func test_hazard_props_are_known_ids_and_blocks_are_slabs() -> String:
	var bad: Variant = SkinPreviewProps.parse([{"kind": "hazard", "id": "lava", "position": [0, 0, 0]}])
	if not (bad is String and String(bad).contains("hazard \"lava\" is not one of")):
		return "an unknown hazard was taken: %s" % [bad]
	var props: Variant = SkinPreviewProps.parse([
			{"kind": "hazard", "id": "block", "position": [0, 0, 0], "radius": 0.5},
			{"kind": "hazard", "id": "falling_block", "position": [3, 0, 0], "radius": 0.5},
			{"kind": "hazard", "id": "rock", "position": [6, 0, 0], "radius": 0.5}])
	if not props is Array:
		return "a block and a rock were refused: %s" % [props]
	var parent: Node3D = Node3D.new()
	var typed: Array[Dictionary] = []
	typed.assign(props)
	var problem: String = SkinPreviewProps.build(typed, parent, Vector3(0.0, 0.0, 10.0))
	var debris: DebrisView = parent.find_children("*", "DebrisView", true, false).front() as DebrisView
	if problem == "" and (debris == null or debris.entry_count() != 3):
		problem = "the props drew no three debris entries"
	if problem == "" and not (debris.entry_is_box(0) and debris.entry_size(0).is_equal_approx(Vector3.ONE)
			and debris.entry_state(0) == DebrisView.EntryState.SOLID):
		problem = "the block is %s, state %d" % [debris.entry_size(0), debris.entry_state(0)]
	if problem == "" and not (debris.entry_is_box(1) and debris.entry_state(1) == DebrisView.EntryState.WARNING):
		problem = "the falling block is in state %d" % debris.entry_state(1)
	if problem == "" and (debris.entry_is_box(2) or debris.entry_state(2) != DebrisView.EntryState.SOLID):
		problem = "the rock is in state %d" % debris.entry_state(2)
	parent.free()
	return problem


## `--test-image` puts the test picture on the fallen pieces and the fires in
## the preview's hazards view, under both lightings; the warnings stay plain.
func test_the_preview_shows_the_test_image_on_the_hazards() -> String:
	var preview: SkinPreview = (load("res://view/skin_preview.tscn") as PackedScene).instantiate() as SkinPreview
	var problem: String = preview.open(PackedStringArray([SkinPreview.TEST_IMAGE_ARG]))
	var shown: int = 0
	for index: int in preview.views().size():
		if problem != "" or not preview.views()[index]["targets"].has(Skins.HAZARDS_TARGET):
			continue
		for lighting: String in SkinPreviewViews.LIGHTINGS:
			problem = preview.show_view(index, lighting) if problem == "" else problem
		var skinned: Dictionary = {}
		var warnings: int = 0
		for node: Node in preview.find_children("*", "MeshInstance3D", true, false):
			var material: Material = (node as MeshInstance3D).material_override
			if material is HazardSkin:
				skinned[(material as HazardSkin).shader.resource_path] = true
				if problem == "" and (material as HazardSkin).get_shader_parameter("skin_albedo") != Skins.texture("hazards.albedo"):
					problem = "a hazard in the preview does not wear the test picture"
			elif material is StandardMaterial3D and node.get_parent() is DebrisView:
				warnings += 1
				if problem == "" and (material as StandardMaterial3D).albedo_texture != null:
					problem = "a warning in the preview wears a texture"
		if problem == "" and skinned.size() != 2:
			problem = "the hazards view shows the pack on %s, not on rock and fire" % [skinned.keys()]
		if problem == "" and warnings < 2:
			problem = "the hazards view shows %d warnings, not a rock and a block about to fall" % warnings
		shown += 1
	preview.free()
	Skins.apply(Skins.DEFAULT_ID)
	return problem if problem != "" or shown > 0 else "the preview shows no hazards view"
