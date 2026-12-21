extends RefCounted

## The `crew_rank_card` check (#2715, part of #2550; CRW-1, CRW-2, CRW-4,
## ARC-4, decision record 0005): the Crew station's card shows the selected
## role's ranks. In `suites/m6/stations.json`:
##
##     {"id": "crew_rank_card", "run": 12345, "replay": "res://...craft_and_fit_idle.replay",
##      "profile": "res://acceptance/fittings/crew_rank_card_profile.json",
##      "checks": ["no_script_errors", "crew_rank_card"]}
##
## The profile's first role, the surveyors, holds every rank of the ranks file.
## After the replay the hub opens on the run with that profile in scratch
## files, as `crew_look_check.gd` does, and the stick and A take the Crew
## station into use. With the surveyors selected and the station settled, the
## card must show a mark and a count for each rank they hold, lowest first, as
## many as hold it, and nothing else, all inside the card box. One picture of
## the screen and its card is saved from the pilot's eye (`AcceptanceStationShot`).
## Whether the ranks read from the seat stays a headset check (`station_cards`, g6).

const CHECK: String = "crew_rank_card"
const ROLE: String = "surveyor"
const PROFILE_FILE: String = "user://meltdown_acceptance_crew_rank_card_profile.json"
const FITTING_FILE: String = "user://meltdown_acceptance_crew_rank_card_fitting.json"
const MOST_TAPS: int = 8


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func frame_work() -> Dictionary[String, Callable]:
	return {CHECK: _start}


static func _start(step: AcceptanceStep, runner: AcceptanceRunner, frames: AcceptanceFrameHook) -> void:
	var base: AcceptanceDrawnBase = AcceptanceDrawnBase.open(CHECK, runner, frames, PROFILE_FILE, FITTING_FILE)
	base.run(frames, [_look.bind(base), _shoot.bind(base, step.id)] as Array[Callable])


static func _judge(_step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	return AcceptanceDrawnBase.judge(CHECK, runner, measurements)


static func _look(base: AcceptanceDrawnBase) -> String:
	var main: Node = base.runner.main
	var hub: HubWiring = base.hub
	if hub.stations == null:
		return "the hub opened on the flat panel, not the stations"
	if not AcceptanceCraftAndFitCheck.choose_station(main, hub, HubBoard.CREW_STATION):
		return "the stick and A did not take the Crew station into use"
	var view: HubBoardView = hub.stations.board_view(HubBoard.CREW_STATION)
	for tap: int in MOST_TAPS:
		if view == null or view.selected_item == HubBoard.CREW_PREFIX + ROLE:
			break
		AcceptanceCraftAndFitCheck._tap(main, {}, AcceptanceCraftAndFitCheck.STICK_DOWN)
	hub.stations.advance(HubStations.SETTLE_SECONDS)
	var picture: HubCrewPicture = HubCrewPicture.of(view)
	if picture == null:
		return "the Crew station has no picture"
	base.measured["selected"] = view.selected_item
	base.measured["ranks"] = picture.ranks.placed().map(func(entry: Dictionary) -> String:
		return "rank %d %s" % [entry["rank"], entry["text"]])
	var problem: String = card_problem(view, hub.text.model)
	if problem == "":
		base.summary = "the %s card shows %s" % [ROLE, base.measured["ranks"]]
	return problem


static func _shoot(base: AcceptanceDrawnBase, step_id: String) -> String:
	return AcceptanceStationShot.shoot(base, CHECK, "%s_crew.png" % step_id, HubBoard.CREW_STATION, "crew ranks")


## What is wrong with the ranks on the card of `view`'s selected role, or "":
## not the surveyors, who must hold every rank of the ranks file; a rank they
## hold left off, shown with the wrong count or out of order; a rank shown that
## nobody holds; or a mark or count outside the card box.
static func card_problem(view: HubBoardView, model: HubModel) -> String:
	var picture: HubCrewPicture = HubCrewPicture.of(view)
	if view == null or picture == null or not picture.filled:
		return "the Crew station draws no figures"
	if view.selected_item != HubBoard.CREW_PREFIX + ROLE:
		return "the stick did not select the %s, %s is selected" % [ROLE, view.selected_item]
	var expected: Array[String] = []
	for group: Dictionary in model.crew_groups():
		if group["role"] == ROLE:
			for entry: Dictionary in HubCrewFigures.rank_counts(model, group):
				expected.append("rank %d %s" % [entry["rank"], entry["text"]])
	if expected.size() < CrewRanks.shipped().count():
		return "the profile's %s hold %s, not every one of the %d ranks" % [ROLE, expected, CrewRanks.shipped().count()]
	var shown: Array[String] = []
	for entry: Dictionary in picture.ranks.placed():
		shown.append("rank %d %s" % [entry["rank"], entry["text"]])
	if shown != expected:
		return "the %s card shows %s; they hold %s" % [ROLE, shown, expected]
	return picture.ranks.problem()
