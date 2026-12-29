class_name AcceptanceCockpitPictures
extends RefCounted

## A check's pictures of the cockpit, on several presets or the one in force
## (#3204, #3248, GFX-2, CMF-8, DEV-6). A cockpit built and photographed
## in one frame is drawn at the scene's origin and without its words, so each is
## shown first and photographed after drawn frames (`AcceptancePicture`).
##
## They are taken in the check's frame work, before the step's judges. Those read
## that the scene's own frames fed the cockpit, so the flown one is only hidden:
## one built from the same preset's file stands in its place, outside the scene's
## wiring, until the last picture. A flight that ended left its end screen in front
## of the cockpit; that is cleared.

const NODE_NAME: String = "PhotographedCockpit"


## Starts the pictures of `check`, saved in `folder`: for each of `views`
## {"file": String, "gauges": ShipGauges} a cockpit showing those gauges and the
## flown ship's slots and hold. A view may also have "preset": int, else it is the
## preset in force; "values": ConsoleReadoutValues, shown in place of the ship's own;
## and "also": Callable, which puts what else the picture needs in the scene. `tidy`
## takes that out again after the last picture, or as a step that was cut short ends.
static func start(check: String, folder: String, views: Array[Dictionary], runner: AcceptanceRunner,
		frames: AcceptanceFrameHook, tidy: Callable = Callable()) -> void:
	var base: AcceptanceDrawnBase = AcceptanceDrawnBase.begin(check, runner, frames)
	var comfort: ComfortWiring = runner.main.get("comfort") as ComfortWiring
	var flown: CockpitFrame = comfort.cockpit_frame if comfort != null else null
	if base.problem != "" or flown == null or flown.get_parent() == null:
		return  # The check's judge says what is missing.
	var put_back: Callable = func() -> String:
		_put_back(flown)
		if tidy.is_valid():
			tidy.call()
		return ""
	frames.on_end(put_back)
	var steps: Array[Callable] = []
	for view: Dictionary in views:
		steps.append_array(AcceptancePicture.show_and_take(base, folder, view["file"], view["file"],
			_show.bind(runner.main, flown, view)))
	steps.append(put_back)
	base.run(frames, steps)


## The gauges of the ship `runner` flew, or null when no replay was flown.
static func flown_gauges(runner: AcceptanceRunner) -> ShipGauges:
	var session: LocalSession = runner.main.get("session") as LocalSession
	if not runner.flown() or session == null:
		return null
	return ShipGauges.take(session.current_ship(), SessionSnapshots.reactor(session.sim.reactor))


## What came of `check`'s picture `file`: its path, or why there is none.
static func noted(check: String, runner: AcceptanceRunner, file: String) -> String:
	var hook: AcceptanceFrameHook = runner.frame_hook()
	var base: AcceptanceDrawnBase = hook.results.get(check) if hook != null else null
	return str((base.measured if base != null else {}).get(file, "skipped %s: its frames were not drawn" % file))


## Puts the cockpit of `view` where `flown` stands, in sight.
static func _show(main: Node, flown: CockpitFrame, view: Dictionary) -> String:
	_put_back(flown)
	AcceptanceStepLevel.clear_end_screens(main)
	var ship: ShipState = (main.get("session") as LocalSession).current_ship()
	var gauges: ShipGauges = view["gauges"]
	var values: ConsoleReadoutValues = view["values"] if view.has("values") \
		else ConsoleReadoutValues.take(ship, main.get("status_panel") as StatusPanel, gauges)
	var shown: CockpitFrame = CockpitFrame.new(CockpitSpec.for_preset(ComfortPresetFiles.load_number(view["preset"]))
		if view.has("preset") else (main.get("comfort") as ComfortWiring).cockpit_spec())
	shown.name = NODE_NAME
	shown.transform = flown.transform
	flown.get_parent().add_child(shown)
	ConsoleGauges.feed(shown, gauges, 0.0)
	CanopyBars.feed(shown, gauges)
	ConsoleReadouts.feed(shown, values)
	CanopyWeapons.feed(shown, values)
	flown.visible = false
	if view.has("also"):
		(view["also"] as Callable).call()
	return ""


static func _put_back(flown: CockpitFrame) -> void:
	if not is_instance_valid(flown) or flown.get_parent() == null:
		return
	var shown: Node = flown.get_parent().get_node_or_null(NODE_NAME)
	if shown == null:
		return
	flown.get_parent().remove_child(shown)
	shown.free()
	flown.visible = true
