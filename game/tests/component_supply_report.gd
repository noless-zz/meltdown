extends RefCounted

## Sums up what runs bank per component kind and judges it against the target
## in `data/run/component_supply.json` (#1655, CRF-1, CRF-2, ARC-4). Shared by
## the unit test and `component_supply_sweep.gd`, which flies the bot.
##
## Over the won runs, per kind: the mean banked and the lowest tenth (the
## banked amount a tenth of won runs fall at or below, `low_tenth`). From the
## upgrade costs in `data/upgrades/`: how many won runs at the lowest tenth's
## rate pay for the cheapest and the dearest upgrade that costs the kind.

const TARGET_FILE: String = "res://data/run/component_supply.json"
const UPGRADES_DIR: String = "res://data/upgrades"
const TARGET_KEYS: Array[String] = ["runs", "first_seed", "taken_share", "zero_share_max",
		"cheapest_within_runs", "every_kind_within_runs"]


## Ids of every banked component kind, from the kind files, sorted; repair
## kinds are never banked, so they are left out.
static func kinds(dir: String = ComponentList.COMPONENTS_DIR) -> Array[String]:
	var texts: Dictionary = {}
	for file: String in DirAccess.get_files_at(dir):
		if file.ends_with(".json"):
			texts[file] = FileAccess.get_file_as_string(dir.path_join(file))
	var list: ComponentList = ComponentList.parse(texts)
	var found: Array[String] = []
	for id: String in list.ids():
		if not list.repairs.has(id):
			found.append(id)
	found.sort()
	return found


## The amount a tenth of `amounts` fall at or below: the value at a tenth of
## the way up the sorted list; 0 for none.
static func low_tenth(amounts: Array[int]) -> int:
	if amounts.is_empty():
		return 0
	var sorted: Array[int] = amounts.duplicate()
	sorted.sort()
	return sorted[int(floor(float(sorted.size() - 1) * 0.1))]


## Whole won runs it takes to bank `cost` at `per_run` a run; -1 for never.
static func runs_to_pay(cost: int, per_run: float) -> int:
	if cost <= 0:
		return 0
	if per_run <= 0.0:
		return -1
	return int(ceil(float(cost) / per_run - 0.000001))


## Per kind of `kinds`: {"won", "mean", "low_tenth", "zero_runs", "dropped_mean"}
## over the won runs of `runs` (`ComponentSupplyFlight.RunSupply` or any object
## with `won`, `banked` and `dropped`).
static func summarise(runs: Array, kinds: Array[String]) -> Dictionary:
	var report: Dictionary = {}
	for kind: String in kinds:
		var amounts: Array[int] = []
		var dropped: int = 0
		for run: Variant in runs:
			if run.won:
				amounts.append(int(run.banked.get(kind, 0)))
				dropped += int(run.dropped.get(kind, 0))
		var total: int = 0
		var zero: int = 0
		for amount: int in amounts:
			total += amount
			zero += 1 if amount == 0 else 0
		var won: int = amounts.size()
		report[kind] = {"won": won, "mean": float(total) / float(maxi(won, 1)),
				"low_tenth": low_tenth(amounts), "zero_runs": zero,
				"dropped_mean": float(dropped) / float(maxi(won, 1))}
	return report


## The cheapest and dearest cost in `kind` of the upgrades in `costs` (one
## dictionary of kind to count per upgrade); [0, 0] when none costs it.
static func cost_range(costs: Array[Dictionary], kind: String) -> Array[int]:
	var least: int = 0
	var most: int = 0
	for cost: Dictionary in costs:
		var amount: int = int(cost.get(kind, 0))
		if amount <= 0:
			continue
		least = amount if least == 0 else mini(least, amount)
		most = maxi(most, amount)
	return [least, most]


## Every upgrade's `cost` from the files in `dir`, read as data only.
static func upgrade_costs(dir: String = UPGRADES_DIR) -> Array[Dictionary]:
	var costs: Array[Dictionary] = []
	for file: String in DirAccess.get_files_at(dir):
		if not file.ends_with(".json"):
			continue
		var upgrade: UpgradeDef = UpgradeDef.parse_json(FileAccess.get_file_as_string(dir.path_join(file)))
		if upgrade.error == "":
			costs.append(upgrade.cost)
	return costs


## The target file's values, or {"error": ...}.
static func read_target(text: String) -> Dictionary:
	var data: Variant = JSON.parse_string(text)
	if typeof(data) != TYPE_DICTIONARY:
		return {"error": "must be a JSON object"}
	for key: Variant in data:
		if not TARGET_KEYS.has(key):
			return {"error": "unknown key \"%s\"" % str(key)}
	for key: String in TARGET_KEYS:
		if not data.has(key):
			return {"error": "missing key \"%s\"" % key}
	for key: String in ["runs", "first_seed", "every_kind_within_runs"]:
		var value: Variant = data[key]
		if typeof(value) != TYPE_FLOAT or value != floorf(value) or value < 1.0:
			return {"error": "key \"%s\" must be a whole number of 1 or more" % key}
	var share: Variant = data["taken_share"]
	if (typeof(share) != TYPE_FLOAT) or share <= 0.0 or share > 1.0:
		return {"error": "key \"taken_share\" must be a number above 0 and at most 1"}
	for key: String in ["zero_share_max", "cheapest_within_runs"]:
		if typeof(data[key]) != TYPE_DICTIONARY:
			return {"error": "key \"%s\" must be an object of kind ids" % key}
	return data


## Every way `report` misses `target`, one line each; empty when it meets it.
## A `zero_share_max` kind may bank nothing in at most that share of the won
## runs; a `cheapest_within_runs` kind's cheapest upgrade must be paid within
## that many won runs at the lowest tenth's rate; and every other kind with an
## upgrade cost within `every_kind_within_runs`.
static func misses(report: Dictionary, target: Dictionary, costs: Array[Dictionary]) -> Array[String]:
	var found: Array[String] = []
	for kind: String in target["zero_share_max"]:
		var allowed: float = float(target["zero_share_max"][kind])
		if not report.has(kind) or int(report[kind]["won"]) == 0:
			found.append("%s: no won run to measure" % kind)
		elif float(report[kind]["zero_runs"]) > allowed * float(report[kind]["won"]) + 0.000001:
			found.append("%s: %d of %d won runs banked none, over the %s allowed" % [kind,
					report[kind]["zero_runs"], report[kind]["won"], allowed])
	for kind: String in report:
		var within: int = int(target["cheapest_within_runs"].get(kind, target["every_kind_within_runs"]))
		var cheapest: int = cost_range(costs, kind)[0]
		var runs: int = runs_to_pay(cheapest, float(report[kind]["low_tenth"]))
		if cheapest > 0 and (runs < 0 or runs > within):
			found.append("%s: the cheapest upgrade (%d) takes %s won runs at the lowest tenth (%d), over %d" % [
					kind, cheapest, "endless" if runs < 0 else str(runs), report[kind]["low_tenth"], within])
	return found


## One line per kind for the pull request and the sweep's output.
static func lines(report: Dictionary, costs: Array[Dictionary]) -> Array[String]:
	var written: Array[String] = []
	var kinds: Array = report.keys()
	kinds.sort()
	for kind: String in kinds:
		var row: Dictionary = report[kind]
		var spread: Array[int] = cost_range(costs, kind)
		written.append('MELTDOWN_SUPPLY {"kind":"%s","won":%d,"mean":%.2f,"low_tenth":%d,"zero_runs":%d,"dropped_mean":%.2f,"cheapest":%d,"cheapest_runs":%d,"dearest":%d,"dearest_runs":%d}' % [
				kind, row["won"], row["mean"], row["low_tenth"], row["zero_runs"], row["dropped_mean"],
				spread[0], runs_to_pay(spread[0], float(row["low_tenth"])),
				spread[1], runs_to_pay(spread[1], float(row["low_tenth"]))])
	return written
