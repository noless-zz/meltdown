class_name CrewRanks
extends RefCounted

## The ranks a rescued miner can have (CRW-4, #2592, decision record 0017):
## from which level of a run each rank is given, how much of the role's benefit
## it adds, and its share of the crew saved before ranks existed. All of it is
## data (ARC-4).
##
## The benefit is a whole percentage, so a crew's amounts add up exactly in
## whole hundredths whatever order the crew is listed in (ARC-1).

const RANKS_FILE: String = "res://data/crew/ranks.json"
const FILE_KEYS: Array[String] = ["ranks"]
## Keys of one rank; all are required, no others.
const RANK_KEYS: Array[String] = ["rank", "from_level", "benefit_percent", "share"]
## What a rank may add at most, as a percentage; only there to refuse nonsense.
const PERCENT_MAX: int = 1000
const NUMBER_MAX: int = 1000000
## One whole unit of a benefit, in the hundredths `scaled` counts in.
const WHOLE: int = 100

## The shipped file, read once: it never changes while the game runs.
static var _shipped: CrewRanks = null

## Share of each rank in the crew saved before ranks existed, lowest rank first.
var shares: Array[int] = []
## Set by `parse_json` when the text was rejected; empty otherwise.
var error: String = ""
var _from_levels: Array[int] = []
var _percents: Array[int] = []


## The ranks of `RANKS_FILE`.
static func shipped() -> CrewRanks:
	if _shipped == null:
		_shipped = parse_json(FileAccess.get_file_as_string(RANKS_FILE))
	return _shipped


## Parses the text of the ranks file. On failure `error` names the rank and the
## key, and no rank is kept.
static func parse_json(text: String) -> CrewRanks:
	var json: JSON = JSON.new()
	if json.parse(text) != OK:
		return _failed("invalid JSON at line %d: %s" % [json.get_error_line(), json.get_error_message()])
	if typeof(json.data) != TYPE_DICTIONARY:
		return _failed("top level must be a JSON object")
	var data: Dictionary = json.data
	for key: Variant in data:
		if not FILE_KEYS.has(str(key)):
			return _failed("unknown key \"%s\"" % str(key))
	if typeof(data.get("ranks")) != TYPE_ARRAY or (data["ranks"] as Array).is_empty():
		return _failed("key \"ranks\" must be a non-empty array")
	var ranks: CrewRanks = CrewRanks.new()
	for entry: Variant in data["ranks"]:
		var message: String = ranks._add(entry)
		if message != "":
			return _failed("rank %d: %s" % [ranks.count() + 1, message])
	return ranks


## How many ranks there are; ranks run from 1 to this.
func count() -> int:
	return _percents.size()


## Rank of a miner rescued on level `level` of a run, counted from 1.
func for_level(level: int) -> int:
	var rank: int = 1
	for i: int in _from_levels.size():
		if level >= _from_levels[i]:
			rank = i + 1
	return rank


## `amount` of a benefit as a miner of `rank` adds it, in hundredths. A rank
## above the highest known one (a file retuned to fewer ranks) counts as the
## highest, one below 1 as rank 1.
func scaled(amount: int, rank: int) -> int:
	if _percents.is_empty():
		return amount * WHOLE
	return amount * _percents[clampi(rank, 1, _percents.size()) - 1]


## Whole units in `hundredths`, to the nearest one; a half goes up (record 0017).
static func rounded(hundredths: int) -> int:
	@warning_ignore("integer_division")
	return (hundredths + WHOLE / 2) / WHOLE


func _add(entry: Variant) -> String:
	if typeof(entry) != TYPE_DICTIONARY:
		return "must be a JSON object"
	var rank: Dictionary = entry
	for key: Variant in rank:
		if not RANK_KEYS.has(str(key)):
			return "unknown key \"%s\"" % str(key)
	var number: int = count() + 1
	# A higher rank is deeper and never adds less (CRW-4).
	var lowest: Dictionary[String, int] = {
		"rank": number,
		"from_level": 1 if number == 1 else _from_levels[-1] + 1,
		"benefit_percent": WHOLE if number == 1 else _percents[-1],
		"share": 1,
	}
	var highest: Dictionary[String, int] = {
		"rank": number,
		"from_level": 1 if number == 1 else NUMBER_MAX,
		"benefit_percent": PERCENT_MAX,
		"share": NUMBER_MAX,
	}
	for key: String in RANK_KEYS:
		if not rank.has(key):
			return "missing key \"%s\"" % key
		var value: Variant = rank[key]
		var whole: bool = typeof(value) == TYPE_FLOAT and float(value) == floorf(float(value))
		if not whole or float(value) < lowest[key] or float(value) > highest[key]:
			return "key \"%s\" is %s, must be a whole number from %d to %d" % [
				key, str(value), lowest[key], highest[key]]
	_from_levels.append(int(rank["from_level"]))
	_percents.append(int(rank["benefit_percent"]))
	shares.append(int(rank["share"]))
	return ""


static func _failed(message: String) -> CrewRanks:
	var ranks: CrewRanks = CrewRanks.new()
	ranks.error = message
	return ranks
