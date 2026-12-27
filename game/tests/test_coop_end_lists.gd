extends RefCounted

## The end screens of a co-op level (#2999, RUN-7, CRF-2, COOP-5, MP-1): they
## list what the team's run banked on earlier levels and what this level banks
## or lost, and the prompt names the base exactly when the press leads there.
## In every test a solo run with other counts waits at the base; nothing of it
## shows. Read from the screens as `DestroyedWiring.update` fills them.

const DT: float = 1.0 / 60.0
const RUN_SEED: int = 2999
const SOLO_BANKED: Dictionary = {"cell_salts": 7}
const TEAM_BANKED: Dictionary = {"scrap_alloy": 4}
const LEVEL_TOOK: Dictionary = {"core_glass": 2}
const BASE_PROMPT: String = "Press Enter: return to base"
const SHAFT_PROMPT: String = "Press Enter: choose the next shaft"
## Longer than either end screen's hold.
const HOLD_SECONDS: float = 6.0


func test_a_lost_level_lists_the_teams_run_and_leads_to_the_base() -> String:
	var wiring: DestroyedWiring = _wiring(_team_run(1))
	var session: LocalSession = _session()
	for ship: ShipState in session.sim.ships:
		ship.hull = 0.0
	_frames(wiring, session)
	var expected: String = wiring.escape.lists.destroyed_text(TEAM_BANKED, LEVEL_TOOK, 0)
	var problem: String = ""
	if wiring.screen.lists_text() != expected:
		problem = "the lost screen lists \"%s\", expected \"%s\"" % [wiring.screen.lists_text(), expected]
	elif _drawn(wiring.screen.list_rows()) != {"Kept from earlier escapes": ["component/scrap_alloy 4"],
			"Lost on this level": ["component/core_glass 2", "logbook/miners_rescued 0"]}:
		problem = "the lost screen draws %s" % _drawn(wiring.screen.list_rows())
	elif wiring.screen.prompt_text() != BASE_PROMPT or not wiring.screen.prompt_visible():
		problem = "the lost screen prompts \"%s\"" % wiring.screen.prompt_text()
	elif not _press(wiring, session):
		problem = "the press did not lead home"
	_free(wiring)
	return problem


func test_an_escape_in_the_middle_lists_the_teams_run_and_leads_to_the_shafts() -> String:
	var wiring: DestroyedWiring = _wiring(_team_run(1))
	var session: LocalSession = _escaped()
	_frames(wiring, session)
	var problem: String = _escape_problem(wiring, SHAFT_PROMPT)
	if problem == "" and (_press(wiring, session) or not wiring.escape.choice.is_open()):
		problem = "the press did not lead to the shaft choice"
	_free(wiring)
	return problem


func test_the_last_escape_lists_the_teams_run_and_leads_to_the_base() -> String:
	var wiring: DestroyedWiring = _wiring(_team_run(2))
	var session: LocalSession = _escaped()
	_frames(wiring, session)
	var problem: String = _escape_problem(wiring, BASE_PROMPT)
	if problem == "" and (not _press(wiring, session) or wiring.escape.choice.is_open()):
		problem = "the press did not lead home"
	_free(wiring)
	return problem


## Nothing was banked before the first level, so the escape lists that level only.
func test_the_first_escape_lists_no_earlier_levels() -> String:
	var wiring: DestroyedWiring = _wiring(_team_run(0))
	_frames(wiring, _escaped())
	var shown: Array = _drawn(wiring.escape.screen.list_rows()).keys()
	_free(wiring)
	return "" if shown == ["Banked", "You brought out", "Pilot 2 brought out"] else "the first escape lists %s" % [shown]


## A lost pilot whose teammate flies on has no press to be told about.
func test_no_prompt_names_the_base_while_the_team_flies_on() -> String:
	var wiring: DestroyedWiring = _wiring(_team_run(1))
	var session: LocalSession = _session()
	session.sim.ships[0].hull = 0.0
	_frames(wiring, session)
	var problem: String = ""
	if wiring.escape.to_base or wiring.screen.prompt_text() != DestroyedScreen.TEAM_TEXT:
		problem = "the waiting pilot reads \"%s\"" % wiring.screen.prompt_text()
	_free(wiring)
	return problem


## What the team can still bring out is not called lost until every ship is (#3078).
func test_the_teams_components_are_lost_only_when_every_ship_is() -> String:
	var wiring: DestroyedWiring = _wiring(_team_run(1))
	var session: LocalSession = _session()
	var lists: EndScreenLists = wiring.escape.lists
	session.sim.ships[0].hull = 0.0
	_frames(wiring, session)
	var problem: String = ""
	if wiring.screen.lists_text() != lists.waiting_text(TEAM_BANKED, LEVEL_TOOK) \
			or wiring.screen.lists_text().contains("Lost on this level"):
		problem = "while the team flies on the pilot reads \"%s\"" % wiring.screen.lists_text()
	elif _drawn(wiring.screen.list_rows()) != {"Kept from earlier escapes": ["component/scrap_alloy 4"],
			"Still counts if a teammate escapes": ["component/core_glass 2"]}:
		problem = "while the team flies on the screen draws %s" % _drawn(wiring.screen.list_rows())
	session.sim.ships[1].hull = 0.0
	_frame(wiring, session, false)
	if problem == "" and (wiring.screen.lists_text() != lists.destroyed_text(TEAM_BANKED, LEVEL_TOOK, 0)
			or not _drawn(wiring.screen.list_rows()).has("Lost on this level")):
		problem = "with every ship lost the pilot reads \"%s\"" % wiring.screen.lists_text()
	_free(wiring)
	return problem


## A co-op level of no run lists nothing and always ends at the base.
func test_a_co_op_level_of_no_run_leads_to_the_base() -> String:
	var wiring: DestroyedWiring = _wiring(null)
	_frames(wiring, _escaped())
	var problem: String = ""
	if wiring.escape.screen.lists_text() != "" or wiring.escape.screen.prompt_text() != BASE_PROMPT:
		problem = "it lists \"%s\" and prompts \"%s\"" % [wiring.escape.screen.lists_text(),
			wiring.escape.screen.prompt_text()]
	_free(wiring)
	return problem


## Out of co-op the solo run's own counts show, and an escape lists its level only.
func test_solo_lists_its_own_run_as_before() -> String:
	var wiring: DestroyedWiring = _wiring(_team_run(1))
	wiring.escape.in_coop = false
	var session: LocalSession = _session()
	var lost: String = wiring.lost_lists(session)
	var escaped: String = wiring.escape.banked_lists(session)
	var lists: EndScreenLists = wiring.escape.lists
	_free(wiring)
	if lost != lists.destroyed_text(SOLO_BANKED, LEVEL_TOOK, 0):
		return "a solo loss lists \"%s\"" % lost
	return "" if escaped == lists.escape_text(LEVEL_TOOK, 0) else "a solo escape lists \"%s\"" % escaped


## Why the escape screen's list or prompt is wrong for level 2 or later, or "".
static func _escape_problem(wiring: DestroyedWiring, prompt: String) -> String:
	var screen: EscapeScreen = wiring.escape.screen
	var kept: Dictionary = wiring.escape.coop_run.state.banked
	var drawn: Dictionary = _drawn(screen.list_rows())
	if drawn != {"Banked": ["component/core_glass 2"], "You brought out": ["component/core_glass 2", "logbook/miners_rescued 0"],
			"Pilot 2 brought out": ["logbook/miners_rescued 0"],
			"Kept from earlier escapes": ["component/scrap_alloy %d" % kept["scrap_alloy"]]}:
		return "the escape screen draws %s" % drawn
	if not screen.lists_text().ends_with(wiring.escape.lists.kept_text(kept)):
		return "the escape screen lists \"%s\"" % screen.lists_text()
	if not screen.prompt_visible() or screen.prompt_text() != prompt:
		return "the escape screen prompts \"%s\", expected \"%s\"" % [screen.prompt_text(), prompt]
	return ""


## The team's run after `escapes` escaped levels, on the level it flies next.
static func _team_run(escapes: int) -> CoopRun:
	var team: CoopRun = CoopRun.new(RUN_SEED, true)
	for level: int in escapes:
		team.choose(team.escape_for_choice(TEAM_BANKED.duplicate())[0])
		team.begin_level()
	return team


## The scene's end screens in a co-op level of `team`, the solo run waiting.
static func _wiring(team: CoopRun) -> DestroyedWiring:
	var wiring: DestroyedWiring = DestroyedWiring.new()
	wiring.screen = DestroyedScreen.new(wiring.escape.lists)
	wiring.escape.screen = EscapeScreen.new(wiring.escape.look, wiring.escape.lists)
	var solo: RunWiring = RunWiring.new(RUN_SEED)
	solo.after_level(ExitRule.Outcome.ESCAPED, 1.0, SOLO_BANKED.duplicate())
	wiring.level_start = LevelStart.new()
	wiring.level_start.run = solo
	wiring.escape.run = solo
	wiring.escape.in_coop = true
	wiring.escape.coop_run = team
	return wiring


## Two ships in open space; this pilot's took the level's components.
static func _session() -> LocalSession:
	var session: LocalSession = LocalSession.new(RUN_SEED)
	session.fly_ships(Replay.new(RUN_SEED, 2), [ShipInputSource.new()] as Array[ShipInputSource])
	session.sim.collected.merge(LEVEL_TOOK)
	session.sim.ships[0].taken.merge(LEVEL_TOOK)
	return session


static func _escaped() -> LocalSession:
	var session: LocalSession = _session()
	for ship: ShipState in session.sim.ships:
		ship.escaped = true
	return session


## Frames with no button down until the end screen's prompt is due.
static func _frames(wiring: DestroyedWiring, session: LocalSession) -> void:
	for frame: int in roundi(HOLD_SECONDS / DT):
		_frame(wiring, session, false)


static func _press(wiring: DestroyedWiring, session: LocalSession) -> bool:
	return _frame(wiring, session, true)


static func _frame(wiring: DestroyedWiring, session: LocalSession, pressed: bool) -> bool:
	session.advance(DT)
	wiring.read_buttons({DestroyedWiring.KEYBOARD_BUTTON: pressed})
	return wiring.update(session, DT, HeadRecentre.new(), false)


## Each drawn row's heading with its icons and counts, "component/core_glass 2".
static func _drawn(rows: EndScreenIconRows) -> Dictionary:
	var out: Dictionary = {}
	for row: int in rows.row_count():
		var keys: Array[String] = rows.icon_keys(row)
		var entries: Array = []
		for i: int in keys.size():
			entries.append("%s %s" % [keys[i], rows.counts_in(row)[i].text])
		out[rows.heading_text(row)] = entries
	return out


static func _free(wiring: DestroyedWiring) -> void:
	wiring.escape.choice.close()
	wiring.screen.free()
	wiring.escape.screen.free()
