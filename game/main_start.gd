class_name MainStart
extends RefCounted

## The main scene's start-up wiring, moved whole out of `main.gd`'s `_ready` (#2490) to keep the
## scene script under 200 lines. It joins the wirings `MainScene` owns to the rig in the order
## they depend on each other; it reads devices and launch arguments and never writes simulation
## state (MP-2, ARC-3). The dedicated server returns before this runs.


## What `_ready` starts between the device and the menus: `main` has started its device and
## then attaches the dev menu, the checklist and the acceptance runner itself.
static func wire(main: MainScene) -> void:
	var args: PackedStringArray = OS.get_cmdline_args() + OS.get_cmdline_user_args()
	main.set_comfort_preset(ComfortSwitch.number_from_launch(args))  # --comfort=custom too (#806).
	main._smoke_probe = XrSmokeProbe.new(XrSmokeProbe.frames_from_args(OS.get_cmdline_user_args()))
	var rig: Node3D = main.get_node("XRRig") as Node3D  # `$XRRig` in `main.gd` before #2490.
	rig.mapping = main.mapping  # One mapping: a remap or left-handed mode reaches the labels (#110).
	main.scheme.attach_models(rig)  # The gripped stick and throttle in the hands (#789).
	main.boost_haptics.left_controller = main.get_node_or_null("XRRig/LeftHand") as XRController3D
	main.boost_haptics.right_controller = main.get_node_or_null("XRRig/RightHand") as XRController3D
	main.controllers = ControllerSampler.for_controllers(
		main.boost_haptics.left_controller, main.boost_haptics.right_controller)
	var opens_hub: bool = StartChoice.opens_hub(main)  # A normal start opens the hub on a new run (#1171).
	main.destroyed.escape.run = main.level_start.choose(StartChoice.source(opens_hub, LevelSwitch.requested_path()))  # #291, #989.
	if not main.use_level(main.level_start.source): main.level_start.source = ""  # The tunnel flies; the panel says so (#747).
	main.place_tunnel()
	main.attach_cockpit_frame()
	main.attach_fade_overlay()
	main.attach_status_panel()
	main.flight_test.attach(main, main.comfort, main.level_start.source, rig)  # After the panel it sits above.
	main.combat.attach(main)  # Main's space is the simulation's; the tunnel is offset.
	main.voice.attach(main, null, rig.get_node_or_null("Camera") as Node3D)  # Voices play where `combat` draws the other ships.
	main.voice.at_base.hub = main.hub  # At the base he talks with his lobby (#3299).
	main.dev_menu.voice = main.voice  # The menu mutes a teammate (#3111).
	main.remarks.attach(rig, main.build_info.commit)  # Its own microphone player, beside the talk one.
	main.remarks.clock = func() -> float: return float(main.comfort.clock.call())  # The map click's clock: one press, one timing.
	main.remarks.still.mapping = main.mapping  # Its dead zone says when a stick is let go (#3154).
	main.dev_menu.remarks_of = func() -> RemarkStore: return main.remarks.store  # The Remarks page deletes these (#2831).
	main.away.attach(rig)
	main.map.attach(rig, main.mapping, main.level_start.crew_totals_for)  # A Surveyor reveals the level (#1393).
	main.meltdown.attach(main, main.session, main.map.route_wiring)  # One route search for map and arrow (#695).
	main.destroyed.attach(rig, main.boost_haptics.left_controller, main.boost_haptics.right_controller, main.level_start)  # #1376.
	main.hub.attach(rig, HubWalking.new(main.comfort, main.mapping))  # The walk turns as the preset does (#1774).
	main.hub.microphone = main.voice.permission  # The Co-op station says whether it is allowed (#3271).
	if opens_hub: StartChoice.open_hub(main.hub, main.level_start, main.destroyed)  # After `destroyed` and the hub attach.
	main.place_rig()
	InstallerProbe.run_if_requested()  # Debug builds, only when asked (#130).
	main.update.attach(main, main.status_panel, main.build_info)
	main.break_prompt.attach(rig, main.comfort, main.update)  # Takes the menu tap while it shows.
