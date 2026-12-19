extends RefCounted

## The `hub_boards` check (#1368, CRW-1, CRW-2, DEV-6, decision record 0005),
## lane-c's file under `acceptance/checks/`. In `suites/m6/base.json`:
##
##     {"id": "hub_boards", "run": 12345, "replay": "res://...craft_and_fit_idle.replay",
##      "profile": "res://acceptance/fittings/hub_boards_profile.json",
##      "checks": ["no_script_errors", "hub_boards"]}
##
## After the replay the hub opens on the run (`HubWiring.open_for`) with the
## profile (three crew roles, some runs logged) and fitting in scratch files,
## and its arrival fade is waited out (`AcceptanceDrawnBase`, #1425).
## Scripted stick and A presses take the Crew Quarters into use: it must draw
## a card per crew role with the selected one framed; the stick down onto the
## ship numbers must draw them as bars with a stock mark. The Logbook has no
## station (#2529): the stick must never stop at one; its gauges are the wall
## billboard's (`log_billboard`, #1827). Then the Workbench's top row switches it to its
## Parts Locker face (#1413): it must draw a tile (icon and count) per banked
## kind with the selected one framed, and the selected one's note must name a
## robot that drops it, by its shown name.
##
## The cards, the bars and the Locker are each photographed from the pilot's
## eye at the station, looking at its screen settled forward, after a few drawn
## frames (#2687): taken in the frame that changed the screen, the words were
## missing. In each picture the screen and its title must not be one flat
## colour (`AcceptanceBoardShot`); where no picture can be taken (a headless
## display, or an XR session, where this step has no left-eye mirror) that is
## said and does not fail the step.
## Telling at a glance what the crew give, how the last runs went and where a
## component comes from stays a headset check.

const CHECK: String = "hub_boards"
const PROFILE_FILE: String = "user://meltdown_acceptance_hub_boards_profile.json"
const FITTING_FILE: String = "user://meltdown_acceptance_hub_boards_fitting.json"
const CREW: String = "crew"
## The Logbook's old station id, which the stations must no longer hold (#2529).
const LOGBOOK: String = "logbook"
const WORKBENCH: String = "craft"
const MAX_MOVES: int = 40
## The pictures' field of view: the whole screen in use, with a little room round it.
const SHOT_FOV_DEG: float = 60.0


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func frame_work() -> Dictionary[String, Callable]:
	return {CHECK: _start}


static func _start(step: AcceptanceStep, runner: AcceptanceRunner, frames: AcceptanceFrameHook) -> void:
	var base: AcceptanceDrawnBase = AcceptanceDrawnBase.open(CHECK, runner, frames, PROFILE_FILE, FITTING_FILE)
	base.run(frames, [_cards.bind(base), _shoot.bind(base, step.id, CREW, "cards"),
		_bars.bind(base), _shoot.bind(base, step.id, CREW, "bars"),
		_locker.bind(base), _shoot.bind(base, step.id, WORKBENCH, "locker")] as Array[Callable])


static func _judge(_step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	var problem: String = AcceptanceDrawnBase.problem_for(CHECK, runner)
	var hook: AcceptanceFrameHook = runner.frame_hook()
	if hook != null and hook.results.has(CHECK):
		measurements.merge(AcceptanceDrawnBase.of(CHECK, runner).measured)
	if problem != "":
		return [AcceptanceReport.RESULT_FAIL, problem]
	return [AcceptanceReport.RESULT_PASS, "%d crew cards, %d bars, no Logbook station, %d locker tiles (%s)%s" %
		[measurements["cards_drawn"], measurements["bars_drawn"], measurements["locker_tiles"],
		measurements["locker_from"], AcceptanceDrawnBase.of(CHECK, runner).unjudged]]


## The Crew Quarters taken into use, on its crew cards.
static func _cards(base: AcceptanceDrawnBase) -> String:
	var hub: HubWiring = base.hub
	if hub.stations == null:
		return "the hub opened on the flat panel, not the stations"
	if not AcceptanceCraftAndFitCheck.choose_station(base.runner.main, hub, CREW):
		return "the stick and A did not take the Crew Quarters into use"
	var view: HubBoardView = hub.stations.board_view(CREW)
	if view == null or not view.visible:
		return "the Crew Quarters draws no board"
	var cards: int = view.items.keys().filter(func(id: String) -> bool: return id.begins_with("crew:")).size()
	base.measured["cards_drawn"] = cards
	if cards != hub.text.model.crew_groups().size() or not view.selected_item.begins_with("crew:") \
			or view.items[view.selected_item].get_node_or_null("Selected") == null:
		return "the Crew Quarters drew %s with %s framed" % [view.items.keys(), view.selected_item]
	hub.stations.advance(HubStations.SETTLE_SECONDS)
	return ""


## The Crew Quarters with the stick down on the ship numbers.
static func _bars(base: AcceptanceDrawnBase) -> String:
	var stations: HubStations = base.hub.stations
	var view: HubBoardView = stations.board_view(CREW)
	for i: int in MAX_MOVES:
		if view.selected_item.begins_with("summary:"):
			break
		AcceptanceCraftAndFitCheck._tap(base.runner.main, {}, AcceptanceCraftAndFitCheck.STICK_DOWN)
	base.measured["bars_drawn"] = view.fills.size()
	if not view.selected_item.begins_with("summary:") or view.fills.is_empty() or view.marks.size() != view.fills.size():
		return "the ship numbers are not drawn as bars (%s)" % view.selected_item
	base.measured["stations"] = stations.ids.size()
	return "the stations still hold a Logbook: %s" % [stations.ids] if stations.ids.has(LOGBOOK) else ""


## The Workbench switched to its Parts Locker face, on its first component.
static func _locker(base: AcceptanceDrawnBase) -> String:
	var main: Node = base.runner.main
	var hub: HubWiring = base.hub
	if not AcceptanceCraftAndFitCheck.choose_station(main, hub, WORKBENCH):
		return "the stick and A did not take the Workbench into use"
	var switch: Dictionary = {"action": HubText.ACTION_FACE, "face": HubLocker.LOCKER}
	if not AcceptanceCraftAndFitCheck.press_in_station(main, hub, switch):
		return "the Workbench has no row that opens the Parts Locker"
	AcceptanceCraftAndFitCheck._tap(main, {}, AcceptanceCraftAndFitCheck.STICK_DOWN)  # Onto the first component.
	var view: HubTreeView = hub.stations.tree_view(WORKBENCH)
	if view == null or not view.board.visible:
		return "the Workbench draws no Parts Locker"
	var tiles: HubBoardView = view.board
	var held: Array[Dictionary] = HubLocker.kinds(hub.text.model)
	base.measured["locker_tiles"] = tiles.items.size()
	if held.is_empty() or tiles.items.size() != mini(held.size(), hub.text.model.config.locker.tile_columns) \
			or not tiles.selected_item.begins_with(HubLocker.ITEM_PREFIX) \
			or tiles.items[tiles.selected_item].get_node_or_null("Selected") == null:
		return "the Parts Locker drew %s with %s framed" % [tiles.items.keys(), tiles.selected_item]
	var from: String = hub.text.note()
	var robots: Array[String] = hub.text.model.parts.drops.names(tiles.selected_item.trim_prefix(HubLocker.ITEM_PREFIX))
	base.measured["locker_from"] = from
	if robots.is_empty() or not from.contains(robots[0]):
		return "the Parts Locker says \"%s\" of %s" % [from, tiles.selected_item]
	hub.stations.advance(HubStations.SETTLE_SECONDS)
	return ""


## Photographs station `id`'s screen as `<step id>_<what>.png`; the problem with it, or "".
static func _shoot(base: AcceptanceDrawnBase, step_id: String, id: String, what: String) -> String:
	var screen: HubStationScreen = base.hub.stations.screen(id)
	var room: HubRoom = base.hub.room
	var path: String = base.runner.screenshots.dir.path_join(CHECK).path_join("%s_%s.png" % [step_id, what])
	var seen: String = base.note_shot(what, AcceptanceBoardShot.take(base.runner, room, path, room.pilot_eye.origin,
		screen, screen.face_size(), screen.get_node("Title") as Label3D, SHOT_FOV_DEG))
	return "" if seen == "" else "in the picture of the %s, %s" % [what, seen]


## Draws the frame and saves it; returns the path, or why there is none. Kept
## for `locker_look_check.gd`, which does not wait for drawn frames yet (#2717).
static func _screenshot(runner: AcceptanceRunner, step_id: String, what: String) -> String:
	if DisplayServer.get_name() == "headless":
		return "skipped: headless display, nothing is drawn"
	RenderingServer.force_draw(true, 0.0)
	var got: Variant = runner.screenshots.grab.call() if runner.screenshots.grab.is_valid() else "nothing to take it with"
	if not got is Image:
		return "skipped: %s" % str(got)
	var folder: String = runner.screenshots.dir.path_join(CHECK)
	DirAccess.make_dir_recursive_absolute(folder)
	var path: String = folder.path_join("%s_%s.png" % [step_id, what])
	var error: Error = (got as Image).save_png(path)
	return path if error == OK else "skipped: cannot write %s: %s" % [path, error_string(error)]
