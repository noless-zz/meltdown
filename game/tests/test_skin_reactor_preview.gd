extends RefCounted

## The skin preview's `reactor` view (#1985, part 3b of #1945; SKN-1, SKN-2,
## SKN-5): a mine view of the target under both lightings with a live reactor
## and a wreck, reactor props that are only ever live or a wreck, and the
## test picture on both under `--test-image`.


## The preview has a mine view of the reactor target under both lightings with
## a live reactor and a wreck; the test picture reaches it.
func test_the_preview_has_a_reactor_view_with_a_live_reactor_and_a_wreck() -> String:
	var views: Dictionary = SkinPreviewViews.load_file()
	if views.has("error"):
		return views["error"]
	for view: Dictionary in views["views"]:
		if not view["targets"].has(Skins.REACTOR_TARGET):
			continue
		if view["place"] != SkinPreviewViews.PLACE_MINE or view["lightings"] != SkinPreviewViews.LIGHTINGS:
			return "the reactor view is %s under %s" % [view["place"], view["lightings"]]
		if not SkinTestImage.shows_on(view):
			return "the test picture does not show on the reactor view"
		var ids: Array[String] = []
		for prop: Dictionary in view["props"]:
			if prop["kind"] == "reactor":
				ids.append(String(prop["id"]))
		ids.sort()
		return "" if ids == ["live", "wreck"] else "the reactor view shows reactors %s" % [ids]
	return "no preview view shows the reactor target"


func test_a_reactor_prop_is_live_or_a_wreck_and_never_turned() -> String:
	var bad: Variant = SkinPreviewProps.parse([{"kind": "reactor", "id": "melted", "position": [0, 0, 0]}])
	if not (bad is String and String(bad).contains("reactor \"melted\" is not one of")):
		return "an unknown reactor was taken: %s" % [bad]
	bad = SkinPreviewProps.parse([{"kind": "reactor", "id": "live", "position": [0, 0, 0], "turn_deg": 90}])
	return "" if bad is String and String(bad).contains("\"turn_deg\" is only for a robot, a pickup or a component") else "a turned reactor was taken: %s" % [bad]


## `--test-image` puts the test picture on the live reactor and the wreck in
## the preview's reactor view, under both lightings, and the wreck burns.
func test_the_preview_shows_the_test_image_on_the_reactor_and_wreck() -> String:
	var preview: SkinPreview = (load("res://view/skin_preview.tscn") as PackedScene).instantiate() as SkinPreview
	var problem: String = preview.open(PackedStringArray([SkinPreview.TEST_IMAGE_ARG]))
	var shown: int = 0
	for index: int in preview.views().size():
		if problem == "" and preview.views()[index]["targets"].has(Skins.REACTOR_TARGET):
			for lighting: String in SkinPreviewViews.LIGHTINGS:
				problem = preview.show_view(index, lighting) if problem == "" else problem
			var reactors: Array[Node] = preview.find_children("*", "ReactorView", true, false)
			var wrecks: int = 0
			for node: Node in reactors:
				var machine: ReactorMachine = (node as ReactorView).machine()
				var rib: ShaderMaterial = machine.ribs()[-1].material_override as ShaderMaterial
				if problem == "" and rib.get_shader_parameter("skin_albedo") != Skins.texture("reactor.albedo"):
					problem = "a reactor in the preview does not wear the test picture"
				wrecks += 1 if machine.destroyed() and machine.flames().emitting else 0
			if problem == "" and (reactors.size() != 2 or wrecks != 1):
				problem = "the reactor view shows %d reactors, %d of them a burning wreck" % [reactors.size(), wrecks]
			shown += 1
	preview.free()
	Skins.apply(Skins.DEFAULT_ID)
	return problem if problem != "" or shown > 0 else "the preview shows no reactor view"
