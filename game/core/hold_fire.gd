class_name HoldFire
extends RefCounted

## The rule that robots do not shoot in the first seconds of a run's level, so a
## pilot is never hit before they can act (#3098, CMB-3, GEN-3). Held by
## `SimRules.hold_fire`, null while it is off: then robots shoot from the first
## tick, as they always did. Read from `data/run/hold_fire.json`; core opens no
## files, so the caller hands the text to `parse_json` and the rule to `install`.
##
## Robots still wake, turn and move in that time, and wind up for their first
## burst only after it. A ship that hits a robot gives the time up for itself:
## from then on every robot may shoot at it, and turns to it even when a teammate
## is nearer, so nobody gets free kills. A teammate who has hit nothing stays safe.
##
## The rule is not hashed, like the others: what it does shows in the robots and
## shots. Who gave the time up is state (`Sim.fire_drawn_by`) and is.

const SECONDS_KEY: String = "seconds"
## Bound that only refuses nonsense: a level half a minute without a shot.
const MAX_SECONDS: float = 30.0
const TICKS_PER_SECOND: int = 60

## Seconds from the level's first tick in which robots hold their fire.
var seconds: float = 3.0
## Set by `parse_json` when the text was rejected; empty otherwise.
var error: String = ""


## Parses the text of the rule's data file: one JSON object holding
## `SECONDS_KEY` as a number and nothing else. On failure the returned rule has
## `error` set, naming the key.
static func parse_json(text: String) -> HoldFire:
	var json: JSON = JSON.new()
	if json.parse(text) != OK:
		return _rejected("invalid JSON at line %d: %s" % [json.get_error_line(),
			json.get_error_message()])
	if typeof(json.data) != TYPE_DICTIONARY:
		return _rejected("top level must be a JSON object")
	var data: Dictionary = json.data
	for key: Variant in data:
		if key != SECONDS_KEY:
			return _rejected("unknown key \"%s\"" % str(key))
	if not data.has(SECONDS_KEY):
		return _rejected("missing key \"%s\"" % SECONDS_KEY)
	var value: Variant = data[SECONDS_KEY]
	# A bool must not pass as 0 or 1.
	if typeof(value) != TYPE_FLOAT and typeof(value) != TYPE_INT:
		return _rejected("key \"%s\" must be a number" % SECONDS_KEY)
	if float(value) <= 0.0 or float(value) > MAX_SECONDS:
		return _rejected("key \"%s\" is %s, must be above 0 and at most %s" % [
			SECONDS_KEY, float(value), MAX_SECONDS])
	var rule: HoldFire = HoldFire.new()
	rule.seconds = float(value)
	return rule


## Switches the rule on in `sim`, or off with null. Returns "" or the problem,
## changing nothing. Here because `Sim` is at its size limit.
static func install(sim: Sim, rule: HoldFire) -> String:
	return sim.rules.set_hold_fire(rule, sim.tick != 0)


## The rule as its data file writes it, at full precision, so a replay reads
## back exactly the time flown.
func to_json() -> String:
	return JSON.stringify({SECONDS_KEY: seconds}, "", true, true)


## The first tick a robot may fire on.
func ticks() -> int:
	return ceili(seconds * TICKS_PER_SECOND)


## True while `sim`'s robots hold their fire on ships that have hit none of them.
static func active(sim: Sim) -> bool:
	return sim.rules.hold_fire != null and sim.tick < sim.rules.hold_fire.ticks()


## Remembers every ship that hit a robot this tick. Called before the robots
## fire, once the tick's hits are in `sim.last_events`.
static func note_hits(sim: Sim) -> void:
	if not active(sim):
		return
	for event: SimEvent in sim.last_events:
		if event.kind == SimEvent.Kind.ROBOT_HIT:
			sim.fire_drawn_by |= 1 << event.ship


## The live ship a robot at `point` turns to: the nearest, but while the time runs
## the nearest that drew fire, if one did. A nearer ship that has hit nothing may
## not be shot at, so it must not shield the one that is shooting (#3098).
static func target_from(sim: Sim, point: Vector3) -> ShipState:
	if sim.fire_drawn_by == 0 or not active(sim):
		return sim.nearest_live_ship(point)
	var best: ShipState = null
	var best_distance: float = INF
	for index: int in sim.ships.size():
		var ship: ShipState = sim.ships[index]
		if sim.fire_drawn_by & (1 << index) == 0 or ship.hull <= 0.0 or ship.escaped:
			continue
		var distance: float = point.distance_squared_to(ship.position)
		if distance < best_distance:
			best = ship
			best_distance = distance
	return best if best != null else sim.nearest_live_ship(point)


## `target` when a robot may shoot at it now, else null, which a robot takes as
## having nobody to shoot at.
static func allowed(sim: Sim, target: ShipState) -> ShipState:
	if target == null or not active(sim) or sim.fire_drawn_by & (1 << sim.ships.find(target)) != 0:
		return target
	return null


static func _rejected(reason: String) -> HoldFire:
	var rule: HoldFire = HoldFire.new()
	rule.error = reason
	return rule
