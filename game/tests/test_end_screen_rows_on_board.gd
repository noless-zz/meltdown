extends RefCounted

## Every row of a co-op escape stands on the end screen's board (#3078, RUN-7,
## COOP-5, CMF-8), for 1 to 4 pilots with and without earlier escapes, with the
## longest headings and the largest counts the data files allow. What is drawn is
## measured as seen from the eye, against the board and against 20 degrees down
## (`AcceptanceRowsOnBoard`).
## Screens of two rows, all that solo has, keep the places they had.

const KEPT: Array[EndScreenLists.Kept] = [EndScreenLists.Kept.LEFT_OUT, EndScreenLists.Kept.EARLIER,
	EndScreenLists.Kept.SINCE_LAUNCH]


func test_every_row_stands_on_the_board_for_one_to_four_pilots() -> String:
	for pilots: int in range(1, 5):
		for kept: EndScreenLists.Kept in KEPT:
			var screen: EscapeScreen = _escape(_rows(pilots, kept, true))
			var problem: String = AcceptanceRowsOnBoard.problem(screen.list_rows(), screen.scene())
			screen.free()
			if problem != "":
				return "%d pilots, kept %s: %s" % [pilots, EndScreenLists.Kept.find_key(kept), problem]
	return ""


## The lost screen of a run flown on, on the level launched on and after it, while the
## team flies and once every ship is lost (#3237): one row or two.
func test_the_lost_screens_of_a_run_flown_on_stand_on_the_board() -> String:
	var lists: EndScreenLists = EndScreenLists.load_shipped()
	var kept: Dictionary = _haul(most_of_a_kind() * (_cap() - 1))
	var haul: Dictionary = _haul(most_of_a_kind())
	for which: EndScreenLists.Kept in KEPT:
		for rows: Array[Dictionary] in [lists.waiting_rows(kept, haul, which),
				lists.destroyed_rows(kept, haul, _miners(), which)] as Array[Array]:
			var screen: DestroyedScreen = DestroyedScreen.new(lists)
			screen.show_state(true, true, true, "x", "", rows)
			var problem: String = AcceptanceRowsOnBoard.problem(screen.list_rows(), screen.scene())
			screen.free()
			if problem != "":
				return "kept %s: %s" % [EndScreenLists.Kept.find_key(which), problem]
	return ""


## Empty hauls draw a word in place of icons; it stays on the board too.
func test_rows_with_nothing_in_them_stand_on_the_board() -> String:
	var screen: EscapeScreen = _escape(_rows(4, EndScreenLists.Kept.EARLIER, false))
	var problem: String = AcceptanceRowsOnBoard.problem(screen.list_rows(), screen.scene())
	screen.free()
	return problem


func test_no_letter_is_smaller_than_the_headings() -> String:
	var screen: EscapeScreen = _escape(_rows(4, EndScreenLists.Kept.EARLIER, true))
	var rows: EndScreenIconRows = screen.list_rows()
	var least: int = roundi(float(EndScreenListsLook.load_file()["font_size"]))
	var problem: String = "" if rows.is_table() else "six rows are stacked"
	for child: Node in rows.get_children():
		if child is Label3D and (child as Label3D).font_size < least:
			problem = "%s is drawn at %d, the headings at %d" % [child.name, (child as Label3D).font_size, least]
	screen.free()
	return problem


## With fewer rows there is room, and the icons are larger.
func test_fewer_rows_have_larger_icons() -> String:
	var sizes: Array[float] = []
	for pilots: int in [4, 2] as Array[int]:
		var screen: EscapeScreen = _escape(_rows(pilots, EndScreenLists.Kept.LEFT_OUT, false))
		sizes.append(screen.list_rows().icon_size_m)
		screen.free()
	return "" if sizes[1] > sizes[0] else "icons of %.4f m in 3 rows, %.4f m in 5" % [sizes[1], sizes[0]]


## The places as they were before #3078: headings centred over centred icons.
func test_two_rows_stay_stacked_as_in_solo() -> String:
	var lists: EndScreenLists = EndScreenLists.load_shipped()
	var escape: EscapeScreen = _escape(lists.escape_rows({"cell_salts": 3}, 2, 1))
	var lost: DestroyedScreen = DestroyedScreen.new(lists)
	lost.show_state(true, true, true, "x", "", lists.destroyed_rows({}, {"cell_salts": 3}, 2))
	var problem: String = ""
	for rows: EndScreenIconRows in [escape.list_rows(), lost.list_rows()] as Array[EndScreenIconRows]:
		var second: Vector3 = rows.heading_in(1).position
		if rows.is_table() or rows.heading_in(0).position != Vector3.ZERO or not is_zero_approx(second.x):
			problem = "two rows are no longer stacked"
		elif absf(second.y + 0.1568) > 0.0005 or absf(rows.icon_size_m - 0.0768) > 0.0005:
			problem = "the second row is at %.4f m with icons of %.4f m" % [second.y, rows.icon_size_m]
	escape.free()
	lost.free()
	return problem


## The rows go back to their full size when a shorter list follows a long one.
func test_a_short_list_after_a_long_one_is_full_size() -> String:
	var screen: EscapeScreen = _escape(_rows(4, EndScreenLists.Kept.EARLIER, true))
	var small: float = screen.list_rows().icon_size_m
	screen.show_state(true, true, 30.0, true, false, "x", "", _rows(1, EndScreenLists.Kept.LEFT_OUT, true))
	var large: float = screen.list_rows().icon_size_m
	screen.free()
	return "" if large > small * 1.5 else "icons of %.4f m after icons of %.4f m" % [large, small]


## The escape screen's rows as `EscapeEndWiring` hands them for `pilots` ships.
static func _rows(pilots: int, kept: EndScreenLists.Kept, full: bool) -> Array[Dictionary]:
	var lists: EndScreenLists = EndScreenLists.load_shipped()
	var most: int = most_of_a_kind()
	var haul: Dictionary = _haul(most) if full else {}
	var rank: int = CrewRanks.shipped().for_level(_cap()) if full else 0
	var rows: Array[Dictionary] = []
	if pilots == 1:
		rows = lists.escape_rows(haul, _miners() if full else 0, rank)
	else:
		var taken: Array[Dictionary] = []
		var miners: Array[int] = []
		for ship: int in pilots:
			taken.append(haul)
			miners.append(_miners() if full else 0)
		# Ship 0 is the reader, so the other headings carry the largest numbers.
		rows = lists.pilot_rows(haul, taken, miners, 0, rank)
	if kept != EndScreenLists.Kept.LEFT_OUT:
		rows.append(lists.kept_row(_haul(most * (_cap() - 1)) if full else {}, kept))
	return rows


static func _escape(rows: Array[Dictionary]) -> EscapeScreen:
	var screen: EscapeScreen = EscapeScreen.new(EscapeScreenLook.load_file(), EndScreenLists.load_shipped())
	screen.show_state(true, true, 30.0, true, false, "x", "", rows)
	return screen


## `count` of every kind that is banked; a repair kind is used up when taken.
static func _haul(count: int) -> Dictionary:
	var haul: Dictionary = {}
	for file: String in DirAccess.get_files_at("res://data/components"):
		var data: Dictionary = _json("res://data/components/" + file)
		if data.has("id") and not data.has("repair_amount"):
			haul[data["id"]] = count
	return haul


## The most one level can give of one kind: the largest number of robots, in the
## shaft and for the team that has the most, each dropping the largest heap.
static func most_of_a_kind() -> int:
	var heap: int = 0
	for file: String in DirAccess.get_files_at("res://data/robots"):
		for drop: Dictionary in _json("res://data/robots/" + file)["components"]:
			heap = maxi(heap, int(drop["count"][1]))
	var shaft: float = 1.0
	for kind: Dictionary in _json("res://data/run/shafts.json")["shafts"]:
		shaft = maxf(shaft, float(kind["risk"]["robot_count"]))
	var team: float = float((_json("res://data/run/coop.json")["robot_count"] as Array).max())
	return ceili(float(_json("res://data/gen/robots.json")["max_per_level"]) * shaft * team) * heap


static func _miners() -> int:
	return int(_json("res://data/gen/miners.json")["count"][1])


static func _cap() -> int:
	return int(_json("res://data/run/run.json")["cap"])


static func _json(path: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(path))
