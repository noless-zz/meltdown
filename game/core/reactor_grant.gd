class_name ReactorGrant
extends RefCounted

## What destroying the reactor grants (#1540, CRF-1, CRF-7): a component kind
## no robot carries, given once to the ships' shared `Sim.collected` in the
## tick the reactor is destroyed, and so banked on escape and lost with the
## ship like any component (CRF-2). The count rises with run depth, so the
## kind follows progress in depth. Data, in `data/components/pickup.json`
## under the optional key `reactor_grant` (ARC-4):
##
##     "reactor_grant": {"id": "core_glass", "first_level": 2, "count": 1, "per_level": 1}
##
## At run depth `first_level` the reactor grants `count`, and `per_level` more
## for every level below that; shallower levels grant nothing. A level flown
## alone has no component rules and so no grant.
##
## The rules a level flies with carry the grant at that level's depth
## (`at_depth`). A grant of nothing is left out of the state hash and the
## replay, so every level it does not reach hashes and replays as before.

const KEYS: Array[String] = ["id", "first_level", "count", "per_level"]
const COUNT_MAX: int = ComponentDrop.COUNT_MAX

## Component kind id; a file in `ComponentList.COMPONENTS_DIR`.
var id: String = ""
## First run depth that grants anything, 1..`RunPlan.MOST_LEVELS`.
var first_level: int = 1
## Granted at `first_level`, 1..`COUNT_MAX`.
var count: int = 1
## Added for each level below `first_level`, 0..`COUNT_MAX`.
var per_level: int = 0
## The run depth of the level these rules fly; 1 until `at_depth`.
var depth: int = 1


## Reads the value of a `reactor_grant` key. Returns the grant, or null with
## `problem[0]` naming the key at fault.
static func read(value: Variant, problem: Array[String]) -> ReactorGrant:
	if typeof(value) != TYPE_DICTIONARY:
		problem.append("key \"reactor_grant\" must be a JSON object")
		return null
	var data: Dictionary = value
	for key: Variant in data:
		if typeof(key) != TYPE_STRING or not KEYS.has(key):
			problem.append("key \"reactor_grant\": unknown key \"%s\"" % str(key))
			return null
	for key: String in KEYS:
		if not data.has(key):
			problem.append("key \"reactor_grant\": missing key \"%s\"" % key)
			return null
	var message: String = ComponentDef.check_id("id", data["id"])
	if message != "":
		problem.append("key \"reactor_grant\": %s" % message)
		return null
	var grant: ReactorGrant = ReactorGrant.new()
	grant.id = data["id"]
	var limits: Dictionary[String, Vector2i] = {"first_level": Vector2i(1, RunPlan.MOST_LEVELS),
			"count": Vector2i(1, COUNT_MAX), "per_level": Vector2i(0, COUNT_MAX)}
	for key: String in limits:
		var number: Variant = data[key]
		# A bool must not pass as 0 or 1.
		if typeof(number) != TYPE_FLOAT and typeof(number) != TYPE_INT \
				or float(number) != floorf(float(number)) \
				or float(number) < float(limits[key].x) or float(number) > float(limits[key].y):
			problem.append("key \"reactor_grant\": key \"%s\" must be a whole number %d to %d" % [
					key, limits[key].x, limits[key].y])
			return null
		grant.set(key, int(number))
	return grant


## How many the reactor grants at run depth `p_depth`; 0 for a level shallower than `first_level`.
func amount_at(p_depth: int) -> int:
	if p_depth < first_level:
		return 0
	return count + per_level * (p_depth - first_level)


## How many the reactor of this level grants.
func amount() -> int:
	return amount_at(depth)


## This grant for a level of run depth `p_depth`.
func at_depth(p_depth: int) -> ReactorGrant:
	var copy: ReactorGrant = ReactorGrant.new()
	copy.id = id
	copy.first_level = first_level
	copy.count = count
	copy.per_level = per_level
	copy.depth = maxi(p_depth, 1)
	return copy


## The grant of this level as the data key writes it, for a replay: the amount
## as a flat count from depth 1, so the replay grants the same without
## knowing the run's depth. Only for an `amount` above 0.
func resolved() -> Dictionary:
	return {"id": id, "first_level": 1, "count": amount(), "per_level": 0}


## Depends only on what this level grants, so the live rules and a replay's
## `resolved` copy hash alike.
func values_hash() -> int:
	return hash(["reactor_grant", id, amount()])


## Gives the grant of `sim`'s rules, in the tick its reactor is destroyed:
## adds to `sim.collected` and appends one COMPONENT_COLLECTED event for `ship`,
## the ship whose shot did it, at the reactor. Nothing without rules, without
## a grant, or for an amount of 0.
static func give(sim: Sim, ship: int, events: Array[SimEvent]) -> void:
	if sim.component_rules == null or sim.component_rules.reactor_grant == null:
		return
	var grant: ReactorGrant = sim.component_rules.reactor_grant
	var granted: int = grant.amount()
	if granted <= 0:
		return
	sim.collected[grant.id] = sim.collected.get(grant.id, 0) + granted
	ComponentPickup.credit(sim, ship, grant.id, granted)
	var event: SimEvent = SimEvent.new(SimEvent.Kind.COMPONENT_COLLECTED, ship,
		float(granted), sim.reactor.position())
	event.component = grant.id
	events.append(event)
