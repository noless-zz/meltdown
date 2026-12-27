class_name ChecklistStepActions
extends RefCounted

## What a checklist step's action does (#1325, #1450, DEV-6, ARC-3, CMF-8):
## a comfort preset, seed, level or the tunnel becomes the dev menu's own
## choice and goes through `ChecklistWiring.apply_choice`, so it takes exactly
## the menu's path, fade included; a `station` action takes the station into
## use with the stick's own presses (`HubStationSelect`). Either way the page
## pins itself first. Nothing here writes simulation state (MP-2).
##
## In a co-op level a step that flies elsewhere is refused here, with its reason
## on the open page (#3113, MP-1): `DevMenuRestart` would drop the choice, since
## it flies this headset alone, and only the log would say why.
##
## It is separate from `ChecklistWiring` so that file stays under the size
## limit (#2365); the wiring keeps `do_action`, `do_station` and `menu_choice`
## as its public names and hands them here. It sits beside it because it joins
## the `meta/` checklist step to the dev menu and the hub.


## Takes `step`'s action through the dev menu's own choice, or a station
## through the stick's presses, then pins the page. A step that flies leaves
## the page open in a co-op level, saying so.
static func do_action(wiring: ChecklistWiring, step: ChecklistStep) -> void:
	if step.action == ChecklistStep.ACTION_STATION:
		do_station(wiring, step)
		return
	var choice: String = menu_choice(step)
	if choice == "":
		return
	if choice.begins_with(DevMenuModel.LEVEL_PREFIX) and wiring.in_coop():
		wiring.model.notice = "Only when flying alone: %s" % step.action_text()
		print("%s %s: a co-op level flies" % [ChecklistWiring.LOG_PREFIX, step.id])
		return
	print("%s %s does %s" % [ChecklistWiring.LOG_PREFIX, step.id, choice])
	wiring.pin()
	if wiring.apply_choice.is_valid():
		wiring.apply_choice.call(choice)


## Pins the page and takes `step`'s station into use; away from the base,
## or with no stations, leaves the page open saying so.
static func do_station(wiring: ChecklistWiring, step: ChecklistStep) -> void:
	if not wiring.at_base() or wiring.hub.stations == null:
		wiring.model.notice = "Only at the home base: %s" % step.action_text()
		print("%s %s: not at the base" % [ChecklistWiring.LOG_PREFIX, step.id])
		return
	print("%s %s does station:%s" % [ChecklistWiring.LOG_PREFIX, step.id, step.action_value])
	wiring.pin()
	HubStationSelect.select(wiring.hub.stations, step.action_value)


## The dev menu result that takes `step`'s action, or "" for none.
static func menu_choice(step: ChecklistStep) -> String:
	match step.action:
		ChecklistStep.ACTION_COMFORT:
			return DevMenuModel.COMFORT_PREFIX + step.action_value
		ChecklistStep.ACTION_SEED:
			return DevMenuModel.LEVEL_PREFIX + LevelSwitch.SEED_PREFIX + step.action_value
		ChecklistStep.ACTION_LEVEL:
			return DevMenuModel.LEVEL_PREFIX + step.action_value
		ChecklistStep.ACTION_TUNNEL:
			return DevMenuModel.LEVEL_PREFIX
	return ""
