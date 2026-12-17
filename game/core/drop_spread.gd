class_name DropSpread
extends RefCounted

## How a destroyed robot's components burst out of its spot and settle apart
## (#2563, CRF-1, SLV-1, ARC-4): the optional block `drop_spread` of
## `data/components/pickup.json`. The owner found every heap of a drop piled
## on the one spot with the dropped gun or part, so the pieces now spread to
## a ring round the spot while the gun or part keeps the spot.
##
## Each heap of one robot's drop gets a place on a ring of up to `spread_m`
## round the spot, drawn from the robot's own seeded stream (the run seed
## salted with its spawn number, as its drop roll is), so the same seed and
## inputs give the same places (ARC-1, ARC-2). Two places of the drop, and a
## place and the spot, are at least `min_gap_m` apart. A place that would be
## in rock, in a lip, in debris or in the reactor, or outside the box the
## robot died in, is pulled back along its line until it is clear by
## `clearance_m` (`DropSpreadPlace`); a place that cannot be made clear and
## apart leaves that heap on the spot. The heap then moves there over
## `spread_seconds`, eased to a stop, and stays: settled heaps never push each
## other, and a ship still takes one by flying through it.
##
## `spread_m` 0, or no block at all, drops every heap on the spot as before
## #2563, and adds nothing to the state hash, so earlier replays keep theirs.

const KEY: String = "drop_spread"
## Every key of the block; all are required and no others are allowed.
const KEYS: Array[String] = ["spread_m", "min_gap_m", "spread_seconds", "clearance_m"]
const SPREAD_MAX: float = 10.0
const SECONDS_MAX: float = 5.0
const CLEARANCE_MAX: float = 2.0
## Mixed into the spread's seed so it never repeats the drop roll's stream:
## a robot's drop is rolled exactly as before and only then placed.
const STREAM_SALT: String = "component spread"

## Largest distance from the spot a heap may settle at, metres. 0 is off.
var spread_m: float = 0.0
## Least distance between two settled heaps of one drop, and from the spot.
var min_gap_m: float = 0.0
## How long a heap takes to reach its place.
var spread_seconds: float = 0.0
## Room a heap keeps from any wall or solid, metres; above 0.
var clearance_m: float = 0.3


## Reads the block, or null with `problem` holding a message naming the key.
static func read(value: Variant, problem: Array[String]) -> DropSpread:
	if typeof(value) != TYPE_DICTIONARY:
		problem.append("key \"%s\" must be an object" % KEY)
		return null
	var data: Dictionary = value
	for key: Variant in data:
		if typeof(key) != TYPE_STRING or not KEYS.has(key):
			problem.append("%s: unknown key \"%s\"" % [KEY, str(key)])
			return null
	var limits: Dictionary[String, float] = {"spread_m": SPREAD_MAX, "min_gap_m": SPREAD_MAX,
		"spread_seconds": SECONDS_MAX, "clearance_m": CLEARANCE_MAX}
	var numbers: Dictionary[String, float] = {}
	for key: String in KEYS:
		if not data.has(key):
			problem.append("%s: missing key \"%s\"" % [KEY, key])
			return null
		var number: Variant = data[key]
		# A bool must not pass as 0 or 1.
		if typeof(number) != TYPE_FLOAT and typeof(number) != TYPE_INT \
				or float(number) < 0.0 or float(number) > limits[key]:
			problem.append("%s: key \"%s\" is %s, must be a number 0 to %s" % [KEY, key,
				str(number), limits[key]])
			return null
		numbers[key] = float(number)
	if numbers["clearance_m"] <= 0.0:
		problem.append("%s: key \"clearance_m\" must be above 0" % KEY)
		return null
	if numbers["spread_m"] > 0.0 and numbers["min_gap_m"] > numbers["spread_m"]:
		problem.append("%s: key \"min_gap_m\" is %s, must be at most spread_m %s" % [KEY,
			numbers["min_gap_m"], numbers["spread_m"]])
		return null
	var spread: DropSpread = DropSpread.new()
	spread.spread_m = numbers["spread_m"]
	spread.min_gap_m = numbers["min_gap_m"]
	spread.spread_seconds = numbers["spread_seconds"]
	spread.clearance_m = numbers["clearance_m"]
	return spread


## True when drops spread at all.
func is_on() -> bool:
	return spread_m > 0.0


## Ticks a heap takes to reach its place; at least one, so a spread of
## 0 seconds still lands on the next tick.
func ticks() -> int:
	return maxi(1, roundi(spread_seconds / ShipState.TICK_DT))


## The block as the data file writes it, for the replay's components line.
func to_data() -> Dictionary:
	return {"spread_m": spread_m, "min_gap_m": min_gap_m, "spread_seconds": spread_seconds,
		"clearance_m": clearance_m}


func values_hash() -> int:
	return hash([KEY, spread_m, min_gap_m, spread_seconds, clearance_m])


## Gives each heap of `items`, one robot's drop at `spot`, its place and starts
## it moving there; the robot had spawn number `serial` in a run with
## `run_seed`. Nothing moves while the spread is off.
func place(sim: Sim, items: Array[ComponentItem], spot: Vector3, run_seed: int,
		serial: int) -> void:
	if not is_on() or items.is_empty():
		return
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = hash([run_seed, STREAM_SALT, serial])
	var offset: float = rng.randf() * TAU
	# Every draw is made up front, so a heap that finds no room never shifts
	# the next heap's place.
	var reach: Array[float] = []
	for item: ComponentItem in items:
		reach.append(spread_m * (0.75 + 0.25 * rng.randf()))
	var placer: DropSpreadPlace = DropSpreadPlace.new(sim, self, spot)
	var step: float = TAU / float(items.size())
	var ticks_to_go: int = ticks()
	for index: int in items.size():
		var target: Vector3 = placer.find(offset + step * float(index), step, reach[index])
		if target == spot:
			continue
		var item: ComponentItem = items[index]
		item.spread_from = spot
		item.spread_to = target
		item.spread_ticks = ticks_to_go
		item.spread_tick = 0


## Moves every heap still on its way one tick nearer its place, easing out so
## it bursts from the spot and settles; a heap that arrives is left exactly at
## its place and stops counting.
static func advance(sim: Sim) -> void:
	for item: ComponentItem in sim.components:
		if item.spread_ticks <= 0:
			continue
		item.spread_tick += 1
		if item.spread_tick >= item.spread_ticks:
			item.position = item.spread_to
			item.spread_ticks = 0
			item.spread_tick = 0
			continue
		var t: float = float(item.spread_tick) / float(item.spread_ticks)
		var eased: float = 1.0 - (1.0 - t) * (1.0 - t)
		item.position = item.spread_from.lerp(item.spread_to, eased)
