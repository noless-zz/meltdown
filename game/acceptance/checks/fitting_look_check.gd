extends RefCounted

## The `fitting_look` check (#1555, CRW-2, GFX-2, DEV-1, decision record 0005):
## the Fitting Bay's picture fills its screen. In `suites/m6/base.json`:
##
##     {"id": "fitting_look", "run": 12345, "replay": "res://...craft_and_fit_idle.replay",
##      "profile": "res://acceptance/fittings/craft_and_fit_profile.json",
##      "checks": ["no_script_errors", "fitting_look"]}
##
## After the replay the hub opens on the run with the profile and fitting in
## scratch files, as `fitting_ship_check.gd` does. Scripted stick and A presses
## build the first weapon the Workbench offers, take the Fitting Bay into use
## and mount the weapon in Primary 1. With the bay settled forward the ship
## must fill the station template's picture side (#1649): the drawing's share
## of it at least the look file's `min_picture_share`, the card's lines no
## taller than the icon they describe, the card's four rows in order inside
## the template's card box with the weapon's name first, no row of words on
## the screen and no other words on the picture, each slot's icon at least
## `min_icon_deg` and each slot's pick target the template's `min_target_deg`
## from the seat. Before the mount, with the slot chosen and the weapon's row
## highlighted, the item list must keep to the template's picture side with
## the weapon's card in the card box and every row and strip at least
## `min_target_deg` from the seat (#1669, `HubListMeasure`). One screenshot is
## saved (skipped on a headless display).
## Whether the picture reads well, and as one design with the Workbench, stays
## a headset check.
##
## Then the confirm and back cues (#1663): in right- and left-handed mode both
## stand in the template's one cue place, naming A and then X
## (`AcceptanceStationCuesLook`).

const CHECK: String = "fitting_look"
const ROOM_CHECK: GDScript = preload("res://acceptance/checks/hub_room_check.gd")
const SHIP_CHECK: GDScript = preload("res://acceptance/checks/fitting_ship_check.gd")
const PROFILE_FILE: String = "user://meltdown_acceptance_fitting_look_profile.json"
const FITTING_FILE: String = "user://meltdown_acceptance_fitting_look_fitting.json"
const SLOT: String = "primary[0]"


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func _judge(step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	if not runner.flown():
		return [AcceptanceReport.RESULT_FAIL, "no replay was flown"]
	var main: Node = runner.main
	var level_start: LevelStart = main.get("level_start") as LevelStart
	var hub: HubWiring = main.get("hub") as HubWiring
	if level_start == null or hub == null or level_start.run == null or not level_start.run.active():
		return [AcceptanceReport.RESULT_FAIL, "the scene flies no run"]
	_remove_scratch()
	level_start.run.store = ProfileStore.new(PROFILE_FILE)
	level_start.run.ship.fittings = FittingStore.new(FITTING_FILE)
	var verdict: Array = [AcceptanceReport.RESULT_FAIL, "the hub did not open"]
	if hub.open_for(level_start.run):
		var arrival: String = ROOM_CHECK.wait_for_arrival(main, hub)
		verdict = _look(runner, step.id, hub, measurements) if arrival == "" \
			else [AcceptanceReport.RESULT_FAIL, arrival]
	if hub.is_open():
		hub.close()
	_remove_scratch()
	return verdict


static func _look(runner: AcceptanceRunner, step_id: String, hub: HubWiring, measurements: Dictionary) -> Array:
	var main: Node = runner.main
	if hub.stations == null:
		return [AcceptanceReport.RESULT_FAIL, "the hub opened on the flat panel, not the stations"]
	var model: HubModel = hub.text.model
	var weapon: String = AcceptanceCraftAndFitCheck.first_weapon(model)
	if weapon == "" or not AcceptanceCraftAndFitCheck.press_row(main, hub, {"action": HubText.ACTION_CRAFT, "id": weapon}):
		return [AcceptanceReport.RESULT_FAIL, AcceptanceCraftAndFitCheck.no_row(hub,
			weapon if weapon != "" else "a weapon from the profile's bank")]
	if not AcceptanceCraftAndFitCheck.choose_station(main, hub, HubFitBay.STATION):
		return [AcceptanceReport.RESULT_FAIL, "the stick and A did not take the Fitting Bay into use"]
	var fit: Dictionary = {"action": HubText.ACTION_FIT, "slot": SLOT, "id": weapon}
	if not AcceptanceCraftAndFitCheck.press_in_station(main, hub, {"action": HubFitBay.ACTION_SLOT, "slot": SLOT}):
		return [AcceptanceReport.RESULT_FAIL, "the stick and A did not choose %s" % SLOT]
	var listed: String = _list(main, hub, fit, model.tree.get_upgrade(weapon).display_name, measurements)
	if listed != "":
		return [AcceptanceReport.RESULT_FAIL, listed]
	if not AcceptanceCraftAndFitCheck.press_in_station(main, hub, fit):
		return [AcceptanceReport.RESULT_FAIL, "the stick and A did not mount %s in %s" % [weapon, SLOT]]
	hub.stations.advance(HubStations.SETTLE_SECONDS)
	var view: HubFittingView = hub.stations.view(HubFitBay.STATION)
	var picture: HubFittingPicture = HubFittingPicture.of(view)
	if picture == null:
		return [AcceptanceReport.RESULT_FAIL, "the Fitting Bay has no picture"]
	measurements["picture_share"] = snappedf(picture.picture_share, 0.001)
	measurements["min_picture_share"] = picture.min_picture_share()
	measurements["hull_share"] = snappedf(picture.hull_share, 0.001)
	measurements["icon_m"] = picture.icon_m
	measurements["card"] = picture.card.words()
	measurements["card_rows"] = picture.card.rows().map(func(row: Dictionary) -> String: return row["kind"])
	measurements["card_line_m"] = snappedf(picture.card.line_m(), 0.0001)
	var problem: String = screen_problem(hub.stations, view, model.tree.get_upgrade(weapon).display_name)
	if problem == "":
		var seen: Dictionary = icon_view(view, hub.room)
		measurements["icon_deg"] = snappedf(seen["deg"], 0.01)
		if float(seen["deg"]) < float(seen["min_deg"]):
			problem = "a slot icon is %.2f° from the seat, the look file asks %.2f°" % [seen["deg"], seen["min_deg"]]
	if problem == "":
		var target: float = target_deg(view, hub.room, model.config.fit_layout.pick_radius_m * 2.0)
		var wanted: float = HubStationTemplate.load_file()["min_target_deg"]
		measurements["target_deg"] = snappedf(target, 0.01)
		if target < wanted:
			problem = "a slot's pick target is %.2f° from the seat, the template asks %.2f°" % [target, wanted]
	if problem != "":
		return [AcceptanceReport.RESULT_FAIL, problem]
	var cues: String = AcceptanceStationCuesLook.problem(runner.main, hub.stations, HubFitBay.STATION, measurements)  # #1663, both hands.
	if cues != "":
		return [AcceptanceReport.RESULT_FAIL, cues]
	measurements["screenshot"] = SHIP_CHECK._screenshot(runner, step_id, "picture")
	return [AcceptanceReport.RESULT_PASS, "the ship covers %.2f of the picture side (at least %.2f asked), card %s" %
		[picture.picture_share, picture.min_picture_share(), picture.card.words()]]


## What is wrong with the item list once the stick is on row `want`, or "":
## the list off the template's picture side, a card not naming `named`, or a
## row or strip under the template's `min_target_deg` with the bay settled forward.
static func _list(main: Node, hub: HubWiring, want: Dictionary, named: String, measurements: Dictionary) -> String:
	for i: int in AcceptanceCraftAndFitCheck.MAX_MOVES:
		if hub.text.selected() == want:
			break
		AcceptanceCraftAndFitCheck._tap(main, {}, AcceptanceCraftAndFitCheck.STICK_DOWN)
	if hub.text.selected() != want:
		return "the item list has no row doing %s" % want
	hub.stations.advance(HubStations.SETTLE_SECONDS)
	var screen: HubStationScreen = hub.stations.screen(HubFitBay.STATION)
	var view: HubFittingView = hub.stations.view(HubFitBay.STATION)
	var template: Dictionary = HubStationTemplate.load_file()
	var problem: String = HubListMeasure.problem(screen, view, template)
	var card: HubItemCardView = HubStationList.card_of(view)
	if problem == "" and card.words()[0] != named:
		problem = "the item list's card reads %s, the row offers %s" % [card.words(), named]
	var target: float = HubListMeasure.least_target_deg(screen, view, hub.room)
	measurements["list_card"] = card.words() if card != null else []
	measurements["list_target_deg"] = snappedf(target, 0.01)
	if problem == "" and target < float(template["min_target_deg"]):
		problem = "a row of the item list is %.2f° from the seat, the template asks %.2f°" % [target, template["min_target_deg"]]
	return "item list: " + problem if problem != "" else ""


## What is wrong with the bay's filled screen, or "": the picture's own
## measures (`HubFittingPicture.problem`), the card's four rows in order inside
## the template's box with `named` first, no row of words on the screen beside
## its title and no words on the view outside the card.
static func screen_problem(stations: HubStations, view: HubFittingView, named: String) -> String:
	var picture: HubFittingPicture = HubFittingPicture.of(view)
	if view == null or picture == null or not view.visible or not view.ship.visible:
		return "the Fitting Bay draws no ship"
	var problem: String = picture.problem()
	if problem != "":
		return problem
	var card: HubItemCardView = picture.card
	var kinds: Array[String] = []
	for row: Dictionary in card.rows():
		kinds.append(row["kind"])
	if kinds != HubItemCardView.ROWS:
		return "the card's rows are %s, not %s" % [kinds, HubItemCardView.ROWS]
	var box: Rect2 = HubStationTemplate.card_rect(HubStationTemplate.load_file()).grow(0.0001)
	for row: Dictionary in card.rows():
		if float(row["top"]) > box.end.y or float(row["bottom"]) < box.position.y:
			return "the card's %s row leaves the template's card box" % row["kind"]
	var lines: Array[String] = card.words()
	if lines.is_empty() or lines[0] != named:
		return "the card reads %s, the selected slot holds %s" % [lines, named]
	if stations.texts().size() != 1:
		return "the screen still shows rows of words: %s" % [stations.texts()]
	for found: Node in view.find_children("*", "Label3D", true, false):
		var label: Label3D = found as Label3D
		if HubScreenMeasure.shown_under(label, view) and label.text.strip_edges() != "" and not card.is_ancestor_of(label):
			return "\"%s\" is written on the picture outside the card" % label.text
	return ""


## How large the smallest slot icon is from `seat`'s origin: {"deg", "min_deg"}.
static func icon_view(view: HubFittingView, seat: Node) -> Dictionary:
	var picture: HubFittingPicture = HubFittingPicture.of(view)
	var least: float = INF
	for slot: String in view.slot_nodes:
		var at: Transform3D = HubScreenMeasure.from_seat(view.slot_nodes[slot], seat)
		var across: float = (view.slot_nodes[slot].get_child(0) as HubIcon).size_m * at.basis.get_scale().y
		least = minf(least, HubScreenMeasure.angle_deg(across, at.origin.length()))
	return {"deg": least, "min_deg": picture.min_icon_deg()}


## The angle the smallest slot's pick target, `across` metres in the ship's
## own drawing (`HubFitBay.slot_at` measures there), subtends from `seat`'s origin.
static func target_deg(view: HubFittingView, seat: Node, across: float) -> float:
	var ship: Vector3 = HubScreenMeasure.in_space_of(view.ship, seat).basis.get_scale()
	var least: float = INF
	for slot: String in view.slot_nodes:
		var at: Vector3 = HubScreenMeasure.from_seat(view.slot_nodes[slot], seat).origin
		least = minf(least, HubScreenMeasure.angle_deg(across * minf(ship.x, ship.y), at.length()))
	return least


static func _remove_scratch() -> void:
	for path: String in [PROFILE_FILE, FITTING_FILE]:
		for each: String in [path, SafeFileWrite.temp_path(path)]:
			if FileAccess.file_exists(each):
				DirAccess.remove_absolute(each)
