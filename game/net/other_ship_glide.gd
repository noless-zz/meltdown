class_name OtherShipGlide
extends RefCounted

## Where a teammate's ship is drawn in co-op while the game guesses where it is
## (#2964, MP-6, MP-10, decision record 0021). `ClientPrediction` flies every ship
## ahead of the agreed game, the others on the input the host last had from them,
## so the host's answer often puts a teammate somewhere else in one step. The ship
## is drawn where it was, and what is left between that and its new place, in
## metres and in turn, is taken over the next few ticks.
##
## One of these for each other ship. `correct` before a tick is flown, `advance`
## after it; what the ship did in between is its own motion and is drawn as it
## is. It only reads the sim (MP-2), and counts ticks, not a clock (ARC-1).
##
## Unlike the own ship's `OwnShipShift`, a wall does not cut the glide short but
## bends it: the ship is drawn at the nearest place inside the level, so it slides
## along the wall and does not jump from it. Only where rock lies between the two
## places, at a corner or a wall, does it cross that in one step: being drawn
## inside the level comes first.
##
## A glide cannot keep up when the answer moves the teammate right up to the own
## ship: the bump is felt on that tick or one of the next (#3131, record 0025). So while
## the two touch, a ship is drawn at most `touch_off_m` from its place.

const FILE: String = "res://data/coop/other_ship_glide.json"
## Used when the file is rejected, so a bad file never stops a game. The keys:
## - `take_seconds`: a correction is fully taken within this time;
## - `max_step_m` and `max_turn_deg`: the most one tick may take, which comes
##   before the time;
## - `near_m`: a teammate this near the own ship may be bumped into next, so it
##   glides faster, in `near_seconds` and `near_step_m` at most a tick;
## - `touch_m`: nearer than this the two ships touch (their centres are 2 m apart
##   then), and the teammate is drawn at most `touch_off_m` from its place,
##   however far that takes it in one tick;
## - `at_once_m`: a ship drawn further off than this is put right in one step (a
##   repair, a rejoin);
## - `wall_margin_m`: how near a wall a gliding ship is drawn. Under the ship's
##   radius, or one that touches a wall could not glide along it.
const DEFAULTS: Dictionary[String, float] = {"take_seconds": 0.3, "max_step_m": 0.3,
	"near_m": 8.0, "near_seconds": 0.1, "near_step_m": 1.0,
	"touch_m": 2.1, "touch_off_m": 2.5,
	"max_turn_deg": 6.0, "at_once_m": 10.0, "wall_margin_m": 0.9}
const LIMITS: Dictionary[String, float] = {"take_seconds": 0.5, "max_step_m": 0.5,
	"near_m": 30.0, "near_seconds": 0.5, "near_step_m": 1.5,
	"touch_m": 3.0, "touch_off_m": 5.0,
	"max_turn_deg": 15.0, "at_once_m": 20.0, "wall_margin_m": 0.95}

## The numbers in use, by the keys of `DEFAULTS`.
var numbers: Dictionary[String, float] = DEFAULTS
## Where the ship is drawn, and which way it faces.
var position: Vector3 = Vector3.ZERO
var orientation: Basis = Basis.IDENTITY
## The ship's velocity before the tick just flown, as the corrected game has it,
## so what it gained in that tick is its engine's push and never a correction.
var velocity_before: Vector3 = Vector3.ZERO

## The drawn place and facing less the guessed ones, still to be taken.
var _off_m: Vector3 = Vector3.ZERO
var _off_turn: Quaternion = Quaternion.IDENTITY
## Taken each tick. They only grow while something is left, so a later
## correction never makes an earlier one take longer.
var _step_m: float = 0.0
var _step_rad: float = 0.0
## Where the guess had the ship when it was last looked at.
var _place: Vector3 = Vector3.ZERO
var _facing: Quaternion = Quaternion.IDENTITY


func _init(p_numbers: Dictionary[String, float] = DEFAULTS) -> void:
	numbers = p_numbers


## The numbers of `file`, or the defaults with a warning.
static func load_numbers(file: String = FILE) -> Dictionary[String, float]:
	var read: Dictionary[String, float] = parse(FileAccess.get_file_as_string(file))
	if not read.is_empty():
		return read
	push_warning("%s needs exactly %s, each above 0 and at most %s; using %s" % [
			file, DEFAULTS.keys(), LIMITS.values(), DEFAULTS.values()])
	return DEFAULTS


## The numbers in `text`, or an empty dictionary when any is missing, unknown
## or out of range.
static func parse(text: String) -> Dictionary[String, float]:
	var none: Dictionary[String, float] = {}
	var json: JSON = JSON.new()
	if json.parse(text) != OK or typeof(json.data) != TYPE_DICTIONARY:
		return none
	var data: Dictionary = json.data
	var read: Dictionary[String, float] = {}
	for key: String in DEFAULTS:
		var value: Variant = data.get(key)
		if typeof(value) != TYPE_FLOAT and typeof(value) != TYPE_INT:
			return none
		var number: float = value
		if not (number > 0.0 and number <= LIMITS[key]):
			return none
		read[key] = number
	return read if data.size() == DEFAULTS.size() else none


## Draws the ship exactly where `ship`, the guess, has it.
func place(ship: ShipState) -> void:
	_drop()
	_look_at(ship)
	velocity_before = ship.velocity
	position = ship.position
	orientation = ship.orientation


## Before a tick: whatever moved or turned `ship` since the last one was the
## host's answer. Calling it again before the same tick adds nothing.
func correct(ship: ShipState) -> void:
	var facing: Quaternion = ship.orientation.get_rotation_quaternion()
	_off_m -= ship.position - _place
	if facing != _facing:
		_off_turn = (_off_turn * _facing * facing.inverse()).normalized()
	_look_at(ship)
	velocity_before = ship.velocity


## After a tick flown in the level `room` (`room_in`; null for open space) with
## the own ship at `own`: takes a step off what is left, and more while the two
## touch. Nothing left draws exactly the guess.
func advance(ship: ShipState, room: BoxUnion, own: Vector3 = Vector3.INF) -> void:
	_look_at(ship)
	var apart: float = own.distance_to(ship.position) if own.is_finite() else INF
	var near: bool = apart <= numbers["near_m"]
	var seconds: float = numbers["near_seconds" if near else "take_seconds"]
	var most_m: float = numbers["near_step_m" if near else "max_step_m"]
	var ticks: float = maxf(floorf(seconds / ShipState.TICK_DT), 1.0)
	var metres: float = _off_m.length()
	var turn: float = _off_turn.angle_to(Quaternion.IDENTITY)
	if metres > numbers["at_once_m"]:
		_drop()
	else:
		# The hair keeps rounding from leaving a last step of next to nothing.
		_step_m = minf(maxf(_step_m, metres / ticks), most_m)
		if metres <= _step_m * 1.0001:
			_off_m = Vector3.ZERO
			_step_m = 0.0
		else:
			_off_m *= (metres - _step_m) / metres
		_step_rad = minf(maxf(_step_rad, turn / ticks), deg_to_rad(numbers["max_turn_deg"]))
		if turn <= _step_rad * 1.0001:
			_off_turn = Quaternion.IDENTITY
			_step_rad = 0.0
		else:
			_off_turn = _off_turn.slerp(Quaternion.IDENTITY, _step_rad / turn)
	if apart <= numbers["touch_m"]:
		_off_m = _off_m.limit_length(numbers["touch_off_m"])
	position = ship.position
	if _off_m != Vector3.ZERO:
		position = nearest_in(room, ship.position + _off_m)
	orientation = ship.orientation
	if _off_turn != Quaternion.IDENTITY:
		orientation = Basis(_off_turn * _facing)


## `walls` with every box moved in by `margin`, or null for open space.
static func room_in(walls: BoxUnion, margin: float) -> BoxUnion:
	if walls == null:
		return null
	var by: Vector3 = Vector3.ONE * margin
	var boxes: Array[BoxBounds] = []
	for box: BoxBounds in walls.boxes:
		var middle: Vector3 = (box.min_corner + box.max_corner) * 0.5
		boxes.append(BoxBounds.new((box.min_corner + by).min(middle), (box.max_corner - by).max(middle)))
	return BoxUnion.new(boxes)


## The place in `room` nearest to `point`: `point` itself when it is inside.
static func nearest_in(room: BoxUnion, point: Vector3) -> Vector3:
	if room == null or room.boxes.is_empty():
		return point
	var best: Vector3 = point
	var best_distance: float = INF
	for box: BoxBounds in room.boxes:
		var inside: Vector3 = point.clamp(box.min_corner, box.max_corner)
		var distance: float = inside.distance_squared_to(point)
		if distance < best_distance:
			best = inside
			best_distance = distance
	return best


func _look_at(ship: ShipState) -> void:
	_place = ship.position
	_facing = ship.orientation.get_rotation_quaternion()


func _drop() -> void:
	_off_m = Vector3.ZERO
	_off_turn = Quaternion.IDENTITY
	_step_m = 0.0
	_step_rad = 0.0
