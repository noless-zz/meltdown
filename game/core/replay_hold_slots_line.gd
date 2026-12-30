class_name ReplayHoldSlotsLine
extends RefCounted

## One ship's extra salvage slots in a replay and in the text a fitted ship
## travels as (version 36, #3250, CRW-1): in co-op each pilot's Cargo Riggers
## widen their own ship's hold alone, and the hold decides which parts leave the
## mine, so every headset needs them (ARC-2, MP-2). Written after the ship's other
## lines, only when it has extra slots, as
##
##   hold_slots <slots>
##
## `ReplayShipLines` puts the ship's number before it. A solo run's slots stay on
## the crew line (`ReplayCrewLine`), which is every ship's.

const VERSION: int = 36
const PREFIX: String = "hold_slots "


## The format version `replay`'s hold lines need; 0 when no ship has one.
static func format_version(replay: Replay) -> int:
	return VERSION if not replay.ship_hold_slots.is_empty() else 0


static func text(slots: int) -> String:
	return "%s%d" % [PREFIX, slots]


## `line` is the whole line. Stores the slots as ship 0's of `scratch`, the one
## ship `ReplayShipLines` reads at a time. The bound only refuses nonsense; the
## crew's cap is the caller's to check (`check_cap`), since it is in a data file.
static func parse(scratch: Replay, line: String, seen: Dictionary[String, bool], version: int) -> String:
	if version < VERSION:
		return "a hold_slots line needs format version %d or later" % VERSION
	if seen.has("hold_slots"):
		return "'hold_slots' appears twice"
	seen["hold_slots"] = true
	var number: String = line.substr(PREFIX.length())
	if not number.is_valid_int():
		return "hold_slots needs a whole number of slots"
	var slots: int = number.to_int()
	if slots < 1 or slots > CrewBonus.HOLD_SLOTS_MAX:
		return "hold_slots must be 1 to %d, found %d" % [CrewBonus.HOLD_SLOTS_MAX, slots]
	scratch.ship_hold_slots[0] = slots
	return ""


## "" when `slots` is no more than `cap`, the most a whole crew may give (CRW-3).
static func check_cap(slots: int, cap: int) -> String:
	return "" if slots <= cap else "%d extra salvage slots are more than the %d a crew may give" % [slots, cap]


## Widens the hold of each ship of `sim` with slots of its own, in place of the
## shared crew's. Before the first tick, after the crew line.
static func apply(replay: Replay, sim: Sim) -> void:
	for index: int in replay.ship_hold_slots:
		sim.ships[index].hold_capacity = ShipState.HOLD_CAPACITY + replay.ship_hold_slots[index]
