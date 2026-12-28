class_name CombatWiring
extends RefCounted

## Joins the session's combat state to what the main scene shows (CMB-1,
## CMB-2, CMB-3, LGT-1, SLV-1): the projectiles, the robots (#228), the
## floating salvage (#287), the component heaps and trapped miners (#1034), the shield and hull bars, the hold row (#316), and
## the weapon row and the pickup and slot messages (#605) on the status panel.
##
## It sits beside `main.gd`, like `ComfortWiring`, because it reads the `net/`
## session, which `view/` may not depend on. It hands the view copies from
## `LocalSession` and never writes simulation state (MP-2).

## The bolts, under the world node once `attach` has run, null before.
var projectile_view: ProjectileView = null
## The robots, beside the bolts once `attach` has run, null before.
var robot_view: RobotView = null
## A bracket on every robot in view, the aim target's standing out (#2446).
var robot_brackets: RobotBrackets = null
## The floating parts, beside the robots once `attach` has run, null before.
var salvage_view: SalvageView = null
## The rings that show when a part is within reach (#600), beside the parts.
var salvage_ring: SalvageRing = null
## The component heaps (#1034), beside the parts once `attach` has run.
var component_view: ComponentView = null
## A bracket on every part, weapon and heap in view, as the robots have (#2448).
var pickup_brackets: PickupBrackets = null
## The trapped miners and their rescue rings (#1034), beside the heaps.
var miner_view: MinerView = null
## Co-op escape pods, their tows and the repair point (#2392).
var pod_view: CoopPodView = null
## The ships flown beside the local one, drawn with the ship look (#1354).
var ships_view: OtherShipsView = null
## Says on the hold row what was just picked up or slotted (#605).
var hold_messages: HoldMessages = HoldMessages.new()
## What the console's read-outs say for a moment: hold, pickups, miners (#1597).
var console_cues: ConsoleCues = ConsoleCues.new()
## The cues, reverb, robot voices and music (#1290, #1291, #1363, #1303).
var sound: CombatSound = CombatSound.new()
## The hit cue on every preset (#618): which side and bar flash. Null when its
## file was rejected; the pulses still go.
var hit_flash: HitFlash = load_hit_flash(HitFlash.DEFAULT_FILE)
## The hit and pickup pulses; the hands are found by `attach`.
var hit_haptics: HitHaptics = HitHaptics.load_shipped()
## The edge strips under the rig's camera, once `attach` found one.
var hit_overlay: HitFlashOverlay = null
## The primaries' ring and the secondaries' sight (#3157), beside the bolts once `attach` has run.
var sights: CombatSights = CombatSights.new()
var aim_reticle: AimReticle:
	get: return sights.aim_reticle
## The console's comparison of a nearby dropped gun with the fitted one (#1919).
var drop_compare: DropCompare = DropCompare.new()
## The slot popup's input step (#1263): the stick chooses while it is open.
var slot_popup_input: SlotPopupInput = SlotPopupInput.from_look(SlotPopupLook.load_file())
## The popup above the choosing hand's stick, once `attach` found the hands.
var slot_popup: SlotPopup = null
var _world: Node3D = null


## Puts the projectile, robot and salvage views under `world`, the node whose space is
## the simulation's: both are drawn at the simulated positions as they are.
## The hit cue finds the rig's hands and camera under `world`, as the main
## scene names them. Calling it again adds nothing.
func attach(world: Node3D) -> void:
	if projectile_view != null:
		return
	hit_haptics.left_controller = world.get_node_or_null("XRRig/LeftHand") as XRController3D
	hit_haptics.right_controller = world.get_node_or_null("XRRig/RightHand") as XRController3D
	var camera: Node3D = world.get_node_or_null("XRRig/Camera") as Node3D
	if camera != null and hit_flash != null:
		hit_overlay = HitFlashOverlay.new(hit_flash)
		camera.add_child(hit_overlay)
	sound.attach(world)
	projectile_view = ProjectileView.new()
	world.add_child(projectile_view)
	robot_view = RobotView.new()
	world.add_child(robot_view)
	robot_brackets = RobotBrackets.new()
	world.add_child(robot_brackets)
	salvage_view = SalvageView.new()
	world.add_child(salvage_view)
	salvage_ring = SalvageRing.new()
	world.add_child(salvage_ring)
	component_view = ComponentView.new()
	world.add_child(component_view)
	pickup_brackets = PickupBrackets.new()
	world.add_child(pickup_brackets)
	miner_view = MinerView.new()
	world.add_child(miner_view)
	pod_view = CoopPodView.new()
	world.add_child(pod_view)
	ships_view = OtherShipsView.new()
	world.add_child(ships_view)
	sights.attach(world)
	_world = world
	_place_slot_popup("right")


## Shows this frame's projectiles, robots and salvage, blended by the session's interpolation
## fraction like the rig. The bolts nearest `camera` get the lights (#187).
## The console's instruments show the ship's gauges (#1461), and its read-outs
## the slots, the hold, the tally and the countdown (#1462), and a nearby
## dropped gun against the fitted one (#1919). `panel`, if given,
## shows them too (#1216), and the weapon slots and the part in its
## hold, and what just happened to the hold. The hit flashes run by `delta`.
## The aim reticle shows along the ship's gun direction on every preset (#1211)
## and the secondaries' sight along its nose (#3157); look-aim reaches it only through that simulated direction (#1239).
## The music follows the session, or the hub while `hub_open` (#1303). The
## panel's tally counts this level's pickups and rescues, and `run`'s bank (#1356).
func update(session: LocalSession, camera: Node3D, panel: StatusPanel = null, delta: float = 0.0,
		hub_open: bool = false, run: RunWiring = null) -> void:
	ViewPartTimes.begin()
	show_hit_flash(delta)
	sound.update_music(session, hub_open, delta)
	ViewPartTimes.lap(&"hit_flash_and_music")
	if slot_popup != null:
		slot_popup.show_open(slot_popup_input.is_open, camera, slot_popup_input.for_secondary)
	var ship: ShipState = session.current_ship()
	# The one snapshot of the gauges this frame (#1216), for the panel and the
	# console's instruments under the rig's frame (#1461); the reactor is a copy.
	var gauges: ShipGauges = ShipGauges.take(ship, SessionSnapshots.reactor(session.sim.reactor))
	var frame: Node3D = MapPlacement.cockpit_frame(camera.get_parent() if camera != null else null)
	ConsoleGauges.feed(frame, gauges, delta)
	CanopyBars.feed(frame, gauges)  # The same snapshot beside the aim point (#2449).
	if panel != null:
		panel.show_gauges(gauges)
		if hit_flash != null:
			panel.flash_bar(false, hit_flash.bar_color, hit_flash.bar_amount(HitFlash.SHIELD))
			panel.flash_bar(true, hit_flash.bar_color, hit_flash.bar_amount(HitFlash.HULL))
		panel.show_hold(held_part(ship), SlotPopupInput.held_secondary(ship, session.sim))
		panel.show_weapons(weapon_names(ship))
		var message: String = hold_messages.update(ship.hold, ship.primary_ids, session.sim.get_instance_id(),
			ship.secondary.ids)
		var in_run: bool = run != null and run.state != null
		panel.tally_row.advance(delta)
		# A rise is cued on the console's Carried or Miners line, never on the hold's (#1597).
		panel.tally_row.show_counts(session.sim.collected.duplicate(),
			RunLevelEnd.rescued_in(session.sim), run.state.banked.duplicate() if in_run else {}, in_run)
		panel.show_hold_message(message)
		console_cues.take(hold_messages, panel.tally_row.tally, delta)
	ViewPartTimes.lap(&"cockpit_gauges")
	var readout_values: ConsoleReadoutValues = ConsoleReadoutValues.take(ship, panel, gauges, console_cues,
		session.sim.alarm)  # Read only: the Alarm read-out's step (#2540).
	ConsoleReadouts.feed(frame, readout_values)
	CanopyWeapons.feed(frame, readout_values)  # The same snapshot beside the aim point (#2450).
	# Read only (#1919); a new session starts it over (#2234).
	drop_compare.update(ship, session.current_salvage(), session.sim.part, session.sim.tick, session.sim.get_instance_id())
	DropCompareView.feed(frame, drop_compare, _world)  # The gun it means is ringed (#2547).
	ViewPartTimes.lap(&"cockpit_readouts")
	if projectile_view == null:
		return
	camera = WatchEye.instead_of(camera)  # The mine as a watched picture needs it (#3196).
	robot_view.view_cone = ViewCone.of_camera(NodePoints.transform_in(robot_view, camera)) if camera != null else null  # #2237.
	projectile_view.view_cone = ViewCone.of_camera(NodePoints.transform_in(projectile_view, camera)) if camera != null else null  # #2411.
	if camera != null:
		projectile_view.set_viewer(NodePoints.point_in(projectile_view, camera))
		# Blasts keep clear of the eye (#1309); the burst node is the robot view's own.
		var bursts: RobotBursts = robot_view.get_node_or_null(RobotBursts.NODE_NAME) as RobotBursts
		if bursts != null:
			bursts.set_viewer(NodePoints.point_in(bursts, camera))
	# The eye sits at the ship's centre, so the muzzles hang off this frame's pose.
	var pose: Transform3D = ComfortWiring.interpolated_pose(session.previous_ship(),
		session.current_ship(), session.interpolation_fraction)
	# What lies in a box the level does not draw is not drawn either (#1382).
	var boxes: VisibleBoxes = VisibleBoxes.of_world(_world)
	projectile_view.boxes = boxes
	robot_view.boxes = boxes
	salvage_view.boxes = boxes
	salvage_ring.boxes = boxes
	component_view.boxes = boxes
	miner_view.boxes = boxes
	# Read only: the weapons tell each bolt's look, the rest where it ended (#1309).
	# Every ship by its number, so each bolt starts at its own ship's guns (#2402).
	var shooters: ShotShips = ShotShips.of(session, pose)
	projectile_view.set_scene(shooters.ships, session.previous_robots(), session.sim.walls)
	projectile_view.friendly_fire = session.sim.rules.friendly_fire != null
	projectile_view.show_projectiles(session.current_projectiles(), session.interpolation_fraction,
		shooters.poses)
	ViewPartTimes.lap(&"projectiles")
	sights.feed(session, pose)
	ViewPartTimes.lap(&"aim_reticle")
	robot_view.show_robots(session.previous_robots(), session.current_robots(),
		session.interpolation_fraction)
	ViewPartTimes.lap(&"robot_views")
	RobotBrackets.feed(robot_brackets, robot_view, session.current_robots(), aim_reticle.target_index, camera)
	ViewPartTimes.lap(&"robot_brackets")
	salvage_view.show_salvage(session.previous_salvage(), session.current_salvage(),
		session.interpolation_fraction)
	# The rules are fixed before the first tick; reading them writes nothing.
	salvage_ring.show_rings(session.previous_salvage(), session.current_salvage(),
		session.interpolation_fraction, session.current_ship(), session.sim.salvage_rules)
	ViewPartTimes.lap(&"salvage")
	# Heaps and miners do not move; the views read the sim's lists and write nothing.
	# Hosted co-op draws each other pilot's helmet, headlight and held map (#2306).
	var heads: Array[Vector3] = []
	var maps: Array[bool] = []
	var dropped: Array[bool] = []
	var away: Array[bool] = []
	if session.hosted != null:
		heads = session.hosted.others.heads()
		maps = session.hosted.others.maps()
		dropped = session.hosted.others.dropped()  # Reconnecting over a dropped pilot (#2393).
		away = session.hosted.others.away()  # Headset off (#2394).
	ships_view.crew = session.hosted != null
	ships_view.show_ships(session.previous_others(), session.current_others(), session.interpolation_fraction, heads, maps,
		dropped, away)
	ViewPartTimes.lap(&"ships")
	component_view.show_heaps(session.sim, delta, NodePoints.point_in(component_view, camera) if camera != null else Vector3.INF)
	PickupBrackets.feed(pickup_brackets, salvage_view, session.current_salvage(), component_view,
		ComponentView.heaps_of(session.sim), camera)
	ViewPartTimes.lap(&"components")
	miner_view.show_miners(session.sim.rescue, session.current_ship(), session.sim.walls, delta)
	# In co-op the agreed game says which pods there are, the drawn ships where a towed one is (#3023).
	pod_view.show_pods(session.hosted.client.sim if session.hosted != null else session.sim, session.own_ship, delta,
		shooters.poses)
	ViewPartTimes.lap(&"miners_and_pods")
	sound.feed(session)
	ViewPartTimes.lap(&"sound")


## Takes in the events of one session advance and `ship`, the local ship
## after it, a session copy (#618), whose index is `own_ship` (#2698): `CombatHitCues` flashes and pulses for
## them. Taken heaps and rescued miners show (#1375). Each alarm chime's
## meaning shows on the console's Alarm read-out (#2540).
## Call it after every advance, so a frame split for a snap loses no event.
func feed_events(events: Array[SimEvent], ship: ShipState, own_ship: int, xr_running: bool) -> void:
	console_cues.hear(events)
	if component_view != null:
		component_view.feed(events, own_ship)
		miner_view.feed(events, own_ship)
	CombatHitCues.feed(events, ship, own_ship, xr_running, hit_flash, hit_haptics)


## The slot popup's step on one frame's mapped `input` (#1263): `values` are
## the raw controller values the stick is read from, `held` is `ShipHold`'s
## answer. The choice reaches the core only in the returned input (ARC-3).
func slot_input(input: ShipInput, values: Dictionary, mapping: ThumbstickMapping,
		session: LocalSession, held: bool) -> ShipInput:
	var hand: String = SlotPopupInput.stick_hand(mapping)
	if slot_popup != null and slot_popup.hand != hand:
		_place_slot_popup(hand)
	var stick: Variant = values.get(hand + "_stick", Vector2.ZERO)
	var ended: bool = session.sim.outcome() != ExitRule.Outcome.RUNNING
	return slot_popup_input.filter(input, stick if stick is Vector2 else Vector2.ZERO, session.current_ship(),
		session.sim.tick, held, ended, SlotPopupInput.held_secondary(session.current_ship(), session.sim))


## Puts the popup under `hand`'s controller, above its stick; nothing without one.
func _place_slot_popup(hand: String) -> void:
	var controller: Node3D = _world.get_node_or_null(
		"XRRig/LeftHand" if hand == "left" else "XRRig/RightHand") as Node3D
	if controller == null:
		return
	if slot_popup == null:
		slot_popup = SlotPopup.new()
	elif slot_popup.get_parent() != null:
		slot_popup.get_parent().remove_child(slot_popup)
	controller.add_child(slot_popup)
	slot_popup.place(ControllerAnchors.load_file(), hand)


## Runs the hit flash by `delta` and shows its edge on the overlay.
func show_hit_flash(delta: float) -> void:
	if hit_flash == null:
		return
	hit_flash.advance(delta)
	if hit_overlay != null:
		hit_overlay.show_flash(hit_flash.side, hit_flash.edge_opacity(), hit_flash.edge_color)


## The hit-flash file at `path`; a rejected one is printed and gives null, so nothing flashes.
static func load_hit_flash(path: String) -> HitFlash:
	var flash: HitFlash = HitFlash.load_file(path)
	if flash.error != "":
		print("Meltdown: hit flash off: %s" % flash.error)
		return null
	return flash


## The part `ship`, a session copy, would slot next (`CombatReadouts`).
static func held_part(ship: ShipState) -> String:
	return CombatReadouts.held_part(ship)


## The weapon name in each of `ship`'s primary slots (`CombatReadouts`, #1210).
static func weapon_names(ship: ShipState) -> Array[String]:
	return CombatReadouts.weapon_names(ship)


## How far a shot from `ship`'s longest-reaching primary flies (`CombatReadouts`).
static func weapon_range(ship: ShipState) -> float:
	return CombatReadouts.weapon_range(ship)
