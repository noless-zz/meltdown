extends RefCounted

## `OtherShipGlide` alone (#2964): how a correction of a teammate's ship is taken,
## in place and in turn, where it is taken at once, and what a wall does to it.

const FAR: Vector3 = Vector3(100.0, 0.0, 0.0)


static func _ship(at: Vector3, basis: Basis = Basis.IDENTITY) -> ShipState:
	var ship: ShipState = ShipState.new()
	ship.position = at
	ship.orientation = basis
	return ship


## A glide drawing a ship at `from` that the host's answer then puts at `to`.
static func _corrected(from: ShipState, to: ShipState) -> OtherShipGlide:
	var glide: OtherShipGlide = OtherShipGlide.new()
	glide.place(from)
	glide.correct(to)
	return glide


## Ticks until a ship corrected by `metres` is drawn in its place with the own ship
## at `own`, or -1 when a tick moved it by more than `most_m`.
static func _ticks_to_take(metres: float, own: Vector3, most_m: float) -> int:
	var ship: ShipState = _ship(Vector3.ZERO)
	var glide: OtherShipGlide = _corrected(_ship(Vector3(0.6, 0.0, -0.8) * metres), ship)
	var last: Vector3 = glide.position
	for tick: int in range(1, 1000):
		glide.advance(ship, null, own)
		if glide.position.distance_to(last) > most_m + 0.001:
			return -1
		if glide.position == ship.position:
			return tick
		last = glide.position
	return 1000


func test_the_shipped_file_is_read() -> String:
	var read: Dictionary[String, float] = OtherShipGlide.parse(FileAccess.get_file_as_string(OtherShipGlide.FILE))
	if read != OtherShipGlide.DEFAULTS:
		return "%s reads as %s, the defaults are %s" % [OtherShipGlide.FILE, read, OtherShipGlide.DEFAULTS]
	return ""


func test_bad_files_are_rejected() -> String:
	var good: String = JSON.stringify(OtherShipGlide.DEFAULTS)
	if OtherShipGlide.parse(good).is_empty():
		return "the defaults are rejected"
	for bad: String in ["", "[]", "{}", good.replace("0.9", "0"), good.replace("0.9", "1.2"),
			good.replace("0.9", "true"), good.replace("}", ",\"more\":1}")]:
		if not OtherShipGlide.parse(bad).is_empty():
			return "accepted %s" % bad
	return ""


func test_a_correction_is_taken_smoothly_and_faster_near_the_own_ship() -> String:
	var numbers: Dictionary[String, float] = OtherShipGlide.DEFAULTS
	for metres: float in [0.001, 0.3, 2.0, 5.0]:
		var far: int = _ticks_to_take(metres, FAR, numbers["max_step_m"])
		var near: int = _ticks_to_take(metres, Vector3(0.0, 3.0, 0.0), numbers["near_step_m"])
		if far < 1 or far > 18:
			return "%.3f m far away took %d ticks" % [metres, far]
		if near < 1 or near > 6:
			return "%.3f m near the own ship took %d ticks" % [metres, near]
	return ""


## A guess this far wrong used to be put right in one jump (#3131).
func test_a_wrong_guess_of_nine_metres_glides() -> String:
	var ticks: int = _ticks_to_take(9.0, FAR, OtherShipGlide.DEFAULTS["max_step_m"])
	return "" if ticks > 1 and ticks <= 31 else "9 m took %d ticks (-1: it jumped)" % ticks


func test_a_repair_is_taken_at_once() -> String:
	var ship: ShipState = _ship(Vector3.ZERO)
	var glide: OtherShipGlide = _corrected(_ship(Vector3(0.0, 0.0, 40.0), Basis(Vector3.UP, 1.0)), ship)
	glide.advance(ship, null)
	if glide.position != ship.position or glide.orientation != ship.orientation:
		return "after 40 m the ship is drawn at %s" % glide.position
	return ""


## The host's answer puts the teammate up against the own ship (#3131): it is drawn
## near its place on that very tick, and glides the rest. Not touching, it glides.
func test_a_ship_that_touches_the_own_ship_is_drawn_near_its_place() -> String:
	var numbers: Dictionary[String, float] = OtherShipGlide.DEFAULTS
	var ship: ShipState = _ship(Vector3.ZERO)
	var from: Vector3 = Vector3(0.0, 0.0, 7.0)
	var touching: OtherShipGlide = _corrected(_ship(from), ship)
	touching.advance(ship, null, Vector3(0.0, 0.0, -2.0))
	if not is_equal_approx(touching.position.z, numbers["touch_off_m"]):
		return "touching, the ship is drawn %s off its place" % touching.position
	touching.advance(ship, null, Vector3(0.0, 0.0, -2.0))
	if not is_equal_approx(touching.position.z, numbers["touch_off_m"] - numbers["near_step_m"]):
		return "a tick later the ship is drawn %s off its place" % touching.position
	var beside: OtherShipGlide = _corrected(_ship(from), ship)
	beside.advance(ship, null, Vector3(0.0, 0.0, -numbers["touch_m"] - 0.1))
	if not is_equal_approx(beside.position.z, from.z - numbers["near_step_m"]):
		return "not touching, the ship is drawn %s off its place" % beside.position
	return ""


## Nor is it drawn in rock when it is taken there.
func test_a_ship_that_touches_the_own_ship_at_a_wall_stays_inside() -> String:
	var walls: BoxUnion = BoxUnion.new([BoxBounds.new(Vector3(-5, -5, -5), Vector3(5, 5, 5)),
			BoxBounds.new(Vector3(3, -5, -5), Vector3(5, 5, 20))] as Array[BoxBounds])
	var margin: float = OtherShipGlide.DEFAULTS["wall_margin_m"]
	var ship: ShipState = _ship(Vector3(0.0, 0.0, 3.8))
	var glide: OtherShipGlide = _corrected(_ship(Vector3(4.0, 0.0, 9.0)), ship)
	glide.advance(ship, OtherShipGlide.room_in(walls, margin), Vector3(-2.0, 0.0, 3.8))
	if not walls.holds(glide.position, margin - 0.001):
		return "the ship is drawn at %s, in or at a wall" % glide.position
	return ""


func test_a_corrected_turn_is_taken_smoothly() -> String:
	var ship: ShipState = _ship(Vector3.ZERO, Basis(Vector3.UP, 0.7))
	var glide: OtherShipGlide = _corrected(_ship(Vector3.ZERO, Basis(Vector3.RIGHT, 0.5)), ship)
	var last: Quaternion = Quaternion(Vector3.RIGHT, 0.5)
	for tick: int in 30:
		glide.advance(ship, null)
		var now: Quaternion = glide.orientation.get_rotation_quaternion()
		var turned: float = rad_to_deg(now.angle_to(last))
		if turned > OtherShipGlide.DEFAULTS["max_turn_deg"] + 0.05:
			return "tick %d turned the ship %.1f degrees" % [tick, turned]
		if glide.orientation == ship.orientation:
			return "" if tick > 4 else "the turn was taken in %d ticks" % (tick + 1)
		last = now
	return "the turn was not taken in half a second"


func test_own_motion_is_drawn_as_it_is_and_asking_twice_adds_nothing() -> String:
	var ship: ShipState = _ship(Vector3.ZERO)
	var glide: OtherShipGlide = OtherShipGlide.new()
	glide.place(ship)
	for tick: int in 5:
		glide.correct(ship)
		glide.correct(ship)
		ship.position += Vector3(0.4, 0.0, 0.0)
		ship.orientation = Basis(Vector3.UP, 0.05 * tick)
		glide.advance(ship, null)
		if glide.position != ship.position or glide.orientation != ship.orientation:
			return "tick %d draws the ship at %s, it is at %s" % [tick, glide.position, ship.position]
	return ""


## Glides a ship corrected from `from` to `to` inside `walls`: "" when it got
## there and was never nearer to a wall than the margin nor, unless rock was in the
## way (`across`), moved further than twice the most a glide takes in a tick.
static func _glide_in(walls: BoxUnion, from: Vector3, to: Vector3, across: bool) -> String:
	var numbers: Dictionary[String, float] = OtherShipGlide.DEFAULTS
	var room: BoxUnion = OtherShipGlide.room_in(walls, numbers["wall_margin_m"])
	var ship: ShipState = _ship(to)
	var glide: OtherShipGlide = _corrected(_ship(from), ship)
	var last: Vector3 = glide.position
	for tick: int in 60:
		glide.advance(ship, room)
		if not walls.holds(glide.position, numbers["wall_margin_m"] - 0.001):
			return "tick %d draws the ship at %s, in or at a wall" % [tick, glide.position]
		if not across and glide.position.distance_to(last) > 2.0 * numbers["max_step_m"]:
			return "tick %d moved the drawn ship from %s to %s" % [tick, last, glide.position]
		last = glide.position
	return "" if last == to else "the ship is still drawn at %s" % last


## A ship flying on towards the wall at x = 5 while it still glides: the guess
## plus what is left would be behind the wall.
func test_a_wall_bends_the_glide_and_does_not_stop_it() -> String:
	var walls: BoxUnion = BoxUnion.new([BoxBounds.new(Vector3(-5, -5, -5), Vector3(5, 5, 5))] as Array[BoxBounds])
	var room: BoxUnion = OtherShipGlide.room_in(walls, OtherShipGlide.DEFAULTS["wall_margin_m"])
	var ship: ShipState = _ship(Vector3(0.0, 0.0, 0.0))
	var glide: OtherShipGlide = _corrected(_ship(Vector3(4.0, 3.0, 0.0)), ship)
	var last: Vector3 = glide.position
	for tick: int in 30:
		glide.correct(ship)
		var step: float = 0.4 if ship.position.x < 3.6 else 0.0
		ship.position.x += step
		glide.advance(ship, room)
		if not walls.holds(glide.position, OtherShipGlide.DEFAULTS["wall_margin_m"] - 0.001):
			return "tick %d draws the ship at %s, in or at the wall" % [tick, glide.position]
		if glide.position.distance_to(last) > step + OtherShipGlide.DEFAULTS["max_step_m"] + 0.001:
			return "tick %d moved the drawn ship from %s to %s" % [tick, last, glide.position]
		last = glide.position
	return "" if last == ship.position else "the ship is still drawn at %s" % last


## Two rooms joined round a corner, and two with rock between them.
func test_rock_between_the_two_places_is_never_drawn_in() -> String:
	var corner: BoxUnion = BoxUnion.new([BoxBounds.new(Vector3(-5, -5, -5), Vector3(5, 5, 5)),
			BoxBounds.new(Vector3(1, -5, -5), Vector3(5, 5, 20))] as Array[BoxBounds])
	var problem: String = _glide_in(corner, Vector3(2.0, 0.0, 7.0), Vector3(-2.0, 0.0, 4.0), true)
	if not problem.is_empty():
		return "round a corner: %s" % problem
	var apart: BoxUnion = BoxUnion.new([BoxBounds.new(Vector3(-5, -5, -5), Vector3(0, 5, 5)),
			BoxBounds.new(Vector3(2, -5, -5), Vector3(8, 5, 5))] as Array[BoxBounds])
	problem = _glide_in(apart, Vector3(4.0, 0.0, 0.0), Vector3(-2.0, 0.0, 0.0), true)
	if not problem.is_empty():
		return "through a wall: %s" % problem
	return _glide_in(corner, Vector3(3.0, 0.0, 12.0), Vector3(3.0, 0.0, 6.0), false)
