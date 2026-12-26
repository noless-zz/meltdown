extends RefCounted

## The `fitting_look` check (#1555, #3039, CRW-2, GFX-2, DEV-1, decision record
## 0005): how fitting on the ship reads. In `suites/m6/base.json`:
##
##     {"id": "fitting_look", "run": 12345, "replay": "res://...craft_and_fit_idle.replay",
##      "profile": "res://acceptance/fittings/craft_and_fit_profile.json",
##      "checks": ["no_script_errors", "fitting_look"]}
##
## After the replay the hub opens on the run with the profile and fitting in
## scratch files, as `fitting_ship_check.gd` does. Scripted stick and A presses
## build the first weapon the Workbench offers, take the Fitting Bay into use,
## choose Primary 1 and mount the weapon there. With the pin chosen the weapon
## must float at it, ringed and named, each choice's pick target at least the
## station template's `min_target_deg` from the bay's place, and the dialog over
## the pin (#3089) must name the slot, what it holds and the weapon, compare them
## by at least one number, and read from the bay's place with every word on its
## plate. Mounted, the dialog must say what the pin holds now. No screen may show
## at the bay. The dialog is photographed comparing and once mounted, after a few
## drawn frames (#2717): its plate and its words must not be one flat colour
## (`AcceptanceStationShot`); a headless display takes and judges none. Whether
## fitting on the ship reads well stays a headset check.
##
## The dialog's foot names the confirm button of each hand mode, A and then X
## (#1663).

const CHECK: String = "fitting_look"
const SHOT_FOLDER: String = "fitting_ship"
const PROFILE_FILE: String = "user://meltdown_acceptance_fitting_look_profile.json"
const FITTING_FILE: String = "user://meltdown_acceptance_fitting_look_fitting.json"
const SLOT: String = "primary[0]"


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func frame_work() -> Dictionary[String, Callable]:
	return {CHECK: _start}


static func _start(step: AcceptanceStep, runner: AcceptanceRunner, frames: AcceptanceFrameHook) -> void:
	var base: AcceptanceDrawnBase = AcceptanceDrawnBase.open(CHECK, runner, frames, PROFILE_FILE, FITTING_FILE)
	base.run(frames, [_look.bind(base), _shoot.bind(base, step.id, "compare"), _mount.bind(base),
		_shoot.bind(base, step.id, "ship")] as Array[Callable])


static func _judge(_step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	return AcceptanceDrawnBase.judge(CHECK, runner, measurements)


## The weapon built, Primary 1 chosen and what the pilot sees there measured.
static func _look(base: AcceptanceDrawnBase) -> String:
	var main: Node = base.runner.main
	var hub: HubWiring = base.hub
	var measurements: Dictionary = base.measured
	if hub.stations == null:
		return "the hub opened on the flat panel, not the stations"
	var model: HubModel = hub.text.model
	var weapon: String = AcceptanceCraftAndFitCheck.first_weapon(model)
	if weapon == "" or not AcceptanceCraftAndFitCheck.press_row(main, hub, {"action": HubText.ACTION_CRAFT, "id": weapon}):
		return AcceptanceCraftAndFitCheck.no_row(hub, weapon if weapon != "" else "a weapon from the profile's bank")
	if not AcceptanceCraftAndFitCheck.choose_station(main, hub, HubFitBay.STATION):
		return "the stick and A did not take the Fitting Bay into use"
	if not AcceptanceCraftAndFitCheck.press_in_station(main, hub, {"action": HubFitBay.ACTION_SLOT, "slot": SLOT}):
		return "the stick and A did not choose %s" % SLOT
	hub.stations.advance(HubStations.SETTLE_SECONDS)
	var named: String = model.tree.get_upgrade(weapon).display_name
	measurements["weapon"] = weapon
	var held: String = HubFitRows.fitted(model, HubFitBay.slot_of(model, SLOT))
	var problem: String = choices_problem(hub.room, weapon, named, measurements)
	if problem == "":
		problem = dialog_problem(hub.room, hub.stations, ["Primary 1", held, named] as Array[String])
	if problem == "" and hub.stations.dialog().lay.marked.is_empty():
		problem = "the dialog compares %s and %s by no number" % [held, named]
	measurements["compare"] = hub.stations.texts()
	return problem if problem != "" else _cues_problem(main, hub.stations, measurements)


## The weapon mounted, and the dialog saying so.
static func _mount(base: AcceptanceDrawnBase) -> String:
	var hub: HubWiring = base.hub
	var weapon: String = base.measured["weapon"]
	if not AcceptanceCraftAndFitCheck.press_in_station(base.runner.main, hub, {"action": HubText.ACTION_FIT, "slot": SLOT, "id": weapon}):
		return "the stick and A did not mount %s in %s" % [weapon, SLOT]
	base.measured["dialog"] = hub.stations.texts()
	base.summary = "%s floated at %s, compared as %s, mounted" % [weapon, SLOT, base.measured["compare"]]
	return dialog_problem(hub.room, hub.stations, ["Primary 1", hub.text.model.tree.get_upgrade(weapon).display_name] as Array[String])


## Photographs the dialog as `what`; the problem with the picture, or "".
static func _shoot(base: AcceptanceDrawnBase, step_id: String, what: String) -> String:
	return AcceptanceStationShot.shoot_dialog(base, SHOT_FOLDER, "%s_%s.png" % [step_id, what], what)


## What is wrong with the button words at the dialog's foot in right- and then
## left-handed mode under `main`, or ""; the hand mode is put back as it was.
static func _cues_problem(main: Node, stations: HubStations, measurements: Dictionary) -> String:
	var mapping: ThumbstickMapping = main.get("mapping") as ThumbstickMapping
	if mapping == null:
		return "the scene has no thumbstick mapping to switch hands with"
	var was: bool = mapping.left_handed
	var template: Dictionary = HubStationTemplate.load_file()
	var read: Array[String] = []
	var problem: String = ""
	for left: bool in [false, true]:
		mapping.left_handed = left
		stations.redraw()
		var foot: String = stations.texts()[-1]
		read.append(foot)
		var confirm: String = HubStationCues.confirm_words(template, AimHand.LEFT if left else AimHand.RIGHT)
		if problem == "" and not (foot.begins_with(confirm) and foot.ends_with(str(template["cue_back_text"]))):
			problem = "%s-handed the dialog's foot says \"%s\"" % ["left" if left else "right", foot]
	mapping.left_handed = was
	stations.redraw()
	measurements["cues"] = read
	return problem


## What is wrong with what floats at the pin chosen, or "": no choice for `item`,
## it not the one ringed and named `named`, or a pick
## target under the template's `min_target_deg` from the bay's place.
static func choices_problem(room: HubRoom, item: String, named: String,
		measurements: Dictionary) -> String:
	var choices: HubFitFloat = HubFitFloat.of(room)
	if choices == null or not choices.visible or not choices.spots.has(item):
		return "%s does not float at the pin chosen" % item
	var target: float = target_deg(room, HubFitFloat.PICK_M * 2.0)
	var wanted: float = HubStationTemplate.load_file()["min_target_deg"]
	measurements["choices"] = choices.spots.size()
	measurements["target_deg"] = snappedf(target, 0.01)
	if choices.selected != item or choices.name_shown() != named:
		return "\"%s\" is ringed and named \"%s\", not %s" % [choices.selected, choices.name_shown(), named]
	return "" if target >= wanted else "a choice's pick target is %.2f° from the bay, the template asks %.2f°" % [target, wanted]


## What is wrong with the dialog on the ship, or "": it hidden, its first words
## not `said`, one that does not read or runs off, or a screen at the bay as well.
static func dialog_problem(room: HubRoom, stations: HubStations, said: Array[String]) -> String:
	var dialog: HubFitDialog = stations.dialog()
	if dialog == null or not dialog.visible:
		return "no dialog shows over the pin"
	if stations.screen(HubFitBay.STATION) != null:
		return "a screen stands at the Fitting Bay"
	if dialog.texts().slice(0, said.size()) != said:
		return "the dialog says %s, not %s first" % [dialog.texts(), said]
	var problem: String = dialog.problem(room, HubScreenLook.load_file())
	return problem if problem != "" else dialog.lay.problem()


## The least angle a pick target `across` metres wide round a shown choice takes
## up from the bay's place in `room`; INF with none shown.
static func target_deg(room: HubRoom, across: float) -> float:
	var mounts: HubShipMounts = HubShipMounts.of(room)
	var choices: HubFitFloat = HubFitFloat.of(room)
	var least: float = INF
	if choices == null or mounts.bay_eye == null:
		return least
	var eye: Vector3 = HubScreenMeasure.in_space_of(mounts, room) * (mounts.bay_eye as Vector3)
	for key: String in choices.spots:
		least = minf(least, HubScreenMeasure.angle_deg(across, eye.distance_to(choices.at(key, room))))
	return least
