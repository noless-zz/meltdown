extends RefCounted

## The skin preview's `exit` view (#1989, part 3f of #1945; SKN-1, SKN-2,
## SKN-5, RUN-3): a mine view of the target under both lightings with a shut
## and an open iris in their signs; exit props only of known ids, drawn by the
## game's own sign and iris facing the camera; and the test picture on the
## blades and the ring under `--test-image`, the sign's text kept plain.

const EXITS: Array[String] = ["shut", "open"]


func test_the_preview_has_an_exit_view_shut_and_open() -> String:
	var views: Dictionary = SkinPreviewViews.load_file()
	if views.has("error"):
		return views["error"]
	for view: Dictionary in views["views"]:
		if not view["targets"].has(Skins.EXIT_TARGET):
			continue
		if view["place"] != SkinPreviewViews.PLACE_MINE or view["lightings"] != SkinPreviewViews.LIGHTINGS:
			return "the exit view is %s under %s" % [view["place"], view["lightings"]]
		if not SkinTestImage.shows_on(view):
			return "the test picture does not show on the exit view"
		var shown: Array[String] = []
		for prop: Dictionary in view["props"]:
			if prop["kind"] == "exit":
				shown.append(String(prop["id"]))
		for id: String in EXITS:
			if not shown.has(id):
				return "the exit view has no %s iris" % id
		return ""
	return "no preview view shows the exit target"


## An exit prop is one of `EXITS`: the sign facing the camera with its iris
## standing shut or open in it.
func test_exit_props_are_known_ids_shut_and_open() -> String:
	var bad: Variant = SkinPreviewProps.parse([{"kind": "exit", "id": "ajar", "position": [0, 0, 0]}])
	if not (bad is String and String(bad).contains("exit \"ajar\" is not one of")):
		return "an unknown exit was taken: %s" % [bad]
	var props: Variant = SkinPreviewProps.parse([{"kind": "exit", "id": "shut", "position": [-4, 0, 0]},
			{"kind": "exit", "id": "open", "position": [4, 0, 0]}])
	if not props is Array:
		return "a shut and an open exit were refused: %s" % [props]
	var parent: Node3D = Node3D.new()
	var typed: Array[Dictionary] = []
	typed.assign(props)
	var eye: Vector3 = Vector3(0.0, 0.0, 10.0)
	var problem: String = SkinPreviewProps.build(typed, parent, eye)
	var signs: Array[Node] = parent.find_children("*", "ExitMarker", true, false)
	var irises: Array[Node] = parent.find_children("*", "ExitIris", true, false)
	if problem == "" and (signs.size() != 2 or irises.size() != 2):
		problem = "the props drew %d signs and %d irises" % [signs.size(), irises.size()]
	for index: int in mini(signs.size(), irises.size()):
		var exit_sign: ExitMarker = signs[index] as ExitMarker
		var toward: Vector3 = exit_sign.position.direction_to(eye)
		if problem == "" and exit_sign.ring_axis().dot(-toward) < 0.99:
			problem = "the %s exit_sign does not face the camera from its mine side" % exit_sign.name
		var openness: float = (irises[index] as ExitIris).openness
		if problem == "" and not is_equal_approx(openness, SkinPreviewProps.EXITS[EXITS[index]]):
			problem = "the %s iris stands %.2f open" % [EXITS[index], openness]
	parent.free()
	return problem


## `--test-image` puts the test picture on the blades and the ring in the
## preview's exit view, under both lightings; the sign's text stays plain.
func test_the_preview_shows_the_test_image_on_the_exit() -> String:
	var preview: SkinPreview = (load("res://view/skin_preview.tscn") as PackedScene).instantiate() as SkinPreview
	var problem: String = preview.open(PackedStringArray([SkinPreview.TEST_IMAGE_ARG]))
	var shown: int = 0
	for index: int in preview.views().size():
		if problem != "" or not preview.views()[index]["targets"].has(Skins.EXIT_TARGET):
			continue
		for lighting: String in SkinPreviewViews.LIGHTINGS:
			problem = preview.show_view(index, lighting) if problem == "" else problem
		var dressed: int = 0
		for node: Node in preview.find_children("*", "ExitIris", true, false):
			var blades: ShaderMaterial = ((node as ExitIris).blades.multimesh.mesh as BoxMesh).material as ShaderMaterial
			if blades.get_shader_parameter("skin_albedo") == Skins.texture("exit.albedo"):
				dressed += 1
		for node: Node in preview.find_children("*", "ExitMarker", true, false):
			var exit_sign: ExitMarker = node as ExitMarker
			if (exit_sign.ring.material_override as ShaderMaterial).get_shader_parameter("skin_albedo") == Skins.texture("exit.albedo"):
				dressed += 1
			if problem == "" and (exit_sign.text.material_override != null or exit_sign.text.modulate != EscapeCueLook.shared()["exit_color"]):
				problem = "the sign's text in the preview takes a pack's material or colour"
		if problem == "" and (dressed != 4 or Skins.texture("exit.albedo") == null):
			problem = "the exit view shows the test picture on %d of two irises and two rings" % dressed
		shown += 1
	preview.free()
	Skins.apply(Skins.DEFAULT_ID)
	return problem if problem != "" or shown > 0 else "the preview shows no exit view"
