extends RefCounted

## After a cut in the connection the pilot who was cut off sees their own ship glide
## to where the host flew it, and not jump (#3160, MP-6, MP-8, CMF-8). They fly flat
## out into the cut, so the host's answer moves the ship as far as it can without the
## afterburner. Direct games and games joined by room code use the relays and
## the bookkeeping of `test_coop_wifi_cut.gd` and `test_coop_relay_wifi_cut.gd`.
##
## Judged on every tick the session hands the view, not on frames: at 90 Hz a frame
## shows two thirds of a tick at most, and so a jump of 9 m as one of 6 m. It
## takes wall time, as ENet's resending does, so all games fly side by side.

const DirectTest := preload("res://tests/test_coop_wifi_cut.gd")
const CodeTest := preload("res://tests/test_coop_relay_wifi_cut.gd")
const EngineTest := preload("res://tests/test_own_ship_shift_engines.gd")
const CUTS_MSEC: Array[int] = [1000, 3000, 5000]
const LATENCIES_MSEC: Array[int] = [5, 75, 150]
const CODE_CUT_MSEC: int = 3000
## The engine part that cruises fastest, and so is moved furthest (#3255, record 0026).
## `test_own_ship_shift_engines.gd` flies it without a network and is moved over 14 m each
## time; how far it is moved here depends on when the packets come.
const FASTEST: String = "coldfire_nozzle"
## Flown on after the longest cut, and how much longer a slow machine may take to
## fly the ticks of the last glide.
const FLY_ON_MSEC: int = 3000
const GLIDE_LIMIT_MSEC: int = 15000
const START_LIMIT_MSEC: int = 15000
## Long enough to be at full speed.
const BEFORE_TICKS: int = 90
const FRAME_USEC: int = 1000000 / 60
const HAIR_M: float = 0.002
## What makes a game worth judging: the least a cut must have moved the ship, and what
## one of them must have, which is more than was once taken in a single step.
const REAL_M: float = 4.0
const FAR_M: float = 8.5


## What the pilot who is cut off is shown.
class Eye:
	var session: LocalSession = null
	var problem: String = ""
	## Set at the cut: before the welcome the session shows the host's ship.
	var judging: bool = false
	## The furthest one answer of the host moved the ship.
	var corrected_m: float = 0.0
	var _drawn: Vector3 = Vector3.ZERO
	var _facing: Basis = Basis.IDENTITY

	func _init(game: HostedCoop) -> void:
		game.client.set_input_source(CoopLeadFlight.Pilot.new())
		session = LocalSession.new(1)
		session.fly_hosted(game)

	## One 60 Hz frame, which flies two ticks at most.
	func frame() -> void:
		var last: ShipState = session.current_ship()
		session.advance(1.0 / 60.0)
		if session.current_ship() == last:
			return
		if session.previous_ship() != last:
			_see(session.previous_ship())
		_see(session.current_ship())

	func _see(ship: ShipState) -> void:
		if judging:
			_judge(ship)
		_drawn = ship.position
		_facing = ship.orientation

	func _judge(ship: ShipState) -> void:
		var step: float = ship.position.distance_to(_drawn)
		var flown: float = ship.velocity.length() * ShipState.TICK_DT
		var most: float = session.own_shift.numbers["max_step_m"]
		if problem == "" and step > flown + most + HAIR_M:
			problem = "one tick moved the drawn ship %.2f m and flew it %.2f m" % [step, flown]
		# The pilot never turns, so nothing else may (CMF-3).
		if problem == "" and ship.orientation != _facing:
			problem = "the view turned by itself"
		corrected_m = maxf(corrected_m, session.own_shift.shift_m.length())


class Direct extends DirectTest.Game:
	var eye: Eye = null
	var engine: String = ""

	func name() -> String:
		return super() if engine == "" else "%s, %s" % [engine, super()]

	func poll() -> void:
		relay.poll()

	func frame(now: int) -> void:
		host.tick()
		eye.frame()
		if cut_from > 0 and now - cut_from >= cut_msec:
			relay.cut = false


class ByCode extends CodeTest.Game:
	var eye: Eye = null

	func frame(now: int) -> void:
		host.tick()
		eye.frame()
		if cut_from > 0 and now - cut_from >= cut_msec:
			relay.cut = false


func test_the_ship_of_a_pilot_who_was_cut_off_glides_and_does_not_jump() -> String:
	var games: Array = []
	var problem: String = ""
	for latency: int in LATENCIES_MSEC:
		for cut: int in CUTS_MSEC:
			games.append(Direct.new())
			if problem == "":
				problem = games[-1].start(_header, latency, cut)
	games.append(Direct.new())
	games[-1].engine = FASTEST
	if problem == "":
		problem = games[-1].start(_fastest_header, LATENCIES_MSEC[0], CUTS_MSEC.max())
	for latency: int in LATENCIES_MSEC:
		games.append(ByCode.new())
		if problem == "":
			problem = games[-1].start(_header, latency, CODE_CUT_MSEC, false)
	if problem == "":
		problem = _fly(games)
	var seen: PackedStringArray = PackedStringArray()
	var furthest: float = 0.0
	for game: Variant in games:
		if problem == "":
			problem = _judge(game)
			furthest = maxf(furthest, game.eye.corrected_m)
			seen.append("%s%s: %.1f m" % ["by code, " if game is ByCode else "", game.name(), game.eye.corrected_m])
		game.stop()
	print("  own ship moved by " + "; ".join(seen))
	if problem == "" and furthest < FAR_M:
		problem = "no cut moved a ship further than %.1f m, so nothing was shown" % furthest
	return problem


static func _judge(game: Variant) -> String:
	var problem: String = game.eye.problem
	if problem == "":
		problem = game.host.problems() + game.joiner.problems()
	if problem == "" and game.eye.corrected_m < REAL_M:
		problem = "it moved the ship only %.2f m" % game.eye.corrected_m
	if problem == "" and game.eye.session.own_shift.shift_m != Vector3.ZERO:
		problem = "the ship is still drawn off its place at the end"
	return "" if problem == "" else "%s: %s" % [game.name(), problem]


## Two ships side by side in a tunnel without an end, so that no wall has a part in it.
static func _header() -> Replay:
	return CoopLeadFlight.header(2)


static func _fastest_header() -> Replay:
	var header: Replay = CoopLeadFlight.header(2)
	header.tuning = EngineTest.tuning_with(EngineTest.part_named(FASTEST))
	return header


## Starts every game, cuts them all at once and flies until each is well past its cut.
static func _fly(games: Array) -> String:
	for game: Variant in games:
		game.eye = Eye.new(game.joiner)
	var limit: int = Time.get_ticks_msec() + START_LIMIT_MSEC
	while not games.all(func(game: Variant) -> bool: return game.joiner.client.sim.tick >= BEFORE_TICKS):
		if Time.get_ticks_msec() > limit:
			return "a game never started: %s" % ", ".join(games.map(func(game: Variant) -> String:
					return "%d %s %s" % [game.joiner.client.sim.tick, game.host.problems(), game.joiner.problems()]))
		_frame(games)
	var from: int = Time.get_ticks_msec()
	for game: Variant in games:
		game.cut(from)
		game.eye.judging = true
	var until: int = from + CUTS_MSEC.max() + FLY_ON_MSEC
	while Time.get_ticks_msec() < until or Time.get_ticks_msec() < until + GLIDE_LIMIT_MSEC \
			and games.any(func(game: Variant) -> bool: return game.eye.session.own_shift.shift_m != Vector3.ZERO):
		_frame(games)
	return ""


## One 60 Hz frame of every game, with the relays running all through it.
static func _frame(games: Array) -> void:
	var until: int = Time.get_ticks_usec() + FRAME_USEC
	for game: Variant in games:
		game.poll()
		game.frame(Time.get_ticks_msec())
	while Time.get_ticks_usec() < until:
		for game: Variant in games:
			game.poll()
		OS.delay_usec(500)
