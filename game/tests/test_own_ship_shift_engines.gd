extends RefCounted

## The glide of the own ship covers the worst cut in the connection with every engine
## part (#3255, MP-6, MP-8, CMF-8, ARC-4). How far off a cut can leave the ship is worked
## out from the ship file and the part files, so a faster part cannot bring back a jump
## unnoticed. The afterburner is left out, as record 0026 has it.

const SHIP_PATH: String = "res://data/ships/default_ship.json"
## Ten seconds from rest, after which no engine part gains speed any more.
const TO_FULL_SPEED_TICKS: int = 600
## The most a drawn ship may move in a tick beyond its own flight.
const MOST_BEYOND_M: float = 0.152
## Time for the longest glide, which takes 147 ticks, to end.
const FLY_ON_TICKS: int = 150
## What the glide covered before #3255.
const OLD_AT_ONCE_M: float = 14.0


## The shipped ship's numbers with `part` fitted; null for none.
static func tuning_with(part: ShipPartDef) -> ShipTuning:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SHIP_PATH))
	var fitted: Array[ShipPartDef] = []
	if part != null:
		fitted.append(part)
	return ShipTuning.parse_json(JSON.stringify(ShipPartDef.apply(data, fitted)))


static func part_named(id: String) -> ShipPartDef:
	var file: String = id + ".json"
	return ShipPartDef.parse_json(FileAccess.get_file_as_string(ShipPartDef.PARTS_DIR.path_join(file)), file)


## How far apart a cut can bring the two places of a ship with `part` that is flown flat
## out: the headset flies on for `MAX_AHEAD` ticks and then waits, while the host, which
## hears nothing, lets it drift. This is for an answer that comes in one piece;
## `test_own_ship_shift_bursts.gd` has the one that comes in two, which leaves it further off.
static func _furthest_apart_m(part: ShipPartDef) -> float:
	var tuning: ShipTuning = tuning_with(part)
	var flown: ShipState = ShipState.new()
	var drifting: ShipState = ShipState.new()
	for ship: ShipState in [flown, drifting]:
		tuning.apply_to(ship)
		for tick: int in TO_FULL_SPEED_TICKS:
			ship.step(Vector3.FORWARD, Vector3.ZERO)
	var furthest: float = 0.0
	for tick: int in ClientPrediction.MAX_AHEAD:
		flown.step(Vector3.FORWARD, Vector3.ZERO)
		drifting.step(Vector3.ZERO, Vector3.ZERO)
		furthest = maxf(furthest, flown.position.distance_to(drifting.position))
	return furthest


## "" when a glide of up to `at_once_m` covers a cut with `part`.
static func _not_covered(part: ShipPartDef, at_once_m: float) -> String:
	var apart: float = _furthest_apart_m(part)
	if apart <= at_once_m:
		return ""
	return "with %s a cut leaves the ship %.1f m off, and only %.1f m glide" % [
			"no engine part" if part == null else part.id, apart, at_once_m]


func test_the_file_and_the_defaults_glide_as_far() -> String:
	var read: Dictionary[String, float] = OwnShipShift.new().numbers
	if read != OwnShipShift.DEFAULTS:
		return "the file has %s, the defaults are %s" % [read, OwnShipShift.DEFAULTS]
	return ""


func test_the_glide_covers_a_cut_with_every_engine_part() -> String:
	var at_once_m: float = OwnShipShift.new().numbers["at_once_m"]
	var problem: String = _not_covered(null, at_once_m)
	var engines: int = 0
	for file: String in DirAccess.get_files_at(ShipPartDef.PARTS_DIR):
		if not file.ends_with(".json"):
			continue
		var part: ShipPartDef = part_named(file.get_basename())
		if part.error != "":
			return part.error
		if part.kind == "engine":
			engines += 1
			if problem == "":
				problem = _not_covered(part, at_once_m)
	return problem if engines > 0 else "no engine part was found"


## The check itself: it sees the part that was too fast for the glide of 14 m, and one
## that would be too fast for the glide of today.
func test_a_part_too_fast_for_the_glide_is_caught() -> String:
	if _not_covered(part_named("coldfire_nozzle"), OLD_AT_ONCE_M) == "":
		return "the Coldfire Nozzle passes with a glide of %.0f m" % OLD_AT_ONCE_M
	var faster: ShipPartDef = ShipPartDef.new()
	faster.id = "a_faster_part"
	faster.kind = "engine"
	faster.stats = {"max_speed": 2.0, "acceleration": 2.0}
	return "" if _not_covered(faster, OwnShipShift.new().numbers["at_once_m"]) != "" else "a cruise of 39 m/s passes"


## A flight with the Coldfire Nozzle through the longest cut a headset flies on in. The
## host's ticks come all at once at the end of it, so the ship is moved by exactly what
## `_furthest_apart_m` works out.
## Returns the furthest it was moved and the most a tick moved the drawn ship beyond its
## own flight, in metres.
static func _fly_through_a_cut(at_once_m: float) -> Vector2:
	var agreed: Sim = Sim.new(1, 1)
	tuning_with(part_named("coldfire_nozzle")).apply_to(agreed.ships[0])
	var prediction: ClientPrediction = ClientPrediction.new(agreed)
	prediction.own_ship = 0
	var shift: OwnShipShift = OwnShipShift.new(prediction)
	shift.numbers = shift.numbers.duplicate()
	shift.numbers["at_once_m"] = at_once_m
	var ahead: ShipInput = ShipInput.new(Vector3i(0, 0, -ShipInput.SCALE))
	var drawn: Vector3 = agreed.ships[0].position
	var most: float = 0.0
	var cut_ends: int = TO_FULL_SPEED_TICKS + ClientPrediction.MAX_AHEAD
	for tick: int in cut_ends + FLY_ON_TICKS:
		if tick < TO_FULL_SPEED_TICKS or tick >= cut_ends:
			# What the host did with the ticks it heard nothing of, then this one.
			while agreed.tick < tick:
				_agree(agreed, prediction, ShipInput.new())
			prediction.apply_own(ahead)
			_agree(agreed, prediction, ahead)
		else:
			prediction.apply_own(ahead)
		var ship: ShipState = ShipState.new()
		ship.position = prediction.predicted.ships[0].position
		shift.draw(ship, null)
		var flown: float = prediction.predicted.ships[0].velocity.length() * ShipState.TICK_DT
		most = maxf(most, ship.position.distance_to(drawn) - flown)
		drawn = ship.position
	return Vector2(prediction.largest_correction_m, most)


static func _agree(agreed: Sim, prediction: ClientPrediction, input: ShipInput) -> void:
	var inputs: Array[ShipInput] = [input]
	agreed.step(inputs)
	prediction.on_agreed(agreed, inputs)


func test_a_flight_with_the_fastest_engine_glides_after_the_longest_cut() -> String:
	var flight: Vector2 = _fly_through_a_cut(OwnShipShift.new().numbers["at_once_m"])
	if flight.y > MOST_BEYOND_M:
		return "a tick moved the drawn ship %.2f m beyond its flight" % flight.y
	if flight.x <= OLD_AT_ONCE_M:
		return "the cut moved the ship only %.2f m" % flight.x
	if _fly_through_a_cut(OLD_AT_ONCE_M).y <= MOST_BEYOND_M:
		return "with a glide of %.0f m the same flight does not jump, so it shows nothing" % OLD_AT_ONCE_M
	return ""
