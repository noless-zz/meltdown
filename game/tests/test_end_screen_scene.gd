extends RefCounted

## The end screens as a panel in a small lit room (#2370, RUN-1, RUN-7, CRF-2,
## SLV-3, LOT-5, CMF-3, CMF-8, ARC-3, ARC-4): what each panel lists (banked
## salvage by kind, miners, losses), which banner shows for a won run, a lost
## run and an escape between levels, the room's opacity following the fade,
## the draw order of its pieces, and its data file.

const NAMES: Dictionary[String, String] = {"cell_salts": "Cell Salts", "core_glass": "Core Glass"}
const COLLECTED: Dictionary = {"core_glass": 2, "cell_salts": 1}
const KEPT: Dictionary = {"cell_salts": 4}
const LOST: Dictionary = {"core_glass": 2, "scrap_alloy": 1}
## The screens' words stand 1.5 m in front of the eye.
const WORDS_M: float = 1.5
const FRAME: float = 1.0 / 90.0
const G2: String = "res://data/levels/g2_level.json"


static func _lists() -> EndScreenLists:
	return EndScreenLists.new(EndScreenListsLook.FALLBACK, NAMES, HubIcons.load_file())


## "group/id x count" of every icon in `rows`' row `row`, left to right.
static func _drawn(rows: EndScreenIconRows, row: int) -> Array[String]:
	var found: Array[String] = []
	var keys: Array[String] = rows.icon_keys(row)
	var counts: Array[Label3D] = rows.counts_in(row)
	for i: int in keys.size():
		found.append("%s x%s" % [keys[i], counts[i].text])
	return found


func test_the_shipped_file_matches_the_fallback() -> String:
	var look: Dictionary = EndScreenSceneLook.parse(FileAccess.get_file_as_string(EndScreenSceneLook.DEFAULT_FILE))
	if look.has("error"):
		return "the shipped file was rejected: %s" % look["error"]
	if look != EndScreenSceneLook.FALLBACK:
		return "the shipped file and the fallback differ"
	return ""


func test_a_bad_file_is_rejected_naming_the_field() -> String:
	var text: String = FileAccess.get_file_as_string(EndScreenSceneLook.DEFAULT_FILE)
	var cases: Dictionary[String, String] = {
		"\"room_near_m\": 2.6": "\"room_near_m\": 2.0",
		"\"won_text\": \"ALL LEVELS CLEARED\"": "\"won_text\": \" \"",
		"\"banner_center_m\": [0.0, 0.34, -1.56]": "\"banner_center_m\": [0.0, 0.34, 1.56]",
		"\"lost_color\": [0.6, 0.12, 0.1]": "\"lost_color\": [0.6, 0.12, 1.5]",
		"\"pixel_size\": 0.001": "\"pixel_size\": true",
	}
	for old: String in cases:
		if not text.contains(old):
			return "the shipped file has no %s" % old
		var field: String = old.get_slice("\"", 1)
		var error: String = str(EndScreenSceneLook.parse(text.replace(old, cases[old])).get("error", ""))
		if not error.contains(field):
			return "%s was not rejected naming %s: '%s'" % [cases[old], field, error]
	if not str(EndScreenSceneLook.parse(text.replace("{", "{\"sky\": 1,")).get("error", "")).contains("sky"):
		return "an unknown key was accepted"
	return ""


func test_the_escape_between_levels_lists_banked_salvage_by_kind_and_miners_with_no_banner() -> String:
	var lists: EndScreenLists = _lists()
	var screen: EscapeScreen = EscapeScreen.new(EscapeScreenLook.FALLBACK, lists)
	screen.show_state(true, true, 30.0, true, false, lists.escape_text(COLLECTED, 3), "",
		lists.escape_rows(COLLECTED, 3))
	var rows: EndScreenIconRows = screen.list_rows()
	if rows.row_count() != 2 or rows.heading_text(0) != "Banked" or rows.heading_text(1) != "Miners brought out":
		return "the escape panel's rows are %d, headed %s" % [rows.row_count(), rows.heading_text(0)]
	if _drawn(rows, 0) != ["component/cell_salts x1", "component/core_glass x2"]:
		return "banked by kind draws %s" % [_drawn(rows, 0)]
	if _drawn(rows, 1) != ["logbook/miners_rescued x3"]:
		return "miners draw %s" % [_drawn(rows, 1)]
	var scene: EndScreenScene = screen.scene()
	var result: String = ""
	if scene.get_parent() != screen or not scene.visible:
		result = "the escape panel stands in no room"
	elif scene.banner_kind() != EndScreenScene.BANNER_NONE or scene.banner_text() != "":
		result = "an escape between levels shows the banner '%s'" % scene.banner_text()
	screen.free()
	return result


func test_the_escape_that_wins_the_run_shows_the_won_banner() -> String:
	var lists: EndScreenLists = _lists()
	var screen: EscapeScreen = EscapeScreen.new(EscapeScreenLook.FALLBACK, lists)
	screen.show_state(true, true, 30.0, true, true, lists.escape_text(COLLECTED, 1), lists.base_prompt(true),
		lists.escape_rows(COLLECTED, 1))
	var scene: EndScreenScene = screen.scene()
	var look: Dictionary = EndScreenSceneLook.FALLBACK
	var result: String = ""
	if scene.banner_kind() != EndScreenScene.BANNER_WON or scene.banner_text() != look["won_text"]:
		result = "a won run shows the banner '%s' (%s)" % [scene.banner_text(), scene.banner_kind()]
	elif not scene.banner_color().is_equal_approx(Color(look["won_color"], 1.0)):
		result = "the won banner is %s, not the won colour" % scene.banner_color()
	elif screen.line_text() != EscapeScreenLook.FALLBACK["won_text"]:
		result = "the won line reads '%s'" % screen.line_text()
	screen.free()
	return result


func test_the_loss_that_ends_the_run_lists_kept_and_lost_and_shows_the_lost_banner() -> String:
	var lists: EndScreenLists = _lists()
	var screen: DestroyedScreen = DestroyedScreen.new(lists)
	screen.show_state(true, true, true, lists.destroyed_text(KEPT, LOST, 2), lists.base_prompt(true),
		lists.destroyed_rows(KEPT, LOST, 2))
	var rows: EndScreenIconRows = screen.list_rows()
	var result: String = ""
	if rows.row_count() != 2 or rows.heading_text(0) != "Kept from earlier escapes" \
			or rows.heading_text(1) != "Lost on this level":
		result = "the destroyed panel's rows are %d" % rows.row_count()
	elif _drawn(rows, 0) != ["component/cell_salts x4"]:
		result = "kept draws %s" % [_drawn(rows, 0)]
	elif _drawn(rows, 1) != ["component/core_glass x2", "component/scrap_alloy x1", "logbook/miners_rescued x2"]:
		result = "losses draw %s" % [_drawn(rows, 1)]
	elif screen.scene().banner_kind() != EndScreenScene.BANNER_LOST \
			or screen.scene().banner_text() != EndScreenSceneLook.FALLBACK["lost_text"]:
		result = "a lost run shows the banner '%s'" % screen.scene().banner_text()
	elif not screen.scene().banner_color().is_equal_approx(Color(EndScreenSceneLook.FALLBACK["lost_color"], 1.0)):
		result = "the lost banner is %s, not the lost colour" % screen.scene().banner_color()
	screen.free()
	return result


func test_a_loss_that_does_not_end_the_run_shows_no_banner() -> String:
	var screen: DestroyedScreen = DestroyedScreen.new(_lists())
	screen.show_state(true, true, true)
	var result: String = ""
	if screen.scene().banner_kind() != EndScreenScene.BANNER_NONE or screen.scene().banner_text() != "":
		result = "a restartable loss shows the banner '%s'" % screen.scene().banner_text()
	elif DestroyedScreen.banner_for("") != EndScreenScene.BANNER_NONE \
			or DestroyedScreen.banner_for("Press A: return to base") != EndScreenScene.BANNER_LOST:
		result = "banner_for is wrong"
	screen.free()
	return result


func test_the_room_comes_up_with_the_fade() -> String:
	var scene: EndScreenScene = EndScreenScene.new()
	scene.show_scene(EndScreenScene.BANNER_WON, 0.25)
	var result: String = ""
	for piece: MeshInstance3D in scene.pieces():
		var alpha: float = (piece.material_override as StandardMaterial3D).albedo_color.a
		if not is_equal_approx(alpha, 0.25):
			result = "%s has opacity %.2f at a quarter fade" % [piece.name, alpha]
	if result == "":
		scene.show_scene(EndScreenScene.BANNER_WON, 1.0)
		if not is_equal_approx(scene.opacity(), 1.0) or not is_equal_approx(scene.banner_color().a, 1.0):
			result = "at full fade the room is at %.2f" % scene.opacity()
	scene.free()
	return result


func test_the_escape_wiring_hands_the_room_its_fade() -> String:
	var rig: Node3D = Node3D.new()
	var wiring: EscapeEndWiring = EscapeEndWiring.new()
	wiring.attach(rig)
	var level: LevelDef = LevelSwitch.load_level(G2)
	var session: LocalSession = LocalSession.for_level(level, 0, null, LocalSession.load_tuning(LevelStart.SHIP_TUNING_PATH))
	session.sim.reactor.destroyed = true
	session.sim.reactor.meltdown_ticks_left = 30 * ReactorState.TICKS_PER_SECOND
	session.sim.ships[0].escaped = true
	for i: int in ceili(0.4 / FRAME):
		wiring.update(session, FRAME, false, Transform3D.IDENTITY, true)
	var result: String = ""
	var scene: EndScreenScene = wiring.screen.scene()
	if not is_equal_approx(scene.opacity(), wiring.sequence.fade_alpha()) or scene.opacity() >= 0.99:
		result = "mid-fade the room is at %.2f, the fade at %.2f" % [scene.opacity(), wiring.sequence.fade_alpha()]
	rig.free()
	return result


func test_the_room_lies_behind_the_board_and_the_board_behind_the_words() -> String:
	var scene: EndScreenScene = EndScreenScene.new()
	var board: float = scene.distance_of(EndScreenScene.BOARD_NAME)
	var banner: float = scene.distance_of(EndScreenScene.BANNER_NAME)
	var result: String = ""
	if board <= WORDS_M or banner <= WORDS_M:
		result = "the board (%.2f m) or banner (%.2f m) stands in front of the words" % [board, banner]
	for piece: MeshInstance3D in scene.pieces():
		var piece_name: String = piece.name
		if piece_name.begins_with(EndScreenScene.BOARD_NAME) or piece_name.begins_with(EndScreenScene.BANNER_NAME) \
				or piece_name.begins_with("Frame"):
			continue
		if piece.position.length() <= board + 0.4:
			result = "%s (%.2f m) is not well behind the board (%.2f m)" % [piece_name, piece.position.length(), board]
		var material: StandardMaterial3D = piece.material_override as StandardMaterial3D
		if not material.no_depth_test or material.render_priority != DestroyedScreen.RENDER_PRIORITY \
				or material.shading_mode != BaseMaterial3D.SHADING_MODE_UNSHADED:
			result = "%s does not draw over the fade, unshaded" % piece_name
	scene.free()
	return result
