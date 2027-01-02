extends RefCounted

## After a cut the host's missed ticks can come in two bursts (#3381, MP-6, MP-8, CMF-8).
## The pilot flies on between them, and the second correction is added to a glide that has
## only begun. Here the packets' times are given, without a network, so each flight is the
## same every time. The afterburner is left out, as record 0026 has it.

const EngineTest := preload("res://tests/test_own_ship_shift_engines.gd")
const FASTEST: String = "coldfire_nozzle"
## What the glide covered before #3381.
const OLD_AT_ONCE_M: float = 15.0
const TO_FULL_SPEED_TICKS: int = 300
## The lead at 150 ms one way: the inputs the host still had when the cut began.
const LEAD_TICKS: int = 18
## Flown on for the longest glide, 22 m at 0.15 m a tick, to end.
const GLIDE_TICKS: int = 150
## Two flights that were traced over a real connection, each as the ticks the host flew alone
## in the first answer, those in the second, and the ticks from one to the other. In the
## first answer's 43 the host went from tick 100 to 143. In #3255 it was at 160 then and the
## second answer came soon. In #3381 that one came 43 ticks later, with 67 more.
const TRACED: Array[Vector3i] = [Vector3i(43, 17, 9), Vector3i(43, 67, 43)]
## What is searched for the furthest: the ticks in each burst and the gap. More of either
## adds nothing, because the headset then waits at `MAX_AHEAD` and the host's ship stands.
const FIRSTS: Array[int] = [24, 32, 40, 48]
const RESTS: Array[int] = [40, 60]
const GAPS: Array[int] = [9, 30, 50]

## By engine part: the game at full speed, from which its flights start.
var _at_speed: Dictionary[String, Sim] = {}


## Flown from the tick the cut begins. The first answer comes when the headset has flown
## all it may. `x` is the furthest the ship was drawn from its place, `y` the most a tick
## moved it beyond its own flight, and `z` what is left of the glide at the end, in metres.
func _fly(part: ShipPartDef, first: int, rest: int, gap: int, at_once_m: float, fly_on: int = GLIDE_TICKS) -> Vector3:
	var agreed: Sim = _sim_at_speed(part)
	var prediction: ClientPrediction = ClientPrediction.new(agreed)
	prediction.own_ship = 0
	prediction.local_tick = agreed.tick
	var shift: OwnShipShift = OwnShipShift.new(prediction)
	shift.numbers = shift.numbers.duplicate()
	shift.numbers["at_once_m"] = at_once_m
	var ahead: ShipInput = ShipInput.new(Vector3i(0, 0, -ShipInput.SCALE))
	var drawn: Vector3 = agreed.ships[0].position
	var seen: Vector3 = Vector3.ZERO
	var second_at: int = ClientPrediction.MAX_AHEAD + gap
	for frame: int in second_at + LEAD_TICKS + fly_on:
		if frame == ClientPrediction.MAX_AHEAD:
			_agree(agreed, prediction, first, ShipInput.new())
		elif frame == second_at:
			_agree(agreed, prediction, rest, ShipInput.new())
		elif frame > second_at + LEAD_TICKS:
			_agree(agreed, prediction, 1, ahead)
		else:
			prediction.fly_again()
		if not prediction.can_sample(agreed.tick):
			continue
		prediction.apply_own(ahead)
		var ship: ShipState = ShipState.new()
		ship.position = prediction.predicted.ships[0].position
		shift.draw(ship, null)
		var flown: float = prediction.predicted.ships[0].velocity.length() * ShipState.TICK_DT
		seen.x = maxf(seen.x, shift.shift_m.length())
		seen.y = maxf(seen.y, ship.position.distance_to(drawn) - flown)
		drawn = ship.position
	seen.z = shift.shift_m.length()
	return seen


## The host's answer: `ticks` more, all flown on `input`, in one go.
static func _agree(agreed: Sim, prediction: ClientPrediction, ticks: int, input: ShipInput) -> void:
	var inputs: Array[ShipInput] = [input]
	for tick: int in ticks:
		agreed.step(inputs)
	prediction.on_agreed(agreed, inputs)


func _sim_at_speed(part: ShipPartDef) -> Sim:
	var id: String = "" if part == null else part.id
	if not _at_speed.has(id):
		var sim: Sim = Sim.new(1, 1)
		EngineTest.tuning_with(part).apply_to(sim.ships[0])
		var ahead: Array[ShipInput] = [ShipInput.new(Vector3i(0, 0, -ShipInput.SCALE))]
		for tick: int in TO_FULL_SPEED_TICKS:
			sim.step(ahead)
		_at_speed[id] = sim
	var copy: Sim = Sim.new(1, 1)
	SimSnapshot.copy(_at_speed[id], copy)
	return copy


## The furthest any two bursts leave a ship with `part` from its place.
func _furthest_m(part: ShipPartDef) -> float:
	var furthest: float = 0.0
	for first: int in FIRSTS:
		for rest: int in RESTS:
			for gap: int in GAPS:
				furthest = maxf(furthest, _fly(part, first, rest, gap, INF, 0).x)
	return furthest


func test_the_traced_flights_glide() -> String:
	var part: ShipPartDef = EngineTest.part_named(FASTEST)
	for traced: Vector3i in TRACED:
		var flight: Vector3 = _fly(part, traced.x, traced.y, traced.z, OwnShipShift.new().numbers["at_once_m"])
		if flight.y > EngineTest.MOST_BEYOND_M:
			return "%s: a tick moved the drawn ship %.2f m beyond its flight" % [traced, flight.y]
		if flight.z > 0.0:
			return "%s: the ship is still drawn %.2f m off its place" % [traced, flight.z]
		if _fly(part, traced.x, traced.y, traced.z, OLD_AT_ONCE_M).y <= EngineTest.MOST_BEYOND_M:
			return "%s does not jump with a glide of %.0f m, so it shows nothing" % [traced, OLD_AT_ONCE_M]
	return ""


func test_the_glide_covers_two_bursts_with_every_engine_part() -> String:
	var at_once_m: float = OwnShipShift.new().numbers["at_once_m"]
	var parts: Array[ShipPartDef] = [null]
	for file: String in DirAccess.get_files_at(ShipPartDef.PARTS_DIR):
		if file.ends_with(".json"):
			var part: ShipPartDef = EngineTest.part_named(file.get_basename())
			if part.kind == "engine":
				parts.append(part)
	var seen: PackedStringArray = PackedStringArray()
	var problem: String = "" if parts.size() > 1 else "no engine part was found"
	for part: ShipPartDef in parts:
		var id: String = "no engine part" if part == null else part.id
		var furthest: float = _furthest_m(part)
		seen.append("%s %.1f m" % [id, furthest])
		if problem == "" and furthest > at_once_m:
			problem = "with %s two bursts leave the ship %.1f m off, and only %.1f m glide" % [id, furthest, at_once_m]
	print("  furthest off after two bursts: " + ", ".join(seen))
	return problem


## The check itself sees a part that would be too fast.
func test_a_part_too_fast_for_two_bursts_is_caught() -> String:
	var faster: ShipPartDef = ShipPartDef.new()
	faster.id = "a_faster_part"
	faster.kind = "engine"
	faster.stats = {"max_speed": 1.4, "acceleration": 1.4}
	var furthest: float = _furthest_m(faster)
	return "" if furthest > OwnShipShift.new().numbers["at_once_m"] else "a cruise of 27 m/s is only %.1f m off" % furthest
