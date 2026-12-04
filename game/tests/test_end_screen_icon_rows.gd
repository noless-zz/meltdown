extends RefCounted

## The end screens' kept, lost, banked and brought-out lists drawn as icons
## with counts under their headings (#1810, RUN-7, CRW-2, DEV-1): the rows
## from a scripted outcome, the icons each kind draws, and their sizes against
## the screen title's cap height and the look's factor.

const NAMES: Dictionary[String, String] = {"cell_salts": "Cell Salts", "core_glass": "Core Glass"}
## A level lost after earlier escapes kept 4 Cell Salts: it had picked up 2 Core
## Glass and 1 Scrap Alloy and carried 1 miner.
const KEPT: Dictionary = {"cell_salts": 4}
const LOST: Dictionary = {"core_glass": 2, "scrap_alloy": 1, "cell_salts": 0}
const EPSILON: float = 0.00001


static func _lists() -> EndScreenLists:
	return EndScreenLists.new(EndScreenListsLook.FALLBACK, NAMES, HubIcons.load_file())


func test_the_destroyed_rows_put_kept_and_lost_under_their_headings() -> String:
	var rows: Array[Dictionary] = _lists().destroyed_rows(KEPT, LOST, 1)
	var expected: Array[Dictionary] = [
		{"heading": "Kept from earlier escapes", "entries": [{"group": "component", "id": "cell_salts", "count": 4}]},
		{"heading": "Lost on this level", "entries": [
			{"group": "component", "id": "core_glass", "count": 2},
			{"group": "component", "id": "scrap_alloy", "count": 1},
			{"group": "logbook", "id": "miners_rescued", "count": 1}]},
	]
	if rows != expected:
		return "destroyed rows %s" % [rows]
	return ""


func test_the_escape_rows_put_banked_and_miners_under_their_headings() -> String:
	var rows: Array[Dictionary] = _lists().escape_rows({"core_glass": 1}, 2)
	if rows.size() != 2 or rows[0]["heading"] != "Banked" or rows[1]["heading"] != "Miners brought out":
		return "escape rows %s" % [rows]
	if rows[0]["entries"] != [{"group": "component", "id": "core_glass", "count": 1}] \
			or rows[1]["entries"] != [{"group": "logbook", "id": "miners_rescued", "count": 2}]:
		return "escape entries %s" % [rows]
	return ""


func test_a_ship_part_is_drawn_with_its_own_icon() -> String:
	var lists: EndScreenLists = _lists()
	if lists.group_of("hull") != "part_family" or lists.group_of("pulse_cannon") != "weapon" \
			or lists.group_of("cell_salts") != "component":
		return "groups %s, %s, %s" % [lists.group_of("hull"), lists.group_of("pulse_cannon"),
			lists.group_of("cell_salts")]
	return ""


func test_the_destroyed_screen_draws_icons_at_least_the_titles_cap_height_times_the_factor() -> String:
	var lists: EndScreenLists = _lists()
	var screen: DestroyedScreen = DestroyedScreen.new(lists)
	screen.show_state(true, true, true, lists.destroyed_text(KEPT, LOST, 1), "",
		lists.destroyed_rows(KEPT, LOST, 1))
	var title_cap: float = EndScreenIconRows.cap_height_m(DestroyedScreen.LINE_FONT, DestroyedScreen.PIXEL_SIZE)
	var result: String = _check_rows(screen.list_rows(), title_cap, DestroyedScreen.PIXEL_SIZE,
		["Kept from earlier escapes", "Lost on this level"],
		[["component/cell_salts"], ["component/core_glass", "component/scrap_alloy", "logbook/miners_rescued"]],
		[["4"], ["2", "1", "1"]])
	screen.free()
	return result


func test_the_escape_screen_draws_icons_at_least_the_titles_cap_height_times_the_factor() -> String:
	var lists: EndScreenLists = _lists()
	var look: Dictionary = EscapeScreenLook.FALLBACK
	var screen: EscapeScreen = EscapeScreen.new(look, lists)
	screen.show_state(true, true, 30.0, true, false, lists.escape_text({"cell_salts": 3}, 2), "",
		lists.escape_rows({"cell_salts": 3}, 2))
	var title_cap: float = EndScreenIconRows.cap_height_m(look["line_font_size"], look["pixel_size"])
	var result: String = _check_rows(screen.list_rows(), title_cap, look["pixel_size"],
		["Banked", "Miners brought out"], [["component/cell_salts"], ["logbook/miners_rescued"]], [["3"], ["2"]])
	screen.free()
	return result


func test_the_icons_are_larger_than_the_old_lines() -> String:
	# The owner's complaint (#1547): the lines were drawn at the lists' 40 px.
	var old_cap: float = EndScreenIconRows.cap_height_m(EndScreenListsLook.FALLBACK["font_size"],
		DestroyedScreen.PIXEL_SIZE)
	var rows: EndScreenIconRows = _lists().make_rows(Vector3.ZERO,
		EndScreenIconRows.cap_height_m(DestroyedScreen.LINE_FONT, DestroyedScreen.PIXEL_SIZE), DestroyedScreen.PIXEL_SIZE)
	var icon: float = rows.count_height_m
	rows.free()
	if icon < old_cap * 1.5:
		return "icons %.4f m against the old lines' cap height %.4f m" % [icon, old_cap]
	return ""


func test_an_empty_row_says_none_and_rows_go_away_outside_a_run() -> String:
	var lists: EndScreenLists = _lists()
	var screen: DestroyedScreen = DestroyedScreen.new(lists)
	screen.show_state(true, true, false, lists.destroyed_text({}, {}, 0), "", lists.destroyed_rows({}, {}, 0))
	var rows: EndScreenIconRows = screen.list_rows()
	var result: String = ""
	var none: Label3D = rows.get_node_or_null(EndScreenIconRows.NONE_NAME) as Label3D
	if rows.row_count() != 2 or none == null or none.text != "nothing" or rows.icons_in(1).size() != 1:
		result = "an empty kept row drew %d rows, none label %s" % [rows.row_count(), none]
	screen.show_state(true, true, false)
	if result == "" and (rows.row_count() != 0 or rows.get_child_count() != 0):
		result = "outside a run %d rows and %d nodes stay" % [rows.row_count(), rows.get_child_count()]
	screen.free()
	return result


func test_the_rows_draw_over_the_fade() -> String:
	var lists: EndScreenLists = _lists()
	var screen: DestroyedScreen = DestroyedScreen.new(lists)
	screen.show_state(true, true, true, "x", "", lists.destroyed_rows(KEPT, LOST, 1))
	var rows: EndScreenIconRows = screen.list_rows()
	var result: String = ""
	for icon: HubIcon in rows.icons_in(1):
		for child: Node in icon.get_children():
			var material: StandardMaterial3D = (child as MeshInstance3D).material_override as StandardMaterial3D
			if not material.no_depth_test or material.render_priority != DestroyedScreen.RENDER_PRIORITY \
					or material.transparency != BaseMaterial3D.TRANSPARENCY_ALPHA:
				result = "icon part %s would hide behind the fade" % child.name
	for label: Label3D in rows.counts_in(1):
		if not label.no_depth_test or label.render_priority != DestroyedScreen.RENDER_PRIORITY:
			result = "count %s would hide behind the fade" % label.name
	# The hub's own icons keep their plain materials (`HubIcon` shares them).
	var hub: HubIcon = HubIcon.new(lists.icons.icon("component", "core_glass"), 0.03)
	if ((hub.get_child(0) as MeshInstance3D).material_override as StandardMaterial3D).no_depth_test:
		result = "the hub's icons now draw through walls"
	hub.free()
	screen.free()
	return result


func _check_rows(rows: EndScreenIconRows, title_cap: float, pixel_size: float, headings: Array[String],
		keys: Array, counts: Array) -> String:
	var wanted: float = title_cap * float(EndScreenListsLook.FALLBACK["icon_cap_factor"])
	if rows.row_count() != headings.size():
		return "%d rows, not %d" % [rows.row_count(), headings.size()]
	var last_bottom: float = INF
	for row: int in headings.size():
		if rows.heading_text(row) != headings[row]:
			return "row %d heading '%s'" % [row, rows.heading_text(row)]
		if rows.icon_keys(row) != Array(keys[row], TYPE_STRING, "", null):
			return "row %d icons %s" % [row, rows.icon_keys(row)]
		var heading_y: float = rows.heading_in(row).position.y
		if heading_y >= last_bottom:
			return "row %d's heading overlaps the row above" % row
		var shown: Array[String] = []
		for i: int in rows.icons_in(row).size():
			var icon: HubIcon = rows.icons_in(row)[i]
			var count: Label3D = rows.counts_in(row)[i]
			shown.append(count.text)
			if icon.size_m < wanted - EPSILON:
				return "row %d icon %d is %.4f m, under %.4f m" % [row, i, icon.size_m, wanted]
			if EndScreenIconRows.cap_height_m(count.font_size, pixel_size) < wanted - EPSILON:
				return "row %d count %d is under %.4f m" % [row, i, wanted]
			if icon.position.y >= heading_y:
				return "row %d icon %d is not under its heading" % [row, i]
			if count.position.x <= icon.position.x + icon.size_m * 0.5 - EPSILON:
				return "row %d count %d overlaps its icon" % [row, i]
			if i > 0 and icon.position.x - icon.size_m * 0.5 <= rows.counts_in(row)[i - 1].position.x:
				return "row %d icon %d overlaps the count before it" % [row, i]
			last_bottom = icon.position.y - icon.size_m * 0.5
		if shown != Array(counts[row], TYPE_STRING, "", null):
			return "row %d counts %s" % [row, shown]
	return ""
