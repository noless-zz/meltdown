extends RefCounted

## The rooms between flights in the skin preview (#2726, part of #1945; SKN-1,
## SKN-5, SKN-6): the dig's hangar, the end screens' room and the launch wall
## are the game's own scenes, wear the pack's base pictures, follow T live, show
## in the caption and under the panel, and are gone when the view changes. Every
## test that applies a pack puts `default` back.

const SCENE: String = "res://view/skin_preview.tscn"
const FIXTURES: String = "res://tests/fixtures/skins"
const VIEWS: Array[String] = ["dig_hangar", "end_screen_room", "launch_wall"]
const SWAP_ARGS: Array[String] = ["--skin=swap", "--skin-root=%s" % FIXTURES]
## How many pieces wear each target: the dig's two sides, roof and four round
## its port, and its floor; the end screens' back and sides, and their floor in
## three strips; the launch's one wall.
const WORN: Dictionary[String, Dictionary] = {
	"dig_hangar": {Skins.BASE_WALLS_TARGET: 7, Skins.BASE_FLOOR_TARGET: 1},
	"end_screen_room": {Skins.BASE_WALLS_TARGET: 3, Skins.BASE_FLOOR_TARGET: 3},
	"launch_wall": {Skins.BASE_WALLS_TARGET: 1},
}


## The preview opened with the fixture pack `swap`, which has base pictures.
func _preview() -> SkinPreview:
	var preview: SkinPreview = (load(SCENE) as PackedScene).instantiate() as SkinPreview
	preview.open(PackedStringArray(SWAP_ARGS))
	return preview


func _done(preview: SkinPreview) -> void:
	preview.free()
	Skins.apply(Skins.DEFAULT_ID)


func _index(preview: SkinPreview, id: String) -> int:
	for index: int in preview.views().size():
		if preview.views()[index]["id"] == id:
			return index
	return -1


func _show(preview: SkinPreview, id: String) -> String:
	var index: int = _index(preview, id)
	return "no view %s" % id if index < 0 else preview.show_view(index, SkinPreviewViews.NORMAL)


func _is_the_games(id: String, scene: Node3D) -> bool:
	return {"dig_hangar": scene is DigScene, "end_screen_room": scene is EndScreenScene,
		"launch_wall": scene is ExitIrisLaunch}[id]


## How many pieces of `scene` are drawn with each base target's own picture.
func _worn(scene: Node3D) -> Dictionary:
	var counts: Dictionary = {}
	for node: Node in scene.find_children("*", "MeshInstance3D", true, false):
		var dressed: ShaderMaterial = (node as MeshInstance3D).material_override as ShaderMaterial
		if dressed == null:
			continue
		for target: String in [Skins.BASE_WALLS_TARGET, Skins.BASE_FLOOR_TARGET]:
			var picture: Texture2D = Skins.texture("%s.albedo" % target)
			if picture != null and dressed.get_shader_parameter("skin_albedo") == picture:
				counts[target] = int(counts.get(target, 0)) + 1
	return counts


func test_each_view_shows_the_games_own_scene_in_the_pack() -> String:
	var preview: SkinPreview = _preview()
	var problem: String = preview.refusal
	for id: String in VIEWS:
		if problem == "":
			problem = _show(preview, id)
		if problem != "":
			break
		var scene: Node3D = preview.stage().flight_scene()
		if not _is_the_games(id, scene):
			problem = "%s does not show the game's own scene" % id
		elif not scene.visible or not scene.transform.is_equal_approx(Transform3D.IDENTITY):
			problem = "%s is hidden or not round the camera" % id
		elif _worn(scene) != WORN[id]:
			problem = "%s wears %s, expected %s" % [id, _worn(scene), WORN[id]]
		elif preview.views()[_index(preview, id)]["targets"] != WORN[id].keys():
			problem = "%s lists other targets than it wears" % id
	_done(preview)
	return problem


func test_t_takes_the_pack_off_and_puts_it_on_again_on_the_same_scene() -> String:
	var preview: SkinPreview = _preview()
	var problem: String = ""
	for id: String in VIEWS:
		_show(preview, id)
		var scene: Node3D = preview.stage().flight_scene()
		preview.toggle_default()
		if problem == "" and (not _worn(scene).is_empty() or Skins.active_id() != Skins.DEFAULT_ID):
			problem = "%s still wears the pack after T" % id
		for node: Node in scene.find_children("*", "MeshInstance3D", true, false):
			if problem == "" and (node as MeshInstance3D).material_override is ShaderMaterial:
				problem = "%s: %s is not plain under default" % [id, node.name]
		preview.toggle_default()
		if problem == "" and (preview.stage().flight_scene() != scene or _worn(scene) != WORN[id]):
			problem = "T did not put the pack on %s again" % id
	_done(preview)
	return problem


func test_the_test_picture_reaches_a_scene_already_shown() -> String:
	var preview: SkinPreview = _preview()
	var problem: String = ""
	for id: String in VIEWS:
		preview.open(PackedStringArray([]))
		_show(preview, id)
		if problem == "" and not _worn(preview.stage().flight_scene()).is_empty():
			problem = "%s wears a picture under default" % id
		var refused: String = preview.use_test_image()
		if problem == "" and (refused != "" or _worn(preview.stage().flight_scene()) != WORN[id]):
			problem = "%s does not wear the test picture: %s" % [id, refused]
	_done(preview)
	return problem


func test_changing_the_view_leaves_nothing_behind() -> String:
	var preview: SkinPreview = _preview()
	var stage: SkinPreviewStage = preview.stage()
	_show(preview, "mine_room")
	var children: Array = stage.get_children().map(func(child: Node) -> String: return child.name)
	var dressed: int = Skins.dressed_count()
	var orphans: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var problem: String = ""
	for id: String in VIEWS:
		_show(preview, id)
		var scene: WeakRef = weakref(stage.flight_scene())
		if problem == "" and stage.camera().environment == null:
			problem = "%s is not shown over the dark" % id
		_show(preview, "mine_room")
		if problem != "":
			continue
		if scene.get_ref() != null or stage.flight_scene() != null:
			problem = "%s is still there after the view changed" % id
		elif stage.camera().environment != null:
			problem = "%s left its dark on the camera" % id
		elif stage.get_children().map(func(child: Node) -> String: return child.name) != children:
			problem = "%s left nodes on the stage" % id
		elif int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) != orphans:
			problem = "%s left orphan nodes" % id
		elif Skins.dressed_count() != dressed:
			problem = "%s left %d materials to dress, not %d" % [id, Skins.dressed_count(), dressed]
	_done(preview)
	return problem


func test_the_caption_lists_the_views_and_the_panel_shows_over_them() -> String:
	var preview: SkinPreview = _preview()
	var label: Label = preview.find_child("Label", true, false) as Label
	var problem: String = ""
	for id: String in VIEWS:
		_show(preview, id)
		preview.show_panel(true)
		if problem == "" and not label.text.contains("View %d/%d: %s (" % [_index(preview, id) + 1,
				preview.views().size(), id]):
			problem = "the caption over %s reads %s" % [id, label.text]
		elif problem == "" and label.text.contains("Not drawn"):
			problem = "the caption says %s is not drawn" % id
		elif problem == "" and (not preview.panel_shown() or preview.panel_rows.is_empty()
				or not preview.panel_text().contains("swap")):
			problem = "the checks panel does not show over %s" % id
	_done(preview)
	return problem


func test_a_bad_scene_view_is_refused_naming_its_field() -> String:
	var good: Dictionary = {"id": "v", "place": "scene", "scene": "dig", "targets": ["base_walls"],
		"camera": {"position": [0, 0, 0], "look_at": [0, 0, -4]}, "lightings": ["normal"]}
	var cases: Dictionary = {
		"": {},
		"\"scene\" must be one of": {"scene": "bridge"},
		"\"scene\" is only for a scene view": {"place": "base"},
		"seen from its origin": {"camera": {"position": [0, 1, 0], "look_at": [0, 0, -4]}},
		"the emergency look is only drawn in the mine": {"lightings": ["normal", "emergency"]},
	}
	for expected: String in cases:
		var view: Dictionary = good.duplicate()
		view.merge(cases[expected], true)
		var parsed: Dictionary = SkinPreviewViews.parse(JSON.stringify({"emergency_seconds": 5.0,
			"mine_boxes": [{"low": [-2, -2, -10], "high": [2, 2, 0]}], "views": [view]}), Skins.slot_list())
		var error: String = parsed.get("error", "")
		if (error != "") if expected == "" else not error.contains(expected):
			return "expected an error with '%s', got '%s'" % [expected, error]
	return ""


func test_without_the_scene_files_builder_the_view_says_why() -> String:
	var stage: SkinPreviewStage = SkinPreviewStage.new()
	stage.use_views(SkinPreviewViews.load_file())
	var problem: String = stage.show_view(VIEWS[0], SkinPreviewViews.NORMAL)
	stage.free()
	return "" if problem.contains("no scene builder") else "got \"%s\"" % problem
