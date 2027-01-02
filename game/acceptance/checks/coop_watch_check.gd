extends RefCounted

## The `coop_watch` check (#3198, MP-1, MP-10, COOP-4, CMF-8, decision records 0005 and
## 0029): a pilot who is out of the mine watches the other fly. In `suites/m5.json`:
##
##     {"id": "coop_watch", "run": 12345, "replay": "res://...craft_and_fit_idle.replay",
##      "checks": ["no_script_errors", "coop_watch"]}
##
## After the replay the scene takes the joiner's seat of a team of two
## (`AcceptanceCoopRunPair`) in the same level it draws. Its pilot is put out of the mine
## while the host's bot flies on. The scene's own frames then run: "You are out" must
## stand first, the control room come by itself with the bot's ship on its screen, the
## stick change to each view and back round to the first, a tap open the menu over the
## room, and the room end with the level, its dark handed on to the escape screen with the
## mine never seen in between. In each view the scene hears the mine from the bot's ship, with
## the picture's left and right, and afterwards from the pilot's head again (#3200).
## While the room is up nothing of the mine is in the pilot's own view, and what a drawn
## frame of it and of the picture costs is measured (#3256).
##
## Each view and the menu are photographed once drawn, as `<step>_behind.png` and so on;
## headless they are skipped. Only scratch profiles are written. Whether a view is
## uncomfortable to watch stays a headset check.

const CHECK: String = "coop_watch"
const MENU_CHECK: GDScript = preload("res://acceptance/checks/menu_at_base_check.gd")
const PROFILE_FILE: String = "user://meltdown_acceptance_coop_watch_profile.json"
const FITTING_FILE: String = "user://meltdown_acceptance_coop_watch_fitting.json"
## The words stand a few seconds and the fades are short; 30 s of frames is ample.
const WAIT_FRAMES: int = 1800
const OWN_SHIP: int = 1
## The bot's ship is drawn after the ears were placed by it, in the same place.
const EARS_OFF_M: float = 0.01


## The host's bot: flies ahead, gently turning.
class Flyer extends ShipInputSource:
	func next_input(_tick: int) -> ShipInput:
		return ShipInput.from_floats(Vector3(0.0, 0.0, -0.05), Vector3(0.0, 0.03, 0.0))


var _base: AcceptanceDrawnBase
var _main: Node
var _pair: AcceptanceCoopRunPair = null
## What the scene flew before, by property, put back as the step ends.
var _before: Dictionary[String, Variant] = {}


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func frame_work() -> Dictionary[String, Callable]:
	return {CHECK: _start}


static func _start(step: AcceptanceStep, runner: AcceptanceRunner, frames: AcceptanceFrameHook) -> void:
	var check: RefCounted = new()
	check._base = AcceptanceDrawnBase.begin(CHECK, runner, frames)
	check._main = runner.main
	frames.results[CHECK + "_work"] = check  # A Callable of a RefCounted does not keep it.
	frames.on_end(check._put_back)
	var steps: Array[Callable] = [check._in_game.bind(check._words.bind(step.run_seed)), check._in_game.bind(check._room_comes)]
	for view: String in WatchCameraLook.VIEWS:
		steps.append(check._in_game.bind(check._look.bind(view)))
	steps.append(check._in_game.bind(check._menu_opens))
	steps.append(check._in_game.bind(check._menu_shows))
	steps.append(check._in_game.bind(check._level_ends))
	check._base.run(frames, steps)


static func _judge(_step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	return AcceptanceDrawnBase.judge(CHECK, runner, measurements)


## `work` with the scene in the co-op game. While frames are drawn between two of these the
## scene stands still and has its own session back: the runner ends a game it finds there.
func _in_game(work: Callable) -> String:
	if _pair != null:
		_main.set("session", _pair.bot_session)
	var problem: String = work.call()
	if not _before.is_empty():
		_main.set("session", _before["session"])
	return problem


## The scene joins the game, and its pilot is out.
func _words(run_seed: int) -> String:
	var level_start: LevelStart = _main.get("level_start") as LevelStart
	if level_start == null or level_start.run == null or not level_start.run.active():
		return "the scene flies no run"
	_before = {"session": _main.get("session"), "source": level_start.source, "store": level_start.run.store,
		"fittings": level_start.run.ship.fittings, "mask": CoopWatchOwnView.camera_of(_main).cull_mask}
	AcceptanceDrawnBase.remove_scratch([PROFILE_FILE, FITTING_FILE])
	level_start.run.store = ProfileStore.new(PROFILE_FILE)
	level_start.run.ship.fittings = FittingStore.new(FITTING_FILE)
	_pair = AcceptanceCoopRunPair.new()
	_pair.host_input = Flyer.new()
	var problem: String = _pair.start(run_seed)
	if problem != "":
		return problem
	_pair.bear_long_frames()
	if not _main.call("use_level", _pair.bot.level_path()):  # Drawn as the launch from the base does.
		return "the scene could not draw the team's level"
	level_start.coop_flown = _pair.bot
	level_start.source = _pair.bot.level_path()
	_main.set("session", _pair.bot_session)
	problem = _pair.put_out(OWN_SHIP)
	if problem != "":
		return problem
	_frame()
	var sign: EscapedSign = _main.get_node_or_null("XRRig/" + EscapedSign.SIGN_NAME) as EscapedSign
	if sign == null or not sign.visible or _watch().fade.up():
		return "the pilot who is out does not read so first"
	_base.measured["words"] = sign.text().replace("\n", " / ")
	return ""


func _room_comes() -> String:
	var waited: int = _frames_until(func() -> bool: return _watch().fade.up())
	_base.measured["words_seconds"] = snappedf(waited * MENU_CHECK.FRAME, 0.1)
	if _frames_until(func() -> bool: return _watch().fade.room >= 1.0) < 0:
		return "the control room never came"
	return "" if _watch().watched == 0 else "ship %d is watched, not the bot's" % _watch().watched


## The room as it stands after the last step's drawn frames, in `view`; then the next one is asked for.
func _look(view: String) -> String:
	var watch: CoopWatchWiring = _watch()
	_frame()  # The picture reaches the screen on the frame after it was first drawn.
	if not _host_heard():
		return "the room did not come back after the drawn frames"
	if watch.view != view or watch.room == null or not watch.room.visible:
		return "the screen shows view \"%s\", not \"%s\"" % [watch.view, view]
	if watch.picture.pictures == 0 or (AcceptanceFrameHook.draws_here() and watch.room.picture() == null):
		return "the screen has no picture"
	var ears: AudioListener3D = _ears()
	var ship: Vector3 = (_main.get("combat") as CombatWiring).ships_view.models()[0].transform.origin
	if ears == null or ears.transform.origin.distance_to(ship) > EARS_OFF_M \
			or not ears.transform.basis.is_equal_approx(watch.picture.camera.transform.basis):
		return "in view \"%s\" the mine is not heard from the bot's ship" % view
	var problem: String = CoopWatchOwnView.mine_in_view(_main, _watch().room)
	if problem != "":
		return problem
	_base.measured["pictures_%s" % view] = watch.picture.pictures
	_base.measured["camera_m_%s" % view] = snappedf(watch.picture.distance(), 0.01)
	_shoot(view)
	CoopWatchOwnView.measure(_main, _watch().picture, view, _base.measured)
	if not _host_heard():
		return "the room did not come back after the picture"
	_frame({"right_stick": Vector2.RIGHT})
	for waited: int in 30:
		_frame()
	return ""


func _menu_opens() -> String:
	if not _host_heard():
		return "the room did not come back for the menu"
	MENU_CHECK.tap(_main)
	_frame()
	return ""


## The menu is over the room and its words are not under the dark; a tap closes it again.
func _menu_shows() -> String:
	var menu: DevMenuWiring = _main.get("dev_menu") as DevMenuWiring
	var fade: FadeOverlay = _main.get("fade_overlay") as FadeOverlay
	if not menu.is_open() or not _watch().room.visible or fade.get_alpha() < 1.0:
		return "a tap in the room did not open the menu over it"
	if (fade.material_override as StandardMaterial3D).render_priority >= DevMenuLook.PLATE_PRIORITY:
		return "the dark lies over the open menu"
	var problem: String = CoopWatchOwnView.mine_in_view(_main, _watch().room)
	if problem != "":
		return "with the menu open, " + problem
	_shoot("menu")
	MENU_CHECK.tap(_main)
	if menu.is_open() or not _host_heard():
		return "the menu did not close on the room"
	return "" if (fade.material_override as StandardMaterial3D).render_priority == FadeOverlay.RENDER_PRIORITY \
		else "the dark stayed under the closed menu"


func _shoot(shot_name: String) -> void:
	if AcceptanceFrameHook.draws_here():
		RenderingServer.force_draw(true, 0.0)
	var shot: Dictionary = _base.runner.screenshots.take_named(shot_name, AcceptanceFrameHook.draws_here())
	_base.measured["%s_screenshot" % shot_name] = str(shot.get("path", shot.get("skipped", "")))


func _level_ends() -> String:
	_base.measured["longest_frame_seconds"] = snappedf((_pair.bot.watch as AcceptancePatientWatch).longest_msec / 1000.0, 0.01)
	if _watch().view != WatchCameraLook.VIEWS[0]:
		return "a stick to the right in each view ended in \"%s\"" % _watch().view
	var problem: String = _pair.put_out(0)
	if problem != "":
		return problem
	var destroyed: DestroyedWiring = _main.get("destroyed") as DestroyedWiring
	var fade: FadeOverlay = _main.get("fade_overlay") as FadeOverlay
	for waited: int in WAIT_FRAMES:
		_frame()
		if fade.get_alpha() < 1.0:
			return "the view cleared to %.2f between the room and the escape screen" % fade.get_alpha()
		if destroyed.escape.sequence.line_shown() and not _watch().fade.up():
			break
	if _watch().fade.up() or _watch().room.visible or not destroyed.escape.screen.visible:
		return "the escape screen did not follow the room"
	if _ears() == null or not _ears().transform.is_equal_approx(Transform3D.IDENTITY) or _ears().top_level:
		return "after the room the ears are not on the pilot's head"
	if CoopWatchOwnView.camera_of(_main).cull_mask != _before["mask"]:
		return "after the room the pilot's view does not show the mine again"
	_base.summary = "out first, the pilot reads \"%s\", %s s later watches the bot in %d views, and the escape screen follows in one dark" % [
		_base.measured["words"], _base.measured["words_seconds"], WatchCameraLook.VIEWS.size()]
	return ""


## Frames until the room is whole again: nobody flies the host while a frame is drawn, and
## where that takes long the scene has begun to tell of its silence. However long one frame
## takes, the host is not lost over it (`AcceptancePatientWatch`).
func _host_heard() -> bool:
	_frame()
	return _frames_until(func() -> bool:
		return _pair.bot.waiting_words() == "" and _watch().fade.room >= 1.0) >= 0


## The listener the scene is heard through now: the viewport's own answer where there is one.
func _ears() -> AudioListener3D:
	var ears: HeadListener = HeadListener.on(_main.get_node_or_null("XRRig/Camera") as Node3D)
	return ears if not _main.is_inside_tree() else _main.get_viewport().get_audio_listener_3d()


func _watch() -> CoopWatchWiring:
	return (_main.get("destroyed") as DestroyedWiring).watch


## One frame of the scene and one of the game.
func _frame(changes: Dictionary = {}) -> void:
	MENU_CHECK.frame(_main, changes)
	_pair.tick()


## The frames flown until `done`, or -1 when it never was.
func _frames_until(done: Callable) -> int:
	for waited: int in WAIT_FRAMES:
		if done.call():
			return waited
		_frame()
	return WAIT_FRAMES if done.call() else -1


func _put_back() -> void:
	if _before.is_empty():
		return
	var level_start: LevelStart = _main.get("level_start") as LevelStart
	(_main.get("destroyed") as DestroyedWiring).reset()
	level_start.coop_flown = null
	if _pair != null:
		_pair.stop()
	_pair = null
	_main.call("use_level", _before["source"])
	_main.set("session", _before["session"])
	level_start.source = _before["source"]
	level_start.run.store = _before["store"]
	level_start.run.ship.fittings = _before["fittings"]
	_before.clear()
	AcceptanceDrawnBase.remove_scratch([PROFILE_FILE, FITTING_FILE])
