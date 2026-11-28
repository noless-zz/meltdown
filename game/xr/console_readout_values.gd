class_name ConsoleReadoutValues
extends RefCounted

## What the console's read-outs show this frame (#1462): plain copies taken
## once per frame from the ship and the status panel's tally and hold row, so
## a read-out never holds the ship or the session and cannot write either
## (ARC-3, MP-2). The panel no longer draws, but it still words the hold and
## counts the pickups, and the dev menu's Info section still reads it.

## Shown for an empty weapon slot, and for an empty hold.
const EMPTY: String = "empty"

## Each primary slot's weapon name, "" for an empty slot.
var primary: Array[String] = []
## Each secondary slot's weapon name, "" for an empty slot.
var secondary: Array[String] = []
## The part in the hold, or the hold row's message while one is up; "" empty.
var held: String = ""
## What this level's flight carries, worded as the tally words it.
var carried: String = ""
## Miners aboard from this level.
var miners: int = 0
## Seconds to the meltdown; negative when none runs.
var countdown: float = -1.0


## The values for `ship` and `panel` (either may be null) and `gauges`'s countdown.
static func take(ship: ShipState, panel: StatusPanel, gauges: ShipGauges) -> ConsoleReadoutValues:
	var values: ConsoleReadoutValues = ConsoleReadoutValues.new()
	if ship != null:
		values.primary = CombatWiring.weapon_names(ship)
		values.secondary = slot_names(ship.secondary_slots)
		values.held = CombatWiring.held_part(ship).capitalize()  # "needle_gun" reads "Needle Gun".
	if panel != null:
		# What just happened to the hold ("+1 Cell Salt", "Miner aboard") outranks
		# the part for the look's `message_seconds`, as it did on the panel.
		if panel.hold_message_seconds_left() > 0.0:
			values.held = str(panel.texts().get(StatusPanel.HOLD_NAME, values.held))
		var tally: StatusPanelTally = panel.tally_row.tally
		values.carried = tally.items_text(tally.carried)
		values.miners = tally.miners
	if gauges != null:
		values.countdown = gauges.countdown
	return values


## Each slot's weapon name, "" for an empty one; a weapon its file names no
## name for still reads "Weapon", never blank.
static func slot_names(slots: Array[WeaponDef]) -> Array[String]:
	var names: Array[String] = []
	for weapon: WeaponDef in slots:
		names.append("" if weapon == null else (weapon.name if not weapon.name.is_empty() else "Weapon"))
	return names


## What `readout` reads now; "" only for a countdown that is not running.
func text_for(readout: CockpitReadout) -> String:
	match readout.shows:
		CockpitReadout.PRIMARY:
			return _slot_text(primary, readout.slot)
		CockpitReadout.SECONDARY:
			return _slot_text(secondary, readout.slot)
		CockpitReadout.HELD:
			return held if held != "" else EMPTY
		CockpitReadout.CARRIED:
			return carried
		CockpitReadout.MINERS:
			return str(miners)
		CockpitReadout.COUNTDOWN:
			return countdown_text(countdown)
	return ""


## Whether `readout` shows nothing worth the eye: an empty slot or hold.
func is_idle(readout: CockpitReadout) -> bool:
	match readout.shows:
		CockpitReadout.PRIMARY, CockpitReadout.SECONDARY, CockpitReadout.HELD:
			return text_for(readout) == EMPTY
	return false


## "1:23" for `seconds` left, "" when no meltdown runs.
static func countdown_text(seconds: float) -> String:
	if seconds < 0.0:
		return ""
	var whole: int = floori(seconds)
	return "%d:%02d" % [floori(whole / 60.0), whole % 60]


static func _slot_text(names: Array[String], slot: int) -> String:
	var index: int = slot - 1
	if index < 0 or index >= names.size() or names[index] == "":
		return EMPTY
	return names[index]
