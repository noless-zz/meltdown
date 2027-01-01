class_name Profile
extends RefCounted

## The save that outlives a run (#928): components banked on escape (CRF-2),
## crafted upgrades (CRF-3), rescued crew (CRW-1, #1010) and lifetime
## statistics (CRW-2, #1069). Lost runs keep it
## (RUN-7). This class is only the data and its JSON text; `ProfileStore` puts
## it on disk.

## The newest profile layout this build understands. A file with a higher number
## came from a newer build and is never read or overwritten (see ProfileStore).
## Version 2 added `crew`. It is optional when reading, so a version 1 file still
## loads; the number was raised because a version 1 build refuses unknown keys,
## and without the bump it would call a file with crew unreadable and then save
## an empty profile over it. With the bump it sees a newer file and leaves it be.
## Version 3 added `stats` (#1069), optional and bumped for the same reason.
## Version 4 added each miner's `rank` (#2592, CRW-4). The number is also the mark
## that a crew has its ranks: `RANKLESS_VERSION` or lower with crew still needs
## `CrewRankSpread`.
## Version 5 added `story_seed` (#3003), optional and bumped for the same reason.
## Version 6 added `empty_places` and each miner's `story` (#3333, COOP-8), both
## optional and bumped for the same reason.
## Version 7 added `lasting_number` and `deals` (#3334, COOP-8), likewise.
const VERSION: int = 7
## The last layout without ranks; a crew waiting for them is written as this.
const RANKLESS_VERSION: int = 3
const KEY_VERSION: String = "version"
const KEY_BANKED: String = "banked"
const KEY_CRAFTED: String = "crafted"
const KEY_CREW: String = "crew"
const KEY_STATS: String = "stats"
const KEY_STORY_SEED: String = "story_seed"
const KEY_EMPTY_PLACES: String = "empty_places"
const KEY_LASTING_NUMBER: String = "lasting_number"
const KEY_DEALS: String = "deals"
## Keys every file must have; the others may be missing (older files).
const KEYS: Array[String] = [KEY_VERSION, KEY_BANKED, KEY_CRAFTED]
const OPTIONAL_KEYS: Array[String] = [
	KEY_CREW, KEY_STATS, KEY_STORY_SEED, KEY_EMPTY_PLACES, KEY_LASTING_NUMBER, KEY_DEALS]
const CREW_ID: String = "id"
const CREW_ROLE: String = "role"
## The miner's rank, from 1 (`CrewRanks`). May be missing, and then counts as 1.
const CREW_RANK: String = "rank"
## The story a miner brought from another pilot's base (`CrewHandover`), "" when
## they had none. Whoever has the key was not rescued by this pilot.
const CREW_STORY: String = "story"
const CREW_KEYS: Array[String] = [CREW_ID, CREW_ROLE]
const OPTIONAL_CREW_KEYS: Array[String] = [CREW_RANK, CREW_STORY]

## `RANKLESS_VERSION` only for a crew that has no ranks yet, so that
## a save made before they are dealt is still one that needs them.
var version: int = VERSION
## Component id to count; only counts above zero are kept.
var banked: Dictionary[String, int] = {}
## Upgrade ids, in the order they were crafted. Nothing fills it yet.
var crafted: Array[String] = []
## Crew members in the order they joined, each `{"id": String, "role": String,
## "rank": int}`, and `"story"` for one from another base. Ids are unique. Whether
## each role exists is a question for `CrewRoles`, which this class does not read;
## `CrewRoster.check` asks it.
var crew: Array[Dictionary] = []
## Lifetime counters (CRW-2); zero for a file written before version 3.
var stats: ProfileStats = ProfileStats.new()
## What the miners' stories are given out from (CRW-5, `CrewStories`); nothing in
## play reads it. `StorySeed.NONE` until `ProfileStore` draws one.
var story_seed: int = StorySeed.NONE
## The places of rescued miners who went to another pilot (`CrewPlaces`). Only the
## stories read it: nothing else counts the ones who left.
var empty_places: Array[Dictionary] = []
## What another pilot's save knows this one by (COOP-8), as names change; nothing
## in play reads it. `StorySeed.NONE` until `ProfileStore` draws one.
var lasting_number: int = StorySeed.NONE
## Deals at the transfer terminal that are not settled on both sides yet.
var deals: DealBook = DealBook.new()
## Set when `parse_json` rejected the text; the profile is then empty.
var error: String = ""
## True when the text was rejected only because its version is newer than ours.
var too_new: bool = false


## Adds `counts` (component id to a whole number of at least 0) to the banked
## counts. Refuses the whole call, changing nothing, if any entry is not that.
func bank(counts: Dictionary) -> bool:
	if not _valid_counts(counts):
		return false
	for id: Variant in counts:
		var add: int = int(counts[id])
		if add > 0:
			banked[str(id)] = banked.get(str(id), 0) + add
	return true


## Takes `counts` from the banked counts. Refuses the whole call, changing
## nothing, if any count would go below zero or any entry is malformed.
func spend(counts: Dictionary) -> bool:
	if not _valid_counts(counts):
		return false
	for id: Variant in counts:
		if int(counts[id]) > banked.get(str(id), 0):
			return false
	for id: Variant in counts:
		var left: int = banked.get(str(id), 0) - int(counts[id])
		if left > 0:
			banked[str(id)] = left
		else:
			banked.erase(str(id))
	return true


## How many of component `id` are banked.
func count_of(id: String) -> int:
	return banked.get(id, 0)


## A profile to try a change on. Its lists are its own, but the crew's entries and the
## deals are the same ones, as making 1000 anew takes milliseconds: take out, put in or
## replace an entry, never change one.
func copy() -> Profile:
	var other: Profile = Profile.new()
	other.version = version
	other.banked = banked.duplicate()
	other.crafted = crafted.duplicate()
	other.crew = crew.duplicate()
	other.stats = ProfileStats.from_dict(stats.to_dict())
	other.story_seed = story_seed
	other.empty_places = empty_places.duplicate()
	other.lasting_number = lasting_number
	other.deals = deals.copy()
	return other


## JSON text with sorted keys, so a profile that did not change writes the same bytes.
func to_json() -> String:
	var data: Dictionary = {
		KEY_VERSION: version,
		KEY_BANKED: banked,
		KEY_CRAFTED: crafted,
		KEY_CREW: crew,
		KEY_STATS: stats.to_dict(),
	}
	# A crew still waiting for ranks is written in the layout from before both, so
	# that a build of that time can read it. It gets its seed when it gets its ranks.
	# The same goes for its lasting number.
	if story_seed != StorySeed.NONE and version > RANKLESS_VERSION:
		data[KEY_STORY_SEED] = story_seed
	if lasting_number != StorySeed.NONE and version > RANKLESS_VERSION:
		data[KEY_LASTING_NUMBER] = lasting_number
	if not empty_places.is_empty():
		data[KEY_EMPTY_PLACES] = empty_places
	if not deals.is_empty():
		data[KEY_DEALS] = deals.to_dict()
	return JSON.stringify(data, "\t", true) + "\n"


## Reads the text `to_json` writes. A rejected text gives an empty profile with
## `error` set (and `too_new` when the version is the only reason); never a crash.
static func parse_json(text: String) -> Profile:
	var json: JSON = JSON.new()
	if json.parse(text) != OK:
		return _rejected("invalid JSON at line %d: %s" % [json.get_error_line(), json.get_error_message()])
	if typeof(json.data) != TYPE_DICTIONARY:
		return _rejected("top level must be a JSON object")
	var data: Dictionary = json.data
	# The version decides how the rest is read, so it is checked before the keys:
	# a newer build may have added keys this one does not know.
	if not data.has(KEY_VERSION) or not whole_number(data[KEY_VERSION]):
		return _rejected("key \"%s\" must be a whole number" % KEY_VERSION)
	var file_version: int = int(data[KEY_VERSION])
	if file_version > VERSION:
		var newer: Profile = _rejected(
			"profile version %d is newer than this build reads (%d)" % [file_version, VERSION])
		newer.too_new = true
		return newer
	if file_version < 1:
		return _rejected("key \"%s\" is %d, must be at least 1" % [KEY_VERSION, file_version])
	for key: Variant in data:
		if not KEYS.has(str(key)) and not OPTIONAL_KEYS.has(str(key)):
			return _rejected("unknown key \"%s\"" % str(key))
	for key: String in KEYS:
		if not data.has(key):
			return _rejected("missing key \"%s\"" % key)
	if typeof(data[KEY_BANKED]) != TYPE_DICTIONARY or not _valid_counts(data[KEY_BANKED]):
		return _rejected("key \"%s\" must map component ids to whole numbers of at least 0" % KEY_BANKED)
	if typeof(data[KEY_CRAFTED]) != TYPE_ARRAY:
		return _rejected("key \"%s\" must be a list of upgrade ids" % KEY_CRAFTED)
	var profile: Profile = Profile.new()
	for item: Variant in data[KEY_CRAFTED]:
		if typeof(item) != TYPE_STRING or String(item).is_empty():
			return _rejected("key \"%s\" must be a list of upgrade ids" % KEY_CRAFTED)
		profile.crafted.append(String(item))
	if data.has(KEY_CREW):
		var crew_error: String = _read_crew(data[KEY_CREW], profile)
		if crew_error != "":
			return _rejected(crew_error)
	if data.has(KEY_EMPTY_PLACES):
		var places_error: String = CrewPlaces.problem(data[KEY_EMPTY_PLACES], CrewRoster.own_roles_of(profile).size())
		if places_error != "":
			return _rejected("key \"%s\": %s" % [KEY_EMPTY_PLACES, places_error])
		profile.empty_places = CrewPlaces.read(data[KEY_EMPTY_PLACES])
	if data.has(KEY_DEALS):
		var deals_error: String = DealBook.problem(data[KEY_DEALS])
		if deals_error != "":
			return _rejected("key \"%s\": %s" % [KEY_DEALS, deals_error])
		profile.deals = DealBook.read(data[KEY_DEALS])
	if data.has(KEY_STATS):
		var stats_error: String = ProfileStats.check(data[KEY_STATS])
		if stats_error != "":
			return _rejected("key \"%s\": %s" % [KEY_STATS, stats_error])
		profile.stats = ProfileStats.from_dict(data[KEY_STATS])
	# Whatever version the file had, it is written back in the current layout,
	# except a crew from before ranks: `CrewRankSpread` raises that one.
	var ranked: bool = profile.crew.is_empty() or file_version > RANKLESS_VERSION
	profile.version = VERSION if ranked else RANKLESS_VERSION
	profile.story_seed = StorySeed.read(data.get(KEY_STORY_SEED))
	profile.lasting_number = StorySeed.read(data.get(KEY_LASTING_NUMBER))
	profile.bank(data[KEY_BANKED])
	return profile


## Error naming the first bad crew entry, or "" when every entry is an object
## with a non-empty string `id` and `role`, at most a `rank` of at least 1 and a
## `story` that fits on a sign besides, and no id repeats.
static func crew_error(entries: Array) -> String:
	var seen: Dictionary[String, bool] = {}
	for i: int in entries.size():
		var entry: Variant = entries[i]
		var label: String = "crew entry %d" % (i + 1)
		if typeof(entry) != TYPE_DICTIONARY:
			return "%s must be an object with \"%s\" and \"%s\"" % [label, CREW_ID, CREW_ROLE]
		var member: Dictionary = entry
		if member.has(CREW_ID) and typeof(member[CREW_ID]) == TYPE_STRING and not String(member[CREW_ID]).is_empty():
			label = "crew entry %d (\"%s\")" % [i + 1, member[CREW_ID]]
		for key: Variant in member:
			if not CREW_KEYS.has(str(key)) and not OPTIONAL_CREW_KEYS.has(str(key)):
				return "%s has unknown key \"%s\"" % [label, str(key)]
		for key: String in CREW_KEYS:
			if not member.has(key) or typeof(member[key]) != TYPE_STRING or String(member[key]).is_empty():
				return "%s: key \"%s\" must be a non-empty string" % [label, key]
		if member.has(CREW_RANK) and (not whole_number(member[CREW_RANK]) or float(member[CREW_RANK]) < 1.0):
			return "%s: key \"%s\" must be a whole number of at least 1" % [label, CREW_RANK]
		if member.has(CREW_STORY):
			var story_error: String = "must be a string" if typeof(member[CREW_STORY]) != TYPE_STRING \
				else CrewStories.unfit(String(member[CREW_STORY]))
			if story_error != "":
				return "%s: key \"%s\" %s" % [label, CREW_STORY, story_error]
		var id: String = member[CREW_ID]
		if seen.has(id):
			return "%s repeats an id used by an earlier entry" % label
		seen[id] = true
	return ""


## Rank of a crew entry; 1 when it has none.
static func rank_of(member: Dictionary) -> int:
	return int(member.get(CREW_RANK, 1))


static func _read_crew(value: Variant, profile: Profile) -> String:
	if typeof(value) != TYPE_ARRAY:
		return "key \"%s\" must be a list of crew entries" % KEY_CREW
	var entries: Array = value
	var message: String = crew_error(entries)
	if message != "":
		return "key \"%s\": %s" % [KEY_CREW, message]
	for entry: Variant in entries:
		var member: Dictionary = entry
		var kept: Dictionary = {CREW_ID: String(member[CREW_ID]), CREW_ROLE: String(member[CREW_ROLE])}
		if member.has(CREW_RANK):
			kept[CREW_RANK] = int(member[CREW_RANK])
		if member.has(CREW_STORY):
			kept[CREW_STORY] = String(member[CREW_STORY])
		profile.crew.append(kept)
	return ""


static func _valid_counts(counts: Dictionary) -> bool:
	for id: Variant in counts:
		if typeof(id) != TYPE_STRING or String(id).is_empty():
			return false
		if not whole_number(counts[id]) or float(counts[id]) < 0.0:
			return false
	return true


## JSON gives every number as a float; a bool must not pass as 0 or 1.
static func whole_number(value: Variant) -> bool:
	if typeof(value) == TYPE_INT:
		return true
	if typeof(value) != TYPE_FLOAT:
		return false
	var number: float = value
	return is_finite(number) and number == floorf(number) and absf(number) < 1.0e15


static func _rejected(reason: String) -> Profile:
	var profile: Profile = Profile.new()
	profile.error = reason
	return profile
