class_name DevMenuWiring
extends RefCounted

## Opens the in-headset dev menu (#753) on a short tap of the left menu button
## and acts on what it returns (#763, decision record 0009). The owner chose
## the tap on #748; the hold of the same button stays the reset (#162), so one
## press is never both (`MenuTap`).
##
## While the menu is open it takes the controls: the frame's values reach the
## rest of `main.gd` idle, so the ship gets neutral input and drifts to a stop
## the way the flight test holds it, and the pointing hand's stick, lower
## button and trigger (`AimHand`: the left ones when left-handed, #1496,
## #1538), B, Y and the other trigger drive the menu's named actions. Being
## first to read the controls, it also turns the pointing trigger into a
## button for every screen (`PointingTrigger`, #1538). Only the menu button
## passes through, so a hold still resets. The frame it closes is idle too,
## and a stick, trigger or button still held then stays away from the ship
## until released once (`DevMenuRelease`, #1206). The status panel hides while
## the menu is open, so the menu never covers it. Nothing here writes simulation
## state: a level or restart goes through `main.gd`'s `restart_level`, a new
## session from the start, behind a fade (MP-2, ARC-3, CMF-8). In solo play
## the open menu also pauses the session (`DevMenuPause`, #1245).
##
## The tap opens it wherever the pilot sits, showing only that place's entries
## (`DevMenuWhere`, #1450, which withdraws #1170's "the hub closes the menu").
## It does nothing during the flight test or a fade between places and closes a
## menu left open when the place changes (decision record 0009). The break
## prompt (#716) takes a tap first; a waiting build is a menu entry (`UpdateWiring`).
##
## Each entry's choice goes to its helper (`DevMenuEntry`, #892; Level, Restart
## level and Flight test to `DevMenuRestart`, which owns the fade). A new entry
## adds one helper and one line in `_init`. It sits beside `main.gd` because it
## restarts the `net/` session and reads the flight test and end screens.

## A stick pushed this far counts as a menu step; well past drift, short of the rim.
const STICK_STEP: float = 0.6
## The other hand's trigger pulled this far steps the seed up by ten; the pointing one confirms (#1538).
const TRIGGER_STEP: float = 0.5
## Button -> menu action beside the pointing hand's confirm: B and Y step the seed in both hand modes,
## and the flat build's Minus steps it down as Y does (#1569).
const BUTTON_ACTIONS: Dictionary[String, String] = {
	"right_button_upper": DevMenuModel.SEED_UP,
	"left_button_upper": DevMenuModel.SEED_DOWN,
	KeyboardSampler.SEED_DOWN_BUTTON: DevMenuModel.SEED_DOWN,
}
const FADE_SECONDS: float = DevMenuRestart.FADE_SECONDS
const LOG_PREFIX: String = DevMenuRestart.LOG_PREFIX

## Under the rig once `attach` has run.
var menu: DevMenu = null
var tap: MenuTap = MenuTap.new()
var ignored_tap: bool = false  # A tap ignored as `blocked()`, this frame.
## Where the pilot sits, what the tap ignores, and the base's update sign (#1450).
var where: DevMenuWhere = DevMenuWhere.new()
## What the menu was using when it closed, kept from the ship until released (#1206).
var release: DevMenuRelease = DevMenuRelease.new()
## One helper per entry kind, in the order `dev_menu.json` lists them.
var entries: Array[DevMenuEntry] = []
## The comfort wiring the Comfort, Refresh, Swivel chair and Auto-level entries read; null in tests without one.
var comfort: ComfortWiring = null
## The break prompt the Break reminder entry shows and switches; null in tests without one.
var break_prompt: BreakPromptWiring = null
## The Refresh entry's 120 Hz option; null in tests without a refresh rate.
var refresh: DevMenuRefresh = null
## The Swivel chair entry; applies the saved choice to `comfort` when made.
var swivel: DevMenuSwivel = null
## The read-only Info section under the menu's entries, once `attach` has run.
var info: DevMenuInfo = null
## The menu's sounds at the panel (#1457), once `attach` has run.
var sounds: MenuSounds = null
## The pointing trigger as a button on every screen, held back across a change (#1538).
var trigger: PointingTrigger = PointingTrigger.load_file()

## The stores and settings below live in the helpers; these names stay for
## `main.gd` and the tests.
var controls_store: ControlsChoice:
	get: return _controls.store
	set(value): _controls.store = value
var scheme: ControlSchemeSwitch:
	get: return _controls.scheme
var mapping: ThumbstickMapping:
	get: return _controls.mapping
var pick_seed: Callable:
	get: return _restarts.pick_seed
	set(value): _restarts.pick_seed = value
var alpha: float:
	get: return maxf(_restarts.alpha, _return.alpha)

var _controls: DevMenuControls = null
var _comfort_entry: DevMenuComfort = null
var _break_entry: DevMenuBreak = null
var _update_entry: DevMenuUpdate = DevMenuUpdate.new()
var _restarts: DevMenuRestart = DevMenuRestart.new()
var _return: DevMenuReturn = DevMenuReturn.new()
var _update: UpdateWiring = null
var _level_start: LevelStart = null
## The session the open menu pauses (`DevMenuPause`); unset, nothing pauses.
var _session_of: Callable = Callable()


func _init(p_scheme: ControlSchemeSwitch = null, p_mapping: ThumbstickMapping = null,
		p_comfort: ComfortWiring = null, p_break_prompt: BreakPromptWiring = null,
		p_rate: RefreshRate = null, p_foveation: FoveationSwitch = null) -> void:
	refresh = DevMenuRefresh.new(p_rate, p_comfort) if p_rate != null else null
	comfort = p_comfort
	break_prompt = p_break_prompt
	_controls = DevMenuControls.new(p_scheme, p_mapping)
	_comfort_entry = DevMenuComfort.new(p_comfort)
	_break_entry = DevMenuBreak.new(p_break_prompt)
	swivel = DevMenuSwivel.new(p_comfort)
	swivel.start()
	var no_refresh: DevMenuEntry = DevMenuEntry.new([DevMenuSpec.KIND_REFRESH], [DevMenuModel.REFRESH_PREFIX])
	var close: DevMenuEntry = DevMenuEntry.new([DevMenuSpec.KIND_CLOSE], [DevMenuModel.CLOSE], true)
	entries = [_update_entry, _comfort_entry, _break_entry,
		refresh if refresh != null else no_refresh, swivel, DevMenuAutoLevel.started(p_comfort), _controls,
		DevMenuFoveation.new(p_foveation), DevMenuMap.new(), DevMenuSkin.started(), DevMenuRenderScale.new(), _restarts, _return, DevMenuChecklist.new(),
		DevMenuLabels.new(), DevMenuAccelVignette.new(p_comfort), close]


## Hangs `p_menu` under `rig` (none in some tests). `restart` flies
## `level_start.source` again from its start; the flight test, the end
## screens and `hub_open` say where the pilot sits (`DevMenuWhere`).
## `session_of` returns the session flying now, which the open menu pauses.
## Calling it again adds nothing.
func attach(rig: Node3D, update: UpdateWiring, level_start: LevelStart, restart: Callable,
		flight_test: FlightTestWiring, destroyed: DestroyedWiring, p_menu: DevMenu = null,
		hub_open: Callable = Callable(), session_of: Callable = Callable()) -> void:
	if menu != null:
		return
	where.attach(rig, flight_test, destroyed, hub_open)
	_session_of = session_of
	_update = update
	_level_start = level_start
	_update_entry.update = update
	_restarts.level_start = level_start
	_restarts.restart = restart
	_restarts.flight_test = flight_test
	_restarts.rig = rig
	(entry_for(DevMenuSpec.KIND_LABELS) as DevMenuLabels).rig = rig  # The labels' setting (#1852).
	_return.wire(level_start, restart, destroyed, hub_open)
	menu = p_menu if p_menu != null else DevMenu.new()
	info = DevMenuInfo.new(menu.model.spec.info_title_text)  # The panel's development lines (#1207).
	info.source = rig
	menu.add_child(info)
	sounds = MenuSounds.new(menu)
	if rig != null:
		rig.add_child(menu)


func is_open() -> bool:
	return menu != null and menu.visible


## Whether the tap is ignored now (`DevMenuWhere.blocked`).
func blocked() -> bool:
	return where.blocked()


## True while the hub is open: the menu then shows the base's entries.
func hub_is_open() -> bool:
	return where.hub_is_open()


## The helper serving `kind` in `dev_menu.json`, or null.
func entry_for(kind: String) -> DevMenuEntry:
	for entry: DevMenuEntry in entries:
		if entry.kinds.has(kind):
			return entry
	return null


## Once per frame, first, with the sampled `values`. Returns the values the
## rest of the frame should read: `values` while the menu is closed, idle
## values but for the menu button while it is open.
func read(values: Dictionary, now: float = MenuTap.steady_seconds()) -> Dictionary:
	values = trigger.read(values, where.screen(is_open(), (entry_for(DevMenuSpec.KIND_CHECKLIST) as DevMenuChecklist).page_shown()))
	if _update != null:
		_update.step()
	if hub_is_open():
		_restarts.cancel()  # A level picked before the hub opened must not fly behind it.
	_restarts.advance(now)
	_return.advance(now)
	var tapped: bool = tap.feed(ResetHold.is_held(values), now)
	if tapped and _update != null and _update.tap_taker.is_valid() and bool(_update.tap_taker.call()):
		tapped = false
	ignored_tap = tapped and blocked()
	if menu == null:
		return values
	var progress: UpdateProgress = _update.progress if _update != null else null
	menu.set_update(_update.waiting_version() if _update != null else "",
		_update != null and _update.download_busy(), progress)
	where.show_sign(menu.model.update_version, progress)
	var was_open: bool = is_open()
	var before: Dictionary = MenuSoundTable.state(menu)
	var held: Dictionary = actions(values, AimHand.hand_for(mapping))  # The hand as the frame began.
	var result: String = ""
	if blocked() or (is_open() and menu.model.place != where.place()):
		menu.close()
	elif tapped:
		_toggle()
	if is_open():
		for entry: DevMenuEntry in entries:
			entry.follow(menu.model)  # Refresh and Swivel chair follow a Comfort choice.
		result = menu.update(held)
		apply(result)
	sounds.hear(before, held, result, now)
	(entry_for(DevMenuSpec.KIND_FOVEATION) as DevMenuFoveation).read(bool(held[DevMenuModel.CONFIRM]), is_open(), now, _restarts.rig)  # #1523.
	_show_panel(not is_open())
	if _session_of.is_valid():
		DevMenuPause.hold(_session_of.call() as LocalSession, is_open())
	if not is_open() and not was_open:
		return release.filter(values)
	if not is_open():
		release.hold(values)  # A still down from Close or a level is not the afterburner (#1206).
	return neutral(values)


## The menu's named actions held in `values`; `hand` steps and confirms (`AimHand`, #1496).
static func actions(values: Dictionary, hand: String = AimHand.RIGHT) -> Dictionary:
	var stick: Vector2 = AimHand.stick_in(values, hand)
	var buttons: Dictionary = values.get("buttons", {})
	var held: Dictionary = {
		DevMenuModel.UP: stick.y >= STICK_STEP,
		DevMenuModel.DOWN: stick.y <= -STICK_STEP,
		DevMenuModel.LEFT: stick.x <= -STICK_STEP,
		DevMenuModel.RIGHT: stick.x >= STICK_STEP,
		DevMenuModel.CONFIRM: AimHand.confirm_held(values, hand),
		DevMenuModel.SEED_UP_FAR: float(values.get(AimHand.other(hand) + "_trigger", 0.0)) >= TRIGGER_STEP,
		DevMenuModel.SEED_DOWN_FAR: false,  # Y steps down; down by ten lost its trigger to confirming (#1538).
	}
	for button: String in BUTTON_ACTIONS:
		held[BUTTON_ACTIONS[button]] = bool(buttons.get(button, false))
	return held


## Idle values keeping only the menu button (and its flat-build key).
static func neutral(values: Dictionary) -> Dictionary:
	var idle: Dictionary = ControllerSampler.idle_values()
	var buttons: Dictionary = values.get("buttons", {})
	for button: String in [ResetHold.BUTTON, ResetHold.KEYBOARD_BUTTON]:
		if bool(buttons.get(button, false)):
			idle["buttons"][button] = true
	return idle


## Acts on a result of `DevMenuModel.press` through the helper that takes it.
## A setting is applied and the menu stays open so the change can be seen; a
## level, restart, update or anything unknown closes it.
func apply(result: String) -> void:
	if result == "":
		return
	for entry: DevMenuEntry in entries:
		if entry.takes(result):
			if entry.closes:
				menu.close()
			entry.choose(result)
			return
	menu.close()


func _toggle() -> void:
	if is_open():
		menu.close()
		return
	menu.model.place = where.place()  # Before the rows are chosen (#1450).
	for entry: DevMenuEntry in entries:
		entry.show_on(menu.model)
	menu.place(head())  # In front of the eyes as they are now, then world-locked (#1206).
	menu.open(_level_start.source if _level_start != null else "",
		_controls.scheme_shown(), _controls.left_handed(), _controls.invert_pitch(),
		_comfort_shown(), _break_shown(), _comfort_entry.custom_base())


## The head's pose in the rig's space, which is the menu's parent space: the
## rig's camera, or the default eye point without a rig or camera.
func head() -> Transform3D:
	var rig: Node3D = _restarts.rig
	var camera: Node3D = rig.get_node_or_null("Camera") as Node3D if rig != null else null
	return camera.transform if camera != null else DevMenu.DEFAULT_HEAD


## Shows or hides the rig's status panel. It hides while the menu is open:
## the corner panels sit within a few degrees of the view centre, where the
## menu opens, and the menu would cover them (#1206). View only (ARC-3).
func _show_panel(shown: bool) -> void:
	var rig: Node3D = _restarts.rig
	var panel: Node3D = rig.get_node_or_null(StatusPanel.NODE_NAME) as Node3D if rig != null else null
	if panel != null and panel.visible != shown:
		panel.visible = shown


## Whether the Break reminder entry opens on On: the reminder's own state.
func _break_shown() -> bool:
	return _break_entry.shown()


## The preset the Comfort entry opens on: the active one, the custom mode included.
func _comfort_shown() -> int:
	return _comfort_entry.shown()
