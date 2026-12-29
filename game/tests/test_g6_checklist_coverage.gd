extends RefCounted

## The G6 checklist holds the owner's whole headset session (#2226, part 1 of
## #2214; DEV-6, DEV-7, ARC-4): every check in `g6_open_checks.gd` has a step or
## a reason, and every step answers one or is kept from the first list.

const NameCheck := preload("res://tests/name_check.gd")
const PATH: String = "res://data/checklists/g6.json"
const OpenChecks := preload("res://tests/g6_open_checks.gd")
const ReturnTest := preload("res://tests/test_return_to_base.gd")

## Steps kept from the 30 Nov list (#1541) under their ids, so marks already
## pulled still load; they carry no new source.
const KEPT: Array[String] = ["voice_note", "base_stations", "workbench_costs", "one_item_one_slot",
	"menu_sections", "controller_labels", "map_place", "mine_walls", "cockpit", "robots_look",
	"weapon_effects", "pickups_miners", "pickup_tally", "fire_debris", "reactor", "portals",
	"shaft_choice", "sound_cues", "room_reverb", "music", "alarm", "robot_voices",
	"suspend_resume", "return_to_base", "quality"]

## Ids of the 30 Nov list that left it: the step was reworked away, waived, or
## its meaning changed and it lives on under a new id.
const RETIRED: Dictionary[String, String] = {
	"base_room": "base_room_layout",
	"base_reading": "station_cards",
	"ship_model": "base_ship",
	"device_suites": "device_run",
	"sensitive_tester": "",
}

## The owner's last pulled marks (1 Dec, build 27d2d4b) as the results file holds them.
const PULLED: Dictionary[String, String] = {
	"base_room": "pass", "base_stations": "fail", "base_reading": "pass", "workbench_costs": "fail",
	"one_item_one_slot": "pass", "menu_sections": "pass", "controller_labels": "fail", "map_place": "pass",
}


static func _g6() -> Checklist:
	return Checklist.load_file(PATH)


func test_every_open_check_maps_to_a_step_or_a_reason() -> String:
	var g6: Checklist = _g6()
	if not g6.is_valid():
		return g6.error
	for source: String in OpenChecks.OPEN_CHECKS:
		var target: String = OpenChecks.OPEN_CHECKS[source]
		if target.begins_with(OpenChecks.DROPPED):
			if target.length() <= OpenChecks.DROPPED.length() + 3:
				return "%s is dropped with no reason" % source
		elif g6.step(target) == null:
			return "%s maps to %s, which g6.json lacks" % [source, target]
	return ""


func test_every_step_is_kept_or_answers_an_open_check() -> String:
	var g6: Checklist = _g6()
	var mapped: Array[String] = []
	mapped.assign(OpenChecks.OPEN_CHECKS.values())
	for step: ChecklistStep in g6.steps:
		if not KEPT.has(step.id) and not mapped.has(step.id):
			return "step %s is neither kept from 30 Nov nor mapped from an open check" % step.id
	for id: String in KEPT:
		if g6.step(id) == null:
			return "kept step %s is missing" % id
	return ""


func test_retired_ids_are_gone_and_their_successors_are_new() -> String:
	var g6: Checklist = _g6()
	for id: String in RETIRED:
		if g6.step(id) != null:
			return "retired step %s is still in g6.json" % id
		var successor: String = RETIRED[id]
		if successor != "" and (g6.step(successor) == null or KEPT.has(successor)):
			return "%s should live on as the new step %s" % [id, successor]
	return ""


func test_the_waived_tester_and_m4b_loot_are_not_on_the_list() -> String:
	var text: String = FileAccess.get_file_as_string(PATH).to_lower()
	for word: String in ["sensitive tester", "rolled"]:
		if text.contains(word):
			return "g6.json still mentions \"%s\"" % word
	return ""


func test_the_steps_are_grouped_by_place() -> String:
	var want: Array[String] = ["Home base", "Launch and flight", "Mine and combat", "Meltdown and escape",
		"Comfort presets", "With a test skin pack", "Verdict"]
	var g6: Checklist = _g6()
	return "" if g6.parts == want else "parts %s" % [g6.parts]


func test_the_pulled_marks_of_kept_steps_still_load() -> String:
	var g6: Checklist = _g6()
	var listed: Array[Dictionary] = []
	for id: String in PULLED:
		listed.append({"id": id, "mark": PULLED[id], "remark": "", "time": "2026-12-01T18:15:00Z",
			"preset": 4, "source": "page"})
	var session: ChecklistSession = ChecklistSession.new(g6)
	var taken: int = session.restore({"checklist": "g6", "steps": listed})
	for id: String in PULLED:
		var kept: bool = g6.step(id) != null
		var mark: String = str(session.marks.get(id, {}).get("mark", ""))
		if kept and mark != PULLED[id]:
			return "%s came back as \"%s\", want %s" % [id, mark, PULLED[id]]
		if not kept and session.marks.has(id):
			return "retired %s took a mark" % id
	return "" if taken == 6 else "%d marks came back, want 6" % taken


func test_the_steps_for_the_remark_and_the_render_scale_are_there() -> String:
	var g6: Checklist = _g6()
	for id: String in ["remark", "render_scale"]:
		if g6.step(id) == null:
			return "g6.json has no %s step" % id
	return ""


## The packs in the build are asked by the name Display → Skin shows (#2712,
## #2787), so a pack added or renamed later shows here as a step to update.
func test_the_built_in_packs_are_asked_by_name() -> String:
	var step: ChecklistStep = _g6().step("skin_packs_built_in")
	if step == null:
		return "g6.json has no skin_packs_built_in step"
	for id: String in DirAccess.get_directories_at("res://data/skins"):
		if id == "default":
			continue
		var manifest: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/skins/%s/skin.json" % id))
		var shown: String = str(manifest.get("name", "")) if manifest is Dictionary else ""
		if shown == "" or not step.do_text.contains(shown):
			return "skin_packs_built_in does not name the pack %s (\"%s\")" % [id, shown]
	return ""


## Delete all must never take a remark that is not on the phone yet, and Wi-Fi
## comes after WhatsApp, the way the owner prefers (#2888, #2909).
func test_remarks_are_sent_before_any_is_deleted() -> String:
	var ids: Array[String] = []
	for step: ChecklistStep in _g6().steps:
		ids.append(step.id)
	var at: int = ids.find("remark_at_base")
	for id: String in ["remarks_whatsapp", "remarks_send", "remarks_page"]:
		var next: int = ids.find(id)
		if at < 0 or next <= at:
			return "%s is missing or out of order in %s" % [id, ids.slice(0, 8)]
		at = next
	return ""


## The two ways to send are asked by the words on the Remarks page, so a row
## renamed later shows here as a step to update.
func test_the_sending_steps_use_the_pages_own_words() -> String:
	var g6: Checklist = _g6()
	var spec: DevMenuSpec = DevMenuSpec.load_file()
	var rules: RemarkSendRules = RemarkSendRules.new()
	var words: Dictionary[String, Array] = {
		"remarks_whatsapp": [spec.remarks_share_text, spec.remarks_shared_text.replace("{app}", "WhatsApp")],
		"remarks_send": [rules.text("send_text"), rules.text("downloaded_text")],
	}
	for id: String in words:
		var step: ChecklistStep = g6.step(id)
		if step == null:
			return "g6.json has no %s step" % id
		for shown: String in words[id]:
			if shown == "" or not (step.do_text + step.look_for).contains(shown):
				return "%s does not name \"%s\"" % [id, shown]
	return ""


## The escape screen's words for a press that leads to the shafts are asked for
## as it shows them (#3114, #3203), so other words later show here.
func test_the_suspend_step_quotes_the_escape_screens_prompt() -> String:
	var lists: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://xr/end_screen_lists.json"))
	var prompt: String = str((lists as Dictionary).get("shaft_prompt_xr", "")) if lists is Dictionary else ""
	var shown: String = prompt.get_slice(": ", 1)
	var step: ChecklistStep = _g6().step("suspend_resume")
	if shown == "" or step == null or not step.look_for.contains(shown):
		return "suspend_resume does not quote \"%s\"" % shown
	return ""


## Crafted parts are asked for by the names on their cards (#3247), so a part
## renamed later shows here as a step to update.
func test_crafted_parts_are_asked_by_the_names_on_their_cards() -> String:
	var parts: Dictionary[String, Array] = {
		"engine_nozzle": ["coldfire_nozzle", "vectored_thrusters"], "weapon_effects": ["drift_mortar"]}
	var g6: Checklist = _g6()
	for id: String in parts:
		var step: ChecklistStep = g6.step(id)
		for part: String in parts[id]:
			var data: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/upgrades/%s.json" % part))
			var shown: String = str((data as Dictionary).get("name", "")) if data is Dictionary else ""
			if shown == "" or step == null or not step.do_text.contains(shown):
				return "%s does not name the part %s (\"%s\")" % [id, part, shown]
	return ""


## The menu on the lost screen is asked for by the words there (#3227, #3247),
## and the step says that a pilot alone has no "Return to base" in it: the row
## shows only in the mine in a solo run, and a missing row would read as a fault.
func test_the_lost_screens_menu_is_asked_as_the_game_shows_it() -> String:
	var step: ChecklistStep = _g6().step("return_to_base")
	if step == null or not step.do_text.contains(DestroyedScreen.LINE_TEXT):
		return "return_to_base is missing or does not name the lost screen"
	var solo: RefCounted = ReturnTest.new()
	var model: DevMenuModel = DevMenuModel.new(DevMenuSpec.load_file(), [])
	var index: int = solo._return_index(model)
	var row: String = str(model.spec.entries[index]["label"])
	if not step.do_text.contains(row) or not step.look_for.contains("no " + row):
		return "return_to_base does not say where the row \"%s\" is and is not" % row
	var entry: DevMenuReturn = DevMenuReturn.new()
	entry.level_start = solo._flying(solo._run())
	for place: String in [DevMenuPlaces.MINE, DevMenuPlaces.END]:
		model.place = place
		entry.show_on(model)
		if model.is_shown(index) != (place == DevMenuPlaces.MINE):
			return "alone, the row \"%s\" is not as the step says at \"%s\"" % [row, place]
	return ""


## The words area has room for `text_lines` lines: the heading, what to do, what
## to look for, the mark and the tally. Anything longer runs into the buttons.
func test_every_step_fits_the_boards_words_area() -> String:
	var board: ChecklistBoard = ChecklistBoard.new()
	var font: Font = ThemeDB.fallback_font
	var page: ChecklistPageModel = ChecklistPageModel.new(ChecklistSession.new(_g6()))
	var problem: String = "" if board.spec.error == "" else board.spec.error
	for index: int in page.session.checklist.steps.size():
		page.show_step(index)
		var tall: float = font.get_multiline_string_size("\n".join(page.page_lines(false)), HORIZONTAL_ALIGNMENT_LEFT,
			board.text_label.width, board.spec.text_font).y
		var lines: int = roundi(tall / font.get_height(board.spec.text_font))
		if lines > board.spec.text_lines and problem == "":
			problem = "step %s takes %d lines on the board, room for %d" % [page.current_step().id, lines,
				board.spec.text_lines]
	board.free()
	return problem


func test_no_step_names_the_original_games() -> String:
	for step: ChecklistStep in _g6().steps:
		for text: String in [step.id, step.do_text, step.look_for]:
			var banned: String = NameCheck.banned_word(text)
			if banned != "":
				return "step %s uses \"%s\" (NAM-3)" % [step.id, banned]
	return ""
