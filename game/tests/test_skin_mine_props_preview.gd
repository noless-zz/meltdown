extends RefCounted

## The skin preview's `mine_props` view (#2451; SKN-1, SKN-5, GFX-2, ARC-4): a
## mine view of the target under both lightings whose room is dressed as a
## room module by the game's own `LevelView`; `room_modules` takes only known
## modules, only in a mine view and no more than the boxes; and the test
## picture is on the props under `--test-image`.

const ROOM: String = "room_four_way"


## A minimal valid views file of two boxes with `view` as its only view.
func _file_with(view: Dictionary) -> String:
	return JSON.stringify({"emergency_seconds": 5.0,
		"mine_boxes": [{"low": [-2, -2, -10], "high": [2, 2, 0]}, {"low": [-8, -4, -28], "high": [8, 4, -10]}],
		"views": [view]})


func _view(changes: Dictionary) -> Dictionary:
	var view: Dictionary = {"id": "v", "place": "mine", "targets": [Skins.MINE_PROPS_TARGET],
		"camera": {"position": [0, 0, 0], "look_at": [0, 0, -5]}, "lightings": ["normal", "emergency"]}
	view.merge(changes, true)
	return view


func test_the_preview_has_a_propped_mine_props_view() -> String:
	var views: Dictionary = SkinPreviewViews.load_file()
	if views.has("error"):
		return views["error"]
	for view: Dictionary in views["views"]:
		if not view["targets"].has(Skins.MINE_PROPS_TARGET):
			continue
		if view["place"] != SkinPreviewViews.PLACE_MINE or view["lightings"] != SkinPreviewViews.LIGHTINGS:
			return "the mine props view is %s under %s" % [view["place"], view["lightings"]]
		if not SkinTestImage.shows_on(view):
			return "the test picture does not show on the mine props view"
		return "" if (view["room_modules"] as Array).has(ROOM) else "the mine props view dresses %s" % [view["room_modules"]]
	return "no preview view shows the mine_props target"


func test_room_modules_are_known_modules_of_a_mine_view() -> String:
	var slots: Dictionary = Skins.slot_list()
	var cases: Dictionary = {
		"\"room_modules\": \"lava_lake\" is not a module": _view({"room_modules": ["", "lava_lake"]}),
		"\"room_modules\" must be a list": _view({"room_modules": ROOM}),
		"\"room_modules\" are only for a mine view": _view({"place": "base", "lightings": ["normal"], "room_modules": [ROOM]}),
		"names more rooms than \"mine_boxes\" has boxes": _view({"room_modules": ["", ROOM, ROOM]}),
	}
	for expected: String in cases:
		var parsed: Dictionary = SkinPreviewViews.parse(_file_with(cases[expected]), slots)
		if not String(parsed.get("error", "")).contains(expected):
			return "expected an error with '%s', got %s" % [expected, parsed]
	var good: Dictionary = SkinPreviewViews.parse(_file_with(_view({"room_modules": ["", ROOM]})), slots)
	if good.has("error"):
		return good["error"]
	var plain: Dictionary = SkinPreviewViews.parse(_file_with(_view({})), slots)
	return "" if (plain["views"][0]["room_modules"] as Array).is_empty() else "a view without the key dresses a room"


## The mine props view draws the room's props, and only in the room's box,
## under both lightings; `--test-image` puts the picture on every prop material.
func test_the_preview_shows_the_test_image_on_the_room_props() -> String:
	var preview: SkinPreview = (load("res://view/skin_preview.tscn") as PackedScene).instantiate() as SkinPreview
	var problem: String = preview.open(PackedStringArray([SkinPreview.TEST_IMAGE_ARG]))
	var shown: int = 0
	for index: int in preview.views().size():
		if problem != "" or not preview.views()[index]["targets"].has(Skins.MINE_PROPS_TARGET):
			continue
		for lighting: String in SkinPreviewViews.LIGHTINGS:
			problem = preview.show_view(index, lighting) if problem == "" else problem
			var level: LevelView = preview.stage().level_view()
			if problem == "" and (level == null or level.props_of(0) != null or level.prop_surfaces_of(1) == 0):
				problem = "the mine props view under %s draws no props in the room, or some in the tunnel" % lighting
			if problem != "":
				continue
			var mesh: ArrayMesh = level.props_of(1).mesh as ArrayMesh
			for surface: int in mesh.get_surface_count():
				var material: ShaderMaterial = mesh.surface_get_material(surface) as ShaderMaterial
				if problem == "" and (material == null
						or material.get_shader_parameter("skin_albedo") != Skins.texture("mine_props.albedo")
						or material.get_shader_parameter("skin_use_albedo") != true):
					problem = "the props' %s in the preview does not wear the test picture" % mesh.surface_get_name(surface)
		shown += 1
	preview.free()
	Skins.apply(Skins.DEFAULT_ID)
	return problem if problem != "" or shown > 0 else "the preview shows no mine props view"
