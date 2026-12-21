class_name MainScene
extends Node3D

## Entry scene. Starts an XR session when an OpenXR runtime is present and falls back to a
## flat window otherwise, so the same build runs on the headset, the desktop and headless CI
## (PLT-2, PLT-4). The scene also flies the local ship: `LocalSession` owns the simulation and
## the rig follows the simulated ship, so the view moves only with the ship's simulated
## motion (CMF-8). The rig reads copies of the ship and never writes simulation state (MP-2, ARC-3).

## Kept here, where tests read them, since #616 moved them to `LevelStart`.
const TUNNEL_OFFSET: Vector3 = LevelStart.TUNNEL_OFFSET
const SHIP_TUNING_PATH: String = LevelStart.SHIP_TUNING_PATH
const ROBOT_SPAWNS_PATH: String = LevelStart.ROBOT_SPAWNS_PATH

## Where each frame's sampled input goes; every tick until the next frame flies it.
var input_source: LatestInputSource = LatestInputSource.new()
## The test tunnel's session until `use_level` replaces it (`LevelStart.tunnel_session`).
var session: LocalSession = LevelStart.tunnel_session(input_source)
## Controller and keyboard values both fly through this one mapping (PLT-5).
var mapping: ThumbstickMapping = ControlsChoice.new().apply_hands(LayoutMapping.load_file())  # #790, #875.
var keyboard: KeyboardSampler = KeyboardSampler.new()
var controllers: ControllerSampler = null  # Built from the rig's hands in `_ready`.
var scheme: ControlSchemeSwitch = ControlSchemeSwitch.from_launch()  # --controls=gripped (#739).
## Comfort preset, filter, switch and one-tick bookkeeping: input only, never ship state (CMF-6, ARC-3).
var comfort: ComfortWiring = ComfortWiring.new(input_source, mapping)

var _session_begun: bool = false
## True between the XR session beginning and stopping; picks the input device.
var _xr_running: bool = false
var _smoke_probe: XrSmokeProbe = null
## Times the hold-both-clicks way back to the start and its fade (#90).
var reset_hold: ResetHold = ResetHold.new()
## The black quad under the camera, added by `attach_fade_overlay`.
var fade_overlay: FadeOverlay = null
var head_recentre: HeadRecentre = HeadRecentre.new()  # Eye point at the ship's centre (#102).
var rig_still: RigStill = RigStill.new()  # A still frame places nothing again (#2445).
var _resume_frame: bool = false  # Set when focus returns; the next frame may run one tick.
var status_panel: StatusPanel = null  # Under the rig, added by `attach_status_panel` (#146).
var build_info: BuildInfo = BuildInfo.load_from(BuildInfo.DEFAULT_PATH)  # On the panel; unknown in an editor.
var boost_haptics: HandHaptics = HandHaptics.new()  # Afterburner (#170), shots and meltdown alarm (#1611).
var combat: CombatWiring = CombatWiring.new()  # Bolts, robots, shield, hull from session copies (#189, #228, MP-2).
var map: MapWiring = MapWiring.new()  # Hologram map in the hand, filled in as the ship explores (#339).
var voice: VoiceWiring = VoiceWiring.new()  # Co-op voice: both grips talk, voices sit at the ships (#2310).
var remarks: RemarkWiring = RemarkWiring.new()  # Both stick clicks held: a spoken remark with a picture (#2548).
var away: CoopAwayWiring = CoopAwayWiring.new()  # Headset off in co-op: no pause, overlay, marked away (#2394).
var meltdown: MeltdownWiring = MeltdownWiring.new()  # Reactor, countdown and outcome row (#359, RUN-2).
var pickup_hint: PickupHint = PickupHint.load_file()  # Fly through a part to pick it up (#606, #600).
var refresh_rate: RefreshRate = RefreshRate.new()  # Preset's rate, asked for and read back (#598).
var foveation: FoveationSwitch = FoveationSwitch.from_launch()  # --foveation switches, logged (#738).
var update: UpdateWiring = UpdateWiring.new()  # Newer-build check, debug headset builds (#646).
var destroyed: DestroyedWiring = DestroyedWiring.new()  # SHIP DESTROYED, its restart, warning pulses (#616).
var level_start: LevelStart = LevelStart.new(comfort)
var flight_test: FlightTestWiring = FlightTestWiring.new()  # First-launch flight test, CMF-4 (#715).
var break_prompt: BreakPromptWiring = BreakPromptWiring.new()  # Take-a-break prompt, CMF-10 (#716).
var vignette: VignetteWiring = VignetteWiring.new()  # Comfort vignette from the shown motion, CMF-1 (#931).
var dev_menu: DevMenuWiring = DevMenuWiring.new(scheme, mapping, comfort, break_prompt, refresh_rate, foveation)  # #763, #852, #871.
var hub: HubWiring = HubWiring.new()  # The hub between runs: craft, fit, launch (#1093).
var checklist: ChecklistWiring = ChecklistWiring.new()  # In-headset test checklist, development builds (#1325).
## True from a shaft confirm's dark frame until the next frame builds its level (#1980, `LevelChange.CONFIRMED`).
var level_build_held: bool = false
## Tests only, never set by shipped code: called inside a held build, just before it, to slow it (#1980).
var level_build_hook: Callable = Callable()
## The dedicated server with `-- --host`, run in place of the scene (#2292, MP-3).
var server: ServerMain = null


func _ready() -> void:
	server = ServerMain.from_launch(OS.get_cmdline_user_args(), build_info.commit)
	if server != null: return  # Nothing of the scene starts on a dedicated server.
	MainDevice.start(self, head_recentre)  # OpenXR when a runtime is present, else flat (#2029).
	MainStart.wire(self)  # The wirings, in the order they depend on each other (#2490).
	dev_menu.attach($XRRig, update, level_start, restart_level, flight_test, destroyed, null, hub.is_open, get.bind("session"))
	dev_menu.menu.remarks.store_of = func() -> RemarkStore: return remarks.store  # The page deletes the scene's own remarks (#2831).
	checklist.attach($XRRig, dev_menu, comfort, level_start, get.bind("session"), build_info.commit, "", hub)  # After the menu it joins.
	AcceptanceStepLabelWiring.attach(self, AcceptanceRunner.start_if_requested(self))  # Only with --acceptance=<suite> (#165); step label #1438.


func _process(delta: float) -> void:
	if server != null:
		if server.advance(roundi(delta * 1000.0)): get_tree().quit(server.exit_code)
		return
	apply_controls(sample_controls())
	advance_frame(delta)
	MainFrame.advance_display(self, delta)
	if _smoke_probe != null and _smoke_probe.is_enabled():
		_smoke_probe.watch_hands(boost_haptics.left_controller, boost_haptics.right_controller)
	if _smoke_probe != null and _smoke_probe.tick():
		print(_smoke_probe.report(_session_begun))
		get_tree().quit()


## This frame's raw values: the controllers while an XR session runs, else the keyboard (PLT-4).
func sample_controls() -> Dictionary:
	return MainDevice.sample(_xr_running, controllers, keyboard)


## Maps raw values through the comfort filter (`MainFrame`); public for tests.
func apply_controls(values: Dictionary) -> void:
	MainFrame.apply_controls(self, values)


## Runs the simulation for one frame and moves the rig to the ship (`MainFrame`); public so tests can drive frames.
func advance_frame(delta_seconds: float) -> void:
	MainFrame.advance_frame(self, delta_seconds)


## Makes preset `number` (1..4) the active one; see `ComfortWiring.set_preset`.
func set_comfort_preset(number: int) -> void:
	comfort.set_preset(number)
	refresh_rate.apply(comfort.preset)  # Display only; the tick stays at 60 Hz (ARC-3).


## Flies the level file at `path` in place of the test tunnel (#291): a new
## session in the level's walls, from its start, with its robots, and the
## level drawn where the tunnel was. Call it before the first frame. Returns
## false, leaving the tunnel and its session, for "" or a rejected file.
func use_level(path: String) -> bool:
	var kept: LocalSession = session  # A run's level drops components (#1028); the tunnel's loadout too (#1050).
	session = level_start.start_or_keep(self, path, input_source, kept)
	return session != kept


## Flies the level, or a run's next one, from its start (#616) through the launch's loading path (MP-2).
## `moved_on` when the run already moved on from the ended session (the hub's launch, #1093).
func restart_level(moved_on: bool = false) -> void:
	session = LevelChange.restart(self, level_start, input_source, session, meltdown, head_recentre, moved_on)  # #2029.


func place_tunnel() -> void:
	var tunnel: Node3D = get_node_or_null("TestTunnel") as Node3D
	if tunnel != null:
		tunnel.position = TUNNEL_OFFSET


## Puts the active preset's cockpit frame under the rig origin, at the head point with the status
## panel, so the head turns inside it (#478); every preset change rebuilds it there (`ComfortWiring.set_preset`).
func attach_cockpit_frame() -> void:
	var rig: Node3D = get_node_or_null("XRRig") as Node3D
	if rig != null:
		comfort.attach_cockpit_frame(rig, head_recentre)  # The swivel recentres with it (#791).
		RigViews.place(head_recentre, comfort.cockpit_frame, status_panel)


func attach_fade_overlay() -> void:
	if fade_overlay == null:
		fade_overlay = RigViews.add_fade_overlay(get_node_or_null("XRRig") as Node3D)


## Under the rig origin, not the camera, so it stays in the cockpit as the head turns.
func attach_status_panel() -> void:
	if status_panel == null:
		status_panel = RigViews.add_status_panel(get_node_or_null("XRRig") as Node3D)
		RigViews.place(head_recentre, comfort.cockpit_frame, status_panel)


## Hands the panel copies of the latest ship state; it never sees the session itself (ARC-3).
func update_status_panel(delta_seconds: float) -> void:
	if status_panel != null:
		RigViews.show_ship(status_panel, session.current_ship(), comfort.number,
			comfort.preset.display_name, refresh_rate.beside(build_info.describe()), delta_seconds, level_start.source)


## Puts the rig at the ship's pose with the head at the ship's centre (`RigViews.place_rig`).
func place_rig() -> void:
	RigViews.place_rig(get_node_or_null("XRRig") as Node3D, head_recentre, comfort, status_panel, session, _xr_running, rig_still)


func _on_session_begun(openxr: OpenXRInterface) -> void:
	_session_begun = true
	_xr_running = true
	head_recentre.request()
	refresh_rate.begin(openxr, comfort.preset)  # PRF-1, CMF-1 (#598).
	foveation.begin(openxr, get_viewport())  # Before the first frame is drawn (#738, #2758).


## The app is shown but has lost input focus: the headset was taken off or the
## system menu is up. Solo play holds still until focus returns (PLT-7). The
## runtime passes through here on the way to focus at start; nothing has flown yet.
## A co-op game goes on without this player instead (#2394).
func on_session_visible() -> void:
	if not away.lose_focus(session):
		session.paused = true


## Focus is back; the session limits the next frame to one tick, so the ship does not jump (CMF-8).
func on_session_focussed() -> void:
	away.regain_focus(session)
	session.paused = false
	_resume_frame = true


func on_session_loss_pending() -> void:
	session.paused = true


## Pauses and hands back to the keyboard; a stopped session resumes only through `on_session_focussed`.
func on_session_stopping() -> void:
	_xr_running = false
	foveation.end()
	session.paused = true
