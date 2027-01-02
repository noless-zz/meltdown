extends RefCounted

## `OwnShipShift` alone (#2959): how a correction of the own ship is taken, where
## it is taken at once, and that a wall cuts it short.

const MOST_BEYOND_M: float = 0.151
const TAKEN_TICKS: int = 30


## Ticks until the shift is gone after one correction by `moved`, or -1 when a
## tick took more than criterion 1 allows.
static func _ticks_to_take(shift: OwnShipShift, moved: Vector3) -> int:
	var before: Vector3 = -moved
	shift.advance(moved, Vector3.ZERO, null)
	var ticks: int = 1
	while ticks < 1000:
		if shift.shift_m.distance_to(before) > MOST_BEYOND_M:
			return -1
		if shift.shift_m == Vector3.ZERO:
			return ticks
		before = shift.shift_m
		shift.advance(Vector3.ZERO, Vector3.ZERO, null)
		ticks += 1
	return ticks


func test_the_shipped_file_is_read() -> String:
	var read: Dictionary[String, float] = OwnShipShift.parse(FileAccess.get_file_as_string(OwnShipShift.FILE))
	return "" if not read.is_empty() else "%s is rejected" % OwnShipShift.FILE


func test_bad_files_are_rejected() -> String:
	var good: String = JSON.stringify(OwnShipShift.DEFAULTS)
	if OwnShipShift.parse(good).is_empty():
		return "the defaults are rejected"
	for bad: String in ["", "[]", "{}", good.replace("0.4", "0"), good.replace("0.4", "0.6"),
			good.replace("0.4", "true"), good.replace("0.15", "0.2"), good.replace("}", ",\"more\":1}")]:
		if not OwnShipShift.parse(bad).is_empty():
			return "accepted %s" % bad
	return ""


func test_corrections_up_to_two_metres_are_taken_smoothly_within_half_a_second() -> String:
	for metres: float in [0.0001, 0.05, 0.3, 1.0, 2.0]:
		var ticks: int = _ticks_to_take(OwnShipShift.new(), Vector3(0.6, 0.0, -0.8) * metres)
		if ticks < 0:
			return "%.4f m: a tick moved the drawn ship more than 0.15 m" % metres
		if ticks > TAKEN_TICKS:
			return "%.4f m took %d ticks" % [metres, ticks]
	return ""


func test_a_larger_one_takes_longer_and_a_repair_is_taken_at_once() -> String:
	var shift: OwnShipShift = OwnShipShift.new()
	var ticks: int = _ticks_to_take(shift, Vector3(5.5, 0.0, 0.0))
	if ticks <= TAKEN_TICKS or ticks > 60:
		return "5.5 m took %d ticks" % ticks
	shift.advance(Vector3(0.0, 0.0, 40.0), Vector3.ZERO, null)
	return "" if shift.shift_m == Vector3.ZERO else "40 m left the ship drawn %s off" % shift.shift_m


## A second correction must not start the first one's time again.
func test_a_later_correction_does_not_hold_up_an_earlier_one() -> String:
	var shift: OwnShipShift = OwnShipShift.new()
	shift.advance(Vector3(1.0, 0.0, 0.0), Vector3.ZERO, null)
	for tick: int in TAKEN_TICKS:
		shift.advance(Vector3(0.001, 0.0, 0.0), Vector3.ZERO, null)
	var left: float = shift.shift_m.length()
	return "" if left <= 0.001 * TAKEN_TICKS else "%.3f m is left half a second after a metre" % left


func test_without_a_correction_the_pose_is_exactly_the_simulated_one() -> String:
	var sim: Sim = Sim.new(1, 1)
	var shift: OwnShipShift = OwnShipShift.new(ClientPrediction.new(sim))
	var ship: ShipState = ShipState.new()
	ship.position = Vector3(0.1, 0.2, 0.3)
	shift.draw(ship, null)
	if ship.position != Vector3(0.1, 0.2, 0.3):
		return "drawn at %s" % ship.position
	return "" if LocalSession.new(7).own_shift == null else "a solo session has a shift"


## The ship is 1.2 m from the wall at x = 5, and was drawn 2 m nearer to it.
func test_a_wall_cuts_the_shift_short() -> String:
	var walls: BoxUnion = BoxUnion.new([BoxBounds.new(Vector3(-5, -5, -5), Vector3(5, 5, 5))] as Array[BoxBounds])
	var shift: OwnShipShift = OwnShipShift.new()
	var at: Vector3 = Vector3(3.8, 0.0, 0.0)
	shift.advance(Vector3(-2.0, 0.0, 0.0), at, walls)
	var drawn: Vector3 = at + shift.shift_m
	if not is_equal_approx(drawn.x, 5.0 - shift.numbers["wall_margin_m"]):
		return "drawn at %s beside the wall at x = 5" % drawn
	return ""


## Two rooms joined by an opening, and a wall between the ship and the place it
## was drawn at in the other room: a shift may pass the opening, not the wall.
func test_a_shift_passes_an_opening_but_not_the_wall_beside_it() -> String:
	var walls: BoxUnion = BoxUnion.new([BoxBounds.new(Vector3(-10, -5, -5), Vector3(0, 5, 5)),
			BoxBounds.new(Vector3(-2, -2, -2), Vector3(3, 2, 2)),
			BoxBounds.new(Vector3(1, -5, -5), Vector3(10, 5, 5))] as Array[BoxBounds])
	var through: OwnShipShift = OwnShipShift.new()
	through.advance(Vector3(-4.0, 0.0, 0.0), Vector3(-1.5, 0.0, 0.0), walls)
	if through.shift_m.x < 3.8:
		return "the opening cut a 4 m shift to %s" % through.shift_m
	var beside: OwnShipShift = OwnShipShift.new()
	beside.advance(Vector3(-4.0, 0.0, 0.0), Vector3(-1.5, 4.0, 0.0), walls)
	if beside.shift_m.x > 1.0 + 0.001:
		return "a shift of %s went through the wall between the rooms" % beside.shift_m
	return ""


## The host's state, taken after a difference (#2931), puts a ship already flown
## somewhere else: it is drawn where it was and glides there, as after any other
## correction (#2990, #3006).
func test_the_ship_glides_to_where_the_hosts_state_has_it() -> String:
	var client: NetClient = NetClient.new(Sim.new(1, 1))
	var prediction: ClientPrediction = client.enable_prediction()
	client.own_ship = 0
	prediction.own_ship = 0
	var before: Vector3 = prediction.predicted.ships[0].position
	var host: Sim = Sim.new(1, 1)
	host.ships[0].position = before + Vector3(1.0, 0.0, 0.0)
	client.resync.awaiting = true
	NetClientInbox.receive(client, NetSessionMessages.encode_state(0, SimWire.encode(host)))
	var there: Vector3 = prediction.predicted.ships[0].position
	if not client.error.is_empty() or not is_equal_approx(there.distance_to(before), 1.0):
		return "the state moved the ship from %s to %s: '%s'" % [before, there, client.error]
	var shift: OwnShipShift = OwnShipShift.new(prediction)
	var drawn: Vector3 = before
	for tick: int in TAKEN_TICKS:
		var ship: ShipState = ShipState.new()
		ship.position = there
		shift.draw(ship, null)
		if ship.position.distance_to(drawn) > MOST_BEYOND_M:
			return "tick %d moved the drawn ship %.2f m" % [tick, ship.position.distance_to(drawn)]
		drawn = ship.position
	return "" if drawn == there else "after half a second the ship is drawn at %s, not %s" % [drawn, there]


## Just under the furthest that glides, which a cut can ask for (#3160, #3255, #3381). It glides
## in the open, but with rock between the two places it is drawn on its own side at once.
func test_a_correction_after_a_cut_glides_but_never_through_rock() -> String:
	var ticks: int = _ticks_to_take(OwnShipShift.new(), Vector3(0.0, 0.0, 21.9))
	if ticks < 0 or ticks > 146:
		return "21.9 m took %d ticks" % ticks
	# A corner: along x, then along z. The ship was flown round it and is put back.
	var walls: BoxUnion = BoxUnion.new([BoxBounds.new(Vector3(-20, -3, -3), Vector3(3, 3, 3)),
			BoxBounds.new(Vector3(-3, -3, -20), Vector3(3, 3, 3))] as Array[BoxBounds])
	var at: Vector3 = Vector3(-8.0, 0.0, 0.0)
	var round_the_corner: Vector3 = Vector3(0.0, 0.0, -9.0)
	var shift: OwnShipShift = OwnShipShift.new()
	shift.advance(at - round_the_corner, at, walls)
	if shift.shift_m == Vector3.ZERO:
		return "nothing of a shift of 12 m was left at the corner"
	for tick: int in ticks:
		var drawn: Vector3 = at + shift.shift_m
		if not walls.boxes.any(func(box: BoxBounds) -> bool: return box.holds(drawn, 0.45)):
			return "tick %d draws the ship at %s, in rock or at its wall" % [tick, drawn]
		shift.advance(Vector3.ZERO, at, walls)
	return "" if shift.shift_m == Vector3.ZERO else "%s is left" % shift.shift_m
