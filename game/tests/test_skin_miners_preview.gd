extends RefCounted

## The skin preview's `miners` view (#1990, part 3g of #1945; SKN-1, SKN-2,
## SKN-5, SLV-3, CRW-1): a mine view of the target under both lightings with a
## trapped miner and crew figures; miner and crew props only of known ids,
## drawn by the game's own code, the crew facing the camera; and the test
## picture on the pods and the suits under `--test-image`.


func test_the_preview_has_a_miners_view_with_a_trapped_miner_and_crew() -> String:
	var views: Dictionary = SkinPreviewViews.load_file()
	if views.has("error"):
		return views["error"]
	for view: Dictionary in views["views"]:
		if not view["targets"].has(Skins.MINERS_TARGET):
			continue
		if view["place"] != SkinPreviewViews.PLACE_MINE or view["lightings"] != SkinPreviewViews.LIGHTINGS:
			return "the miners view is %s under %s" % [view["place"], view["lightings"]]
		if not SkinTestImage.shows_on(view):
			return "the test picture does not show on the miners view"
		var kinds: Array[String] = []
		for prop: Dictionary in view["props"]:
			kinds.append(String(prop["kind"]))
		if not kinds.has("miner") or not kinds.has("crew"):
			return "the miners view shows %s, not a trapped miner and crew" % [kinds]
		return ""
	return "no preview view shows the miners target"


## A miner prop is `trapped`, a crew prop a role of the tavern's look; both are
## drawn by the game's code, the trapped miner with its pod and label and the
## figure standing in its role's colour, facing the camera.
func test_miner_and_crew_props_are_known_ids_drawn_by_the_game() -> String:
	var bad: Variant = SkinPreviewProps.parse([{"kind": "miner", "id": "rescued", "position": [0, 0, 0]}])
	if not (bad is String and String(bad).contains("miner \"rescued\" is not one of")):
		return "an unknown miner was taken: %s" % [bad]
	bad = SkinPreviewProps.parse([{"kind": "crew", "id": "pilot", "position": [0, 0, 0]}])
	if not (bad is String and String(bad).contains("\"pilot\" is not a role of")):
		return "an unknown role was taken: %s" % [bad]
	var props: Variant = SkinPreviewProps.parse([{"kind": "miner", "id": "trapped", "position": [-2, 0, 0]},
			{"kind": "crew", "id": "surveyor", "position": [2, -1, 0]}])
	if not props is Array:
		return "a trapped miner and a surveyor were refused: %s" % [props]
	var parent: Node3D = Node3D.new()
	var typed: Array[Dictionary] = []
	typed.assign(props)
	var eye: Vector3 = Vector3(0.0, 0.0, 10.0)
	var problem: String = SkinPreviewProps.build(typed, parent, eye)
	var miners: Array[Node] = parent.find_children("*", "MinerView", true, false)
	if problem == "" and (miners.size() != 1 or (miners[0] as MinerView).shown_count() != 1):
		problem = "the props drew %d miner views" % miners.size()
	if problem == "" and ((miners[0] as MinerView).label.shown_count() != 1 \
			or PickupModel.model_of((miners[0] as MinerView).marker(0)) == null):
		problem = "the trapped miner shows no label or no pod"
	var figure: MultiMeshInstance3D = parent.get_node_or_null("Crew_surveyor") as MultiMeshInstance3D
	if problem == "" and figure == null:
		problem = "no crew figure was drawn"
	# The headless renderer keeps no instance data to read back, so the
	# figure's role colour is not checked here; it is in the screenshots.
	if problem == "" and (-figure.transform.basis.z).dot(figure.position.direction_to(
			Vector3(eye.x, figure.position.y, eye.z))) < 0.99:
		problem = "the figure does not face the camera"
	parent.free()
	return problem


## `--test-image` puts the test picture on the pods and the suits in the
## preview's miners view, under both lightings.
func test_the_preview_shows_the_test_image_on_the_miners() -> String:
	var preview: SkinPreview = (load("res://view/skin_preview.tscn") as PackedScene).instantiate() as SkinPreview
	var problem: String = preview.open(PackedStringArray([SkinPreview.TEST_IMAGE_ARG]))
	var shown: int = 0
	for index: int in preview.views().size():
		if problem != "" or not preview.views()[index]["targets"].has(Skins.MINERS_TARGET):
			continue
		for lighting: String in SkinPreviewViews.LIGHTINGS:
			problem = preview.show_view(index, lighting) if problem == "" else problem
		var dressed: int = 0
		var figures: int = 0
		for node: Node in preview.find_children("Crew_*", "MultiMeshInstance3D", true, false):
			figures += 1
			if ((node as MultiMeshInstance3D).material_override as ShaderMaterial).get_shader_parameter("skin_albedo") == Skins.texture("miners.albedo"):
				dressed += 1
		for node: Node in preview.find_children("*", "MinerView", true, false):
			var marker: Node3D = (node as MinerView).marker(0)
			for piece: Node in PickupModel.model_of(marker).get_children():
				var body: ShaderMaterial = (piece as MeshInstance3D).material_override as ShaderMaterial
				if body != null and body.get_shader_parameter("skin_albedo") == Skins.texture("miners.albedo"):
					dressed += 1
					break
		if problem == "" and (figures == 0 or dressed != figures + 1 or Skins.texture("miners.albedo") == null):
			problem = "the miners view shows the test picture on %d of %d figures and a pod" % [dressed, figures]
		shown += 1
	preview.free()
	Skins.apply(Skins.DEFAULT_ID)
	return problem if problem != "" or shown > 0 else "the preview shows no miners view"
