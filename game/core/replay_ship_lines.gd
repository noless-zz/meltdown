class_name ReplayShipLines
extends RefCounted

## Per-ship tuning and weapons in a replay (version 29, #2296): in co-op each
## player flies the ship they fitted (CRF-4, decision record 0016), so one
## ship's numbers and weapons can differ from the others'. Written as
##
##   ship <index> tuning <json>
##   ship <index> weapon <kind> <slot> <id> <json>
##   ship <index> utility <slots> <json list of module ids>
##   ship <index> hold_slots <slots>
##
## where everything after the index is exactly a `tuning` or `weapon` line of
## `ReplayLines`, a `ReplayUtilityLine` (version 33, #2994) or a
## `ReplayHoldSlotsLine` (version 36, #3250), read the same way. A ship with a line of its own takes that ship's tuning, or weapons and
## modules, in place of the shared `tuning` and `loadout`.

const VERSION: int = 29
const PREFIX: String = "ship "


## The format version a replay's ship lines need: `VERSION` when it has any,
## later once a ship has a module or extra salvage slots.
static func format_version(replay: Replay) -> int:
	if not replay.ship_hold_slots.is_empty():
		return ReplayHoldSlotsLine.VERSION
	for loadout: ShipLoadout in replay.ship_loadouts.values():
		if ReplayUtilityLine.is_needed(loadout):
			return ReplayUtilityLine.VERSION
	return VERSION if not (replay.ship_tunings.is_empty() and replay.ship_loadouts.is_empty()) else 0


## The ship lines of `replay`, by ship index.
static func lines(replay: Replay) -> PackedStringArray:
	var written: PackedStringArray = PackedStringArray()
	var indexes: Array[int] = []
	for index: int in replay.ship_tunings.keys() + replay.ship_loadouts.keys() + replay.ship_hold_slots.keys():
		if not indexes.has(index):
			indexes.append(index)
	indexes.sort()
	for index: int in indexes:
		var tuning: ShipTuning = replay.ship_tunings.get(index, null)
		var loadout: ShipLoadout = replay.ship_loadouts.get(index, null)
		for line: String in ship_text(tuning, loadout, replay.ship_hold_slots.get(index, 0)).split("\n", false):
			written.append("%s%d %s" % [PREFIX, index, line])
	return written


## One ship's tuning, weapon, module and salvage slot lines without the ship prefix:
## the text a player's fitted ship travels as (`read_ship` reads it back). `hold_slots`
## are the slots its pilot's crew adds, `meltdown_seconds` what it adds to the
## countdown, which only this text has (`ShipMeltdownLine`, #3251).
static func ship_text(tuning: ShipTuning, loadout: ShipLoadout, hold_slots: int = 0, meltdown_seconds: int = 0) -> String:
	var written: PackedStringArray = PackedStringArray()
	if tuning != null:
		written.append(ReplayLines.tuning_text(tuning))
	if loadout != null:
		written.append_array(ReplayLines.weapon_lines(loadout))
		if ReplayUtilityLine.is_needed(loadout):
			written.append(ReplayUtilityLine.text(loadout))
	if hold_slots > 0:
		written.append(ReplayHoldSlotsLine.text(hold_slots))
	if meltdown_seconds > 0:
		written.append(ShipMeltdownLine.text(meltdown_seconds))
	return "\n".join(written)


## Reads `text` (from `ship_text`) as ship `index`'s own tuning, weapons,
## modules and salvage slots. A module that is not in `known_modules`, the ids with a data file
## (`ShipLoadout.module_ids`; core opens no files), is refused, so a caller that
## names none takes no modules; nor are more slots than `slots_cap`, the most a crew
## may give (`SpawnLoader.hold_slots_cap`), or more seconds than `seconds_cap`. The
## seconds go to the whole team (`ShipMeltdownLine.give_team`). Returns "" or the problem; on a problem the ship
## keeps what it had.
static func read_ship(replay: Replay, index: int, text: String, known_modules: Array[String] = [],
		slots_cap: int = 0, seconds_cap: int = 0) -> String:
	var seen: Dictionary[String, bool] = {Replay.FORMAT_NAME: true}
	var scratch: Replay = Replay.new()
	for line: String in text.split("\n", false):
		var problem: String = ShipMeltdownLine.parse(scratch, line, seen, seconds_cap) \
			if line.begins_with(ShipMeltdownLine.PREFIX) else _read_line(scratch, line, seen, Replay.FORMAT_VERSION)
		if problem != "":
			return problem
	if scratch.loadout != null:
		var unknown: String = scratch.loadout.check_modules(known_modules)
		if unknown != "":
			return unknown
	var too_many: String = ReplayHoldSlotsLine.check_cap(scratch.ship_hold_slots.get(0, 0), slots_cap)
	if too_many != "":
		return too_many
	_store(replay, index, scratch)
	ShipMeltdownLine.give_team(replay, scratch)
	return ""


## `line` is a whole `ship ...` line of a replay header.
static func parse(replay: Replay, line: String, seen: Dictionary[String, bool], version: int) -> String:
	if seen.is_empty():
		return "the first line must be '%s <version>'" % Replay.FORMAT_NAME
	if version < VERSION:
		return "a ship line needs format version %d or later" % VERSION
	var words: PackedStringArray = line.split(" ", false, 2)
	if words.size() != 3 or not words[1].is_valid_int():
		return "a ship line needs a ship number and a tuning, weapon, utility or hold_slots line"
	var index: int = words[1].to_int()
	if index < 0 or index >= replay.ship_count:
		return "ship %d is not one of the %d ships" % [index, replay.ship_count]
	# Each ship has its own "appears twice" checks, kept in `seen` under its prefix.
	var prefix: String = "%s%d " % [PREFIX, index]
	var ship_seen: Dictionary[String, bool] = {Replay.FORMAT_NAME: true}
	for key: String in seen:
		if key.begins_with(prefix):
			ship_seen[key.substr(prefix.length())] = true
	var scratch: Replay = Replay.new()
	scratch.tuning = replay.ship_tunings.get(index, null)
	scratch.loadout = replay.ship_loadouts.get(index, null)
	var problem: String = _read_line(scratch, words[2], ship_seen, version)
	if problem != "":
		return "ship %d: %s" % [index, problem]
	for key: String in ship_seen:
		seen[prefix + key] = true
	_store(replay, index, scratch)
	return ""


static func _read_line(scratch: Replay, line: String, seen: Dictionary[String, bool], version: int) -> String:
	if line.begins_with("tuning "):
		return ReplayLines.parse_tuning_line(scratch, line.substr(7), seen, version)
	if line.begins_with("weapon "):
		return ReplayLines.parse_weapon_line(scratch, line, seen, version)
	if line.begins_with(ReplayUtilityLine.PREFIX):
		return ReplayUtilityLine.parse(scratch, line, seen, version)
	if line.begins_with(ReplayHoldSlotsLine.PREFIX):
		return ReplayHoldSlotsLine.parse(scratch, line, seen, version)
	return "expected a tuning, weapon, utility or hold_slots line, found '%s'" % line.get_slice(" ", 0)


static func _store(replay: Replay, index: int, scratch: Replay) -> void:
	if scratch.tuning != null:
		replay.ship_tunings[index] = scratch.tuning
	if scratch.loadout != null:
		replay.ship_loadouts[index] = scratch.loadout
	if scratch.ship_hold_slots.has(0):
		replay.ship_hold_slots[index] = scratch.ship_hold_slots[0]
