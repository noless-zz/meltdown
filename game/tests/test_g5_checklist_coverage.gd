extends RefCounted

## The G5 checklist holds the owner's co-op headset session (#2389, #3300, gate
## #2312; DEV-6, DEV-7, ARC-4): every check in `g5_open_checks.gd` has a step or a
## reason, every step answers one, and the list can be done in an evening. That its
## steps say what the game says is `test_g5_checklist_words.gd`'s.

const NameCheck := preload("res://tests/name_check.gd")
const OpenChecks := preload("res://tests/g5_open_checks.gd")
const Fit := preload("res://tests/checklist_fit.gd")
const PATH: String = "res://data/checklists/g5.json"
const G6_PATH: String = "res://data/checklists/g6.json"
## One evening's worth (#3300).
const MOST_STEPS: int = 30
## The ids the owner's marks are kept under, 20 since 14 Dec and 9 since 31 Dec: none may be
## renamed or go.
const KEPT: Array[String] = ["station_reads", "letter_pad", "lobby_ready", "local_join", "code_join",
	"launch_together", "other_ships", "own_ship_feel", "own_comfort", "escape_pod", "voice_mic", "voice_heard",
	"voice_mute", "level_end", "host_lost", "headset_off", "rejoin", "device_run_m5", "coop_soak", "gate_run",
	"base_visit", "base_transfer", "wifi_cut", "watch_teammate", "escape_together", "shaft_vote",
	"leave_and_rejoin", "friendly_fire", "keep_run"]


static func _g5() -> Checklist:
	return Checklist.load_file(PATH)


func test_the_g5_checklist_loads_and_every_step_says_what_to_do_and_see() -> String:
	var g5: Checklist = _g5()
	if not g5.is_valid():
		return g5.error
	if g5.id != "g5" or g5.issue != 2312:
		return "id %s, issue %d; want g5 on gate #2312" % [g5.id, g5.issue]
	for step: ChecklistStep in g5.steps:
		if step.id == "" or step.do_text.strip_edges() == "" or step.look_for.strip_edges() == "":
			return "step \"%s\" lacks an id, a do or a look_for" % step.id
	return ""


func test_every_m5_check_maps_to_a_step_or_a_reason() -> String:
	var g5: Checklist = _g5()
	for table: Dictionary[String, String] in [OpenChecks.M5_CHECKS, OpenChecks.PULL_CHECKS]:
		for source: String in table:
			var target: String = table[source]
			if target.begins_with(OpenChecks.DROPPED):
				if target.length() <= OpenChecks.DROPPED.length() + 3:
					return "%s is dropped with no reason" % source
			elif g5.step(target) == null:
				return "%s maps to %s, which g5.json lacks" % [source, target]
	return ""


func test_every_m5_issue_is_a_source() -> String:
	var sources: String = " ".join(OpenChecks.M5_CHECKS.keys())
	for issue: int in OpenChecks.M5_ISSUES:
		if not sources.contains("#%d" % issue):
			return "M5 issue #%d has no line in the coverage table" % issue
	return ""


func test_no_pull_request_both_asks_for_a_check_and_for_none() -> String:
	var sources: String = " ".join(OpenChecks.PULL_CHECKS.keys())
	for pull: int in OpenChecks.PULLS_WITHOUT_A_CHECK:
		if sources.contains("#%d" % pull):
			return "#%d is listed with a check and without one" % pull
	return ""


func test_every_step_answers_an_m5_check() -> String:
	var mapped: Array[String] = []
	mapped.assign(OpenChecks.M5_CHECKS.values() + OpenChecks.PULL_CHECKS.values())
	for step: ChecklistStep in _g5().steps:
		if not mapped.has(step.id):
			return "step %s answers no M5 check" % step.id
	return ""


func test_no_id_was_renamed_and_one_evening_is_enough() -> String:
	var g5: Checklist = _g5()
	for id: String in KEPT:
		if g5.step(id) == null:
			return "step %s is gone, and the marks given to it" % id
	return "" if g5.steps.size() <= MOST_STEPS else "%d steps, want %d at most" % [g5.steps.size(), MOST_STEPS]


func test_every_step_fits_the_boards_words_area() -> String:
	return Fit.problem(_g5())


func test_the_owners_run_is_its_own_last_part() -> String:
	var g5: Checklist = _g5()
	var want: Array[String] = ["Base and lobby", "Joining", "First game", "Between levels", "Later levels",
		"Second game", "Device runs", "The gate run"]
	if g5.parts != want:
		return "parts %s" % [g5.parts]
	var last: ChecklistStep = g5.steps[-1]
	return "" if last.id == "gate_run" else "the last step is %s, want gate_run" % last.id


func test_g5_progress_is_kept_apart_from_g6() -> String:
	var store: ChecklistStore = ChecklistStore.new()
	store.prefix = "user://test_g5_checklist_"
	var g5_path: String = store.path_for("g5")
	var g6_path: String = store.path_for("g6")
	if g5_path == g6_path:
		return "both save to %s" % g5_path
	DirAccess.remove_absolute(g5_path)
	DirAccess.remove_absolute(g6_path)
	var g5: ChecklistSession = ChecklistSession.new(_g5())
	g5.mark(0, ChecklistSession.PASS, "", {"preset": 1, "source": "page"}, "2026-12-14T08:00:00Z")
	var problem: String = store.save(g5, "abc123")
	if problem != "":
		return problem
	var g6: ChecklistSession = ChecklistSession.new(Checklist.load_file(G6_PATH))
	var taken: int = store.load_into(g6)
	var again: ChecklistSession = ChecklistSession.new(_g5())
	var back: int = store.load_into(again)
	DirAccess.remove_absolute(g5_path)
	if taken != 0 or not g6.marks.is_empty():
		return "G6 took %d marks from the G5 save" % taken
	return "" if back == 1 and again.marks.has("station_reads") else "G5 took back %s" % again.marks


func test_the_build_still_opens_on_g6() -> String:
	var shown: String = ChecklistWiring.default_path()
	return "" if shown == G6_PATH else "the board would open %s" % shown


func test_no_step_names_the_original_games() -> String:
	for step: ChecklistStep in _g5().steps:
		for text: String in [step.id, step.do_text, step.look_for]:
			var banned: String = NameCheck.banned_word(text)
			if banned != "":
				return "step %s uses \"%s\" (NAM-3)" % [step.id, banned]
	return ""
