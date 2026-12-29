extends RefCounted

## How far each headset of a co-op game flies ahead of the agreed game (#3095,
## MP-6, PRF-9), and what its pilot sees of the lead coming down (CMF-8). A host
## who waited for the others, or anyone after the host froze or a connection was
## cut, must be back within three seconds to what its connection needs.

const LATENCIES_MSEC: Array[int] = [5, 75, 150]
## Criterion 1: ticks over a round trip.
const LEAD_OVER: int = 6
const LONGEST_WAIT_SECONDS: float = 20.0
const SHORT_WAIT_SECONDS: float = 4.0
const SETTLED_SECONDS: float = 3.0
const WATCHED_SECONDS: float = 3.0
## Longer than a lead given up by mistake took to show: it was tried after 10 s.
const SLOWER_SECONDS: int = 15
const CUT_MSEC: int = 3000
const FROZEN_SECONDS: float = 2.0
## Criterion 3: metres a tick beyond the flight itself, here even for a frame.
const MOST_BEYOND_M: float = 0.15
## A lead that comes down may slow the ship to this much of its flight, not stop it.
const LEAST_OF_FLIGHT: float = 0.4


func test_a_headset_that_waited_is_a_round_trip_ahead() -> String:
	return _at_every_latency(LONGEST_WAIT_SECONDS, func(flight: CoopLeadFlight) -> String:
		return _stays_near(flight, "after the wait"))


func test_the_lead_comes_down_after_the_host_froze() -> String:
	return _at_every_latency(SHORT_WAIT_SECONDS, func(flight: CoopLeadFlight) -> String:
		flight.fly(SETTLED_SECONDS)
		flight.host_frozen = FROZEN_SECONDS
		flight.fly(FROZEN_SECONDS)
		if flight.lead(1) < ClientPrediction.MAX_AHEAD:
			return "a joiner was only %d ticks ahead while the host was frozen" % flight.lead(1)
		return _stays_near(flight, "after the freeze", [1, 2]))


func test_the_lead_comes_down_after_a_cut() -> String:
	return _at_every_latency(SHORT_WAIT_SECONDS, func(flight: CoopLeadFlight) -> String:
		flight.fly(SETTLED_SECONDS)
		flight.cut(2, CUT_MSEC)
		flight.fly(CUT_MSEC / 1000.0)
		# The ship of the player who was cut off is put where the host flew it.
		return _stays_near(flight, "after the cut", [0, 1]))


func test_a_ship_that_waits_for_the_others_is_drawn_still() -> String:
	var flight: CoopLeadFlight = CoopLeadFlight.new()
	var problem: String = flight.open(2, 0)
	flight.fly(1.0)
	for frame: int in 90:
		flight.frame()
		if problem == "" and flight.moved_m[0] > 0.0:
			problem = "the waiting ship moved %f m in a frame" % flight.moved_m[0]
	if problem == "" and (flight.sessions[0].sim.tick == 0 or flight.games[0].stalls > 0):
		problem = "the host flew %d ticks and counted %d stalls" % [flight.sessions[0].sim.tick, flight.games[0].stalls]
	flight.stop()
	return problem


## A connection that got slower needs its longer lead. The game waits once for the
## longer way, and is never held up again by a pilot who gives up that lead (#3162).
func test_a_slower_connection_holds_the_game_up_only_once() -> String:
	for change: Array[int] in [[5, 75], [75, 150]] as Array[Array]:
		var flight: CoopLeadFlight = CoopLeadFlight.new()
		var problem: String = _changed(flight, change[0], change[1])
		flight.fly(SETTLED_SECONDS)
		var held: int = 0
		for second: int in SLOWER_SECONDS:
			held += _held_ticks(flight, 1.0)
		if problem == "" and held > 0:
			problem = "the game was held up for %d ticks after it had settled" % held
		if problem == "" and flight.games[1].lead.lowered > 0:
			problem = "the joiner gave up a lead of which nothing waited"
		problem = problem if problem != "" else flight.problems()
		flight.stop()
		if problem != "":
			return "from %d to %d ms: %s" % [change[0], change[1], problem]
	return ""


## The other way the inputs come sooner than they are used, so the lead follows.
func test_a_faster_connection_brings_the_lead_down() -> String:
	var flight: CoopLeadFlight = CoopLeadFlight.new()
	var problem: String = _changed(flight, 150, 75)
	flight.fly(SETTLED_SECONDS)
	var most: int = 2 * 75 * 60 / 1000 + LEAD_OVER
	if problem == "" and (flight.lead(1) > most or flight.games[1].lead.lowered != 1):
		problem = "the joiner is %d ticks ahead, at most %d are needed; brought down %d times" % [
			flight.lead(1), most, flight.games[1].lead.lowered]
	flight.stop()
	return problem


## A lead that comes down after a freeze takes only ticks that wait: the game is not
## held up by it, not on a connection that swings, nor when it becomes slower meanwhile.
func test_bringing_a_lead_down_never_holds_the_game_up() -> String:
	# One way before and after the change, and how much each packet may take longer.
	for case: Array[int] in [[75, 75, 40], [75, 150, 0]] as Array[Array]:
		var flight: CoopLeadFlight = CoopLeadFlight.new()
		var problem: String = _changed(flight, case[0], case[0], case[2])
		flight.host_frozen = FROZEN_SECONDS
		flight.fly(FROZEN_SECONDS + 1.0)
		for link: NetLink in [flight.games[0].host.link, flight.games[1].client.link]:
			link.latency_msec = case[1]
		var held: int = _held_ticks(flight, 1.0 + SETTLED_SECONDS)
		if problem == "" and held > 0:
			problem = "the game was held up for %d ticks" % held
		var lowered: Array = flight.games.map(func(game: HostedCoop) -> int: return game.lead.lowered)
		if problem == "" and lowered != [0, 1]:
			problem = "the leads came down %s times, not once for the joiner alone" % [lowered]
		problem = problem if problem != "" else flight.problems()
		flight.stop()
		if problem != "":
			return "%s ms: %s" % [case, problem]
	return ""


## Criterion 4. Before #3095 the host stalled 127 ticks of this and the joiner 30, most
## of the joiner's before its welcome.
func test_a_lossy_connection_stalls_no_more_ticks_than_before() -> String:
	var flight: CoopLeadFlight = CoopLeadFlight.new()
	var problem: String = flight.open(2, 150, 0.02)
	flight.fly(2.0)
	if problem == "":
		problem = flight.join()
	flight.fly(60.0)
	var stalls: Array = flight.games.map(func(game: HostedCoop) -> int: return game.stalls)
	if problem == "":
		problem = flight.problems()
	if problem == "" and (stalls[0] > 36 or stalls[1] > 30):
		problem = "%s ticks stalled" % [stalls]
	print("  150 ms, 2%% loss, a minute: %s ticks stalled" % [stalls])
	flight.stop()
	return problem


## A game of two in even flight at `from_msec` one way, whose connection has just gone to `to_msec`.
static func _changed(flight: CoopLeadFlight, from_msec: int, to_msec: int,
		jitter_msec: int = 0) -> String:
	var problem: String = flight.open(2, from_msec, 0.0, jitter_msec)
	if problem == "":
		problem = flight.join()
	flight.fly(SETTLED_SECONDS)
	for link: NetLink in [flight.games[0].host.link, flight.games[1].client.link]:
		link.latency_msec = to_msec
	return problem


## How many ticks fewer than 60 a second the agreed game flies in the next `seconds`.
static func _held_ticks(flight: CoopLeadFlight, seconds: float) -> int:
	var from: int = flight.games[0].host.sim.tick
	flight.fly(seconds)
	return roundi(seconds * 60.0) - (flight.games[0].host.sim.tick - from)


## `judge` on a game of three at each latency, right after its agreed game has started. The
## host waited `wait_seconds` for the last of them, the first joiner half of that.
static func _at_every_latency(wait_seconds: float, judge: Callable) -> String:
	for latency: int in LATENCIES_MSEC:
		var flight: CoopLeadFlight = CoopLeadFlight.new()
		var problem: String = flight.open(3, latency)
		for joiner: int in 2:
			flight.fly(wait_seconds / 2.0)
			if problem == "":
				problem = flight.join()
		if problem == "":
			problem = judge.call(flight)
		if problem == "":
			problem = flight.problems()
		flight.stop()
		if problem != "":
			return "%d ms one way: %s" % [latency, problem]
	return ""


## Flies on from now. After `SETTLED_SECONDS` every headset must be near the agreed
## game and stay so. The ships in `drawn` must meanwhile neither jump nor stop.
static func _stays_near(flight: CoopLeadFlight, when: String, drawn: Array[int] = []) -> String:
	var most: Array[int] = [0, 0, 0]
	# The pilots fly flat out and have reached their top speed by now.
	var even: float = 0.0
	for ship: int in drawn:
		even = flight.sessions[ship].current_ship().velocity.length() * CoopLeadFlight.FRAME
	for index: int in roundi((SETTLED_SECONDS + WATCHED_SECONDS) / CoopLeadFlight.FRAME):
		flight.frame()
		var seconds: float = (index + 1) * CoopLeadFlight.FRAME
		for ship: int in drawn:
			var moved: float = flight.moved_m[ship]
			# A joiner hears of the host's return half a round trip after it.
			if moved > even + MOST_BEYOND_M or seconds > 0.5 and moved < even * LEAST_OF_FLIGHT:
				return "%.2f s %s ship %d was drawn %.3f m on in a frame, in even flight %.3f m" % [seconds, when,
					ship, moved, even]
		for ship: int in most.size():
			if seconds >= SETTLED_SECONDS:
				most[ship] = maxi(most[ship], flight.lead(ship))
	print("  %d ms one way, %s: at most %s ticks ahead" % [flight.latency_msec, when, most])
	for ship: int in most.size():
		var trip_msec: int = 2 * flight.latency_msec if ship > 0 else 0
		if most[ship] > trip_msec * 60.0 / 1000.0 + LEAD_OVER:
			return "ship %d was %d ticks ahead %s" % [ship, most[ship], when]
	return ""
