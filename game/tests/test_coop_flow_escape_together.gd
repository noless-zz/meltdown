extends RefCounted

## Co-op flows for leaving the escape screen together (#3152, decision record 0024,
## MP-1, MP-2, RUN-1, RUN-3, COOP-5, MP-8): teams of two and three over 127.0.0.1, on
## a middle and on the run's last level, with the scene's own end screens. A player
## back after the team has gone on is in `test_coop_return_at_shaft`.

const RUN_SEED: int = 3152
const WAIT_FRAMES: int = 600
const HOST_LEFT: String = "the host left the game"


## Runs `play` on a team of `players` whose level has ended.
static func _with(players: int, last: bool, play: Callable, lost: int = -1) -> String:
	var team: CoopEscapeTeam = CoopEscapeTeam.new()
	var problem: String = team.end_level(players, RUN_SEED, last, lost)
	if problem == "":
		problem = play.call(team)
	team.stop()
	return "" if problem == "" else "%d players, last level %s: %s" % [players, last, problem]


func test_the_last_press_takes_everyone_on() -> String:
	for last: bool in [false, true]:
		for players: int in [2, 3]:
			var problem: String = _with(players, last, _all_press.bind(last))
			if problem != "":
				return problem
	return ""


static func _all_press(team: CoopEscapeTeam, last: bool) -> String:
	if not team.all_prompted():
		return "the prompt never showed"
	var players: int = team.flights.size()
	for player: int in range(players - 1, 0, -1):  # The host is the last.
		team.press(player)
		team.press(player)  # Again: it changes nothing.
		team.run_frames(90)
		var problem: String = team.still_there()
		if problem != "":
			return problem
	var told: CoopEscapeReady = team.flights[1].escape_ready
	if told.pilots.size() != players or told.ready.has(0) or told.ready.size() != players - 1 \
			or told.seconds_left < 1 or told.seconds_left > 9:
		return "player 1 was told that %s of %s pressed, with %d s left" % [told.ready, told.pilots, told.seconds_left]
	var from: int = team.frames
	team.press(0)
	var problem: String = team.leave_together(last)
	if problem == "" and team.frames - from > 60:
		problem = "the team left %d frames after the last press" % (team.frames - from)
	for player: int in players:
		if problem == "" and last:
			problem = team.banked_once(player)
		if problem == "" and last and team.pilots[player].hub.coop.rows()[0]["text"].contains(HOST_LEFT):
			problem = "player %d reads that the host left" % player
	return problem


func test_ten_seconds_after_one_press_everyone_goes_on() -> String:
	for last: bool in [false, true]:
		for presser: int in 2:
			var problem: String = _with(3 if presser == 1 else 2, last, _one_presses.bind(presser, last))
			if problem != "":
				return "ship %d pressed, %s" % [presser, problem]
	return ""


static func _one_presses(team: CoopEscapeTeam, presser: int, last: bool) -> String:
	if not team.all_prompted():
		return "the prompt never showed"
	team.press(presser)
	var from: int = team.frames
	var problem: String = team.leave_together(last)
	for player: int in team.left.size():
		var waited: int = team.left[player] - from
		if problem == "" and (waited < WAIT_FRAMES - 5 or waited > WAIT_FRAMES + 60):
			problem = "player %d went on %d frames after the press" % [player, waited]
		if problem == "" and team.ends[player].fade_dropped:
			problem = "player %d's screen let light in" % player
	return problem


## Until someone presses, nothing runs out.
func test_nobody_is_hurried_before_the_first_press() -> String:
	return _with(2, false, func(team: CoopEscapeTeam) -> String:
		if not team.all_prompted():
			return "the prompt never showed"
		team.run_frames(WAIT_FRAMES + 60)
		return team.still_there())


func test_a_lost_pilot_is_waited_for_and_goes_along() -> String:
	return _with(3, true, func(team: CoopEscapeTeam) -> String:
		if not team.all_prompted():
			return "the lost pilot never saw the escape screen"
		team.press(0)
		team.press(1)
		team.run_frames(60)
		var problem: String = team.still_there()
		if problem != "":
			return problem
		team.press(2)
		problem = team.leave_together(true)
		return problem if problem != "" else team.banked_once(2), 2)


func test_a_pilot_whose_screen_still_fades_in_goes_along_and_banks_once() -> String:
	for last: bool in [false, true]:
		var problem: String = _with(2, last, _one_fades.bind(last))
		if problem != "":
			return problem
	return ""


static func _one_fades(team: CoopEscapeTeam, last: bool) -> String:
	team.ends[1].escape.sequence = DestroyedSequence.new({"fade_seconds": 60.0, "hold_seconds": 60.0})
	if not team.all_prompted([1]):
		return "the prompt never showed"
	team.press(0)
	var problem: String = team.leave_together(last)
	if problem == "" and not last and team.ends[1].fade_alpha() != 1.0:
		problem = "the slow pilot's shafts show in the light"
	if problem == "" and last:
		problem = team.banked_once(1)
	if problem == "" and not last and team.flights[1].coop_run.state.banked != CoopEscapeTeam.CARRIED:
		problem = "the slow pilot's run banked %s" % team.flights[1].coop_run.state.banked
	return problem


func test_a_pilot_who_goes_along_leaves_the_screen_as_one_who_pressed() -> String:
	for last: bool in [false, true]:
		var problem: String = _with(3, last, _along_as_pressed.bind(last))
		if problem != "":
			return problem
	return ""


## Player 0 presses; player 1 sees the prompt but never presses, and player 2's screen
## still fades in. Left standing, the screen would come back up over what follows.
static func _along_as_pressed(team: CoopEscapeTeam, last: bool) -> String:
	team.ends[2].escape.sequence = DestroyedSequence.new({"fade_seconds": 60.0, "hold_seconds": 60.0})
	if not team.all_prompted([2]):
		return "the prompt never showed"
	team.press(0)
	var problem: String = team.leave_together(last)
	for player: int in team.ends.size():
		var sequence: DestroyedSequence = team.ends[player].escape.sequence
		if problem == "" and (sequence.line_shown() or sequence.state != team.ends[0].escape.sequence.state):
			problem = "player %d's end screen stands at %s" % [player, DestroyedSequence.State.find_key(sequence.state)]
	return problem


## The two who stay do not wait for the third, who had not pressed.
func test_a_pilot_who_drops_is_not_waited_for() -> String:
	return _with(3, false, func(team: CoopEscapeTeam) -> String:
		if not team.all_prompted():
			return "the prompt never showed"
		team.press(0)
		team.press(1)
		var problem: String = team.drop(2)
		var from: int = team.frames
		if problem == "":
			problem = team.leave_together(false)
		return problem if problem != "" or team.frames - from < 60 else "the team waited %d frames" % (team.frames - from))


func test_a_joiner_whose_host_leaves_comes_home_with_the_reason() -> String:
	return _with(2, true, func(team: CoopEscapeTeam) -> String:
		if not team.all_prompted():
			return "the prompt never showed"
		team.press(1)
		team.idle.append(0)
		team.flights[0].stop()
		if not team._until(func() -> bool: return team.left[1] >= 0):
			return "the joiner was left on the escape screen"
		if not str(team.pilots[1].hub.coop.rows()[0]["text"]).contains(HOST_LEFT):
			return "the joiner reads \"%s\"" % team.pilots[1].hub.coop.rows()[0]["text"]
		return team.banked_once(1))


## A host who says nothing more: the joiner's own press takes them on once the wait
## is over, and not a moment before; the host watch goes on as it always did.
func test_a_silent_host_does_not_hold_a_joiner_who_pressed() -> String:
	var team: CoopTeamFlights = CoopTeamFlights.new()
	var problem: String = team.start(2, RUN_SEED)
	if problem == "":
		team.idle.append(0)
		var flight: CoopFlight = team.flights[1]
		for ship: ShipState in flight.agreed_sim().ships:
			ship.escaped = true
		var went_at: int = -1
		flight.escape_ready.goes_on(true)
		for now: int in range(0, 20000, 100):
			CoopEscapeTogether.follow(flight, now)
			if flight.ended_early(now):
				problem = "the joiner lost the host after %d ms" % now
				break
			team.tick()
			if went_at < 0 and flight.escape_ready.goes_on(false):
				went_at = now
		if problem == "" and went_at != flight.escape_ready.wait.wait_msec:
			problem = "the joiner went on after %d ms" % went_at
		if problem == "" and not flight.ended_early(CoopHostWatch.MOVE_ON_SILENCE_MSEC + 20000):
			problem = "the silent host is never lost"
	team.stop()
	return problem


## The host of a last level leaves right after its word. A joiner who gets both at
## once goes home as after a press, not as from a lost host.
func test_the_word_and_the_hosts_leaving_in_one_frame_is_no_lost_host() -> String:
	var team: CoopTeamFlights = CoopTeamFlights.new()
	var problem: String = team.start(2, RUN_SEED)
	if problem == "":
		var host: CoopFlight = team.flights[0]
		var joiner: CoopFlight = team.flights[1]
		for ship: ShipState in joiner.agreed_sim().ships:
			ship.escaped = true
		joiner.ended_early(0)
		host.escape_ready.goes_on(true)
		joiner.escape_ready.goes_on(true)
		CoopEscapeTogether.follow(joiner, 0)
		if not team._until(func() -> bool:
				CoopEscapeTogether.follow(host, 0)
				return host.escape_ready.goes_on(false)):
			problem = "the host never went on"
		team.idle.append(0)
		host.stop()
		if problem == "" and not team._until(func() -> bool: return joiner.coop.client.disconnected):
			problem = "the joiner never saw the host go"
		CoopEscapeTogether.follow(joiner, 100)
		if problem == "" and (joiner.ended_early(100) or not joiner.escape_ready.goes_on(false)):
			problem = "the joiner's level ended with \"%s\"" % joiner.end_reason
		if problem == "" and not joiner.ended_early(200):
			problem = "past the escape screen the host's leaving counts for nothing"
	team.stop()
	return problem
