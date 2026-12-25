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
## station template's `min_target_deg` from the bay's place, and the card beside
## the ship must say the weapon. Mounted, the card must say what the pin holds
## beside the ship's numbers: its rows in order inside the template's card box
## (#1649) and no list written. The bay is photographed after a few drawn frames
## (#2717): the card, its title and its words must not be one flat colour in the
## picture (`AcceptanceStationShot`); a headless display takes and judges none.
## Whether fitting on the ship reads well stays a headset check.
##
## Then the confirm and back cues (#1663): in right- and left-handed mode both
## stand in the template's one cue place, naming A and then X
## (`AcceptanceStationCuesLook`).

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
	base.run(frames, [_look.bind(base), _shoot.bind(base, step.id)] as Array[Callable])


static func _judge(_step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	return AcceptanceDrawnBase.judge(CHECK, runner, measurements)


## The weapon built and mounted, and what the pilot sees measured on the way.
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
	var problem: String = choices_problem(hub.room, hub.stations, weapon, named, measurements)
	if problem != "":
		return problem
	if not AcceptanceCraftAndFitCheck.press_in_station(main, hub, {"action": HubText.ACTION_FIT, "slot": SLOT, "id": weapon}):
		return "the stick and A did not mount %s in %s" % [weapon, SLOT]
	hub.stations.advance(HubStations.SETTLE_SECONDS)
	problem = screen_problem(hub.stations, named)
	var card: HubItemCardView = HubStationList.card_of(hub.stations.view(HubFitBay.STATION))
	measurements["card"] = card.words() if card != null else []
	measurements["bars"] = hub.stations.view(HubFitBay.STATION).board.fills.size()
	if problem == "":
		problem = AcceptanceStationCuesLook.problem(main, hub.stations, HubFitBay.STATION, measurements)  # #1663, both hands.
	if problem == "":
		base.summary = "%s floated at %s, mounted, card %s" % [weapon, SLOT, measurements["card"]]
	return problem


## Photographs the bay's picture; the problem with the picture, or "".
static func _shoot(base: AcceptanceDrawnBase, step_id: String) -> String:
	return AcceptanceStationShot.shoot(base, SHOT_FOLDER, "%s_picture.png" % step_id, HubFitBay.STATION, "ship")


## What is wrong with what floats at the pin chosen, or "": no choice for `item`,
## it not the one ringed and named `named`, a card that says another, or a pick
## target under the template's `min_target_deg` from the bay's place.
static func choices_problem(room: HubRoom, stations: HubStations, item: String, named: String,
		measurements: Dictionary) -> String:
	var choices: HubFitFloat = HubFitFloat.of(room)
	if choices == null or not choices.visible or not choices.spots.has(item):
		return "%s does not float at the pin chosen" % item
	var words: Array[String] = HubStationList.card_of(stations.view(HubFitBay.STATION)).words()
	var target: float = target_deg(room, HubFitFloat.PICK_M * 2.0)
	var wanted: float = HubStationTemplate.load_file()["min_target_deg"]
	measurements["choices"] = choices.spots.size()
	measurements["choice_card"] = words
	measurements["target_deg"] = snappedf(target, 0.01)
	if choices.selected != item or choices.name_shown() != named:
		return "\"%s\" is ringed and named \"%s\", not %s" % [choices.selected, choices.name_shown(), named]
	if words.is_empty() or words[0] != named:
		return "the card reads %s, the choice is %s" % [words, named]
	return "" if target >= wanted else "a choice's pick target is %.2f° from the bay, the template asks %.2f°" % [target, wanted]


## What is wrong with the card beside the ship while a pin is picked, or "": no
## numbers of the ship, the card's rows out of order or of the template's box or
## not saying `named` first, or a list of words beside its title.
static func screen_problem(stations: HubStations, named: String) -> String:
	var view: HubFittingView = stations.view(HubFitBay.STATION)
	if view == null or not view.visible or not view.board.visible:
		return "the card beside the ship shows no numbers"
	var card: HubItemCardView = HubStationList.card_of(view)
	var problem: String = HubListMeasure.card_problem(card, HubStationTemplate.load_file())
	if problem != "":
		return problem
	if card.words().is_empty() or card.words()[0] != named:
		return "the card reads %s, the pin holds %s" % [card.words(), named]
	return "" if stations.texts().size() == 1 else "a list is written beside the ship: %s" % [stations.texts()]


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
