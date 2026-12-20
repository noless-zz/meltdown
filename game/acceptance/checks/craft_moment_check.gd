extends RefCounted

## The `craft_moment` check (#1402, CRF-3, CRW-2, CMF-3, DEV-6, decision
## record 0005), lane-c's file under `acceptance/checks/`. In
## `suites/m6/base.json` it has its own step, after `workbench_tree`:
##
##     {"id": "craft_moment", "run": 12345, "replay": "res://...craft_and_fit_idle.replay",
##      "profile": "res://acceptance/fittings/craft_moment_profile.json",
##      "checks": ["no_script_errors", "craft_moment"]}
##
## After the replay the hub opens on the run with the profile and fitting in
## scratch files; scripted stick and A presses take the Workbench into use and
## build `BUILD`. The build must start the crafting moment (`HubCraftMoment`) on
## that node; it is held half way through the fill and photographed there after
## a few drawn frames (#2717), and the screen, its title and the card's words
## must not be one flat colour (`AcceptanceStationShot`). Played to its end, the
## node must be drawn built and every node the build unlocked drawn buildable,
## all at rest. Whether it feels like making something stays a headset check.

const CHECK: String = "craft_moment"
## The base room opens behind an arrival fade; the mid-craft picture must wait
## for it or it shows a dark room (#1425).
const ROOM_CHECK: GDScript = preload("res://acceptance/checks/hub_room_check.gd")
const PROFILE_FILE: String = "user://meltdown_acceptance_craft_moment_profile.json"
const FITTING_FILE: String = "user://meltdown_acceptance_craft_moment_fitting.json"
const STATION: String = "craft"
## Built in the step; `craft_moment_profile.json` banks enough for it and for
## the upgrade it unlocks, so the unlock shows as buildable.
const BUILD: String = "needle_gun"


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func frame_work() -> Dictionary[String, Callable]:
	return {CHECK: _start}


static func _start(step: AcceptanceStep, runner: AcceptanceRunner, frames: AcceptanceFrameHook) -> void:
	var base: AcceptanceDrawnBase = AcceptanceDrawnBase.open(CHECK, runner, frames, PROFILE_FILE, FITTING_FILE)
	frames.on_end(_let_play.bind(base))
	base.run(frames, [_build.bind(base), _shoot.bind(base, step.id), _play_out.bind(base)] as Array[Callable])


static func _judge(_step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	return AcceptanceDrawnBase.judge(CHECK, runner, measurements)


## `BUILD` built at the Workbench, its crafting moment held half way through the fill.
static func _build(base: AcceptanceDrawnBase) -> String:
	var main: Node = base.runner.main
	var hub: HubWiring = base.hub
	var measurements: Dictionary = base.measured
	if hub.stations == null or not AcceptanceCraftAndFitCheck.choose_station(main, hub, STATION):
		return "the stick and A did not take the Workbench into use"
	var view: HubTreeView = hub.stations.tree_view(STATION)
	var weapon: String = BUILD
	measurements["built"] = weapon
	if view == null or not hub.text.model.craftable().has(weapon) \
			or not AcceptanceCraftAndFitCheck.press_in_station(main, hub, {"action": HubText.ACTION_CRAFT, "id": weapon}):
		return "the Workbench cannot build %s from the profile's bank" % weapon
	if not view.moment.running() or view.moment.crafted != weapon:
		return "building %s started no crafting moment (%s)" % [weapon, view.moment.crafted]
	view.set_process(false)  # The drawn frames before the picture must not play the moment on; `_let_play` undoes it.
	var unlocked: Array[String] = view.moment.unlocked.duplicate()
	measurements["unlocked"] = ",".join(unlocked)
	measurements["components_flying"] = view.moment.flying_count()
	hub.stations.advance(HubStations.SETTLE_SECONDS)  # The screen forward; the moment has its own clock.
	var half: float = float(HubScreenLook.load_file()["craft_fill_seconds"]) * 0.5
	view.advance(maxf(0.0, half - view.moment.elapsed))
	measurements["fill_at_screenshot"] = snappedf(view.moment.fill(), 0.01)
	measurements["room_fade"] = ROOM_CHECK.room_fade(hub.launching)  # What covers the room as the picture is taken.
	return ""


## The moment played to its end.
static func _play_out(base: AcceptanceDrawnBase) -> String:
	var view: HubTreeView = base.hub.stations.tree_view(STATION)
	var weapon: String = view.moment.crafted
	var unlocked: Array[String] = view.moment.unlocked.duplicate()
	view.advance(view.moment.duration())
	if view.moment.running():
		return "the moment is still playing after its %.2f s" % view.moment.duration()
	if view.states.get(weapon, "") != HubTreeView.BUILT:
		return "after the moment %s is drawn %s, not built" % [weapon, view.states.get(weapon, "")]
	for id: String in unlocked:
		if view.states.get(id, "") != HubTreeView.READY:
			return "after the moment %s is drawn %s, not buildable" % [id, view.states.get(id, "")]
	if unlocked.is_empty():
		return "building %s unlocked no drawn node, so no glow was seen" % weapon
	base.summary = "%s filled and ended built, %s ended buildable" % [weapon, ", ".join(unlocked)]
	return ""


## Photographs the moment half way; the problem with the picture, or "".
static func _shoot(base: AcceptanceDrawnBase, step_id: String) -> String:
	return AcceptanceStationShot.shoot(base, CHECK, "%s_mid_craft.png" % step_id, STATION, "mid_craft")


## Has the Workbench's tree play its moments by itself again, as the step ends.
static func _let_play(base: AcceptanceDrawnBase) -> void:
	var stations: HubStations = base.hub.stations if base.hub != null else null
	if stations != null and stations.tree_view(STATION) != null:
		stations.tree_view(STATION).set_process(true)
