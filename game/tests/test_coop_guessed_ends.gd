extends RefCounted

## A co-op loss or escape that a headset only guessed, and the host's answer took
## back (#3025, MP-2, MP-6, RUN-7, CMF-8), over 127.0.0.1 with every packet held
## back (`CoopGuessEndFlight`). The guess must darken nothing; the real end that
## follows must show as soon as it is agreed, with the haul that is banked: on the
## host's headset as on the joiner's at most a round trip after it was guessed. The
## host waits `CoopGuessEndFlight.LATE_TICKS` for the joiner first, which must not
## leave it flying further ahead than that (#3095).

const MOST_FRAMES: int = 1500
## A round trip is two latencies; the host and the joiner each act once a tick,
## and a packet waits for the next one at every hand-over.
const TICKS_OVER: int = 8
const WHERE: String = "%s at %d ms: "


func test_a_loss_taken_back_darkens_nothing_at_150_ms() -> String:
	return _fly(CoopGuessEndFlight.End.LOSS, 150, true)


func test_an_escape_taken_back_darkens_nothing_at_150_ms() -> String:
	return _fly(CoopGuessEndFlight.End.ESCAPE, 150, true)


func test_a_real_loss_shows_within_a_round_trip_at_5_and_75_ms() -> String:
	var problem: String = _fly(CoopGuessEndFlight.End.LOSS, 5, false)
	return problem if problem != "" else _fly(CoopGuessEndFlight.End.LOSS, 75, false)


func test_a_real_escape_shows_within_a_round_trip_at_5_and_75_ms() -> String:
	var problem: String = _fly(CoopGuessEndFlight.End.ESCAPE, 5, false)
	return problem if problem != "" else _fly(CoopGuessEndFlight.End.ESCAPE, 75, false)


## The lists, the time left and the way the press leads come from the agreed
## game, whatever the guess holds at that moment.
func test_the_screens_count_from_the_agreed_game() -> String:
	var problem: String = _guess_differs(CoopGuessEndFlight.End.ESCAPE)
	return problem if problem != "" else _guess_differs(CoopGuessEndFlight.End.LOSS)


## The rows of a lost pilot whose teammate flies on (#3078) are the agreed game's too.
func test_a_lost_pilot_reads_what_the_team_carries_in_the_agreed_game() -> String:
	var flight: CoopGuessEndFlight = CoopGuessEndFlight.new()
	var problem: String = flight.start(CoopGuessEndFlight.End.LOSS, 0)
	if problem == "":
		var session: LocalSession = flight.sessions[1]
		var agreed: Sim = flight.agreed(1)
		agreed.ships[1].hull = 0.0
		agreed.collected["scrap_alloy"] = 3
		session.sim.collected["scrap_alloy"] = 99
		var wiring: DestroyedWiring = flight.screens[1]
		var banked: Dictionary = wiring.escape.coop_run.state.banked
		if not PodWait.team_flies(session) or session.sim == agreed:
			problem = "no teammate flies on, or the guess is the agreed game"
		elif wiring.lost_rows(session) != wiring.escape.lists.waiting_rows(banked, {"scrap_alloy": 3}):
			problem = "the rows read %s" % [wiring.lost_rows(session)]
		elif wiring.lost_lists(session) != wiring.escape.lists.waiting_text(banked, {"scrap_alloy": 3}):
			problem = "the text reads %s" % wiring.lost_lists(session)
	flight.stop()
	return problem


static func _fly(end: CoopGuessEndFlight.End, latency_msec: int, taken_back: bool) -> String:
	var flight: CoopGuessEndFlight = CoopGuessEndFlight.new()
	var problem: String = flight.start(end, latency_msec)
	if problem == "":
		problem = _until_the_end_shows(flight, latency_msec, taken_back)
	if problem == "":
		problem = _haul_is_banked(flight)
	flight.stop()
	return "" if problem == "" else WHERE % [CoopGuessEndFlight.End.keys()[end], latency_msec] + problem


## Flies until both headsets show the end. Counts, per headset, the frames
## between the guess that proved right and the screen, which must be no more than
## the ticks that headset flies ahead of the agreed game.
static func _until_the_end_shows(flight: CoopGuessEndFlight, latency_msec: int, taken_back: bool) -> String:
	var guessed_for: Array[int] = [0, 0]
	var waited: Array[int] = [-1, -1]
	var taken: int = 0
	for frame: int in MOST_FRAMES:
		flight.frame()
		for ship: int in guessed_for.size():
			if waited[ship] >= 0:
				continue
			var agreed: bool = flight.ended(flight.agreed(ship), ship)
			if flight.darkened(ship) != agreed:
				return "ship %d's end screen is %s while the agreed game says %s" % [ship,
					"up" if not agreed else "down", "it ended" if agreed else "it goes on"]
			if agreed:
				waited[ship] = guessed_for[ship]
				var lead: int = flight.sessions[ship].sim.tick - flight.agreed(ship).tick
				if waited[ship] > lead + 1:
					return "ship %d's screen came %d ticks after the guess, which flies %d ahead" % [ship,
						waited[ship], lead]
			elif flight.ended(flight.sessions[ship].sim, ship):
				guessed_for[ship] += 1
			elif guessed_for[ship] > 0:
				taken += 1
				guessed_for[ship] = 0
		if not waited.has(-1):
			break
	if waited.has(-1):
		return "the end never showed on both headsets"
	if taken_back and taken == 0:
		return "no guessed end was taken back, so nothing was shown to be safe"
	var most: int = ceili(2.0 * latency_msec * 60.0 / 1000.0) + TICKS_OVER
	print("  %s, %d ms one way: %d guesses taken back, the screen waited %s ticks" % [
		CoopGuessEndFlight.End.keys()[flight.end], latency_msec, taken, waited])
	for ship: int in guessed_for.size():
		if waited[ship] > most:
			return "ship %d's screen came %d ticks after the guess, at most %d allowed" % [ship, waited[ship], most]
		var client: NetClient = flight.games[ship].client
		if client.hash_checks == 0 or not client.desyncs.is_empty():
			return "ship %d matched %d hashes, desyncs %s" % [ship, client.hash_checks, client.desyncs]
	return ""


## Each headset's escape screen lists exactly what its pilot then banks.
static func _haul_is_banked(flight: CoopGuessEndFlight) -> String:
	if flight.end != CoopGuessEndFlight.End.ESCAPE:
		return ""
	var roles: CrewRoles = CrewRoles.parse_json(FileAccess.get_file_as_string(CrewRoles.ROLES_FILE))
	for ship: int in flight.sessions.size():
		var level: CoopFlight = CoopFlight.new()
		var profile: Profile = Profile.new()
		var problem: String = level.bank(profile, roles, flight.agreed(ship))
		var rows: Array[Dictionary] = flight.screens[ship].escape.banked_rows(flight.sessions[ship])
		var shown: Dictionary = {}
		for entry: Dictionary in rows[0]["entries"]:
			shown[entry["id"]] = entry["count"]
		if problem != "" or profile.banked.is_empty() or shown != profile.banked:
			return "ship %d reads %s and banks %s %s" % [ship, shown, profile.banked, problem]
	return ""


static func _guess_differs(end: CoopGuessEndFlight.End) -> String:
	var flight: CoopGuessEndFlight = CoopGuessEndFlight.new()
	var problem: String = flight.start(end, 0)
	for frame: int in MOST_FRAMES:
		if problem != "" or flight.darkened(1):
			break
		flight.frame()
	if problem == "" and not flight.darkened(1):
		problem = "the level never ended"
	if problem == "":
		var before: Array = _read(flight)
		var guess: Sim = flight.sessions[1].sim
		guess.collected["scrap_alloy"] = 99
		guess.ships[0].taken["scrap_alloy"] = 99
		guess.reactor.meltdown_ticks_left = 7
		for ship: ShipState in guess.ships:
			ship.escaped = false
			ship.hull = 1.0
		var after: Array = _read(flight)
		if after != before or not flight.darkened(1):
			problem = "%s: the screens read %s, then %s with another guess" % [
				CoopGuessEndFlight.End.keys()[end], before, after]
		elif end == CoopGuessEndFlight.End.ESCAPE:
			problem = _press_banks_the_agreed_haul(flight)
	flight.stop()
	return problem


## The joiner's press to the shafts, still with the wrong guess, takes the agreed haul into the team's run.
static func _press_banks_the_agreed_haul(flight: CoopGuessEndFlight) -> String:
	var wiring: DestroyedWiring = flight.screens[1]
	for frame: int in MOST_FRAMES:
		if wiring.escape.choice.is_open():
			break
		wiring.read_buttons({DestroyedWiring.KEYBOARD_BUTTON: wiring.escape.sequence.prompt_shown() and frame % 2 == 0})
		flight.show(1)
	var banked: Dictionary = wiring.escape.coop_run.state.banked
	if not wiring.escape.choice.is_open() or banked != flight.agreed(1).collected:
		return "the press took %s into the run, the team has %s" % [banked, flight.agreed(1).collected]
	return ""


## What the joiner's end screens say on a frame flown now.
static func _read(flight: CoopGuessEndFlight) -> Array:
	flight.show(1)
	var wiring: DestroyedWiring = flight.screens[1]
	var session: LocalSession = flight.sessions[1]
	return [wiring.lists_shown, wiring.escape.lists_shown, wiring.lost_rows(session), wiring.escape.banked_rows(session),
		EscapeEndWiring.seconds_left(session), wiring.escape.to_base]
