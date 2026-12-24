class_name OwnShipShift
extends RefCounted

## How far from its simulated place the player's own ship is drawn in co-op
## (#2959, MP-6). The host's answer can put the ship flown ahead somewhere else
## in one step, and the view would jump with it. So the ship is drawn where it
## was, and the difference is taken over the next few ticks.
##
## Only the position the session hands the view changes. The simulation, the
## inputs and the orientation never do, so the aim stays where the simulation
## has it and the view never turns by itself (MP-2, ARC-3, CMF-3).
##
## Counts in ticks and reads no clock (ARC-1).

const FILE: String = "res://data/coop/own_ship_shift.json"
## Used when the file is rejected, so a bad file never stops a game. The keys:
## - `take_seconds`: a correction is fully taken within this time;
## - `max_step_m`: the most one tick may take, which comes before the time;
## - `at_once_m`: a ship drawn further off than this is put right in one step
##   (a repair, a rejoin), because gliding that far would be flying blind;
## - `wall_margin_m`: how near a wall the ship may be drawn by a shift. Below the
##   ship's radius, or a ship touching a wall would have no room for one.
const DEFAULTS: Dictionary[String, float] = {
	"take_seconds": 0.4, "max_step_m": 0.15, "at_once_m": 8.0, "wall_margin_m": 0.5}
const LIMITS: Dictionary[String, float] = {
	"take_seconds": 0.5, "max_step_m": 0.15, "at_once_m": 20.0, "wall_margin_m": 0.9}

## The numbers in use, by the keys of `DEFAULTS`.
var numbers: Dictionary[String, float] = DEFAULTS
## The drawn position less the simulated one, metres.
var shift_m: Vector3 = Vector3.ZERO

var _prediction: ClientPrediction = null
## Metres taken each tick. It only grows while a shift is left, so whatever is
## added later never makes an earlier correction take longer.
var _step_m: float = 0.0
## The level with every wall moved in by the margin, and the walls it is of.
var _room: BoxUnion = null
var _room_of: BoxUnion = null


## `prediction` flies the ship and says how far each correction moved it.
func _init(prediction: ClientPrediction = null, file: String = FILE) -> void:
	_prediction = prediction
	var read: Dictionary[String, float] = parse(FileAccess.get_file_as_string(file))
	if read.is_empty():
		push_warning("%s needs exactly %s, each above 0 and at most %s; using %s" % [
				file, DEFAULTS.keys(), LIMITS.values(), DEFAULTS.values()])
		return
	numbers = read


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


## Moves `ship`, the view's copy of the own ship after a tick flown in `walls`,
## to where it is drawn. Once per tick flown. Without a shift it is not written,
## so the drawn pose is then exactly the simulated one.
func draw(ship: ShipState, walls: BoxUnion) -> void:
	advance(_prediction.take_moved(), ship.position, walls)
	if shift_m != Vector3.ZERO:
		ship.position += shift_m


## One tick: adds a correction that moved the ship by `moved`, takes a step off
## the shift, and cuts it short where a wall is between `at`, the ship's
## simulated place, and where it would be drawn.
func advance(moved: Vector3, at: Vector3, walls: BoxUnion) -> void:
	shift_m -= moved
	var left: float = shift_m.length()
	if left <= 0.0 or left > numbers["at_once_m"]:
		drop()
		return
	var ticks: float = maxf(floorf(numbers["take_seconds"] / ShipState.TICK_DT), 1.0)
	_step_m = minf(maxf(_step_m, left / ticks), numbers["max_step_m"])
	# The hair keeps rounding from leaving a last step of next to nothing.
	if left <= _step_m * 1.0001:
		drop()
		return
	shift_m *= (left - _step_m) / left
	var kept: float = LineOfSight.exit_fraction(_room_in(walls), at, at + shift_m)
	if kept >= 0.0:
		shift_m *= kept


## The ship is drawn where it is from now on.
func drop() -> void:
	shift_m = Vector3.ZERO
	_step_m = 0.0


## `walls` moved in by the margin, or null for open space. A line that stays in
## it keeps the margin from every wall, also in an opening between two boxes.
func _room_in(walls: BoxUnion) -> BoxUnion:
	if walls == _room_of:
		return _room
	_room_of = walls
	_room = null
	if walls == null:
		return null
	var margin: Vector3 = Vector3.ONE * numbers["wall_margin_m"]
	var boxes: Array[BoxBounds] = []
	for box: BoxBounds in walls.boxes:
		var middle: Vector3 = (box.min_corner + box.max_corner) * 0.5
		boxes.append(BoxBounds.new((box.min_corner + margin).min(middle), (box.max_corner - margin).max(middle)))
	_room = BoxUnion.new(boxes)
	return _room
