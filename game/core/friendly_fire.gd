class_name FriendlyFire
extends RefCounted

## The co-op rule that lets a player's shot hit another player's ship (#2932,
## MP-1, CMB-1). Held by `SimRules.friendly_fire`, null while it is off: then
## every shot passes through teammates, as it always did. Read from
## `data/coop/friendly_fire.json`; core opens no files, so the caller hands the
## text to `parse_json` and the rule to `install`.
##
## `ProjectileHits` asks it about direct hits and `SecondaryShots` about blasts.
## Homing and aim assist never do: they seek robots only. Not hashed, like the
## other rules: what it does shows in the ships' own state (ARC-1, ARC-2).

const FACTOR_KEY: String = "damage_factor"
## A factor of 0 would be a hit that is felt and does nothing, so off is the
## only way to have no damage.
const MAX_FACTOR: float = 10.0

## What a shot's damage is multiplied by when it hits a teammate.
var damage_factor: float = 1.0
## Set by `parse_json` when the text was rejected; empty otherwise.
var error: String = ""


## Parses the text of the rule's data file: one JSON object holding
## `FACTOR_KEY` as a number and nothing else. On failure the returned rule has
## `error` set, naming the key.
static func parse_json(text: String) -> FriendlyFire:
	var json: JSON = JSON.new()
	if json.parse(text) != OK:
		return _rejected("invalid JSON at line %d: %s" % [json.get_error_line(),
			json.get_error_message()])
	if typeof(json.data) != TYPE_DICTIONARY:
		return _rejected("top level must be a JSON object")
	var data: Dictionary = json.data
	for key: Variant in data:
		if key != FACTOR_KEY:
			return _rejected("unknown key \"%s\"" % str(key))
	if not data.has(FACTOR_KEY):
		return _rejected("missing key \"%s\"" % FACTOR_KEY)
	var value: Variant = data[FACTOR_KEY]
	# A bool must not pass as 0 or 1.
	if typeof(value) != TYPE_FLOAT and typeof(value) != TYPE_INT:
		return _rejected("key \"%s\" must be a number" % FACTOR_KEY)
	if float(value) <= 0.0 or float(value) > MAX_FACTOR:
		return _rejected("key \"%s\" is %s, must be above 0 and at most %s" % [
			FACTOR_KEY, float(value), MAX_FACTOR])
	var rule: FriendlyFire = FriendlyFire.new()
	rule.damage_factor = float(value)
	return rule


## Switches friendly fire on in `sim` with `rule`, or off with null. Returns ""
## or the problem, changing nothing. Here because `Sim` is at its size limit.
static func install(sim: Sim, rule: FriendlyFire) -> String:
	return sim.rules.set_friendly_fire(rule, sim.tick != 0)


## The rule as its data file writes it, at full precision, so a replay reads
## back exactly the factor flown.
func to_json() -> String:
	return JSON.stringify({FACTOR_KEY: damage_factor}, "", true, true)


## True when a shot of ship `shooter` can hurt ship `index`: never its own
## ship, one that has left the level, or one already destroyed.
static func can_hit(sim: Sim, shooter: int, index: int) -> bool:
	var ship: ShipState = sim.ships[index]
	return index != shooter and not ship.escaped and not ship.is_destroyed()


## Deals `projectile`'s damage, times the factor, to ship `index`, shield
## first, and reports it. `direction` is the unit direction the hit came along.
func hurt(sim: Sim, projectile: Projectile, index: int, direction: Vector3,
		hit_events: Array[SimEvent]) -> void:
	var damage: float = projectile.damage * damage_factor
	sim.ships[index].apply_damage(damage)
	hit_events.append(SimEvent.new(SimEvent.Kind.SHIP_HIT, index, damage, direction))


static func _rejected(reason: String) -> FriendlyFire:
	var rule: FriendlyFire = FriendlyFire.new()
	rule.error = reason
	return rule
