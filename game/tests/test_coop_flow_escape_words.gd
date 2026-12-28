extends RefCounted

## Co-op flows for what the escape screen says while the team gets ready (#3156, MP-1,
## MP-2, RUN-3): teams of two and three over 127.0.0.1 (`CoopEscapeTeam`), each with the
## scene's own end screens, on a middle and on the run's last level. The rule they
## follow is `test_coop_flow_escape_together`'s.

const RUN_SEED: int = 3156


## Runs `play` on a team of `players` whose level has ended and whose screens hang on rigs.
static func _with(players: int, last: bool, play: Callable) -> String:
	var team: CoopEscapeTeam = CoopEscapeTeam.new()
	var problem: String = team.end_level(players, RUN_SEED, last)
	var rigs: Array[Node3D] = []
	for player: int in team.ends.size():
		rigs.append(Node3D.new())
		team.ends[player].escape.attach(rigs[-1])
		team.pilots[player].session.own_ship = player  # The scene's own frame sets it; the team ticks only the games.
	if problem == "" and not team.all_prompted():
		problem = "the prompt never showed"
	if problem == "":
		team.tick()
		problem = play.call(team)
	team.stop()
	for rig: Node3D in rigs:
		rig.free()
	return "" if problem == "" else "%d players, last level %s: %s" % [players, last, problem]


static func _read(team: CoopEscapeTeam, player: int) -> String:
	return team.ends[player].escape.screen.prompt_text()


## "" when each player's prompt is that of `want`, in which {s} stands for the seconds
## their own headset holds and which must lie within 1 and 10.
static func _all_read(team: CoopEscapeTeam, want: Array[String]) -> String:
	for player: int in want.size():
		var left: int = team.flights[player].escape_ready.seconds_to_show()
		var text: String = want[player].replace("{s}", str(left))
		if _read(team, player) != text or (want[player].contains("{s}") and (left < 1 or left > 10)):
			return "player %d reads \"%s\", not \"%s\"" % [player, _read(team, player), text]
	return ""


func test_two_pilots_read_who_is_ready_and_who_is_missing() -> String:
	for last: bool in [false, true]:
		for presser: int in 2:
			var problem: String = _with(2, last, _one_presses.bind(presser))
			if problem != "":
				return "ship %d pressed, %s" % [presser, problem]
	return ""


static func _one_presses(team: CoopEscapeTeam, presser: int) -> String:
	var leads: String = team.ends[0].escape.next_prompt(false)
	var problem: String = _all_read(team, [leads, leads])
	if problem != "":
		return "before a press, %s" % problem
	team.press(presser)
	team.run_frames(90)
	var want: Array[String] = ["", ""]
	want[presser] = "Ready. Waiting for Pilot %d\nGoing on in {s} s" % (2 - presser)
	want[1 - presser] = "Ready: Pilot %d. Going on in {s} s\n%s" % [presser + 1, leads]
	return _all_read(team, want)


## A joiner's own press shows at once, before the host has answered.
func test_a_joiner_reads_ready_on_the_frame_of_the_press() -> String:
	return _with(2, false, func(team: CoopEscapeTeam) -> String:
		team.holding.append(1)
		team.tick()
		return _all_read(team, ["Press Enter: choose the next shaft", "Ready. Waiting for the team\nGoing on in {s} s"]))


## Three pilots: the names follow each press, and a pilot who drops is no longer waited for.
func test_the_names_follow_the_team() -> String:
	return _with(3, false, func(team: CoopEscapeTeam) -> String:
		var leads: String = team.ends[0].escape.next_prompt(false)
		team.press(2)
		team.run_frames(30)
		var problem: String = _all_read(team, ["Ready: Pilot 3. Going on in {s} s\n" + leads, "Ready: Pilot 3. Going on in {s} s\n" + leads,
			"Ready. Waiting for Pilot 1, Pilot 2\nGoing on in {s} s"])
		if problem != "":
			return problem
		team.press(0)
		team.run_frames(30)
		problem = _all_read(team, ["Ready. Waiting for Pilot 2\nGoing on in {s} s", "Ready: Pilot 1, Pilot 3. Going on in {s} s\n" + leads,
			"Ready. Waiting for Pilot 2\nGoing on in {s} s"])
		return problem if problem != "" else team.still_there())


## The only pilot who had pressed is gone: the ones who stay read today's prompt again.
func test_the_words_go_with_the_one_who_was_ready() -> String:
	return _with(3, false, func(team: CoopEscapeTeam) -> String:
		var leads: String = team.ends[0].escape.next_prompt(false)
		team.press(2)
		team.run_frames(30)
		var problem: String = team.drop(2)
		team.run_frames(30)
		return problem if problem != "" else _all_read(team, [leads, leads]))


## Alone in the game, or left behind by the team, a pilot's press concerns nobody else.
func test_a_pilot_alone_reads_nothing_of_a_team() -> String:
	var wiring: EscapeEndWiring = EscapeEndWiring.new()
	var session: LocalSession = LocalSession.new()
	if wiring.team_prompt(session, "press", true) != "press":
		return "solo, the prompt reads \"%s\"" % wiring.team_prompt(session, "press", true)
	wiring.team = CoopEscapeReady.new()
	wiring.team.goes_on(true)
	wiring.team.press(0)
	wiring.team.count([0], 0)
	if wiring.team_prompt(session, "press", true) != "press":
		return "alone in the game the prompt reads \"%s\"" % wiring.team_prompt(session, "press", true)
	wiring.team = CoopEscapeReady.new()
	wiring.team.hear({"pilots": [0, 1] as Array[int], "ready": [1] as Array[int], "seconds_left": 0,
		"stand": CoopEscapeReady.Stand.ALONE})
	if wiring.team_prompt(session, "press", true) != "press":
		return "left behind, the prompt reads \"%s\"" % wiring.team_prompt(session, "press", true)
	return ""
