class_name MainFrame
extends RefCounted

## The main scene's per-frame work, moved whole out of `main.gd` (#2490) to keep the scene
## script under 200 lines: a frame's controls through the comfort filter, and the frame's
## simulation advance with everything that follows the ship. `MainScene.apply_controls` and
## `MainScene.advance_frame` call these, so tests still drive frames through the scene. The
## view and rig read copies of the session; only the session advances it (MP-2, ARC-3).


## Maps raw values through the comfort filter to the input ticks fly until the next frame.
static func apply_controls(main: MainScene, values: Dictionary) -> void:
	ViewPartTimes.begin()  # `MainDevice.sample` marked the sampling before this.
	var dev_menu: DevMenuWiring = main.dev_menu
	var flight_test: FlightTestWiring = main.flight_test
	var destroyed: DestroyedWiring = main.destroyed
	var session: LocalSession = main.session
	# The remark chord is read before any menu, panel or the base takes the controls, so a
	# remark records everywhere; its clicks reach none of them, nor flying (#2548, #2830).
	values = main.voice.hold_at_base(main.remarks.read(values))  # Then grips held to talk at the base, for the same reason (#3299).
	values = main.hub.read(destroyed.escape.read(main.checklist.read(dev_menu.read(values))))  # An open menu or panel takes the controls.
	values = destroyed.watch.read(values, destroyed.aiming.hand())  # A co-op pilot who is out (#3198).
	values = main.voice.hold(values, main.scheme.is_gripped())  # Grips held to talk in co-op fly nothing (#2310).
	var buttons: Dictionary = flight_test.read_buttons(values.get("buttons", {}), ResetHold.is_held(values))
	if main.comfort.read_label_button(buttons):
		main.get_node("XRRig").toggle_labels()  # View only (ARC-3, #181); in every label setting (#1852).
	main.map.buttons = buttons
	destroyed.read_buttons(buttons)
	main.reset_hold.press(ResetHold.is_held(values) and not flight_test.takes_menu_hold())  # Skips the test.
	var held: bool = ShipHold.is_held(dev_menu, flight_test, session, destroyed) or main.hub.alpha() > 0.0  # Also while the mine fades in (#1396).
	var input: ShipInput = main.combat.slot_input(flight_test.held(main.scheme.map_values(main.mapping, values)), values, main.mapping, session, held)  # #1263.
	main.comfort.hand_input(input, session.current_ship().orientation, main.reset_hold.reset_due(), held)
	ViewPartTimes.lap(&"controls")


## Runs the simulation for one frame and moves the rig to the ship.
## A pending snap or reset gets a tick of its own: the frame is split where
## the next tick falls, so a hitch frame cannot fly it twice.
static func advance_frame(main: MainScene, delta_seconds: float) -> void:
	ViewPartTimes.begin()
	var comfort: ComfortWiring = main.comfort
	var hub: HubWiring = main.hub
	var dev_menu: DevMenuWiring = main.dev_menu
	var flight_test: FlightTestWiring = main.flight_test
	var destroyed: DestroyedWiring = main.destroyed
	main.reset_hold.advance(delta_seconds)
	var resuming: bool = main._resume_frame
	main._resume_frame = false
	var to_tick: float = (1.0 - main.session.interpolation_fraction) * ShipState.TICK_DT
	if comfort.one_tick_pending and not main.session.holds_still() and not hub.is_open() and delta_seconds > to_tick:
		main.session.advance(to_tick)
		end_one_tick_if_flown(main)
		# The session limits a resumed frame to one tick; the split must too.
		main.session.advance(0.0 if resuming else delta_seconds - to_tick)
		end_one_tick_if_flown(main)  # A later tick ends the snap's showing.
	else:
		main.session.advance(0.0 if hub.is_open() else delta_seconds)  # Nothing flies behind the hub (#1171).
		end_one_tick_if_flown(main)
	# A paused view holds still (CMF-8), shake included.
	comfort.advance_hit_shake(0.0 if main.session.holds_still() else delta_seconds)
	var held: bool = main.level_build_held  # A shaft confirm's level is built a frame after it, behind the dark (#1980).
	var asked: int = LevelChange.NONE if held else LevelChange.due(hub, destroyed, main.level_start, main.session, main.head_recentre, delta_seconds, main._xr_running)
	main.level_build_held = asked == LevelChange.CONFIRMED
	var change: int = LevelChange.to_build(held, asked)
	if held and main.level_build_hook.is_valid(): main.level_build_hook.call()
	if change != LevelChange.NONE: main.restart_level(change == LevelChange.LAUNCH)  # The hub's launch moved the run on.
	if main.fade_overlay != null: main.fade_overlay.set_alpha(LevelChange.fade_alpha(main.reset_hold, destroyed, dev_menu, hub, main.level_build_held))
	if main.fade_overlay != null: main.fade_overlay.draw_at(DevMenuLook.PLATE_PRIORITY - 1 if dev_menu.is_open() else FadeOverlay.RENDER_PRIORITY)  # A menu opened in the dark shows (#3198).
	# Read after a restart, which replaces the session.
	var session: LocalSession = main.session
	ViewPartTimes.lap(&"level_change")
	main.boost_haptics.follow(session, main.mapping, main._xr_running, ShipHold.is_held(dev_menu, flight_test, session, destroyed) or hub.is_open())  # #170, #1611.
	main.place_rig()
	ViewPartTimes.lap(&"place_rig")
	main.vignette.update(comfort, session, delta_seconds, main.get_node_or_null("XRRig"), hub.walk_motion())  # View only (ARC-3).
	ClimbViewPanel.update_on(comfort.cockpit_frame, comfort.preset, ClimbView.flown_lift(session.replay), ShipHold.is_held(dev_menu, flight_test, session, destroyed) or hub.is_open())  # View only (#1777).
	flight_test.update(delta_seconds, session.holds_still())
	main.break_prompt.update(delta_seconds, BreakPromptWiring.is_flying(session, flight_test, destroyed), main._xr_running)
	ViewPartTimes.lap(&"comfort_views")
	destroyed.watch.update(main, session, main.level_start.coop_flown, destroyed, main.combat.ships_view,
		RigViews.head_point(main.head_recentre), hub.is_open(), dev_menu.is_open(), delta_seconds)  # Before anything asks what is in view (#3198).
	main.combat.update(session, main.get_node_or_null("XRRig/Camera") as Node3D, main.status_panel, delta_seconds, hub.is_open(), main.level_start.run)
	ViewPartTimes.begin()  # `combat.update` laps its own parts.
	main.voice.update(session)
	main.remarks.update(session, RemarkWiring.level_text(main.level_start), dev_menu.where.place())  # View only (ARC-3).
	var cockpit: Transform3D = comfort.cockpit_frame.transform if comfort.cockpit_frame != null else RigViews.head_point(main.head_recentre)
	main.away.update(session, main.level_start.coop_flown, cockpit)
	CoopOutWiring.update_on(main.get_node("XRRig"), session, main.level_start.coop_flown, hub.is_open(), cockpit)  # Out before the team (#3000).
	main.get_node("XRRig").pickup_hint = main.pickup_hint.is_due(session.current_ship(), session.current_salvage())  # View only.
	ViewPartTimes.lap(&"voice_and_hints")
	main.map.update(session, delta_seconds, comfort.shared_click_hold(), comfort.number)  # Effects by preset (#1996).
	ViewPartTimes.lap(&"map")
	main.meltdown.update(session, main.status_panel)
	main.update_status_panel(delta_seconds)
	if dev_menu.is_open(): dev_menu.menu.cover_behind()  # Last: it hides what this frame wrote behind the menu (#3302).
	ViewPartTimes.lap(&"status_panel")


## Runs after every `session.advance`. The ticks' events reach the hit shake
## and the combat cues through `TickFeel` (#169, #618). A flown reset is followed by the
## fade back in and a recentre.
static func end_one_tick_if_flown(main: MainScene) -> void:
	ViewPartTimes.lap(&"session_copies")  # Without the ticks, the report's simulation part (`skip`, #2654).
	var session: LocalSession = main.session
	TickFeel.feed(session.frame_events(), session.current_ship(), session.own_ship, main.comfort.shaking,
		main.combat, main._xr_running)  # #618, #2697, #2698.
	if main.comfort.end_one_tick_if_flown(session.ticks_last_advance):
		main.reset_hold.reset_flown()
		main.head_recentre.request()
	ViewPartTimes.lap(&"tick_events")


## The display's own per-frame work: the refresh rate asked for and the foveation switches.
static func advance_display(main: MainScene, delta_seconds: float) -> void:
	ViewPartTimes.begin()
	main.refresh_rate.advance_frame()
	main.foveation.advance(delta_seconds)
	ViewPartTimes.lap(&"display_rate")
