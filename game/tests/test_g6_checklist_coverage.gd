extends RefCounted

## The G6 checklist holds the owner's whole headset session (#2226, part 1 of
## #2214; DEV-6, DEV-7, ARC-4). `OPEN_CHECKS` is every headset check still open
## for G6, by source: an item of the Planner's "headset checks" comments on gate
## #1304 (3 to 10 Dec, the 1 Dec check for #1645, the 4 Dec evening shaping, and
## those of 17 and 18 Dec that #2646 names), a check in #2712's tables, #2828's or
## #2869's list, or an open `playtest` parent whose parts have merged. Each maps to the
## step id that covers it, or to "dropped: <reason>". The same table is in the
## pull request body.

const NameCheck := preload("res://tests/name_check.gd")
const PATH: String = "res://data/checklists/g6.json"
const DROPPED: String = "dropped: "

const OPEN_CHECKS: Dictionary[String, String] = {
	"#1304 1 Dec: #1645 wall centres, edge strips kept, veins like rock": "mine_walls",
	"#1304 3 Dec: #1717 preset 1 vertical tunnel, see and shoot above and below": "steep_tunnel_sight",
	"#1304 3 Dec: #1757 moving round the base on preset 1 and a higher preset": "base_moving",
	"#1304 3 Dec: #1757 selecting at the Workbench holds still": "workbench_select_still",
	"#1304 3 Dec: #1757 the ship at the base reads as the ship you fly": "base_ship",
	"#1304 3 Dec: #1757 each rescued miner seen in the tavern": "tavern_miners",
	"#1304 4 Dec: #1725 push a skin pack from the PC": "skin_pack_switch",
	"#1304 4 Dec: #1726 dev menu lists the pack, switches all at once, restart keeps it": "skin_pack_switch",
	"#1304 4 Dec: #1727 make_skin seam check (0.06) a first guess": "skin_pack_switch",
	"#1304 4 Dec: #1777 hold B and A in a shaft (seed 57) to see up and down": "steep_tunnel_sight",
	"#1304 4 Dec: #1778 headlight swings with travel": "steep_tunnel_sight",
	"#1304 4 Dec: #1768 look-aim along a vertical tunnel; taller cone on presets 2 to 4": "steep_look_aim",
	"#1304 4 Dec: #1767 room reads as a base: bench, billboard, doorway, tavern": "base_room_layout",
	"#1304 4 Dec: #1769 each miner a person, a full tavern a crowd": "tavern_miners",
	"#1304 4 Dec: #1771 point then A holds still, one flick one page, Locker pointing": "workbench_select_still",
	"#1304 4 Dec: #1744 card panel and Now: / Default: read clearly": "workbench_costs",
	"#1304 4 Dec: #1547 Launch asks once when a run waits, double A resumes": "launch_resume",
	"#1304 4 Dec: #1602 Y switches the headlight, label clear of boost": "headlight_switch",
	"#1304 4 Dec: #1611 haptics for primaries, secondaries and the alarm": "haptics",
	"#1304 4 Dec: #1623 sound moves between the ears as you turn": "sound_cues",
	"#1304 4 Dec: #1697 drops differ between levels": "drops_vary",
	"#1304 4 Dec evening: #1826 docking scene on arrival": "base_arrival",
	"#1304 4 Dec evening: #1849 / #1859 gate lip closed and solid": "gate_lips",
	"#1304 4 Dec evening: #1852 controller labels back from the menu": "controller_labels",
	"#1304 7 Dec: #1837 / #1920 first mine picked at the hangar door": "hangar_door_shafts",
	"#1304 7 Dec: #1776 fitting on the ship's slot marks": "fitting_on_ship",
	"#1304 7 Dec: #1905 hull skin panel lines with wiki_built": "skin_ship_hull",
	"#1304 7 Dec: #1607 speed-change vignette on preset 1": "vignette_speed",
	"#1304 7 Dec: #1918 rolled primaries fire faster or wider":
		DROPPED + "M4b loot (#1886), after G6; the roll itself is seen on drop_compare",
	"#1304 7 Dec: #1863 no stutter opening a station": "station_opening",
	"#1304 7 Dec: device run only, #1878 #1891 #1890 #1911 #1837": "device_run",
	"#1304 7 Dec: #1866 Windows skin workbench": DROPPED + "not on the gate (Planner, 7 Dec); a PC tool",
	"#1304 8 Dec: #1956 / #1957 / #1958 exit iris in a wall, shut until the reactor dies": "exit_iris",
	"#1304 8 Dec: #1919 drop compare pop-up readable and placed right": "drop_compare",
	"#1304 8 Dec: #1954 home base walls readable": DROPPED + "passed by the owner on 7 Dec",
	"#1304 8 Dec: #1954 home base floor points to the hangar door": "skin_base",
	"#1304 8 Dec: #1955 mine walls read correctly every way": "skin_mine_walls",
	"#1304 8 Dec: #1935 view_not_flat and view_not_magnified worth their name": "device_run",
	"#1304 8 Dec: #1953 / #1937 frame runs asked for on #1865":
		DROPPED + "#1865 is after G6 (owner, 12 Dec)",
	"#1304 9 Dec: #1959 carrier dig between levels": "carrier_dig",
	"#1304 9 Dec: #1984 robot skins": "skin_robots",
	"#1304 9 Dec: #1985 reactor skin": "skin_reactor_exit",
	"#1304 9 Dec: #1986 guns and shots skins": "skin_guns_pickups",
	"#1304 9 Dec: #1987 pickup skins": "skin_guns_pickups",
	"#1304 9 Dec: #1988 hazard skins, also on preset 1": "skin_miners_hazards",
	"#1304 9 Dec: #1996 map opens as a scan": "map_open",
	"#1304 9 Dec: #1997 map draw-in": "map_open",
	"#1304 9 Dec: #1998 map shimmer on presets 3 and 4": "map_shimmer",
	"#1304 9 Dec: #1993 no stutter after a Workbench build": "station_opening",
	"#1304 9 Dec: #1894 lips solid: shots stop, ship pushed off": "gate_lips",
	"#1304 10 Dec: #1989 exit iris skin": "skin_reactor_exit",
	"#1304 10 Dec: #2012 fitted guns at the base skin": "skin_base",
	"#1304 10 Dec: #1952 lips with debris in a meltdown": "meltdown_lips",
	"#1304 10 Dec: #1990 miners skin": "skin_miners_hazards",
	"#1304 10 Dec: #1990 crew skin": "skin_base",
	"#1304 10 Dec: #1991 base props skin": "skin_base",
	"#1304 10 Dec: #1980 dark frame between levels on preset 1": "level_change_dark",
	"#1304 10 Dec: #2032 map draw-in without a hitch": "map_open",
	"#1304 10 Dec: #2026 cockpit skin, the roof call, frame rate": "skin_cockpit",
	"#1304 10 Dec: #2028 device_acceptance.ps1 under PowerShell 5.1": "device_run",
	"#1304 owed: complete m1 to m6 device run": "device_run",
	"#1304 owed: suspend, quit and resume": "suspend_resume",
	"#1304 owed: Return to base counts as a lost ship": "return_to_base",
	"#1304 gate: VR-sensitive tester on preset 1":
		DROPPED + "waived for G6 by the owner (12 Dec 19:55); still owed after the gate",
	"#1717 steep tunnels flown by sight on preset 1": "steep_tunnel_sight",
	"#1640 collect, craft and fire a secondary (collect and fire)": "secondary_pickup_fire",
	"#1640 collect, craft and fire a secondary (craft and fit)": "secondary_craft_fit",
	"#1543 part 1 secondary weapons in play": "secondary_pickup_fire",
	"#1543 part 2 audit of every Must": DROPPED + "posted on #1304 on 29 Nov (PR #1624); not a headset check",
	"#1653 console readable on presets 3 and 4": "console_gauges",
	"#1641 one station template and item card": "station_cards",
	"#1539 pictures big, text small at the base": "station_cards",
	"#1757 room layout, Logbook billboard and tavern": "base_room_layout",
	"#1946 exit iris in a wall, shut until the objective": "exit_iris",
	"#1304 17 Dec: #2545 / #2544 arriving reads as docking, with no blip": "base_arrival",
	"#1304 17 Dec: #2538 walk round the whole base and the ship": "base_room_layout",
	"#1304 17 Dec: #2535 / #2536 / #2537 huge hall, far miners, nobody crowds the seat": "tavern_miners",
	"#1304 17 Dec: #2528 enter with A or right trigger, leave with B or left": "station_opening",
	"#1304 17 Dec: #2539 miners' jobs by uniform and badge": "station_cards",
	"#1304 17 Dec: #2531 / #2532 far-side and middle marks on the ship": "fitting_on_ship",
	"#1304 17 Dec: #2565 landing gear and real gun models": "base_ship",
	"#1304 17 Dec: #2542 / #2543 the dig ends, one story for leaving a level": "carrier_dig",
	"#1304 17 Dec: #2540 the ALARM plate explains the chime": "alarm",
	"#1304 18 Dec: #2566 each shaft's cost and gain clear from its lines": "shaft_choice",
	"#1304 18 Dec: #2589 the Logbook billboard reads from the seat": "station_opening",
	"#1304 18 Dec: #2548 a spoken remark during a run": "remark",
	"#1304 18 Dec: #1614 dynamic resolution softens, never zooms": "render_scale",
	"#2712: #2368 places told apart by colour": "mine_places",
	"#2712: #2368 rings show a tunnel's run": "mine_places",
	"#2712: #2368 the mine still feels dark": "mine_places",
	"#2712: #2656 moving shaft pictures help, do not distract from the lines, still on preset 1": "shaft_cards",
	"#2712: #2648 heading and roll read at a glance from the ship marker": "map_place",
	"#2712: #2661 with a pack on, rock outcrops and girders told apart": "skin_mine_walls",
	"#2712: #2658 with a pack on, the hangar behind the exit iris is the base's ship": "skin_same_ship",
	"#2712: #2659 with a pack on, the dig, the dock and the end screens are the base's ship": "skin_same_ship",
	"#2712: #2546 the hangar door's Random card": "hangar_door_random",
	"#2712: #2563 a robot's drop bursts out, settles apart, none in rock": "drop_burst",
	"#2712: #2530 the Crew station's sign is found and says what is there": "crew_station_sign",
	"#2712: #2681 pillars one piece, meeting the rim cleanly, on presets 1 and 2": "cockpit",
	"#2712: #2621 a wall at the glass is darker and still reads as a wall": "wall_at_glass",
	"#2712: #2724 the pointed shaft card reads cleanly, its name on one line": "shaft_cards",
	"#2712: #2751 the hall lived in, not packed, ranks read walking through": "tavern_hall",
	"#2712: #2730 the first flight test's dark tunnel shows its walls and its run": "test_tunnel",
	"#2712: #2725 with a pack on, launching looks like leaving the same ship": "skin_same_ship",
	"#2712: #2771 the five packs in the build, each by name": "skin_packs_built_in",
	"#2712: #2771 high_vis and calm at speed in a tunnel": "skin_packs_speed",
	"#2712: #2758 / #734 foveation level 1, then 3 dynamic, a minute each, no flat colour": "foveation",
	"#2828: #2820 every shaft card line reads from the seat, the widest one's far end too": "shaft_choice",
	"#2828: #2815 a pack switched in a mine: no freeze, \"(loading)\", old look until on": "skin_pack_switch",
	"#2828: #2825 no bright ring between the open launch iris's rim and the rock": "exit_iris",
	"#2828: #2818 the ship never stops against a rock it cannot see": "fire_debris",
	"#2828: #2823 a cave-in reads as a wall of fallen rock, not a door": "fire_debris",
	"#2828: #2824 the dock's clamps and cradle": "base_arrival",
	"#2869: #2841 a remark at the base, seated and walking": "remark_at_base",
	"#2869: #2841 a remark on the shaft choice": "remark_at_shaft",
	"#2869: #2850 the Remarks page: list, picture, clip, two-press deletes": "remarks_page",
	"#2869: #2854 Send to phone: address, download, Downloaded, Back stops it": "remarks_send",
	"#2869: #2840 the Crew card's rank counts read from the station's place": "station_cards",
	"#2869: #2859 nothing crosses a used screen's lower rows; pedestals hold the screens": "station_screens",
	"#2869: #2877 the Workbench used from its left; its shorter bench reads as one": "station_screens",
	"#2869: #2860 the headlight on a wall stays even while shooting beside point lights": "mine_walls",
	"#2869: #2846 the shipped packs show their proper names": "skin_pack_switch",
	"#2869: #2851 a frame step with a shipped pack on, its cost read in the device run": "device_run",
	"#2869: #2865 the base pictures come from the headset too": "device_run",
}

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
	for source: String in OPEN_CHECKS:
		var target: String = OPEN_CHECKS[source]
		if target.begins_with(DROPPED):
			if target.length() <= DROPPED.length() + 3:
				return "%s is dropped with no reason" % source
		elif g6.step(target) == null:
			return "%s maps to %s, which g6.json lacks" % [source, target]
	return ""


func test_every_step_is_kept_or_answers_an_open_check() -> String:
	var g6: Checklist = _g6()
	var mapped: Array[String] = []
	mapped.assign(OPEN_CHECKS.values())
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
