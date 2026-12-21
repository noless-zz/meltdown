extends RefCounted

## The `leave_story` check (#2543, RUN-1, RUN-3, CRW-2, CMF-8, DEV-7), lane-c's
## file under `acceptance/checks/`. In `suites/m6/story.json`:
##
##     {"id": "leave_story", "run": 12345,
##      "replay": "res://acceptance/replays/run_advances.replay",
##      "checks": ["outcome", "no_script_errors", "leave_story"]}
##
## Both ways of leaving a level must tell one story. The replay escapes the
## run's first level and A on the escape screen starts the carrier's dig, as
## in `dig_ends`: going deeper. The panel is closed again without choosing and
## the base is opened on the same run, as a lost, abandoned or suspended run
## opens it: going home. The first frame of each must show the same hangar
## pieces (`DigSceneHangar.describe`); going deeper must end on the depth dug
## down to with the rock stopped, and going home on the clamps shut under the
## "Returning to base" sign with the rock never moving. A picture sequence of
## each is saved for the reviewer (decision record 0005):
## `<step id>_deeper_1_start.png`, `_deeper_2_mid.png`, `_deeper_3_end.png` and
## the same three for `_home_`, each after the frames that changed the scene
## have been drawn (`AcceptanceDrawnBase`, #2804): photographed inside the
## changing frame, the DEPTH readout had no letters and the sign one blank
## card. A screenshot that cannot be taken is noted and never fails the step. It opens the base, so it is the step's last check.
## Whether the two read as one story stays the owner's headset check
## (`carrier_dig`, gate #1304).

const CHECK: String = "leave_story"
const LOOK_CHECK: GDScript = preload("res://acceptance/checks/shaft_choice_look_check.gd")
const PROFILE_FILE: String = "user://meltdown_acceptance_leave_story_profile.json"
const FITTING_FILE: String = "user://meltdown_acceptance_leave_story_fitting.json"
## The escape screen's fade and hold are a few seconds; 30 s of frames is ample.
const WAIT_FRAMES: int = 1800


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func frame_work() -> Dictionary[String, Callable]:
	return {CHECK: _start}


## What one path's steps hand on: the hangar going deeper opened on, the rock's
## first heights, and the docking scene's first pieces.
class Story:
	extends RefCounted
	var deeper: Array[String] = []
	var first_rock: PackedFloat32Array = PackedFloat32Array()
	var home: Array[String] = []


static func _start(step: AcceptanceStep, runner: AcceptanceRunner, frames: AcceptanceFrameHook) -> void:
	var base: AcceptanceDrawnBase = AcceptanceDrawnBase.begin(CHECK, runner, frames)
	var story: Story = Story.new()
	base.run(frames, [LOOK_CHECK.open_choice.bind(runner.main, frames), _deeper_start.bind(base, story),
		_deeper_mid.bind(base, step.id), _deeper_end.bind(base, step.id, story),
		_go_home.bind(base, step.id, frames, story), _home_mid.bind(base, step.id),
		_home_end.bind(base, step.id, story), _home_last.bind(base, step.id)] as Array[Callable])


static func _judge(_step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	return AcceptanceDrawnBase.judge(CHECK, runner, measurements)


## The dig as A starts it: its hangar and rock, kept to compare.
static func _deeper_start(base: AcceptanceDrawnBase, story: Story) -> String:
	var choice: ShaftChoiceWiring = LOOK_CHECK.choice_of(base.runner.main)
	if choice.dig == null or not choice.dig.playing():
		return "A on the escape screen did not start the dig"
	story.deeper = DigSceneHangar.describe(choice.dig.hangar_pieces())
	story.first_rock = choice.dig.strip_heights()
	return ""


## The first picture going deeper, then the dig plays to half its least time.
static func _deeper_mid(base: AcceptanceDrawnBase, step_id: String) -> String:
	base.measured["screenshot_deeper_1"] = LOOK_CHECK.photograph(base.runner, "%s_deeper_1_start" % step_id)["shot"]
	var dig: DigScene = LOOK_CHECK.choice_of(base.runner.main).dig
	var frames: int = 0
	while dig.motion.elapsed < dig.motion.min_seconds * 0.5 and frames < WAIT_FRAMES:
		LOOK_CHECK._frame(base.runner.main, {})
		frames += 1
	return ""


## The middle picture, then the dig plays until the shaft panel shows.
static func _deeper_end(base: AcceptanceDrawnBase, step_id: String, story: Story) -> String:
	base.measured["screenshot_deeper_2"] = LOOK_CHECK.photograph(base.runner, "%s_deeper_2_mid" % step_id)["shot"]
	var choice: ShaftChoiceWiring = LOOK_CHECK.choice_of(base.runner.main)
	var dig: DigScene = choice.dig
	var frames: int = 0
	while not choice.choosing() and frames < WAIT_FRAMES:
		LOOK_CHECK._frame(base.runner.main, {})
		frames += 1
	LOOK_CHECK._frame(base.runner.main, {})
	if not choice.choosing():
		return "the dig never ended in the shaft panel"
	if dig.strip_heights() == story.first_rock or dig.motion.speed() != 0.0:
		return "going deeper, the rock did not stream and then stop"
	if dig.readout_text() != str(dig.look["readout_format"]) % dig.motion.to_depth:
		return "going deeper ends on %s" % dig.readout_text()
	base.measured["deeper_end"] = dig.readout_text()
	return ""


## The last picture going deeper; then the panel closes without choosing and the
## base opens on the same run, as a lost, abandoned or suspended run opens it.
static func _go_home(base: AcceptanceDrawnBase, step_id: String, frames: AcceptanceFrameHook, story: Story) -> String:
	base.measured["screenshot_deeper_3"] = LOOK_CHECK.photograph(base.runner, "%s_deeper_3_end" % step_id)["shot"]
	LOOK_CHECK.choice_of(base.runner.main).close()
	var main: Node = base.runner.main
	var hub: HubWiring = main.get("hub") as HubWiring
	var run: RunWiring = (main.get("level_start") as LevelStart).run
	if hub == null:
		return "the scene has no base"
	var scratch: Array[String] = [PROFILE_FILE, FITTING_FILE]
	AcceptanceDrawnBase.remove_scratch(scratch)
	run.store = ProfileStore.new(PROFILE_FILE)
	run.ship.fittings = FittingStore.new(FITTING_FILE)
	frames.on_end(func() -> void:
		if hub.is_open():
			hub.close()
		AcceptanceDrawnBase.remove_scratch(scratch))
	if not hub.open_for(run):
		return "the base did not open on the run"
	var launch: HubLaunch = hub.launching
	if launch.dock == null or not launch.docking():
		return "the base opened without the docking scene"
	story.home = DigSceneHangar.describe(launch.dock.hangar_pieces())
	if story.home != story.deeper:
		return "going home opens on another hangar: %s" % _first_difference(story.deeper, story.home)
	base.measured["hangar_pieces"] = story.home.size()
	return ""


## The first picture going home, then the docking scene plays to half its least time.
static func _home_mid(base: AcceptanceDrawnBase, step_id: String) -> String:
	base.measured["screenshot_home_1"] = LOOK_CHECK.photograph(base.runner, "%s_home_1_start" % step_id)["shot"]
	var launch: HubLaunch = (base.runner.main.get("hub") as HubWiring).launching
	var dock: DockScene = launch.dock
	var frames: int = 0
	while dock.motion.elapsed < dock.motion.min_seconds * 0.5 and launch.docking() and frames < WAIT_FRAMES:
		LOOK_CHECK._frame(base.runner.main, {})
		frames += 1
	return ""


## The middle picture going home, then the clamps shut with the rock still.
static func _home_end(base: AcceptanceDrawnBase, step_id: String, story: Story) -> String:
	base.measured["screenshot_home_2"] = LOOK_CHECK.photograph(base.runner, "%s_home_2_mid" % step_id)["shot"]
	var launch: HubLaunch = (base.runner.main.get("hub") as HubWiring).launching
	var dock: DockScene = launch.dock
	var frames: int = 0
	while dock.motion.clamps() < 1.0 and launch.docking() and frames < WAIT_FRAMES:
		LOOK_CHECK._frame(base.runner.main, {})
		frames += 1
	if dock.motion.clamps() < 1.0:
		return "the docking scene ended %.2f s in with the clamps %.2f shut" % [dock.motion.elapsed, dock.motion.clamps()]
	if DigSceneHangar.describe(dock.hangar_pieces()) != story.home:
		return "going home, the hangar or its rock moved"
	base.measured["home_end"] = dock.sign_text()
	if dock.sign_text() == base.measured.get("deeper_end", ""):
		return "both paths end on %s" % dock.sign_text()
	base.summary = "both paths open on the same %d hangar pieces; deeper ends on %s, home on %s" % [
		story.home.size(), base.measured.get("deeper_end", ""), dock.sign_text()]
	return ""


static func _first_difference(one: Array[String], other: Array[String]) -> String:
	for i: int in mini(one.size(), other.size()):
		if one[i] != other[i]:
			return "%s against %s" % [one[i], other[i]]
	return "%d pieces against %d" % [one.size(), other.size()]


## The last picture going home, once the shut clamps and the sign are drawn.
static func _home_last(base: AcceptanceDrawnBase, step_id: String) -> String:
	base.measured["screenshot_home_3"] = LOOK_CHECK.photograph(base.runner, "%s_home_3_end" % step_id)["shot"]
	return ""
