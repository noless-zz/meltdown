class_name RunPlan
extends RefCounted

## A run as a chain of levels drawn from one run seed (RUN-1, GEN-2, #926):
## how many levels it has and each level's generator seed and depth. Read from
## `data/run/run.json`; core opens no files, so the caller hands the text to
## `build`.
##
## Runs grow longer (#1889, RUN-1): the level count comes from how many runs
## the profile has finished, by the file's `curve` from `first_levels` and never
## above `cap`. Losing a ship does not lower the count, since only finished runs
## are counted (RUN-7). A suspended run keeps its own count (RUN-8):
## `build_saved` takes the count its save holds.
##
## The seeds come from a documented integer mix, never from a random number
## generator or the clock (ARC-2), and use only 32-bit arithmetic with masks, so
## every device gets the same plan for the same run seed (GEN-2):
##
## - `base` folds the 64-bit run seed into 32 bits: its low 32 bits XOR
##   `fmix32` of its high 32 bits (a run seed from 0 to 2^32 - 1 is its own base).
## - A save from before #1889 holds no count; its run had the seeded draw of the
##   time, `3 + fmix32(base) % 3` (`legacy_count`), and resumes with it.
## - Level `i` (0-based) has seed `fmix32((base + (i + 1) * seed_salt) mod 2^32)`.
##
## - Level `i` drops components from stream `fmix32(plan_seed_i XOR DROP_SALT)`,
##   where `plan_seed_i` is level `i`'s seed above (#1697).
##
## `fmix32` is the MurmurHash3 finaliser, a bijection on 32-bit values, and the
## salt must be odd, so the inputs of one run's levels differ and no two levels
## of a run share a seed, nor a drop stream.

## Every key of the data file, in the order the file lists them.
const KEYS: Array[String] = ["first_levels", "cap", "curve", "seed_salt"]
## How the level count grows with finished runs `n`, from `first_levels` `f`:
## `plus_one` is f + n, `plus_one_every_two` f + n / 2 (rounded down) and
## `doubling` f * 2^n; each is held at `cap`.
const CURVES: Array[String] = ["plus_one", "plus_one_every_two", "doubling"]
## Used, with a warning naming the key, when the file's curve or cap is refused.
const DEFAULT_CURVE: String = "plus_one"
const DEFAULT_CAP: int = 8
## Most levels a run may have; keeps every `(i + 1) * seed_salt` far below 2^63.
const MOST_LEVELS: int = 16
## The draw every run had before #1889 (`min_levels` 3, `max_levels` 5 in the
## run file of the time): a save that holds no count resumes with it.
const LEGACY_MIN_LEVELS: int = 3
const LEGACY_MAX_LEVELS: int = 5
const MASK_32: int = 0xFFFFFFFF
## What `_whole` gives for a value that is not a whole number; below any valid field.
const NOT_WHOLE: int = -(1 << 62)
## Mixed into a level's plan seed for its drop stream, so the stream is not the
## generator seed itself (#1697). Any fixed 32-bit value works; changing it
## moves every run level's drops and pinned run hashes. This one was picked
## from a few candidates because the m4 suite's `run_advances` flight still
## picks up exactly one cell salt with it, so `components_bank` keeps its point.
const DROP_SALT: int = 0x0EA977B0

## Levels of the first run, 1..`cap`.
var first_levels: int = 3
## Most levels a run grows to, 1..`MOST_LEVELS`.
var cap: int = DEFAULT_CAP
## One of `CURVES`.
var curve: String = DEFAULT_CURVE
## Odd integer, 1..2^32 - 1, stepping one level's mix input to the next.
var seed_salt: int = 2654435769
## The run seed this plan was built from.
var run_seed: int = 0
## Each level's generator seed, by 0-based level index; level `i` has depth `i + 1`.
var level_seeds: Array[int] = []
## Set by `build` when the text was rejected; empty otherwise, and then
## `level_seeds` is empty.
var error: String = ""
## Set when the curve or cap was refused and its default used instead; names
## the key. The plan is still built.
var warning: String = ""


## Parses the text of a run data file and builds the plan for `p_run_seed`, the
## run after `finished_runs` finished ones. A missing, unknown or out-of-range
## key is an error that names the key; a bad `curve` or `cap` is a warning and
## its default is used.
static func build(p_run_seed: int, text: String, finished_runs: int = 0) -> RunPlan:
	var plan: RunPlan = RunPlan.new()
	plan.run_seed = p_run_seed
	plan.error = plan._parse(text)
	if plan.error == "":
		plan._draw(plan.levels_for(finished_runs))
	return plan


## The plan of a suspended run whose save holds `saved_levels` levels (RUN-8):
## the count it was started with, whatever the curve now gives. 0 is a save
## from before #1889, which resumes with `legacy_count`.
static func build_saved(p_run_seed: int, text: String, saved_levels: int) -> RunPlan:
	var plan: RunPlan = RunPlan.new()
	plan.run_seed = p_run_seed
	plan.error = plan._parse(text)
	if plan.error == "" and (saved_levels < 0 or saved_levels > MOST_LEVELS):
		plan.error = "a saved run of %d levels, must be 1 to %d" % [saved_levels, MOST_LEVELS]
	if plan.error == "":
		plan._draw(saved_levels if saved_levels > 0 else legacy_count(p_run_seed))
	return plan


## Levels of the run after `finished_runs` finished ones, by `curve` from
## `first_levels`, never above `cap`. A negative count counts as 0.
func levels_for(finished_runs: int) -> int:
	# Every curve grows by at least one level every two runs, so past twice the
	# cap the count is held at the cap; this also keeps doubling in range.
	var runs: int = clampi(finished_runs, 0, 2 * MOST_LEVELS)
	var count: int = first_levels
	match curve:
		"plus_one":
			count += runs
		"plus_one_every_two":
			count += runs / 2
		"doubling":
			for i: int in runs:
				if count >= cap:
					break
				count *= 2
	return mini(count, cap)


## The seeded 3-5 draw of a run from before #1889, for a save that holds no count.
static func legacy_count(p_run_seed: int) -> int:
	var spread: int = LEGACY_MAX_LEVELS - LEGACY_MIN_LEVELS + 1
	return LEGACY_MIN_LEVELS + fmix32(_fold(p_run_seed)) % spread


func level_count() -> int:
	return level_seeds.size()


## Generator seed of the level at `index` (0-based).
func level_seed(index: int) -> int:
	return level_seeds[index]


## 1-based depth of the level at `index`: the first level is depth 1.
func depth(index: int) -> int:
	return index + 1


## The stream the level at `index` (0-based) rolls robot drops from (#1697,
## CRF-1): the sim's `run_seed` on that level. From the run seed and the index
## only, so the shaft chosen into a level does not move it, and two levels of
## one run never share it, so a spawn number rolls differently on each level.
func drop_seed(index: int) -> int:
	return fmix32(level_seed(index) ^ DROP_SALT)


## Shafts offered after the level at `index` (RUN-1, #927): 2 or 3 kinds of
## `shafts`, drawn from that level's seed, so from the run seed and the index.
## None after the last level or for an index outside the plan.
func offer_after(index: int, shafts: ShaftOffer) -> Array[String]:
	if index < 0 or index + 1 >= level_count():
		return []
	return shafts.draw(level_seed(index))


## The shafts offered for the first level (#1837, RUN-1): `first_offer` kinds
## of `shafts`, drawn from the run seed's base, so the same run seed always
## offers the same ones. Empty for a plan without levels.
func first_offer(shafts: ShaftOffer) -> Array[String]:
	if level_count() == 0:
		var none: Array[String] = []
		return none
	return shafts.draw_first(_fold(run_seed))


## The first level's shaft when the pilot picks none (#1837): one of
## `first_offer`, chosen from the run seed. "" for a plan without levels.
func default_first(shafts: ShaftOffer) -> String:
	if level_count() == 0:
		return ""
	return shafts.default_first(_fold(run_seed))


## Generator seed of the level at `index` when it is reached through the shaft
## `kind` (the first level too since #1837); -1 for an index outside the plan
## or an unknown kind.
func level_seed_through(index: int, shafts: ShaftOffer, kind: String) -> int:
	if index < 0 or index >= level_count():
		return -1
	return shafts.seed_for(level_seed(index), kind)


func plan_hash() -> int:
	return hash([run_seed, level_seeds])


## The MurmurHash3 32-bit finaliser on a value 0..2^32 - 1.
static func fmix32(value: int) -> int:
	var h: int = value & MASK_32
	h ^= h >> 16
	h = _mul32(h, 0x85EBCA6B)
	h ^= h >> 13
	h = _mul32(h, 0xC2B2AE35)
	h ^= h >> 16
	return h


## `a * b mod 2^32` for values 0..2^32 - 1, in 16-bit halves so no product
## leaves 64-bit range (integer overflow is not something to lean on).
static func _mul32(a: int, b: int) -> int:
	var low: int = a * (b & 0xFFFF)
	var high: int = ((a * (b >> 16)) & 0xFFFF) << 16
	return (low + high) & MASK_32


static func _fold(value: int) -> int:
	return (value & MASK_32) ^ fmix32((value >> 32) & MASK_32)


func _draw(count: int) -> void:
	var base: int = _fold(run_seed)
	level_seeds.clear()
	for i: int in count:
		level_seeds.append(fmix32((base + (i + 1) * seed_salt) & MASK_32))


func _parse(text: String) -> String:
	var json: JSON = JSON.new()
	if json.parse(text) != OK:
		return "invalid JSON at line %d: %s" % [json.get_error_line(), json.get_error_message()]
	if typeof(json.data) != TYPE_DICTIONARY:
		return "top level must be a JSON object"
	var data: Dictionary = json.data
	for key: Variant in data:
		if typeof(key) != TYPE_STRING or not KEYS.has(key):
			return "unknown key \"%s\"" % str(key)
	for key: String in KEYS:
		if not data.has(key):
			return "missing key \"%s\"" % key
	var warnings: Array[String] = []
	curve = DEFAULT_CURVE
	if typeof(data["curve"]) == TYPE_STRING and CURVES.has(data["curve"]):
		curve = data["curve"]
	else:
		warnings.append("key \"curve\" is %s, must be one of %s; using \"%s\"" % [
			JSON.stringify(data["curve"]), ", ".join(CURVES), DEFAULT_CURVE])
	var read_cap: int = _whole(data["cap"])
	cap = read_cap
	if read_cap < 1 or read_cap > MOST_LEVELS:
		cap = DEFAULT_CAP
		warnings.append("key \"cap\" is %s, must be a whole number 1 to %d; using %d" % [
			JSON.stringify(data["cap"]), MOST_LEVELS, DEFAULT_CAP])
	warning = "; ".join(warnings)
	for key: String in ["first_levels", "seed_salt"]:
		if _whole(data[key]) == NOT_WHOLE:
			return "key \"%s\" must be a whole number" % key
	first_levels = _whole(data["first_levels"])
	seed_salt = _whole(data["seed_salt"])
	if first_levels < 1 or first_levels > cap:
		return "key \"first_levels\" is %d, must be 1 to cap (%d)" % [first_levels, cap]
	if seed_salt < 1 or seed_salt > MASK_32 or seed_salt % 2 == 0:
		return "key \"seed_salt\" is %d, must be odd and 1 to %d" % [seed_salt, MASK_32]
	return ""


## `value` as an int, or `NOT_WHOLE`. JSON numbers may arrive as floats; a bool
## must not pass as 0 or 1.
static func _whole(value: Variant) -> int:
	if typeof(value) == TYPE_INT:
		return value
	if typeof(value) == TYPE_FLOAT and is_finite(value) and value == floorf(value) and absf(value) < 1.0e15:
		return int(value)
	return NOT_WHOLE
