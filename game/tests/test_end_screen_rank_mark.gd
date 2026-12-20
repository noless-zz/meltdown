extends RefCounted

## The rank of the miners an escape brought out, beside their count (#2729,
## CRW-4, CRW-1, SLV-3, ARC-4): the rank shown is the one the escape saves with
## them, at every band of the ranks file and of a changed one; the mark is the
## tavern's, stays in its row, and is only there for miners who were saved.

const RANK_CHECK: GDScript = preload("res://acceptance/checks/end_summary_rank_check.gd")
const CROWD_FILE: String = "res://view/hub_tavern_crowd.json"
const LONG_RUN: String = "{\"first_levels\": 8, \"cap\": 8, \"curve\": \"plus_one\", \"seed_salt\": 2654435769}"
const RUN_SEED: int = 12345
## The most miners a co-op escape message can carry (`CoopResults`).
const MOST_MINERS: int = 255
const EPSILON: float = 0.00001


func _lists(crowd: HubTavernCrowdSpec = null) -> EndScreenLists:
	return EndScreenLists.new(EndScreenListsLook.FALLBACK, {}, HubIcons.load_file(), crowd)


func _ranks(from_levels: Array[int]) -> CrewRanks:
	var entries: Array[Dictionary] = []
	for i: int in from_levels.size():
		entries.append({"rank": i + 1, "from_level": from_levels[i], "benefit_percent": 100 + 10 * i, "share": 1})
	return CrewRanks.parse_json(JSON.stringify({"ranks": entries}))


## An escape screen between levels showing `miners` of `rank`.
func _screen(lists: EndScreenLists, miners: int, rank: int) -> EscapeScreen:
	var screen: EscapeScreen = EscapeScreen.new(EscapeScreenLook.FALLBACK, lists)
	screen.show_state(true, true, 30.0, true, false, "x", "", lists.escape_rows({"cell_salts": 2}, miners, rank))
	return screen


func test_the_rank_shown_is_the_one_the_escape_saves() -> String:
	var known: CrewRanks = CrewRanks.shipped()
	var problem: String = ""
	for bands: CrewRanks in [known, _ranks([1, 2, 4]), _ranks([1, 8])] as Array[CrewRanks]:
		if bands.error != "":
			return "the test's ranks were refused: %s" % bands.error
		# The escape and the screen both read the shipped file's ranks.
		CrewRanks._shipped = bands
		if problem == "":
			problem = _shown_and_saved(bands)
	CrewRanks._shipped = known
	return problem


## Escapes every level of an eight-level run with two miners and compares, level by level.
func _shown_and_saved(bands: CrewRanks) -> String:
	var run: RunWiring = RunWiring.new(RUN_SEED, null, func() -> int: return 77, LONG_RUN, false)
	if run.state == null or run.state.plan.level_count() != 8:
		return "the test's run has no eight levels"
	var wiring: EscapeEndWiring = EscapeEndWiring.new()
	wiring.run = run
	var seen: Dictionary[int, bool] = {}
	for level: int in 8:
		var rows: Array[Dictionary] = wiring.lists.escape_rows({}, 2, EscapeEndWiring.rescue_rank(run.state.level_index))
		var shown: int = rows[1]["entries"][0].get(EndScreenLists.RANK, 0)
		var profile: Profile = Profile.new()
		var banked: RunEscapeBank = RunEscapeBank.bank(run.state, {}, run.state.level_index, 2, profile, null,
			run.roles, RunStatsRecorder.new())
		if banked.crew_error != "" or profile.crew.size() != 2:
			return "level %d: %d joined, '%s'" % [level + 1, profile.crew.size(), banked.crew_error]
		for member: Dictionary in profile.crew:
			if member[Profile.CREW_RANK] != shown:
				return "level %d shows rank %d and saves %s" % [level + 1, shown, member]
		seen[shown] = true
		run.state.level_index += 1
	return "" if seen.size() == bands.count() else "ranks %s were seen of %d" % [seen.keys(), bands.count()]


func test_the_wiring_marks_the_flown_levels_rank_in_a_run_and_a_coop_run() -> String:
	var wiring: EscapeEndWiring = EscapeEndWiring.new()
	wiring.run = RunWiring.new(RUN_SEED, null, func() -> int: return 77, LONG_RUN, false)
	wiring.run.state.level_index = 2
	wiring.coop_run = CoopRun.new(RUN_SEED, false)
	var session: LocalSession = LocalSession.for_level(LevelSwitch.load_level("res://data/levels/g2_level.json"), 0, null,
		LocalSession.load_tuning(LevelStart.SHIP_TUNING_PATH))
	if wiring.banked_rows(session)[1]["entries"][0].has(EndScreenLists.RANK):
		return "an escape with no miners has a rank"
	var rescue: MinerRescue = MinerRescue.new()
	rescue.rescued = 1
	session.sim.rescue = rescue
	for coop: bool in [false, true]:
		wiring.in_coop = coop
		var entry: Dictionary = wiring.banked_rows(session)[1]["entries"][0]
		var wanted: int = CrewRanks.shipped().for_level(1 if coop else 3)
		if entry["count"] != 1 or entry.get(EndScreenLists.RANK, 0) != wanted:
			return "in %s the miners' entry is %s, rank %d expected" % ["co-op" if coop else "a solo run", entry, wanted]
	return ""


func test_the_mark_has_the_ranks_bars_in_the_taverns_colour_inside_its_row() -> String:
	var lists: EndScreenLists = _lists()
	var problem: String = ""
	for rank: int in range(1, CrewRanks.shipped().count() + 1):
		for miners: int in [1, MOST_MINERS]:
			var screen: EscapeScreen = _screen(lists, miners, rank)
			if problem == "":
				problem = _mark_problem(screen, lists.crowd, rank)
			screen.free()
	return problem


func _mark_problem(screen: EscapeScreen, crowd: HubTavernCrowdSpec, rank: int) -> String:
	var rows: EndScreenIconRows = screen.list_rows()
	if not rows.rank_marks_in(0).is_empty() or rows.rank_marks_in(1).size() != 1:
		return "rank %d is not marked once, beside the miners" % rank
	var mark: EndScreenRankMark = rows.rank_marks_in(1)[0]
	if mark.bar_count() != rank:
		return "rank %d shows %d bars" % [rank, mark.bar_count()]
	for color: Color in mark.bar_colors():
		if color != crowd.ranks.colours[rank - 1]:
			return "rank %d has a bar of %s" % [rank, color]
	var icon: HubIcon = rows.icons_in(1)[0]
	var count: Label3D = rows.counts_in(1)[0]
	var digits_end: float = count.position.x \
		+ count.text.length() * count.font_size * count.pixel_size * EndScreenIconRows.DIGIT_RATIO
	var row: Rect2 = Rect2(-10.0, icon.position.y - icon.size_m * 0.5, 20.0, icon.size_m).grow(EPSILON)
	var under: Rect2 = row
	var under_offset: float = -1.0
	var edge: Rect2 = Rect2()
	for child: Node in mark.get_children():
		var piece: MeshInstance3D = child as MeshInstance3D
		var size: Vector2 = (piece.mesh as QuadMesh).size
		var at: Vector3 = mark.position + piece.position
		var box: Rect2 = Rect2(Vector2(at.x, at.y) - size * 0.5, size)
		if not under.grow(EPSILON).encloses(box) or piece.sorting_offset <= under_offset:
			return "rank %d: %s is off the piece under it or may draw behind it" % [rank, piece.name]
		if piece.name == EndScreenRankMark.EDGE_NAME:
			edge = box
		if not String(piece.name).begins_with(EndScreenRankMark.BAR_NAME):
			under = box
			under_offset = piece.sorting_offset
		var material: StandardMaterial3D = piece.material_override as StandardMaterial3D
		if not material.no_depth_test or material.render_priority != DestroyedScreen.RENDER_PRIORITY:
			return "rank %d: %s would hide behind the fade" % [rank, piece.name]
		if not row.encloses(box) or box.position.x <= digits_end:
			return "rank %d: %s at %s leaves its row %s or touches the count ending at %.3f" % [rank, piece.name, box,
				row, digits_end]
	# The whole row stays centred on the board and inside it.
	var board: Vector2 = EndScreenSceneLook.FALLBACK["board_size_m"]
	var left: float = icon.position.x - icon.size_m * 0.5
	if absf(left + edge.end.x) > 0.001 or edge.end.x >= board.x * 0.5:
		return "rank %d: the row runs from %.3f to %.3f on a board %.2f m wide" % [rank, left, edge.end.x, board.x]
	return ""


func test_the_bars_stand_as_they_do_to_someone_facing_the_miner() -> String:
	var mark: EndScreenRankMark = EndScreenRankMark.new(2, 0.08, HubTavernCrowdSpec.load_shipped())
	var first: Node3D = mark.get_node("%s1" % EndScreenRankMark.BAR_NAME) as Node3D
	var second: Node3D = mark.get_node("%s2" % EndScreenRankMark.BAR_NAME) as Node3D
	var result: String = "" if first.position.x > second.position.x else "the bars are mirrored"
	mark.free()
	return result


func test_a_changed_look_is_followed() -> String:
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CROWD_FILE))
	raw["ranks"]["colours"] = [[0.1, 0.2, 0.3], [0.5, 0.25, 0.75]]
	raw["ranks"]["bars"] = (raw["ranks"]["bars"] as Array).slice(0, 2)
	raw["ranks"]["plate"]["size_m"] = [0.16, 0.3, 0.06]
	var lists: EndScreenLists = _lists(HubTavernCrowdSpec.parse(JSON.stringify(raw)))
	if lists.crowd.error != "":
		return "the changed look was refused: %s" % lists.crowd.error
	var screen: EscapeScreen = _screen(lists, MOST_MINERS, 2)
	var problem: String = _mark_problem(screen, lists.crowd, 2)
	screen.free()
	return problem


func test_no_miners_or_a_lost_ship_show_no_mark() -> String:
	var lists: EndScreenLists = _lists()
	var escape: EscapeScreen = _screen(lists, 0, 3)
	var destroyed: DestroyedScreen = DestroyedScreen.new(lists)
	destroyed.show_state(true, true, true, "x", "", lists.destroyed_rows({"cell_salts": 2}, {}, 2))
	var problem: String = ""
	for rows: EndScreenIconRows in [escape.list_rows(), destroyed.list_rows()] as Array[EndScreenIconRows]:
		for row: int in rows.row_count():
			if not rows.rank_marks_in(row).is_empty():
				problem = "row \"%s\" has a rank mark" % rows.heading_text(row)
	escape.free()
	destroyed.free()
	return problem


## Without a ranks file, or the tavern's look, the row is the one before #2729.
func test_an_unreadable_file_leaves_the_count_alone() -> String:
	var lists: EndScreenLists = _lists()
	var unread: int = EscapeEndWiring.rescue_rank(6, CrewRanks.parse_json("not json"))
	var plain: Array[Dictionary] = [{"group": "logbook", "id": "miners_rescued", "count": 2}]
	if unread != 0 or lists.escape_rows({}, 2, unread)[1]["entries"] != plain:
		return "without a ranks file the rank is %d and the row %s" % [unread, lists.escape_rows({}, 2, unread)[1]]
	var bare: EndScreenLists = _lists(HubTavernCrowdSpec.parse("{}"))
	var screen: EscapeScreen = _screen(bare, 2, 3)
	var rows: EndScreenIconRows = screen.list_rows()
	var problem: String = ""
	if not rows.rank_marks_in(1).is_empty() or rows.counts_in(1)[0].text != "2":
		problem = "without the tavern's look the row draws %d marks" % rows.rank_marks_in(1).size()
	screen.free()
	return problem


func test_the_acceptance_check_names_what_is_wrong() -> String:
	var lists: EndScreenLists = _lists()
	var marked: EscapeScreen = _screen(lists, 1, 2)
	var plain: EscapeScreen = _screen(lists, 1, 0)
	var other: EndScreenLists = _lists()
	other.crowd.ranks.colours[1] = Color.BLACK
	var found: Array[String] = [
		RANK_CHECK.judge_rows(marked.list_rows(), 2, lists.crowd),
		RANK_CHECK.judge_rows(marked.list_rows(), 3, lists.crowd),
		RANK_CHECK.judge_rows(plain.list_rows(), 2, lists.crowd),
		RANK_CHECK.judge_rows(marked.list_rows(), 2, other.crowd),
	]
	marked.free()
	plain.free()
	if found[0] != "" or not found[1].contains("2 bars") or not found[2].contains("0 rank marks") \
			or not found[3].contains("the tavern's"):
		return "the check found %s" % [found]
	return ""


func test_the_end_summary_step_judges_the_mark() -> String:
	for suite: AcceptanceSuite in AcceptanceSuite.load_named("m6"):
		for step: AcceptanceStep in suite.steps:
			if step.id == "end_summary":
				return "" if step.checks.has(RANK_CHECK.CHECK) else "end_summary checks %s" % [step.checks]
	return "the m6 suite has no end_summary step"
