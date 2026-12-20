extends RefCounted

## The `locker_look` check (#1669, part 2 of playtest #1641, CRW-2, CRF-4,
## DEV-1, decision record 0005), lane-b's file under `acceptance/checks/`: the
## Parts Locker on the station template, as `fitting_look` covers the bay. In
## `suites/m6/base.json`:
##
##     {"id": "locker_look", "run": 12345, "replay": "res://...craft_and_fit_idle.replay",
##      "profile": "res://acceptance/fittings/hub_boards_profile.json",
##      "checks": ["no_script_errors", "locker_look"]}
##
## After the replay the hub opens on the run with the profile and fitting in
## scratch files, as `hub_boards_check.gd` does. Scripted stick and A presses
## take the Workbench into use, switch it to its Parts Locker and step onto
## the first component. With the station settled forward, the Locker's rows,
## row icons and tiles must keep to the template's picture side and the
## component's card stand in the card box with the template's rows: its name
## and count, where it comes from and what spends it (`HubLocker.card`).
## Every row and tile must subtend the template's `min_target_deg` from the
## seat. It is photographed after a few drawn frames (#2717): the screen, its
## title and the card's words must not be one flat colour in the picture
## (`AcceptanceStationShot`); a headless display takes and judges none. Whether
## it reads like the Workbench stays a headset check.
##
## Then the confirm and back cues (#1663): in right- and left-handed mode both
## stand in the template's one cue place, naming A and then X
## (`AcceptanceStationCuesLook`).

const CHECK: String = "locker_look"
const SHOT_FOLDER: String = "hub_boards"
const PROFILE_FILE: String = "user://meltdown_acceptance_locker_look_profile.json"
const FITTING_FILE: String = "user://meltdown_acceptance_locker_look_fitting.json"


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func frame_work() -> Dictionary[String, Callable]:
	return {CHECK: _start}


static func _start(step: AcceptanceStep, runner: AcceptanceRunner, frames: AcceptanceFrameHook) -> void:
	var base: AcceptanceDrawnBase = AcceptanceDrawnBase.open(CHECK, runner, frames, PROFILE_FILE, FITTING_FILE)
	base.run(frames, [_look.bind(base), _shoot.bind(base, step.id)] as Array[Callable])


static func _judge(_step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	return AcceptanceDrawnBase.judge(CHECK, runner, measurements)


## The Workbench switched to its Parts Locker, on its first component.
static func _look(base: AcceptanceDrawnBase) -> String:
	var main: Node = base.runner.main
	var hub: HubWiring = base.hub
	var measurements: Dictionary = base.measured
	if hub.stations == null:
		return "the hub opened on the flat panel, not the stations"
	if not AcceptanceCraftAndFitCheck.choose_station(main, hub, HubLocker.STATION):
		return "the stick and A did not take the Workbench into use"
	var switch: Dictionary = {"action": HubText.ACTION_FACE, "face": HubLocker.LOCKER}
	if not AcceptanceCraftAndFitCheck.press_in_station(main, hub, switch):
		return "the Workbench has no row that opens the Parts Locker"
	AcceptanceCraftAndFitCheck._tap(main, {}, AcceptanceCraftAndFitCheck.STICK_DOWN)  # Onto the first component.
	hub.stations.advance(HubStations.SETTLE_SECONDS)
	var view: HubTreeView = hub.stations.tree_view(HubLocker.STATION)
	var screen: HubStationScreen = hub.stations.screen(HubLocker.STATION)
	if view == null or not view.board.visible or not view.board.selected_item.begins_with(HubLocker.ITEM_PREFIX):
		return "the Workbench draws no Parts Locker with a component selected"
	var template: Dictionary = HubStationTemplate.load_file()
	var problem: String = screen_problem(hub.text.model, screen, view, template)
	var card: HubItemCardView = HubStationList.card_of(view)
	measurements["card"] = card.words() if card != null else []
	measurements["tiles"] = view.board.items.size()
	measurements["row_span"] = [snappedf(screen.row_span().x, 0.001), snappedf(screen.row_span().y, 0.001)]
	if problem == "":
		var target: float = HubListMeasure.least_target_deg(screen, view, hub.room)
		measurements["target_deg"] = snappedf(target, 0.01)
		if target < float(template["min_target_deg"]):
			problem = "a row or tile is %.2f° from the seat, the template asks %.2f°" % [target, template["min_target_deg"]]
	if problem != "":
		return problem
	var cues: String = AcceptanceStationCuesLook.problem(main, hub.stations, HubLocker.STATION, measurements)  # #1663, both hands.
	if cues != "":
		return cues
	base.summary = "%d tiles on the picture side, card %s" % [view.board.items.size(), card.words()]
	return ""


## Photographs the Locker; the problem with the picture, or "".
static func _shoot(base: AcceptanceDrawnBase, step_id: String) -> String:
	return AcceptanceStationShot.shoot(base, SHOT_FOLDER, "%s_locker_look.png" % step_id, HubLocker.STATION, "locker")


## What is wrong with the Locker on the template, or "": the list's own
## measures (`HubListMeasure.problem`) and a card that does not say the
## selected component's name and count, where it comes from and what spends it.
static func screen_problem(model: HubModel, screen: HubStationScreen, view: HubTreeView, template: Dictionary) -> String:
	var problem: String = HubListMeasure.problem(screen, view, template)
	if problem != "":
		return problem
	var id: String = view.board.selected_item.trim_prefix(HubLocker.ITEM_PREFIX)
	var wanted: Dictionary = HubLocker.card(model, id)
	var shown: Array[String] = HubStationList.card_of(view).words()
	if wanted.is_empty() or shown != [wanted["name"], wanted["needs_text"], wanted["have_text"]]:
		return "the card reads %s for %s" % [shown, id]
	return ""
