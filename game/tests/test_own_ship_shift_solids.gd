extends RefCounted

## `OwnShipShift` beside solid debris and a standing reactor (#3009): a ship that
## glides past one is never drawn in it, and one that is not there, not solid yet
## or destroyed changes nothing.

const MARGIN_M: float = OwnShipShift.DEFAULTS["wall_margin_m"]
## Rounding when a shift is cut to end exactly at the margin.
const HAIR_M: float = 0.001
const ROCK: String = "[{\"position\": [0, 0, 0], \"radius\": 1.5, \"after_seconds\": 1}]"
const DOOR: String = "[{\"position\": [0, 0, 0], \"size\": [3, 3, 3], \"after_seconds\": 1}]"
const FIRE: String = "[{\"position\": [0, 0, 0], \"radius\": 1.5, \"after_seconds\": 1," \
	+ " \"kind\": \"fire\", \"damage_per_second\": 5}]"
const REACTOR: String = "{\"position\": [0, 0, 0], \"radius\": 1.5, \"hull\": 10, \"meltdown_seconds\": 60}"
const TICKS: int = 30


## The debris of `text`, all of it down when `down`.
static func _debris(text: String, down: bool = true) -> MeltdownDebris:
	var debris: MeltdownDebris = MeltdownDebris.parse_json(text)
	debris.elapsed_ticks = 60 if down else 59
	return debris


## The places drawn while a ship flies past the middle, 2.6 m beside it and so
## just clear of what is there, after a correction of 3 m away from it.
static func _glide_past(debris: MeltdownDebris, reactor: ReactorState) -> PackedVector3Array:
	var shift: OwnShipShift = OwnShipShift.new()
	var drawn: PackedVector3Array = []
	for tick: int in TICKS:
		var at: Vector3 = Vector3(2.6, 0.1, -4.0 + 0.35 * tick)
		shift.advance(Vector3(3.0, 0.0, 0.0) if tick == 0 else Vector3.ZERO, at, null, debris, reactor)
		drawn.append(at + shift.shift_m)
	return drawn


## The least distance of `places` from a ball, or a cube when `cube`, that reaches
## 1.5 m from the middle; 0 inside it.
static func _nearest(places: PackedVector3Array, cube: bool) -> float:
	var least: float = INF
	for place: Vector3 in places:
		var surface: Vector3 = place.clamp(Vector3.ONE * -1.5, Vector3.ONE * 1.5) if cube else place.limit_length(1.5)
		least = minf(least, place.distance_to(surface))
	return least


## Judges a glide past one obstacle against the same glide with the check taken out.
static func _judge(debris: MeltdownDebris, reactor: ReactorState, cube: bool) -> String:
	var unchecked: float = _nearest(_glide_past(null, null), cube)
	if unchecked > 0.0:
		return "without the check the ship is drawn %.2f m clear, so nothing is shown" % unchecked
	var checked: PackedVector3Array = _glide_past(debris, reactor)
	var nearest: float = _nearest(checked, cube)
	if nearest < MARGIN_M - HAIR_M:
		return "the ship is drawn %.3f m from it" % nearest
	if is_equal_approx(checked[0].x, 2.6):
		return "the shift was dropped before anything was in its way"
	return ""


func test_a_glide_past_a_fallen_rock_keeps_the_margin() -> String:
	return _judge(_debris(ROCK), null, false)


func test_a_glide_past_a_fallen_door_keeps_the_margin() -> String:
	return _judge(_debris(DOOR), null, true)


func test_a_glide_past_a_standing_reactor_keeps_the_margin() -> String:
	return _judge(null, ReactorState.parse_json(REACTOR), false)


## The nearest of several things in the way decides, whichever is looked at first.
func test_the_nearest_thing_in_the_way_stops_the_shift() -> String:
	var near: String = "{\"position\": [5, 0, 0], \"radius\": 1, \"after_seconds\": 1}"
	var far: String = "{\"position\": [2, 0, 0], \"size\": [1, 1, 1], \"after_seconds\": 1}"
	for text: String in ["[%s, %s]" % [near, far], "[%s, %s]" % [far, near]]:
		var shift: OwnShipShift = OwnShipShift.new()
		var at: Vector3 = Vector3(7.5, 0.0, 0.0)
		shift.advance(Vector3(7.0, 0.0, 0.0), at, null, _debris(text), ReactorState.parse_json(REACTOR))
		var drawn: float = at.x + shift.shift_m.x
		if absf(drawn - (6.0 + MARGIN_M)) > HAIR_M:
			return "drawn at x = %.3f beside the rock that ends at x = 6" % drawn
	return ""


func test_what_a_ship_flies_through_changes_nothing() -> String:
	var free: PackedVector3Array = _glide_past(null, null)
	var wreck: ReactorState = ReactorState.parse_json(REACTOR)
	wreck.destroyed = true
	if _glide_past(null, wreck) != free:
		return "a destroyed reactor changes where the ship is drawn"
	if _glide_past(_debris(ROCK, false), null) != free:
		return "a rock still to fall changes where the ship is drawn"
	if _glide_past(_debris(FIRE), null) != free:
		return "a fire changes where the ship is drawn"
	var held: MeltdownDebris = _debris(DOOR)
	held.skipped[0] = true
	return "" if _glide_past(held, null) == free else "a door held back changes where the ship is drawn"


func test_solids_that_are_not_near_change_nothing() -> String:
	var debris: MeltdownDebris = _debris("[{\"position\": [0, 6, 0], \"radius\": 1.5, \"after_seconds\": 1}," \
			+ " {\"position\": [0, -6, 0], \"size\": [6, 3, 6], \"after_seconds\": 1}]")
	var reactor: ReactorState = ReactorState.parse_json(REACTOR.replace("[0, 0, 0]", "[-8, 0, 0]"))
	if _glide_past(debris, reactor) != _glide_past(null, null):
		return "debris and a reactor out of the way change where the ship is drawn"
	return ""


## A rock that lands where the ship is drawn, not where it is, stops the shift on
## the tick it turns solid.
func test_a_rock_that_lands_on_the_drawn_ship_puts_it_beside_the_rock() -> String:
	var debris: MeltdownDebris = _debris(ROCK, false)
	var shift: OwnShipShift = OwnShipShift.new()
	var at: Vector3 = Vector3(3.0, 0.0, 0.0)
	shift.advance(Vector3(3.0, 0.0, 0.0), at, null, debris)
	if (at + shift.shift_m).length() > 1.0:
		return "the ship is drawn at %s before the rock is down" % (at + shift.shift_m)
	debris.elapsed_ticks = 60
	shift.advance(Vector3.ZERO, at, null, debris)
	var clear: float = (at + shift.shift_m).length() - 1.5
	return "" if absf(clear - MARGIN_M) <= HAIR_M else "the ship is drawn %.3f m from the rock" % clear


## The session hands over the debris and the reactor of the sim it draws, and
## neither the simulation nor the drawn ship's facing changes by it (MP-2, CMF-3).
func test_the_session_keeps_the_drawn_ship_out_of_both() -> String:
	for with_debris: bool in [true, false]:
		var sim: Sim = Sim.new(3009, 1)
		sim.ships[0].position = Vector3(2.6, 0.0, 0.0)
		sim.ships[0].orientation = Basis(Vector3.UP, 0.7)
		if with_debris:
			sim.set_debris(_debris(ROCK))
		else:
			sim.set_reactor(ReactorState.parse_json(REACTOR))
		var frames: LocalSessionFrames = LocalSessionFrames.new()
		frames.own_shift = OwnShipShift.new(ClientPrediction.new(sim))
		frames._take_start_snapshots(sim)
		frames.own_shift.shift_m = Vector3(-2.0, 0.0, 0.0)
		var before: int = sim.state_hash()
		frames._take_tick_snapshots(sim)
		var what: String = "the rock" if with_debris else "the reactor"
		var drawn: ShipState = frames.current_ship()
		if absf(drawn.position.x - (1.5 + MARGIN_M)) > HAIR_M:
			return "%s: the session draws the ship at %s" % [what, drawn.position]
		if drawn.orientation != sim.ships[0].orientation or sim.state_hash() != before:
			return "%s: drawing the ship turned it or changed the simulation" % what
	return ""
