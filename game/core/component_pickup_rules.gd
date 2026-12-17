class_name ComponentPickupRules
extends RefCounted

## The rules a `ComponentPickup` holds and the questions they answer: the
## reach, the shaft's tier weights, the reactor's grant and the repair kinds
## (CRF-1, CRF-2, LOT-3, #2112). Separate so `component_pickup.gd` stays under
## the line limit as M4b's component elements land there: parsing the data
## file and the per-tick logic (drop, collect, repair, hash) stay in
## `ComponentPickup`, which extends this.
##
## Shaft tier weights (#1000, CRF-7, RUN-1): a level reached through a chosen
## shaft may carry that shaft's `reward.tier_weights`, three whole numbers for
## component tiers 1, 2 and 3 (`set_tier_weights`). Each drop-table line's
## `chance` is then multiplied by its kind's tier weight divided by the mean of
## the three weights, and capped at 1.0: a weight above the mean makes that tier
## likelier, a weight of 0 stops it dropping. Only the chance changes, never the
## draws, so every robot's table still means what it says and a robot's stream
## is drawn exactly as before. Weights `[1, 1, 1]`, or none, roll exactly as an
## unweighted level does. A kind with no known tier keeps its chance.
##
## The optional key `reactor_grant` (#1540, `ReactorGrant`) names a kind the
## reactor itself grants when destroyed, with a count that rises with depth.
##
## The optional key `drop_spread` (#2563, `DropSpread`) spreads a robot's
## heaps out of its spot.
##
## Repair kinds (#1601, CMB-2): the caller hands over each repair kind's hull
## points (`set_repairs`, from `ComponentList.repairs`). A ship that takes a
## heap of one regains that many hull points per item, never above its
## maximum, and banks nothing; shields are left alone. Which robots drop one,
## and how often, is their drop tables' business like any other kind (ARC-4).

## How far beyond its `radius` a ship's centre may pass from a component and
## still take it, metres, 0..`REACH_MAX`.
var pickup_reach: float = 2.5

## Every key of the data file; all are required and no others are allowed.
const KEYS: Array[String] = ["pickup_reach"]
const GRANT_KEY: String = "reactor_grant"
const REACH_MAX: float = 20.0
## Mixed into every roll's seed so the component stream never repeats another
## stream drawn from the same run seed.
const STREAM_SALT: String = "component drops"

## Set by `parse_json` when the text was rejected; empty otherwise.
var error: String = ""
## Tier 1..3 weights of the shaft the level was reached through; empty for none.
var tier_weights: Array[int] = []
## Tier of each component kind by id, given with the weights.
var kind_tiers: Dictionary[String, int] = {}
## What destroying the reactor grants on this level; null for nothing.
var reactor_grant: ReactorGrant = null
## Hull points per item of each repair kind, by id; empty for none.
var repairs: Dictionary[String, float] = {}
## How a robot's heaps spread out of its spot, or null for not at all.
var spread: DropSpread = null

const TIERS: int = 3


## Without weights this is the hash every earlier replay was pinned with, so
## the weights join the state hash only when set, and the reactor's grant only
## on a level where it grants something.
## Repairs, and a drop spread that is on, join only when set, for the same reason.
func values_hash() -> int:
	var plain: int = _weights_hash()
	if reactor_grant != null and reactor_grant.amount() > 0:
		plain = hash([plain, reactor_grant.values_hash()])
	if spreads():
		plain = hash([plain, spread.values_hash()])
	if repairs.is_empty():
		return plain
	var ids: Array[String] = []
	ids.assign(repairs.keys())
	ids.sort()
	var pairs: Array = ["repairs"]
	for id: String in ids:
		pairs.append_array([id, repairs[id]])
	return hash([plain, pairs])


func _weights_hash() -> int:
	if tier_weights.is_empty():
		return hash(["pickup_reach", pickup_reach])
	var kinds: Array[String] = []
	kinds.assign(kind_tiers.keys())
	kinds.sort()
	var tiers: Array = []
	for kind: String in kinds:
		tiers.append_array([kind, kind_tiers[kind]])
	return hash(["pickup_reach", pickup_reach, "tier_weights", tier_weights, tiers])


## Weighs the drop rolls by `weights`, three whole numbers of 0 or more with
## at least one above 0, for tiers 1, 2 and 3; `tiers` gives each kind id its
## tier, 1..3. Returns "" or the problem, naming the value, and then leaves
## the rules unweighted.
func set_tier_weights(weights: Array, tiers: Dictionary) -> String:
	var bad: String = "tier weights %s must be %d whole numbers of 0 or more, at least one above 0" % [
		JSON.stringify(weights), TIERS]
	if weights.size() != TIERS:
		return bad
	var checked: Array[int] = []
	var total: int = 0
	for value: Variant in weights:
		if not _is_whole(value) or float(value) < 0.0:
			return bad
		checked.append(int(value))
		total += int(value)
	if total <= 0:
		return bad
	var checked_tiers: Dictionary[String, int] = {}
	for kind: Variant in tiers:
		var tier: Variant = tiers[kind]
		if typeof(kind) != TYPE_STRING or not _is_whole(tier) or int(tier) < 1 or int(tier) > TIERS:
			return "the tier of \"%s\" is %s, must be a whole number 1 to %d" % [str(kind), str(tier), TIERS]
		checked_tiers[kind] = int(tier)
	tier_weights = checked
	kind_tiers = checked_tiers
	return ""


## Makes each id in `p_repairs` a repair kind worth its value in hull points:
## an id written as `ComponentDef.check_id` asks, a number above 0 and at most
## `ComponentDef.REPAIR_MAX`. Returns "" or the problem, naming the id, and
## then leaves the repairs as they were.
func set_repairs(p_repairs: Dictionary) -> String:
	var checked: Dictionary[String, float] = {}
	for id: Variant in p_repairs:
		var problem: String = ComponentDef.check_id("repairs", id)
		if problem != "":
			return problem
		var amount: Variant = p_repairs[id]
		if typeof(amount) != TYPE_FLOAT and typeof(amount) != TYPE_INT \
				or float(amount) <= 0.0 or float(amount) > ComponentDef.REPAIR_MAX:
			return "the repair of \"%s\" is %s, must be above 0 and at most %s" % [id, str(amount),
				ComponentDef.REPAIR_MAX]
		checked[id] = float(amount)
	repairs = checked
	return ""


## The chance `drop` rolls with under these rules: the table's chance, scaled
## by its kind's tier weight over the mean weight and capped at 1.0, as the
## class comment says.
func chance_of(drop: ComponentDrop) -> float:
	if tier_weights.is_empty() or not kind_tiers.has(drop.id):
		return drop.chance
	var total: int = 0
	for weight: int in tier_weights:
		total += weight
	var mean: float = float(total) / float(TIERS)
	return minf(drop.chance * float(tier_weights[kind_tiers[drop.id] - 1]) / mean, 1.0)


## True when a robot's heaps spread out of its spot.
func spreads() -> bool:
	return spread != null and spread.is_on()


## A JSON number with no fraction; a bool is not one.
static func _is_whole(value: Variant) -> bool:
	return (typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT) and float(value) == floorf(float(value))
