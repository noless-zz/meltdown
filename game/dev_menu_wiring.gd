class_name DevMenuWiring
extends RefCounted

## Opens the in-headset dev menu (#753) on a short tap of the left menu button
## and acts on what it returns (#763, decision record 0009). The owner chose
## the tap on #748; the hold of the same button stays the reset (#162), so one
## press is never both (`MenuTap`).
##
## While the menu is open it takes the controls (`DevMenuInput`): the rest of
## `main.gd` gets idle values, as the flight test holds the ship. Being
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
## The tap opens it wherever the pilot sits, showing only that place's entries,
## and closes a menu left open when the place changes (`DevMenuWhere`, #1450,
## decision record 0009). The break prompt (#716) takes a tap first.
##
## Each entry's choice goes to its helper (`DevMenuEntry`, #892). The helpers
## are grouped by the menu's sections (#2034), `DevMenuTopEntries` for the top
## list: a new entry adds one helper and one line in its section's file. It
## sits beside `main.gd` as it restarts the `net/` session and reads the
## flight test and end screens.

const STICK_STEP: float = DevMenuInput.STICK_STEP
const BUTTON_ACTIONS: Dictionary[String, String] = DevMenuInput.BUTTON_ACTIONS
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
## One helper per entry kind: the top list's and each section's.
var entries: Array[DevMenuEntry] = []
## The comfort wiring the Comfort, Refresh, Swivel chair and Auto-level entries read; null in tests without one.
var comfort: ComfortWiring = null
## The break prompt the Break reminder entry shows and switches; null in tests without one.
var break_prompt: BreakPromptWiring = null
## The Refresh entry's 120 Hz option; null in tests without a refresh rate.
var refresh: DevMenuRefresh:
	get: return _comfort.refresh
## The Swivel chair entry; applies the saved choice to `comfort` when made.
var swivel: DevMenuSwivel:
	get: return _comfort.swivel
## The read-only Info section under the menu's entries, once `attach` has run.
var info: DevMenuInfo = null
## The menu's sounds at the panel (#1457), once `attach` has run.
var sounds: MenuSounds = null
## The pointing trigger as a button on every screen, held back across a change (#1538).
var trigger: PointingTrigger = PointingTrigger.load_file()

## The stores and settings below live in the helpers; these names stay for
## `main.gd` and the tests.
var controls_store: ControlsChoice:
	get: return _controls.controls.store
	set(value): _controls.controls.store = value
var scheme: ControlSchemeSwitch:
	get: return _controls.controls.scheme
var mapping: ThumbstickMapping:
	get: return _controls.controls.mapping
var pick_seed: Callable:
	get: return _mine.restarts.pick_seed
	set(value): _mine.restarts.pick_seed = value
## Co-op voice, for the Mute rows (#3111); null in tests without it.
var voice: VoiceWiring:
	get: return _mute.voice
	set(value): _mute.voice = value
var alpha: float:
	get: return _mine.alpha()

var _comfort: DevMenuComfortEntries = null
var _controls: DevMenuControlsEntries = null
var _mine: DevMenuMineEntries = DevMenuMineEntries.new()
var _mute: DevMenuMute = DevMenuMute.new()  # The Team section's one helper.
var _top: DevMenuTopEntries = DevMenuTopEntries.new()
var _update: UpdateWiring = null  # The frame's; acceptance checks swap in a waiting one.
var _level_start: LevelStart = null
## The session the open menu pauses (`DevMenuPause`); unset, nothing pauses.
var _session_of: Callable = Callable()
## Returns the scene's `RemarkStore` for the menu's Remarks page (#2831); `attach` hands it on.
var remarks_of: Callable = Callable()


func _init(p_scheme: ControlSchemeSwitch = null, p_mapping: ThumbstickMapping = null,
		p_comfort: ComfortWiring = null, p_break_prompt: BreakPromptWiring = null,
		p_rate: RefreshRate = null, p_foveation: FoveationSwitch = null) -> void:
	comfort = p_comfort
	break_prompt = p_break_prompt
	_controls = DevMenuControlsEntries.new(p_scheme, p_mapping)
	_comfort = DevMenuComfortEntries.new(p_comfort, p_break_prompt, p_rate, p_foveation)
	for section: Array[DevMenuEntry] in [_top.first, _comfort.entries, _controls.entries, _mine.entries,
			DevMenuDisplayEntries.new().entries, [_mute] as Array[DevMenuEntry], _top.last]:
		entries.append_array(section)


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
	_top.update.update = update
	_top.check.update = update
	_mine.attach(rig, level_start, restart, flight_test, destroyed, hub_open)
	_mute.level_start = level_start
	_controls.attach(rig)
	menu = p_menu if p_menu != null else DevMenu.new()
	menu.remarks.store_of = remarks_of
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
	values = trigger.read(values, where.screen(is_open(), _top.checklist.page_shown()))
	_top.step(_update)
	_mine.advance(now, hub_is_open())
	for entry: DevMenuEntry in entries:
		entry.step()  # A skin pack loads on when the menu closes (#2784).
	var tapped: bool = _top.tap_left(tap.feed(ResetHold.is_held(values), now), _update)
	ignored_tap = tapped and blocked()
	if menu == null:
		return values
	_top.show_waiting(menu, where, _update)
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
	_comfort.foveation.read(bool(held[DevMenuModel.CONFIRM]), is_open(), now, _mine.restarts.rig)  # #1523.
	_show_panel(not is_open())
	if _session_of.is_valid():
		DevMenuPause.hold(_session_of.call() as LocalSession, is_open())
	if not is_open() and not was_open:
		return release.filter(values)
	if not is_open():
		release.hold(values)  # A still down from Close or a level is not the afterburner (#1206).
	return neutral(values)


## The menu's named actions held in `values` (`DevMenuInput.actions`).
static func actions(values: Dictionary, hand: String = AimHand.RIGHT) -> Dictionary:
	return DevMenuInput.actions(values, hand)


## Idle values keeping only the menu button (`DevMenuInput.neutral`).
static func neutral(values: Dictionary) -> Dictionary:
	return DevMenuInput.neutral(values)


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
			entry.follow(menu.model)  # A refused choice is not drawn even for one frame (#2907).
			menu.redraw()
			return
	menu.close()


func _toggle() -> void:
	if is_open():
		menu.close()
		return
	menu.model.place = where.place()  # Before the rows are chosen (#1450).
	for entry: DevMenuEntry in entries:
		entry.show_on(menu.model)
	menu.place(head())  # In front of the eyes as they are now; it follows the view once they turn away.
	var controls: DevMenuControls = _controls.controls
	menu.open(_level_start.source if _level_start != null else "",
		controls.scheme_shown(), controls.left_handed(), controls.invert_pitch(),
		_comfort_shown(), _break_shown(), _comfort.comfort.custom_base())


## The head's pose in the rig's space, which is the menu's parent space: the
## rig's camera, or the default eye point without a rig or camera.
func head() -> Transform3D:
	var rig: Node3D = _mine.restarts.rig
	var camera: Node3D = rig.get_node_or_null("Camera") as Node3D if rig != null else null
	return camera.transform if camera != null else DevMenu.DEFAULT_HEAD


## Shows or hides the rig's status panel. It hides while the menu is open:
## the corner panels sit within a few degrees of the view centre, where the
## menu opens, and the menu would cover them (#1206). View only (ARC-3).
func _show_panel(shown: bool) -> void:
	var rig: Node3D = _mine.restarts.rig
	var panel: Node3D = rig.get_node_or_null(StatusPanel.NODE_NAME) as Node3D if rig != null else null
	if panel != null and panel.visible != shown:
		panel.visible = shown


## Whether the Break reminder entry opens on On: the reminder's own state.
func _break_shown() -> bool:
	return _comfort.break_entry.shown()


## The preset the Comfort entry opens on: the active one, the custom mode included.
func _comfort_shown() -> int:
	return _comfort.comfort.shown()
