class_name ConsoleReadoutValues
extends RefCounted

## What the console's read-outs show this frame (#1462): plain copies taken
## once per frame from the ship and the status panel's tally and hold row, so
## a read-out never holds the ship or the session and cannot write either
## (ARC-3, MP-2). The panel no longer draws, but it still counts the pickups,
## and the dev menu's Info section still reads it. What just happened shows
## through `ConsoleCues` (#1597).

## Shown for an empty weapon slot, and for an empty hold.
const EMPTY: String = "empty"

## Each primary slot's weapon name, "" for an empty slot.
var primary: Array[String] = []
## Each secondary slot's weapon name, "" for an empty slot.
var secondary: Array[String] = []
## The part in the hold, "" when empty.
var held: String = ""
## Each primary and secondary slot's part id, "" for an empty slot or a weapon
## with no id; the console draws the weapon's icon by it (#1686).
var primary_ids: Array[String] = []
var secondary_ids: Array[String] = []
## Rounds left in each secondary slot, -1 for a slot whose weapon uses none
## or is empty (#1686, #1553).
var rounds: Array[int] = []
## The held part's id, "" when the hold is empty.
var held_id: String = ""
## Components this level carries, by kind id, none at zero (#1686).
var carried_counts: Dictionary[String, int] = {}
## What this level's flight carries, worded as the tally words it.
var carried: String = ""
## Miners aboard from this level.
var miners: int = 0
## Seconds to the meltdown; negative when none runs.
var countdown: float = -1.0
## The alarm's level 0..1, or -1 in a level with no alarm (#2540, RUN-6).
var alarm_level: float = -1.0
## Alarm steps passed at that level, and how many the alarm has.
var alarm_step: int = 0
var alarm_steps: int = 0
## The Alarm read-out's value in words: "Calm", "Step 1/2"; "" with no alarm.
var alarm_text: String = ""
## The cue words standing in for a line's value, by `CockpitReadout` kind (#1597).
var cued: Dictionary[String, String] = {}
## The colour a cued line's value is drawn in.
var cue_color: Color = Color.WHITE


## The values for `ship` and `panel` (either may be null), `gauges`'s countdown
## and, when given, the lines `cues` has a cue up on (#1597): a cue stands in
## for its line's value and draws in the cue colour. A miner or a component
## never reaches the Held line; only the hold's own moments do. `alarm`, the
## session's alarm or null, is only read (#2540, MP-2).
static func take(ship: ShipState, panel: StatusPanel, gauges: ShipGauges,
		cues: ConsoleCues = null, alarm: Alarm = null) -> ConsoleReadoutValues:
	var values: ConsoleReadoutValues = ConsoleReadoutValues.new()
	if ship != null:
		values.primary = CombatWiring.weapon_names(ship)
		values.secondary = slot_names(ship.secondary_slots)
		values.held = CombatWiring.held_part(ship).capitalize()  # "needle_gun" reads "Needle Gun".
		values.held_id = CombatWiring.held_part(ship)
		values.primary_ids = ship.primary_ids.duplicate()
		values.secondary_ids = ship.secondary.ids.duplicate()
		values.rounds = rounds_of(ship)
	if panel != null:
		var tally: StatusPanelTally = panel.tally_row.tally
		values.carried = tally.items_text(tally.carried)
		values.carried_counts = tally.carried.duplicate()
		values.miners = tally.miners
	if gauges != null:
		values.countdown = gauges.countdown
	values.take_alarm(alarm, cues.look.alarm if cues != null else ConsoleAlarmWords.new())
	if cues != null:
		values.cue_color = cues.look.cue_color
		for kind: String in [CockpitReadout.HELD, CockpitReadout.CARRIED, CockpitReadout.MINERS, CockpitReadout.ALARM]:
			if cues.is_cued(kind):
				values.cued[kind] = cues.text_of(kind)
	return values


## Copies `alarm`'s level and the steps it has passed, worded by `words`;
## nothing with no alarm. Steps are counted from the level, so the read-out
## says what the level is whatever the alarm's own count (#2540).
func take_alarm(alarm: Alarm, words: ConsoleAlarmWords) -> void:
	if alarm == null:
		return
	alarm_level = alarm.level
	alarm_steps = alarm.steps.size()
	alarm_step = 0
	for step: float in alarm.steps:
		if alarm.level >= step:
			alarm_step += 1
	alarm_text = words.step_words(alarm_step, alarm_steps)


## Each slot's weapon name, "" for an empty one; a weapon its file names no
## name for still reads "Weapon", never blank.
static func slot_names(slots: Array[WeaponDef]) -> Array[String]:
	var names: Array[String] = []
	for weapon: WeaponDef in slots:
		names.append("" if weapon == null else (weapon.name if not weapon.name.is_empty() else "Weapon"))
	return names


## Rounds left in each of `ship`'s secondary slots, -1 where the slot is
## empty or its weapon uses no rounds.
static func rounds_of(ship: ShipState) -> Array[int]:
	var found: Array[int] = []
	for slot: int in ship.secondary_slots.size():
		var weapon: WeaponDef = ship.secondary_slots[slot]
		var uses: bool = weapon != null and weapon.uses_ammo() and slot < ship.secondary.ammo.size()
		found.append(ship.secondary.ammo[slot] if uses else -1)
	return found


## True when `other` would draw every read-out exactly as these values do, so
## the console can skip the frame (#2324). The countdown counts by its shown
## time and whether it is in the warning colour, not by its raw seconds.
func same_as(other: ConsoleReadoutValues) -> bool:
	return other != null and primary == other.primary and secondary == other.secondary \
		and held == other.held and held_id == other.held_id and primary_ids == other.primary_ids \
		and secondary_ids == other.secondary_ids and rounds == other.rounds \
		and carried_counts == other.carried_counts and carried == other.carried \
		and miners == other.miners and alarm_text == other.alarm_text and alarm_step == other.alarm_step \
		and alarm_steps == other.alarm_steps and cued == other.cued and cue_color == other.cue_color \
		and countdown_text(countdown) == countdown_text(other.countdown) \
		and _warns(countdown) == _warns(other.countdown)


## What `readout` reads now; "" only for a countdown that is not running.
func text_for(readout: CockpitReadout) -> String:
	if cued.has(readout.shows):
		return cued[readout.shows]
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
		CockpitReadout.ALARM:
			return alarm_text
	return ""


## Whether `readout` shows a cue now.
func is_cued(readout: CockpitReadout) -> bool:
	return cued.has(readout.shows)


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


## Whether `seconds` draws the countdown in the warning colour (`ConsoleReadouts`).
static func _warns(seconds: float) -> bool:
	return seconds >= 0.0 and seconds < StatusPanel.MELTDOWN_WARNING_SECONDS


static func _slot_text(names: Array[String], slot: int) -> String:
	var index: int = slot - 1
	if index < 0 or index >= names.size() or names[index] == "":
		return EMPTY
	return names[index]
