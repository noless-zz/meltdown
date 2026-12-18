extends RefCounted

## A headset model's own render scale bounds (#2655, PLT-3, GFX-7, ARC-4): the
## name picks the row and a Quest 3 or an unknown model keeps today's numbers;
## a Quest 3S is at its ceiling from the first frame and never above it; a bad
## row is refused with the field named and the plain numbers stay; the dev
## menu's row and the m6 check name the model and the row.

const CHECK: GDScript = preload("res://acceptance/checks/render_scale_check.gd")
const SCRATCH: String = "user://t2655_render_scale.json"
const BUDGET_MS: float = 1000.0 / 90.0
const QUEST_3: Array[String] = ["Quest 3", "eureka"]
const QUEST_3S: Array[String] = ["Quest 3S", "panther"]


static func _table(names: Array[String]) -> RenderScaleTable:
	return RenderScaleTable.load_file(RenderScaleTable.DEFAULT_FILE, PackedStringArray(names))


## The shipped file with `changes` made to its first row.
static func _with_row(changes: Dictionary) -> Dictionary:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(RenderScaleTable.DEFAULT_FILE))
	(data["headsets"][0] as Dictionary).merge(changes, true)
	return data


static func _write(data: Dictionary) -> void:
	var file: FileAccess = FileAccess.open(SCRATCH, FileAccess.WRITE)
	file.store_string(JSON.stringify(data))
	file.close()


func test_the_model_name_picks_the_row() -> String:
	var plain: Array = [QUEST_3, ["Quest 2", "hollywood"], ["Meta Quest"], ["GenericDevice"], [""], []]
	for names: Array in plain:
		var typed: Array[String] = []
		typed.assign(names)
		var table: RenderScaleTable = _table(typed)
		if table.row_name != "" or table.ceiling != 1.0 or table.floor_scale != 0.8 or not table.enabled:
			return "%s got row \"%s\", %s..%s" % [names, table.row_name, table.floor_scale, table.ceiling]
	# Either name alone is enough, and the case does not matter.
	var small: Array = [QUEST_3S, ["Quest 3S"], ["quest 3s"], ["Meta Quest", "panther"]]
	for names: Array in small:
		var typed: Array[String] = []
		typed.assign(names)
		var table: RenderScaleTable = _table(typed)
		if table.row_name != "Quest 3S" or table.ceiling != 0.85 or table.floor_scale != 0.8 or table.row_error != "":
			return "%s got row \"%s\", %s..%s" % [names, table.row_name, table.floor_scale, table.ceiling]
	return ""


func test_a_quest_3s_stays_under_its_ceiling() -> String:
	var controller: RenderScaleController = RenderScaleController.new(_table(QUEST_3S))
	if controller.scale != 0.85:
		return "it starts at %s" % controller.scale
	var highest: float = 0.0
	var lowest: float = 1.0
	for i: int in 3000:
		var share: float = 0.05 if i < 1000 or i >= 1500 else 2.5
		var scale: float = controller.advance(BUDGET_MS * share, BUDGET_MS * share, 90.0)
		highest = maxf(highest, scale)
		lowest = minf(lowest, scale)
	if highest != 0.85 or lowest != 0.8 or controller.scale != 0.85:
		return "it ranged %s..%s and ended at %s" % [lowest, highest, controller.scale]
	return ""


func test_the_first_headset_frame_is_at_the_ceiling() -> String:
	var problem: String = _first_frame(QUEST_3S, 0.85, "Quest 3S, row Quest 3S")
	return problem if problem != "" else _first_frame(QUEST_3, 1.0, "Quest 3, no row")


static func _first_frame(names: Array[String], expected: float, text: String) -> String:
	var scaler: RenderScaler = RenderScaler.new(RenderScaleController.new(_table(names)))
	scaler.region.target_size = func() -> Vector2i: return Vector2i(1000, 1000)
	scaler.region.send = func(_region: Rect2i) -> void: pass
	var viewport: SubViewport = SubViewport.new()
	viewport.use_xr = true
	scaler.tick(viewport)
	var drawn: float = RenderScaler.in_use
	var named: String = RenderScaler.headset_text
	viewport.free()
	scaler.free()
	RenderRegion.share = Vector2.ONE
	RenderScaler.in_use = 1.0
	RenderScaler.headset_text = ""
	if drawn != expected or named != text:
		return "%s: the first frame is at %s, named \"%s\"" % [names, drawn, named]
	return ""


func test_a_bad_row_is_refused_and_the_plain_numbers_stay() -> String:
	var bad: Array = [[{"ceiling": 0.85, "floor": 0.9}, "ceiling"], [{"floor": 0.75}, "floor"],
		[{"ceiling": 1.1}, "ceiling"], [{"ceiling": "0.85"}, "ceiling"], [{"floor": true}, "floor"],
		[{"reported_as": []}, "reported_as"], [{"reported_as": [3]}, "reported_as"], [{"name": ""}, "name"],
		[{"step": 0.1}, "step"]]
	for pair: Array in bad:
		_write(_with_row(pair[0]))
		var table: RenderScaleTable = RenderScaleTable.load_file(SCRATCH, PackedStringArray(QUEST_3S))
		DirAccess.remove_absolute(SCRATCH)
		if not table.row_error.contains("\"%s\"" % pair[1]):
			return "%s gave \"%s\"" % [pair[0], table.row_error]
		if table.error != "" or not table.enabled or table.row_name != "" or table.ceiling != 1.0 \
				or table.floor_scale != 0.8:
			return "%s: error \"%s\", row \"%s\", %s..%s" % [pair[0], table.error, table.row_name,
				table.floor_scale, table.ceiling]
	return ""


func test_the_list_is_optional_and_must_be_a_list() -> String:
	var data: Dictionary = _with_row({})
	data.erase("headsets")
	var without: RenderScaleTable = RenderScaleTable.parse(JSON.stringify(data))
	data["headsets"] = {"Quest 3S": 0.85}
	var mistyped: RenderScaleTable = RenderScaleTable.parse(JSON.stringify(data))
	if without.error != "" or without.row_error != "":
		return "without the list: \"%s\" \"%s\"" % [without.error, without.row_error]
	if mistyped.error != "" or not mistyped.row_error.contains("\"headsets\""):
		return "an object for the list: \"%s\" \"%s\"" % [mistyped.error, mistyped.row_error]
	return ""


func test_the_check_reports_the_model_and_the_row() -> String:
	for names: Array[String] in [QUEST_3, QUEST_3S]:
		var row: String = "Quest 3S" if names == QUEST_3S else "none"
		var measured: Dictionary = {}
		var verdict: Array = CHECK.judge_table(RenderScaleTable.DEFAULT_FILE, measured, PackedStringArray(names))
		if verdict[0] != AcceptanceReport.RESULT_PASS or measured["headset_model"] != names[0] \
				or measured["render_scale_row"] != row or not str(verdict[1]).contains(names[0]):
			return "%s: %s, measured %s" % [names, verdict, measured]
	_write(_with_row({"floor": 0.5}))
	var refused: Array = CHECK.judge_table(SCRATCH, {}, PackedStringArray(QUEST_3))
	_write(_with_row({"floor": 0.85}))
	var fixed: Array = CHECK.judge_table(SCRATCH, {}, PackedStringArray(QUEST_3S))
	DirAccess.remove_absolute(SCRATCH)
	if refused[0] != AcceptanceReport.RESULT_FAIL or not str(refused[1]).contains("\"floor\""):
		return "a refused row: %s" % [refused]
	if fixed[0] != AcceptanceReport.RESULT_PASS:
		return "a row with one fixed scale: %s" % [fixed]
	return ""


func test_the_dev_menu_row_names_the_model_and_the_row() -> String:
	var model: DevMenuModel = DevMenuModel.new(DevMenuSpec.load_file(), [])
	var entry: DevMenuRenderScale = DevMenuRenderScale.new()
	entry.read_scale = func() -> float: return 0.85
	entry.read_headset = func() -> String: return "Quest 3S, row Quest 3S"
	entry.follow(model)
	var value: DevMenuValue = model.value(DevMenuSpec.KIND_RENDER_SCALE)
	if value.plain_text() != "85%" or value.value_text() != "85% (Quest 3S, row Quest 3S)":
		return "the row reads \"%s\" and \"%s\"" % [value.plain_text(), value.value_text()]
	return ""
