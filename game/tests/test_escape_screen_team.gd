extends RefCounted

## The escape screen's prompt while a co-op team gets ready (#3156, MP-1, RUN-3,
## CMF-8, ARC-4): its words for every way a team can stand, where they are drawn for
## up to four pilots, and its data file. The words in a game over the network are
## `test_coop_flow_escape_words`'.

const PRESS: String = "Press A: choose the next shaft"


static func _shipped() -> EscapeScreenTeam:
	return EscapeScreenTeam.load_file()


func test_the_words_for_each_way_the_team_stands() -> String:
	var words: EscapeScreenTeam = _shipped()
	# pilots, ready, own, pressed, seconds, and what is read.
	var cases: Array[Array] = [
		[[0, 1], [], 0, false, -1, PRESS],
		[[0, 1], [0], 0, true, 8, "Ready. Waiting for Pilot 2\nGoing on in 8 s"],
		[[0, 1], [], 1, true, 10, "Ready. Waiting for Pilot 1\nGoing on in 10 s"],
		[[], [], 1, true, 10, "Ready. Waiting for the team\nGoing on in 10 s"],
		[[0, 1, 2, 3], [2, 0], 0, true, 3, "Ready. Waiting for Pilot 2, Pilot 4\nGoing on in 3 s"],
		[[0, 1], [1, 0], 0, true, 0, "Everyone is ready\nGoing on in 0 s"],
		[[0, 1], [1], 0, false, 7, "Ready: Pilot 2. Going on in 7 s\n" + PRESS],
		[[0, 1, 2, 3], [3, 0], 1, false, 1, "Ready: Pilot 1, Pilot 4. Going on in 1 s\n" + PRESS],
	]
	for case: Array in cases:
		var pilots: Array[int] = []
		pilots.assign(case[0])
		var ready: Array[int] = []
		ready.assign(case[1])
		var read: String = words.prompt(pilots, ready, case[2], case[3], case[4], PRESS)
		if read != case[5]:
			return "%s reads \"%s\"" % [case, read]
	return ""


## Every prompt of one to four pilots, on the way to the shafts and home, in both hand
## modes and in the flat build, over the most rows a team can have.
func test_every_prompt_stands_clear_on_the_board() -> String:
	var lists: EndScreenLists = EndScreenLists.load_shipped()
	var words: EscapeScreenTeam = _shipped()
	var leads: Array[String] = [EscapeScreenLook.load_file()["prompt_flat"]]
	for hand: String in [AimHand.RIGHT, AimHand.LEFT] as Array[String]:
		for in_headset: bool in [true, false] as Array[bool]:
			leads.append(lists.base_prompt(in_headset, hand))
			leads.append(lists.shaft_prompt(in_headset, hand))
	for count: int in range(1, 5):
		var pilots: Array[int] = []
		pilots.assign(range(count))
		var screen: EscapeScreen = _screen(lists)
		var problem: String = ""
		for lead: String in leads:
			for others: int in count:
				var ready: Array[int] = pilots.slice(1, 1 + others)
				for pressed: bool in [true, false] as Array[bool]:
					var text: String = words.prompt(pilots, ready, 0, pressed, 60, lead)
					_show(screen, text, 0.0 if text == lead else float(words.look[EscapeScreenTeam.FONT_SIZE]), lists, count)
					problem = AcceptanceRowsOnBoard.prompt_problem(screen) if problem == "" else problem
		screen.free()
		if problem != "":
			return "%d pilots: %s" % [count, problem]
	return ""


## What the test above measures with does find a prompt that is too large or too long.
func test_a_prompt_that_does_not_fit_is_found() -> String:
	var lists: EndScreenLists = EndScreenLists.load_shipped()
	var screen: EscapeScreen = _screen(lists)
	var two: String = "Ready: Pilot 2. Going on in 7 s\n" + PRESS
	_show(screen, two, 60.0, lists, 4)
	var large: String = AcceptanceRowsOnBoard.prompt_problem(screen)
	_show(screen, "%s %s %s" % [PRESS, PRESS, PRESS], 40.0, lists, 4)
	var long: String = AcceptanceRowsOnBoard.prompt_problem(screen)
	screen.free()
	return "" if large.contains("into the") and long.contains("leaves the board") else "found \"%s\" and \"%s\"" % [large, long]


func test_the_prompt_is_as_large_as_before_once_the_team_is_gone() -> String:
	var lists: EndScreenLists = EndScreenLists.load_shipped()
	var screen: EscapeScreen = _screen(lists)
	var label: Label3D = screen.get_node(EscapeScreen.PROMPT_NAME) as Label3D
	var before: int = label.font_size
	screen.size_prompt(40.0)
	var small: int = label.font_size
	screen.size_prompt(0.0)
	var after: int = label.font_size
	screen.free()
	return "" if small == 40 and after == before and before == 48 else "the prompt was %d, %d and %d" % [before, small, after]


func test_the_shipped_file_matches_the_fallback() -> String:
	var read: Dictionary = EscapeScreenTeam.parse(FileAccess.get_file_as_string(EscapeScreenTeam.DEFAULT_FILE))
	if read != EscapeScreenTeam.FALLBACK:
		return "the shipped file reads as %s" % read
	var headings: float = EndScreenListsLook.load_file()["font_size"]
	return "" if read["font_size"] >= headings else "the prompt's letters are smaller than the headings'"


func test_bad_files_are_refused_naming_the_field() -> String:
	var shipped: String = FileAccess.get_file_as_string(EscapeScreenTeam.DEFAULT_FILE)
	var bad: Dictionary[String, String] = {
		shipped.replace("Waiting for {pilots}", "Waiting"): "waiting_text",
		shipped.replace("{pilots}. Going on in {seconds} s", "{pilots}"): "others_text",
		shipped.replace("Pilot {number}", "Pilot"): "pilot_text",
		shipped.replace("\"Everyone is ready\"", "\"\""): "all_ready_text",
		shipped.replace("\"Going on in {seconds} s\"", "7"): "seconds_text",
		shipped.replace("40", "true"): "font_size",
		shipped.replace("40", "4"): "font_size",
		shipped.replace("\"font_size\"", "\"size\""): "size",
		shipped.replace("\t\"between_pilots_text\": \", \",\n", ""): "between_pilots_text",
		"[]": "object",
		"{": "invalid JSON",
	}
	for text: String in bad:
		var read: Dictionary = EscapeScreenTeam.parse(text)
		if text == shipped or read.size() != 1 or not str(read.get("error", "")).contains(bad[text]):
			return "a bad \"%s\" gave %s" % [bad[text], read]
	return "" if EscapeScreenTeam.load_file("res://no_such_file.json").look == EscapeScreenTeam.FALLBACK \
		else "a missing file did not give the built-in words"


static func _screen(lists: EndScreenLists) -> EscapeScreen:
	return EscapeScreen.new(EscapeScreenLook.load_file(), lists)


static func _show(screen: EscapeScreen, text: String, size: float, lists: EndScreenLists, pilots: int) -> void:
	var haul: Dictionary = {"scrap_alloy": 12, "cell_salts": 5}
	var rows: Array[Dictionary] = lists.escape_rows(haul, 1)
	if pilots > 1:
		var taken: Array[Dictionary] = []
		var miners: Array[int] = []
		for ship: int in pilots:
			taken.append(haul)
			miners.append(1)
		rows = lists.pilot_rows(haul, taken, miners, 0)
		rows.append(lists.kept_row(haul))
	screen.size_prompt(size)
	screen.show_state(true, true, 30.0, true, false, "x", text, rows)
