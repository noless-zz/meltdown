extends RefCounted

## The `crew_look` check (#1557, part of playtest #1539, CRW-2, DEV-1,
## decision record 0005): the Crew Quarters' figures fill the station
## template's picture side. In `suites/m6/base.json`:
##
##     {"id": "crew_look", "run": 12345, "replay": "res://...craft_and_fit_idle.replay",
##      "profile": "res://acceptance/fittings/hub_boards_profile.json",
##      "checks": ["no_script_errors", "crew_look"]}
##
## After the replay the hub opens on the run with the profile (three crew roles
## of four held) and fitting in scratch files, as `hub_boards_check.gd` does.
## Scripted stick and A presses take the Crew Quarters into use. With the
## station settled forward: a figure per role held and an outline per role
## nobody holds; the figures' share of the picture side at least the look
## file's `min_picture_share`; no caption taller than the icon it describes;
## the card's rows in order inside the template's card box, naming the
## selected role first; no row of words on the screen, only its title and
## under it the station's opening line (#2530: what the station holds,
## "Rescued 37, 4 roles, boosts"); nothing but counts and numbers on the
## figures; each role icon at least the
## look file's `min_icon_deg` from the seat. One screenshot is saved (skipped
## on a headless display). Whether the crew read at a glance stays a headset check.
##
## Then the confirm and back cues (#1663): in right- and left-handed mode both
## stand in the template's one cue place, naming A and then X
## (`AcceptanceStationCuesLook`).

const CHECK: String = "crew_look"
const ROOM_CHECK: GDScript = preload("res://acceptance/checks/hub_room_check.gd")
const SHIP_CHECK: GDScript = preload("res://acceptance/checks/fitting_ship_check.gd")
const PROFILE_FILE: String = "user://meltdown_acceptance_crew_look_profile.json"
const FITTING_FILE: String = "user://meltdown_acceptance_crew_look_fitting.json"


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
	if hub.stations == null:
		return [AcceptanceReport.RESULT_FAIL, "the hub opened on the flat panel, not the stations"]
	if not AcceptanceCraftAndFitCheck.choose_station(runner.main, hub, HubBoard.CREW_STATION):
		return [AcceptanceReport.RESULT_FAIL, "the stick and A did not take the Crew Quarters into use"]
	hub.stations.advance(HubStations.SETTLE_SECONDS)
	var view: HubBoardView = hub.stations.board_view(HubBoard.CREW_STATION)
	var picture: HubCrewPicture = HubCrewPicture.of(view)
	if picture == null:
		return [AcceptanceReport.RESULT_FAIL, "the Crew Quarters has no picture"]
	var model: HubModel = hub.text.model
	measurements["figures"] = view.items.keys()
	measurements["picture_share"] = snappedf(picture.picture_share, 0.001)
	measurements["min_picture_share"] = picture.min_picture_share()
	measurements["icon_m"] = picture.icon_m
	measurements["card"] = picture.card.words()
	measurements["screen"] = hub.stations.texts()
	var problem: String = screen_problem(hub.stations, view, model)
	if problem == "":
		var deg: float = icon_deg(view, hub.room)
		measurements["icon_deg"] = snappedf(deg, 0.01)
		if deg < picture.min_icon_deg():
			problem = "a role icon is %.2f° from the seat, the look file asks %.2f°" % [deg, picture.min_icon_deg()]
	if problem != "":
		return [AcceptanceReport.RESULT_FAIL, problem]
	var cues: String = AcceptanceStationCuesLook.problem(runner.main, hub.stations, HubBoard.CREW_STATION, measurements)  # #1663, both hands.
	if cues != "":
		return [AcceptanceReport.RESULT_FAIL, cues]
	measurements["screenshot"] = SHIP_CHECK._screenshot(runner, step_id, "crew")
	return [AcceptanceReport.RESULT_PASS, "%d figures cover %.2f of the picture side (at least %.2f asked), card %s" %
		[view.items.size(), picture.picture_share, picture.min_picture_share(), picture.card.words()]]


## What is wrong with the Crew Quarters' filled screen for `model`, or "".
static func screen_problem(stations: HubStations, view: HubBoardView, model: HubModel) -> String:
	var picture: HubCrewPicture = HubCrewPicture.of(view)
	if view == null or picture == null or not view.visible:
		return "the Crew Quarters draws no figures"
	var problem: String = picture.problem(view)
	if problem != "":
		return problem
	var held: int = model.crew_groups().size()
	var empty: int = view.items.keys().filter(func(id: String) -> bool: return id.begins_with(HubCrewFigures.EMPTY_PREFIX)).size()
	if view.items.size() - empty != held or (model.roles != null and held + empty < model.roles.ids.size()):
		return "drew %s for %d roles held" % [view.items.keys(), held]
	var kinds: Array[String] = []
	var box: Rect2 = HubStationTemplate.card_rect(HubStationTemplate.load_file()).grow(0.0001)
	for row: Dictionary in picture.card.rows():
		kinds.append(row["kind"])
		if float(row["top"]) > box.end.y or float(row["bottom"]) < box.position.y:
			return "the card's %s row leaves the template's card box" % row["kind"]
	if kinds != HubItemCardView.ROWS:
		return "the card's rows are %s, not %s" % [kinds, HubItemCardView.ROWS]
	var words: Array[String] = picture.card.words()
	var role: String = view.selected_item.trim_prefix(HubBoard.CREW_PREFIX)
	if words.is_empty() or not words[0].begins_with(model.roles.role_name(role)):
		return "the card reads %s, the selected figure is %s" % [words, view.selected_item]
	var opening: String = HubTextCrew.opening(model)["text"]
	if stations.texts().size() != 2 or stations.texts()[1] != opening:
		return "the screen shows %s, not its title and the opening line \"%s\"" % [stations.texts(), opening]
	for found: Node in view.find_children("*", "Label3D", true, false):
		var label: Label3D = found as Label3D
		if HubScreenMeasure.shown_under(label, view) and not picture.card.is_ancestor_of(label) \
				and not (label.text.begins_with("×") or label.text.begins_with("+")):
			return "\"%s\" is written on the picture outside the card" % label.text
	return ""


## How large the smallest role icon is from `seat`'s origin, in degrees.
static func icon_deg(view: HubBoardView, seat: Node) -> float:
	var least: float = INF
	for id: String in view.items:
		var icon: HubIcon = view.items[id].get_node_or_null(HubCrewFigure.ROLE_ICON) as HubIcon
		if icon == null:
			continue
		var at: Transform3D = HubScreenMeasure.from_seat(icon, seat)
		least = minf(least, HubScreenMeasure.angle_deg(icon.size_m * at.basis.get_scale().y, at.origin.length()))
	return least


static func _remove_scratch() -> void:
	for path: String in [PROFILE_FILE, FITTING_FILE]:
		for each: String in [path, SafeFileWrite.temp_path(path)]:
			if FileAccess.file_exists(each):
				DirAccess.remove_absolute(each)
