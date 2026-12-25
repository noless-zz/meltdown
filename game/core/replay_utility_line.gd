class_name ReplayUtilityLine
extends RefCounted

## One ship's utility modules in a replay and in the text a fitted ship travels
## as (version 33, #2994, CRF-5): in co-op each player's modules differ, and aim
## assist bends that ship's shots, so every headset needs them (ARC-2, MP-2).
## Written after the ship's weapon lines, only when a module is fitted, as
##
##   utility <slots> ["wide_radar","aim_assist"]
##
## with the ship's number of utility slots and the module of each filled slot
## in slot order. `ReplayShipLines` puts the ship's number before it.

const VERSION: int = 33
const PREFIX: String = "utility "


## Whether `loadout` has a module, so a ship without one is written as before.
static func is_needed(loadout: ShipLoadout) -> bool:
	return loadout != null and not loadout.utility_ids.is_empty()


static func text(loadout: ShipLoadout) -> String:
	return "%s%d %s" % [PREFIX, loadout.utility_slots, JSON.stringify(loadout.utility_ids)]


## `line` is the whole line. Sets the modules on `replay.loadout`, creating it
## when no weapon line came before. Whether each module exists is the caller's
## to check (`ShipLoadout.check_modules`): that takes the data files.
static func parse(replay: Replay, line: String, seen: Dictionary[String, bool], version: int) -> String:
	if version < VERSION:
		return "a utility line needs format version %d or later" % VERSION
	if seen.has("utility"):
		return "'utility' appears twice"
	seen["utility"] = true
	var words: PackedStringArray = line.split(" ", false, 2)
	if words.size() != 3 or not words[1].is_valid_int():
		return "utility needs a number of slots and a list of modules"
	var slots: int = words[1].to_int()
	if slots < 0 or slots > ShipTuning.UTILITY_SLOTS_MAX:
		return "utility slots must be 0 to %d, found %d" % [ShipTuning.UTILITY_SLOTS_MAX, slots]
	var json: JSON = JSON.new()
	if json.parse(words[2]) != OK:
		return "utility: invalid JSON: %s" % json.get_error_message()
	var read: ShipLoadout = ShipLoadout.from_data({ShipLoadout.UTILITY_KEY: json.data})
	if read.error != "":
		return read.error
	read.utility_slots = slots
	var too_many: String = read.check_utility_count()
	if too_many != "":
		return too_many
	if replay.loadout == null:
		replay.loadout = ShipLoadout.new()
	replay.loadout.utility_slots = slots
	replay.loadout.utility_ids = read.utility_ids
	return ""
