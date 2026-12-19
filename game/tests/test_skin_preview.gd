extends RefCounted

## The skin preview scene (#1815, SKN-5, SKN-1, SKN-3, ARC-3, ARC-4): its
## views are data naming known skin targets, it opens `default` and a fixture
## pack headless without script errors, a refused pack shows `default` with the
## reason, and its `skin_preview` acceptance step is in m6's look part. Every
## test that applies a pack puts `default` back.

const SCENE: String = "res://view/skin_preview.tscn"
const FIXTURES: String = "res://tests/fixtures/skins"
const CHECK: GDScript = preload("res://acceptance/checks/skin_preview_check.gd")
const PART_PATH: String = "res://acceptance/suites/m6/look.json"


func _preview() -> SkinPreview:
	return (load(SCENE) as PackedScene).instantiate() as SkinPreview


## A minimal valid views file with `view` as its only view.
func _file_with(view: Dictionary) -> String:
	return JSON.stringify({"emergency_seconds": 5.0,
		"mine_boxes": [{"low": [-2, -2, -10], "high": [2, 2, 0]}], "views": [view]})


func _view(changes: Dictionary) -> Dictionary:
	var view: Dictionary = {"id": "v", "place": "mine", "targets": ["mine_wall_rock"],
		"camera": {"position": [0, 0, 0], "look_at": [0, 0, -5]}, "lightings": ["normal", "emergency"]}
	view.merge(changes, true)
	return view


func test_every_view_names_a_known_slot_and_every_target_has_a_view() -> String:
	var slots: Dictionary = Skins.slot_list()
	var parsed: Dictionary = SkinPreviewViews.load_file()
	if parsed.has("error"):
		return parsed["error"]
	var seen: Array[String] = []
	for view: Dictionary in parsed["views"]:
		for target: String in view["targets"]:
			if not (slots["targets"] as Dictionary).has(target):
				return "view %s names %s, not in the slot list" % [view["id"], target]
			seen.append(target)
	for target: String in slots["targets"]:
		if not seen.has(target):
			return "no preview view shows the slot list's target %s" % target
	return ""


func test_the_mine_views_offer_both_lightings_and_the_cockpit_sits_in_the_mine() -> String:
	var parsed: Dictionary = SkinPreviewViews.load_file()
	var cockpits: int = 0
	for view: Dictionary in parsed["views"]:
		if view["place"] == SkinPreviewViews.PLACE_MINE and view["lightings"] != SkinPreviewViews.LIGHTINGS:
			return "mine view %s lists %s" % [view["id"], view["lightings"]]
		if int(view["cockpit_preset"]) > 0:
			cockpits += 1
	return "" if cockpits > 0 else "no view seats a cockpit"


func test_a_bad_view_is_refused_naming_its_field() -> String:
	var slots: Dictionary = Skins.slot_list()
	var cases: Dictionary = {
		"\"targets\": \"robot\" is not a target": _view({"targets": ["robot"]}),
		"the emergency look is only drawn in the mine": _view({"place": "base"}),
		"\"cockpit_preset\" is only for a mine view": _view({"place": "base", "lightings": ["normal"], "cockpit_preset": 1}),
		"\"cockpit_preset\" must be a whole number": _view({"cockpit_preset": 7}),
		"\"look_at\" must differ": _view({"camera": {"position": [1, 1, 1], "look_at": [1, 1, 1]}}),
		"unknown key \"lights\"": _view({"lights": []}),
	}
	for expected: String in cases:
		var parsed: Dictionary = SkinPreviewViews.parse(_file_with(cases[expected]), slots)
		if not String(parsed.get("error", "")).contains(expected):
			return "expected an error with '%s', got %s" % [expected, parsed]
	var good: Dictionary = SkinPreviewViews.parse(_file_with(_view({})), slots)
	return good.get("error", "")


func test_the_command_line_names_the_pack_and_its_folder() -> String:
	var asked: Dictionary = SkinPreview.parse_args(PackedStringArray(["--acceptance=m6", "--skin=rust",
		"--skin-root=C:/packs"]))
	if asked != {"skin": "rust", "root": "C:/packs", "test_image": false}:
		return "parsed %s" % [asked]
	var test: Dictionary = SkinPreview.parse_args(PackedStringArray(["--test-image"]))
	if not test["test_image"]:
		return "--test-image parsed as %s" % [test]
	var bare: Dictionary = SkinPreview.parse_args(PackedStringArray([]))
	return "" if bare == {"skin": Skins.DEFAULT_ID, "root": "", "test_image": false} else "without arguments: %s" % [bare]


## Shows every view under every lighting it lists; "" or the first problem.
func _show_all(preview: SkinPreview) -> String:
	for index: int in preview.views().size():
		var view: Dictionary = preview.views()[index]
		for lighting: String in view["lightings"]:
			var problem: String = preview.show_view(index, lighting)
			if problem != "":
				return "%s %s: %s" % [view["id"], lighting, problem]
			var stage: SkinPreviewStage = preview.stage()
			if stage.view_id != view["id"] or stage.lighting != lighting:
				return "showed %s %s for %s %s" % [stage.view_id, stage.lighting, view["id"], lighting]
			var drawn: Dictionary = {"mine": stage.level_view(), "base": stage.hub_room(), "scene": stage.flight_scene()}
			if drawn[view["place"]] == null:
				return "%s drew no %s" % [view["id"], view["place"]]
			if stage.level_view() != null:
				var glowing: bool = stage.level_view().meltdown_walls.value() != MeltdownWalls.OFF
				if glowing != (lighting == SkinPreviewViews.EMERGENCY):
					return "%s under %s: the walls' emergency look is %s" % [view["id"], lighting, glowing]
			if int(view["cockpit_preset"]) > 0 and stage.find_children("*", "CockpitFrame", true, false).is_empty():
				return "%s seats no cockpit" % view["id"]
	return ""


func test_the_scene_shows_every_view_with_default() -> String:
	var preview: SkinPreview = _preview()
	var problem: String = preview.open(PackedStringArray(["--skin=default"]))
	if problem == "" and (preview.refusal != "" or Skins.active_id() != Skins.DEFAULT_ID):
		problem = "default not in use: %s %s" % [Skins.active_id(), preview.refusal]
	if problem == "":
		problem = _show_all(preview)
	preview.free()
	return problem


func test_the_scene_shows_a_fixture_pack_from_its_folder() -> String:
	var preview: SkinPreview = _preview()
	var problem: String = preview.open(PackedStringArray(["--skin=swap", "--skin-root=%s" % FIXTURES]))
	if problem == "" and (preview.refusal != "" or Skins.active_id() != "swap"):
		problem = "swap not in use: %s %s" % [Skins.active_id(), preview.refusal]
	if problem == "":
		problem = _show_all(preview)
	preview.free()
	Skins.apply(Skins.DEFAULT_ID)
	return problem


func test_a_refused_pack_shows_default_and_the_reason() -> String:
	var preview: SkinPreview = _preview()
	var problem: String = preview.open(PackedStringArray(["--skin=no_such_pack", "--skin-root=%s" % FIXTURES]))
	if problem == "" and preview.refusal == "":
		problem = "the missing pack was not refused"
	if problem == "" and Skins.active_id() != Skins.DEFAULT_ID:
		problem = "%s is in use after a refusal" % Skins.active_id()
	var caption: Label = preview.find_child("Label", true, false) as Label
	if problem == "" and (caption == null or not caption.text.contains(preview.refusal)):
		problem = "the caption does not show the reason"
	preview.free()
	Skins.apply(Skins.DEFAULT_ID)
	return problem


## Unit tests run before the tree's main loop, so `_ready` is called by hand:
## the runner passes no `--skin`, so it opens `default`.
func test_ready_opens_the_command_lines_pack() -> String:
	var preview: SkinPreview = _preview()
	preview._ready()
	var problem: String = "" if preview.stage().view_id != "" else "nothing shown after _ready: %s" % preview.views_error
	if problem == "" and Skins.active_id() != Skins.DEFAULT_ID:
		problem = "%s in use without --skin" % Skins.active_id()
	preview.free()
	Skins.apply(Skins.DEFAULT_ID)
	return problem


func test_the_step_is_in_m6s_look_part_and_its_check_registered() -> String:
	if not AcceptanceCheckFiles.judges().has(CHECK.CHECK):
		return "no check file judges %s: %s" % [CHECK.CHECK, AcceptanceCheckFiles.problem()]
	if not AcceptanceCheckFiles.frame_work().has(CHECK.CHECK):
		return "%s has no frame work" % CHECK.CHECK
	if not FileAccess.get_file_as_string(PART_PATH).contains("\"id\": \"%s\"" % CHECK.CHECK):
		return "%s has no step %s" % [PART_PATH, CHECK.CHECK]
	var suites: Array[AcceptanceSuite] = AcceptanceSuite.load_named("m6")
	if suites.size() != 1 or suites[0].error != "":
		return "m6 did not load"
	for step: AcceptanceStep in suites[0].steps:
		if step.id == CHECK.CHECK:
			for needed: String in ["final_hash", CHECK.CHECK, "no_script_errors"]:
				if not step.has_check(needed):
					return "the step does not check %s" % needed
			return ""
	return "m6 has no step %s" % CHECK.CHECK


func test_the_judge_skips_when_nothing_is_drawn_and_fails_a_broken_view() -> String:
	var work: SkinPreviewShots = SkinPreviewShots.new()
	work.done = true
	work.wanted = ["a_normal"]
	work.shown = [{"shot": "a_normal", "problem": "", "screenshot": "skipped"}]
	var verdict: Array = CHECK.judge(work, {})
	if verdict[0] != AcceptanceReport.RESULT_SKIPPED:
		return "nothing drawn was judged %s" % [verdict]
	work.drawn = true
	verdict = CHECK.judge(work, {})
	if verdict[0] != AcceptanceReport.RESULT_PASS:
		return "a drawn view was judged %s" % [verdict]
	work.shown[0]["problem"] = "broken"
	verdict = CHECK.judge(work, {})
	return "" if verdict[0] == AcceptanceReport.RESULT_FAIL else "a broken view was judged %s" % [verdict]
