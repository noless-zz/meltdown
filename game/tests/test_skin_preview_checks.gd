extends RefCounted

## The skin preview's before / after toggle and pass / fail panel (#1816,
## SKN-5, SKN-2, SKN-3): T switches the shown pack between the candidate and
## `default` on the view already built; the panel's rows come from the pack
## loader itself, for `default` and for the fixture pack `heavy`, whose four
## 2048-pixel slots are over the texture memory budget; the tunnel view places
## a hazard, a pickup and a robot drawn by the game's own views. Every test
## that applies a pack puts `default` back.

const SCENE: String = "res://view/skin_preview.tscn"
const FIXTURES: String = "res://tests/fixtures/skins"
const ROOT: String = "user://skin_preview_check_tests"


func _preview() -> SkinPreview:
	return (load(SCENE) as PackedScene).instantiate() as SkinPreview


func _row(rows: Array[Dictionary], check: String) -> Dictionary:
	for row: Dictionary in rows:
		if row["check"] == check:
			return row
	return {}


func _budget() -> int:
	return int(Skins.slot_list()["max_pack_bytes"])


func test_the_panel_passes_default() -> String:
	var rows: Array[Dictionary] = SkinPreviewPanel.rows(Skins.DEFAULT_ID)
	if rows.size() != 3 or not SkinPreviewPanel.all_pass(rows):
		return "default's rows: %s" % [rows]
	var memory: String = _row(rows, SkinPreviewPanel.MEMORY)["value"]
	var expected: String = "0.0 of %.1f MiB" % (_budget() / SkinPreviewPanel.MIB)
	if memory != expected:
		return "default's memory reads \"%s\", expected \"%s\"" % [memory, expected]
	var text: String = SkinPreviewPanel.text(Skins.DEFAULT_ID, rows)
	return "" if text.contains("usable") and not text.contains("FAIL") else "panel text: %s" % text


func test_the_panel_fails_an_over_budget_pack_with_the_measured_memory_and_the_reason() -> String:
	var rows: Array[Dictionary] = SkinPreviewPanel.rows("heavy", FIXTURES)
	var bytes: int = SkinPack.texture_bytes(2048) * 4
	if bytes <= _budget():
		return "the fixture is not over the budget any more: %d of %d" % [bytes, _budget()]
	var memory: Dictionary = _row(rows, SkinPreviewPanel.MEMORY)
	var expected: String = "%.1f of %.1f MiB" % [bytes / SkinPreviewPanel.MIB, _budget() / SkinPreviewPanel.MIB]
	if memory.get("pass", true) or memory.get("value") != expected:
		return "memory row %s, expected a fail reading \"%s\"" % [memory, expected]
	var loader: Dictionary = _row(rows, SkinPreviewPanel.LOADER)
	# The same words SKN-3's refusal uses, so the panel and the refusal agree.
	var refusal: String = Skins.check("heavy", FIXTURES)["error"]
	if loader.get("pass", true) or loader.get("value") != refusal or not refusal.contains("over the budget of %d" % _budget()):
		return "loader row %s, refusal %s" % [loader, refusal]
	if not _row(rows, SkinPreviewPanel.SURFACES).get("pass", false):
		return "a pack naming only listed surfaces failed the surfaces row: %s" % [rows]
	var text: String = SkinPreviewPanel.text("heavy", rows)
	return "" if text.contains("NOT usable") and text.contains("FAIL  Texture memory: %s" % expected) \
			else "panel text: %s" % text


func test_a_pack_naming_a_robot_slot_fails_the_surfaces_row() -> String:
	var dir: String = ROOT.path_join("robots")
	DirAccess.make_dir_recursive_absolute(dir)
	var out: FileAccess = FileAccess.open(dir.path_join(SkinPack.MANIFEST), FileAccess.WRITE)
	out.store_string(JSON.stringify({"id": "robots", "name": "Robots", "slots": {"robot.albedo": ""}}))
	out.close()
	var rows: Array[Dictionary] = SkinPreviewPanel.rows("robots", ROOT)
	var surfaces: Dictionary = _row(rows, SkinPreviewPanel.SURFACES)
	if surfaces.get("pass", true) or not String(surfaces.get("value")).contains("unknown slot \"robot.albedo\""):
		return "surfaces row %s" % [surfaces]
	var memory: Dictionary = _row(rows, SkinPreviewPanel.MEMORY)
	return "" if not memory["pass"] and String(memory["value"]).begins_with("not checked") else "memory row %s" % [memory]


func test_the_loader_names_the_check_that_refused() -> String:
	var heavy: Dictionary = Skins.check("heavy", FIXTURES)
	if heavy.get("check") != SkinPack.CHECK_BUDGET or int(heavy.get("bytes", 0)) != SkinPack.texture_bytes(2048) * 4:
		return "heavy refused as %s with %s bytes" % [heavy.get("check"), heavy.get("bytes")]
	var missing: Dictionary = SkinPack.load_dir(FIXTURES.path_join("no_such_pack"), Skins.slot_list())
	if missing.get("check") != SkinPack.CHECK_PACK:
		return "a missing manifest refused as %s" % missing.get("check")
	var reach: String = SkinPack.reach_problem({"values": {"pickup": {}}}, Skins.slot_list())
	return "" if reach == "values for unknown target \"pickup\"" else "reach: %s" % reach


func test_t_shows_default_on_the_same_view_and_back() -> String:
	var preview: SkinPreview = _preview()
	var problem: String = preview.open(PackedStringArray(["--skin=swap", "--skin-root=%s" % FIXTURES]))
	var level: LevelView = preview.stage().level_view()
	if problem == "":
		preview.toggle_default()
		var caption: String = (preview.find_child("Label", true, false) as Label).text
		if Skins.active_id() != Skins.DEFAULT_ID or not preview.showing_default:
			problem = "after T %s is in use" % Skins.active_id()
		elif not caption.contains("Showing default, toggled from candidate swap"):
			problem = "the caption does not say default is shown: %s" % caption
		elif preview.stage().level_view() != level:
			problem = "T rebuilt the view"
	if problem == "":
		preview.toggle_default()
		if Skins.active_id() != "swap" or preview.showing_default:
			problem = "T did not bring the candidate back: %s" % Skins.active_id()
		elif not (preview.find_child("Label", true, false) as Label).text.contains("Showing candidate swap"):
			problem = "the caption does not say the candidate is shown"
	preview.free()
	Skins.apply(Skins.DEFAULT_ID)
	return problem


func test_the_panel_is_drawn_in_the_view_and_shows_a_refused_candidate() -> String:
	var preview: SkinPreview = _preview()
	preview.open(PackedStringArray(["--skin=heavy", "--skin-root=%s" % FIXTURES]))
	var problem: String = ""
	var panel: Node = preview.viewport().find_child("Panel", true, false)
	if panel == null or not preview.panel_shown():
		problem = "no panel shown inside the view's viewport"
	elif not preview.panel_text().contains("NOT usable") or not preview.panel_text().contains("over the budget"):
		problem = "panel text: %s" % preview.panel_text()
	elif Skins.active_id() != Skins.DEFAULT_ID:
		problem = "%s in use after a refusal" % Skins.active_id()
	if problem == "":
		preview.show_panel(false)
		problem = "" if not preview.panel_shown() else "P did not hide the panel"
	preview.free()
	Skins.apply(Skins.DEFAULT_ID)
	return problem


func test_the_tunnel_view_draws_a_hazard_a_pickup_and_a_robot() -> String:
	var views: Dictionary = SkinPreviewViews.load_file()
	var kinds: Array[String] = []
	for prop: Dictionary in (views["views"][0] as Dictionary)["props"]:
		kinds.append(prop["kind"])
	kinds.sort()
	if views["views"][0]["id"] != "mine_tunnel" or kinds != ["hazard", "pickup", "robot"]:
		return "the first view %s places %s" % [views["views"][0]["id"], kinds]
	var preview: SkinPreview = _preview()
	var problem: String = preview.open(PackedStringArray([]))
	for lighting: String in SkinPreviewViews.LIGHTINGS:
		if problem == "":
			problem = preview.show_view(0, lighting)
		var stage: SkinPreviewStage = preview.stage()
		var robots: RobotView = stage.find_children("*", "RobotView", true, false).front() as RobotView \
				if not stage.find_children("*", "RobotView", true, false).is_empty() else null
		var salvage: SalvageView = stage.find_children("*", "SalvageView", true, false).front() as SalvageView \
				if not stage.find_children("*", "SalvageView", true, false).is_empty() else null
		var debris: DebrisView = stage.find_children("*", "DebrisView", true, false).front() as DebrisView \
				if not stage.find_children("*", "DebrisView", true, false).is_empty() else null
		if problem == "" and (robots == null or robots.node_count() != 1 or not robots.node(0).visible):
			problem = "no robot drawn under %s lighting" % lighting
		if problem == "" and (salvage == null or salvage.node_count() != 1 or not salvage.node(0).visible):
			problem = "no pickup drawn under %s lighting" % lighting
		if problem == "" and (debris == null or debris.entry_count() != 1 or not debris.entry(0).visible):
			problem = "no hazard drawn under %s lighting" % lighting
	preview.free()
	return problem


func test_bad_props_are_refused_naming_the_field() -> String:
	var cases: Dictionary = {
		"\"props\" are only for a mine view": [{"place": "base", "lightings": ["normal"]},
			[{"kind": "pickup", "id": "arc_lance", "position": [0, 0, -2]}]],
		"no robot data file": [{}, [{"kind": "robot", "id": "no_such_robot", "position": [0, 0, -2]}]],
		"is not a part of": [{}, [{"kind": "pickup", "id": "no_such_part", "position": [0, 0, -2]}]],
		"hazard \"lava\" is not one of": [{}, [{"kind": "hazard", "id": "lava", "position": [0, 0, -2]}]],
		"\"radius\" is only for a hazard": [{}, [{"kind": "robot", "id": "drone", "position": [0, 0, -2], "radius": 1}]],
		"\"position\" must be three numbers": [{}, [{"kind": "hazard", "id": "fire", "position": [0, 0]}]],
	}
	for expected: String in cases:
		var view: Dictionary = {"id": "v", "place": "mine", "targets": ["mine_wall_rock"],
			"camera": {"position": [0, 0, 0], "look_at": [0, 0, -5]}, "lightings": ["normal", "emergency"]}
		view.merge(cases[expected][0], true)
		view["props"] = cases[expected][1]
		var text: String = JSON.stringify({"emergency_seconds": 5.0,
			"mine_boxes": [{"low": [-2, -2, -10], "high": [2, 2, 0]}], "views": [view]})
		var parsed: Dictionary = SkinPreviewViews.parse(text, Skins.slot_list())
		if not String(parsed.get("error", "")).contains(expected):
			return "expected an error with '%s', got %s" % [expected, parsed.get("error", "no error")]
	return ""


## The acceptance step's frame work takes every view and lighting, then one
## shot with T toggled to `default` and one of the panel (criterion 5), then
## every view the test image shows on (#1954): the mine tunnel and room
## (#1955), the cockpit (#2026) and the home base views.
func test_the_step_adds_a_toggled_shot_and_a_panel_shot() -> String:
	var preview: SkinPreview = _preview()
	preview.open(PackedStringArray([]))
	var work: SkinPreviewShots = SkinPreviewShots.new()
	work._preview = preview
	work._make_plan()
	var views: int = 0
	var base: Array[String] = []
	var mine: int = 0
	for view: Dictionary in preview.views():
		views += (view["lightings"] as Array).size()
		if SkinTestImage.shows_on(view):
			base.append("%s_%s" % [SkinPreviewShots.TEST_IMAGE, view["id"]])
			mine += 1 if view["place"] == SkinPreviewViews.PLACE_MINE else 0
	preview.free()
	if mine < 2:
		return "the test image is shot on %d mine views, not the tunnel and the room" % mine
	if not base.has("%s_cockpit" % SkinPreviewShots.TEST_IMAGE):
		return "the test image is not shot on the cockpit, which it fills (#2026)"
	if work.wanted.size() != views + 2 + base.size():
		return "%d shots planned for %d views and lightings and %d base views" % [work.wanted.size(), views, base.size()]
	if work.wanted.slice(views, views + 2) != [SkinPreviewShots.TOGGLED, SkinPreviewShots.PANEL]:
		return "the shots after the views are %s" % [work.wanted.slice(views, views + 2)]
	return "" if work.wanted.slice(views + 2) == base else "the test image shots are %s" % [work.wanted.slice(views + 2)]
