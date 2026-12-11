extends RefCounted

## The skin preview's `robots` view (#1984, part 3a of #1945; SKN-1, SKN-5,
## SKN-6): a mine view of the target under both lightings with every robot
## type, turned to show its sides and back, and the test picture on the robots
## under `--test-image`. Separate from `test_skin_robots.gd` so that file has
## room for the target's own follow-ups (#2069).

const RobotsTest := preload("res://tests/test_skin_robots.gd")


## The preview has a mine view of the robots target under both lightings with
## every type in it and a drone's sides and back; the test picture reaches it.
func test_the_preview_has_a_robots_view_with_every_type() -> String:
	var views: Dictionary = SkinPreviewViews.load_file()
	if views.has("error"):
		return views["error"]
	for view: Dictionary in views["views"]:
		if not view["targets"].has(Skins.ROBOTS_TARGET):
			continue
		if view["place"] != SkinPreviewViews.PLACE_MINE or view["lightings"] != SkinPreviewViews.LIGHTINGS:
			return "the robots view is %s under %s" % [view["place"], view["lightings"]]
		if not SkinTestImage.shows_on(view):
			return "the test picture does not show on the robots view"
		var ids: Dictionary = {}
		var turns: Dictionary = {}
		for prop: Dictionary in view["props"]:
			ids[prop["id"]] = true
			turns[prop["turn_deg"]] = true
		for def: RobotDef in RobotsTest.new()._types():
			if not ids.has(def.id):
				return "the robots view has no %s" % def.id
		return "" if turns.has(90.0) and turns.has(180.0) and turns.has(-90.0) \
				else "the robots view turns no robot to show both sides and its back: %s" % [turns.keys()]
	return "no preview view shows the robots target"


## Robots and, since #1986, pickups (and components, #1987) turn; a hazard does not.
func test_turn_deg_is_for_robots_and_pickups_only() -> String:
	var bad: Variant = SkinPreviewProps.parse([{"kind": "hazard", "id": "fire", "position": [0, 0, 0], "turn_deg": 90}])
	return "" if bad is String and String(bad).contains("\"turn_deg\" is only for a robot, a pickup or a component") else "a turned hazard was taken: %s" % [bad]


## `--test-image` puts the test picture on the robots in the preview's robots
## view, under both lightings.
func test_the_preview_shows_the_test_image_on_the_robots() -> String:
	var preview: SkinPreview = (load("res://view/skin_preview.tscn") as PackedScene).instantiate() as SkinPreview
	var problem: String = preview.open(PackedStringArray([SkinPreview.TEST_IMAGE_ARG]))
	var shown: int = 0
	for index: int in preview.views().size():
		if problem == "" and preview.views()[index]["targets"].has(Skins.ROBOTS_TARGET):
			for lighting: String in SkinPreviewViews.LIGHTINGS:
				problem = preview.show_view(index, lighting) if problem == "" else problem
			var robots: Array[Node] = preview.find_children("*", "RobotView", true, false)
			var body: ShaderMaterial = (robots.back() as RobotView).body_material(0) if not robots.is_empty() else null
			if problem == "" and (body == null or body.get_shader_parameter("skin_albedo") != Skins.texture("robots.albedo")):
				problem = "the robots in the preview do not wear the test picture"
			shown += 1
	preview.free()
	Skins.apply(Skins.DEFAULT_ID)
	return problem if problem != "" or shown > 0 else "the preview shows no robots view"
