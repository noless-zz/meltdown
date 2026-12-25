class_name ComponentPickup
extends ComponentPickupRules

## How destroyed robots drop components and ships take them (CRF-1, ARC-4).
## An instance holds the rules read from `data/components/pickup.json`; core
## opens no files, so the caller hands the text to `parse_json` and the rules
## to `Sim.set_component_rules`. The static functions are the per-tick logic,
## kept out of `Sim` so its tick stays short.
##
## Each robot rolls its drop table from its own stream: the run seed salted
## with the robot's spawn number. So the order robots die in, or how many other
## robots died first, never changes what one robot drops (ARC-2).
##
## The fields, the tier weights, the reactor's grant and the repair kinds are
## in `ComponentPickupRules` (#2112), which this extends.


## Parses the text of the pickup file. A missing or unknown key is an error
## naming the key. On failure the returned rules have `error` set.
static func parse_json(text: String) -> ComponentPickup:
	var json: JSON = JSON.new()
	if json.parse(text) != OK:
		return _rejected("invalid JSON at line %d: %s" % [json.get_error_line(),
			json.get_error_message()])
	if typeof(json.data) != TYPE_DICTIONARY:
		return _rejected("top level must be a JSON object")
	var data: Dictionary = json.data
	for key: Variant in data:
		if typeof(key) != TYPE_STRING or not (KEYS.has(key) or key == GRANT_KEY or key == DropSpread.KEY):
			return _rejected("unknown key \"%s\"" % str(key))
	if not data.has("pickup_reach"):
		return _rejected("missing key \"pickup_reach\"")
	var value: Variant = data["pickup_reach"]
	# A bool must not pass as 0 or 1.
	if typeof(value) != TYPE_FLOAT and typeof(value) != TYPE_INT:
		return _rejected("key \"pickup_reach\" must be a number")
	if float(value) < 0.0 or float(value) > REACH_MAX:
		return _rejected("key \"pickup_reach\" is %s, must be 0 to %s" % [float(value), REACH_MAX])
	var rules: ComponentPickup = ComponentPickup.new()
	rules.pickup_reach = float(value)
	if data.has(GRANT_KEY):
		var problem: Array[String] = []
		rules.reactor_grant = ReactorGrant.read(data[GRANT_KEY], problem)
		if not problem.is_empty():
			return _rejected(problem[0])
	if data.has(DropSpread.KEY):
		var spread_problem: Array[String] = []
		rules.spread = DropSpread.read(data[DropSpread.KEY], spread_problem)
		if not spread_problem.is_empty():
			return _rejected(spread_problem[0])
	return rules


## Gives `sim` the rules unless `started`; for `Sim.set_component_rules`.
static func install(sim: Sim, rules: ComponentPickup, started: bool) -> String:
	if started:
		return "the component rules are set before the first tick"
	if rules == null or rules.error != "":
		return "the component rules are not resolved"
	sim.component_rules = rules
	return ""


## What a robot of type `def` with spawn number `serial` drops at `position`:
## each line of its table rolled once, in table order, `chance` first and then
## a count in [min, max]. Both numbers are drawn for every line, hit or miss,
## so one line's odds never shift the next line's roll. `rules`, when given,
## scales each line's chance by its tier weight (`chance_of`).
static func roll(def: RobotDef, run_seed: int, serial: int, position: Vector3,
		rules: ComponentPickup = null) -> Array[ComponentItem]:
	var items: Array[ComponentItem] = []
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = hash([run_seed, STREAM_SALT, serial])
	for drop: ComponentDrop in def.components:
		var draw: float = rng.randf()
		var count: int = rng.randi_range(drop.count_min, drop.count_max)
		var chance: float = rules.chance_of(drop) if rules != null else drop.chance
		# randf can return exactly 1.0, so a certain line is tested apart.
		if chance >= 1.0 or draw < chance:
			items.append(ComponentItem.new(drop.id, count, position))
	return items


## Leaves the components of every robot destroyed this tick, in robot order,
## each heap starting out from the robot's spot to its place when the rules
## spread drops (`DropSpread`, #2563). Called before the destroyed robots are
## removed. Does nothing without rules.
static func drop(sim: Sim) -> void:
	if sim.component_rules == null:
		return
	for robot: RobotState in sim.robots:
		if robot.is_alive():
			continue
		var serial: int = sim.robot_serials.get(robot, -1)
		var items: Array[ComponentItem] = roll(robot.def, sim.run_seed, serial, robot.position,
			sim.component_rules)
		if sim.component_rules.spreads():
			sim.component_rules.spread.place(sim, items, robot.position, sim.run_seed, serial)
		sim.components.append_array(items)


## Lets every live ship take the components its centre passed within
## `radius + pickup_reach` of on its path this tick, from `from[i]` to where it
## is now, so a fast pass still takes them. Ships go in index order, so on a
## tie the lower index gets the item; each ship takes items in list order. A
## taken item adds its count to `sim.collected`, or for a repair kind mends
## the ship's hull instead (`repair`), leaves `sim.components` (keeping the
## order of the rest) and adds one COMPONENT_COLLECTED event. `sim.collected`
## is one pool for every ship: in co-op any ship's pickup adds to it (COOP-2).
## Heaps still spreading move first (`DropSpread.advance`), so a ship takes a
## heap where it is drawn this tick.
static func collect(sim: Sim, from: Array[Vector3]) -> void:
	if sim.component_rules == null or sim.components.is_empty():
		return
	if sim.component_rules.spreads():
		DropSpread.advance(sim)
	var kept: Array[ComponentItem] = sim.components.duplicate()
	for i: int in sim.ships.size():
		var ship: ShipState = sim.ships[i]
		if ship.is_destroyed() or ship.escaped:
			continue
		var reach: float = ship.radius + sim.component_rules.pickup_reach
		var left: Array[ComponentItem] = []
		for item: ComponentItem in kept:
			if Projectile.segment_entry(from[i], ship.position, item.position, reach) < 0.0:
				left.append(item)
				continue
			if sim.component_rules.repairs.has(item.kind_id):
				repair(ship, sim.component_rules.repairs[item.kind_id] * item.count)
			else:
				sim.collected[item.kind_id] = sim.collected.get(item.kind_id, 0) + item.count
				credit(sim, i, item.kind_id, item.count)
			var event: SimEvent = SimEvent.new(SimEvent.Kind.COMPONENT_COLLECTED, i,
				float(item.count), item.position)
			event.component = item.kind_id
			sim.last_events.append(event)
		kept = left
	sim.components = kept


## Adds `count` of `kind` to what ship `ship` took (`Sim.collected_by`).
static func credit(sim: Sim, ship: int, kind: String, count: int) -> void:
	if ship < 0:
		return
	while sim.collected_by.size() <= ship:
		sim.collected_by.append({})
	var taken: Dictionary = sim.collected_by[ship]
	taken[kind] = int(taken.get(kind, 0)) + count


## Gives `ship` back `amount` hull points, never above its maximum and never
## lowering it; a full hull takes the patch and stays as it is (CMB-2). The
## shield is not touched: it recharges from energy on its own.
static func repair(ship: ShipState, amount: float) -> void:
	ship.hull = maxf(ship.hull, minf(ship.hull + amount, ship.max_hull))


## Hash of the component state, joined to the sim's only with rules set: the
## rules, every item, the collected counts by sorted kind, and every robot's
## drop table.
static func state_hash(sim: Sim) -> int:
	var parts: Array[int] = [hash("components"), sim.component_rules.values_hash()]
	for item: ComponentItem in sim.components:
		parts.append(item.state_hash())
	var kinds: Array[String] = []
	kinds.assign(sim.collected.keys())
	kinds.sort()
	for kind: String in kinds:
		parts.append(hash([kind, sim.collected[kind]]))
	for robot: RobotState in sim.robots:
		parts.append(robot.def.values_hash(true))
	return hash(parts)


static func _rejected(message: String) -> ComponentPickup:
	var rules: ComponentPickup = ComponentPickup.new()
	rules.error = message
	return rules
