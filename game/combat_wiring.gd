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
## The floating parts, beside the robots once `attach` has run, null before.
var salvage_view: SalvageView = null
## The rings that show when a part is within reach (#600), beside the parts.
var salvage_ring: SalvageRing = null
## The component heaps (#1034), beside the parts once `attach` has run.
var component_view: ComponentView = null
## The trapped miners and their rescue rings (#1034), beside the heaps.
var miner_view: MinerView = null
## The ships flown beside the local one, drawn with the ship look (#1354).
var ships_view: OtherShipsView = null
## Says on the hold row what was just picked up or slotted (#605).
var hold_messages: HoldMessages = HoldMessages.new()
## What the console's read-outs say for a moment: hold, pickups, miners (#1597).
var console_cues: ConsoleCues = ConsoleCues.new()
## The positional sound cues (#1290), beside the bolts once `attach` has run.
var sound_cues: SoundCues = null
## The reverb of the room the ship is in (#1291), on the bus the cues play on.
var room_reverb: RoomReverb = null
## The robots' looping voices (#1363), beside the cues once `attach` has run.
var robot_voices: RobotVoices = null
## The adaptive music (#1303), beside the cues once `attach` has run.
var music: MusicWiring = MusicWiring.new()
var _sound_sim: Sim = null
## The hit cue on every preset (#618): which side and bar flash. Null when its
## file was rejected; the pulses still go.
var hit_flash: HitFlash = load_hit_flash(HitFlash.DEFAULT_FILE)
## The hit and pickup pulses; the hands are found by `attach`.
var hit_haptics: HitHaptics = HitHaptics.load_shipped()
## The edge strips under the rig's camera, once `attach` found one.
var hit_overlay: HitFlashOverlay = null
## Where the guns point, on every preset (#923, #1211), beside the bolts once `attach` has run.
var aim_reticle: AimReticle = null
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
	room_reverb = RoomReverb.new()
	room_reverb.ensure_bus()
	world.add_child(room_reverb)
	sound_cues = SoundCues.new()
	world.add_child(sound_cues)
	robot_voices = RobotVoices.new()
	robot_voices.ensure_bus()
	world.add_child(robot_voices)
	music.attach(world)
	projectile_view = ProjectileView.new()
	world.add_child(projectile_view)
	robot_view = RobotView.new()
	world.add_child(robot_view)
	salvage_view = SalvageView.new()
	world.add_child(salvage_view)
	salvage_ring = SalvageRing.new()
	world.add_child(salvage_ring)
	component_view = ComponentView.new()
	world.add_child(component_view)
	miner_view = MinerView.new()
	world.add_child(miner_view)
	ships_view = OtherShipsView.new()
	world.add_child(ships_view)
	aim_reticle = AimReticle.new()
	world.add_child(aim_reticle)
	_world = world
	_place_slot_popup("right")


## Shows this frame's projectiles, robots and salvage, blended by the session's interpolation
## fraction like the rig. The bolts nearest `camera` get the lights (#187).
## The console's instruments show the ship's gauges (#1461), and its read-outs
## the slots, the hold, the tally and the countdown (#1462). `panel`, if given,
## shows them too (#1216), and the weapon slots and the part in its
## hold, and what just happened to the hold. The hit flashes run by `delta`.
## The aim reticle shows along the ship's gun direction on every preset
## (#1211); look-aim reaches it only through that simulated direction (#1239).
## The music follows the session, or the hub while `hub_open` (#1303). The
## panel's tally counts this level's pickups and rescues, and `run`'s bank (#1356).
func update(session: LocalSession, camera: Node3D, panel: StatusPanel = null, delta: float = 0.0,
		hub_open: bool = false, run: RunWiring = null) -> void:
	show_hit_flash(delta)
	music.update(session, hub_open, delta)
	if slot_popup != null:
		slot_popup.show_open(slot_popup_input.is_open, camera, slot_popup_input.for_secondary)
	var ship: ShipState = session.current_ship()
	# The one snapshot of the gauges this frame (#1216), for the panel and the
	# console's instruments under the rig's frame (#1461); the reactor is a copy.
	var gauges: ShipGauges = ShipGauges.take(ship, SessionSnapshots.reactor(session.sim.reactor))
	var frame: Node3D = MapPlacement.cockpit_frame(camera.get_parent() if camera != null else null)
	ConsoleGauges.feed(frame, gauges, delta)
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
			RunWiring.rescued_in(session.sim), run.state.banked.duplicate() if in_run else {}, in_run)
		panel.show_hold_message(message)
		console_cues.take(hold_messages, panel.tally_row.tally, delta)
	ConsoleReadouts.feed(frame, ConsoleReadoutValues.take(ship, panel, gauges, console_cues))
	if projectile_view == null:
		return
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
	projectile_view.set_scene([session.current_ship()] as Array[ShipState], session.previous_robots(),
		session.sim.walls)
	projectile_view.show_projectiles(session.current_projectiles(), session.interpolation_fraction,
		[pose] as Array[Transform3D])
	aim_reticle.show_aim(pose, session.current_ship().gun_direction, session.current_robots(),
		weapon_range(session.current_ship()))
	robot_view.show_robots(session.previous_robots(), session.current_robots(),
		session.interpolation_fraction)
	salvage_view.show_salvage(session.previous_salvage(), session.current_salvage(),
		session.interpolation_fraction)
	# The rules are fixed before the first tick; reading them writes nothing.
	salvage_ring.show_rings(session.previous_salvage(), session.current_salvage(),
		session.interpolation_fraction, session.current_ship(), session.sim.salvage_rules)
	# Heaps and miners do not move; the views read the sim's lists and write nothing.
	ships_view.show_ships(session.previous_others(), session.current_others(), session.interpolation_fraction)
	component_view.show_heaps(session.sim, delta, NodePoints.point_in(component_view, camera) if camera != null else Vector3.INF)
	miner_view.show_miners(session.sim.rescue, session.current_ship(), session.sim.walls, delta)
	feed_sound(session)


## Plays the cues of the session's last advance (#1290). A new simulation is a
## new level, so the old one's bolts are forgotten rather than heard ending,
## and its first room's reverb is heard at once (#1291). The robots' voices
## follow the robots after the advance (#1363), and stop with the old level.
func feed_sound(session: LocalSession) -> void:
	if sound_cues == null:
		return
	if session.sim != _sound_sim:
		sound_cues.reset()
		room_reverb.reset()
		robot_voices.reset()
		_sound_sim = session.sim
	room_reverb.follow(session.sim.walls, session.current_ship().position, session.sim.tick)
	sound_cues.feed(session.frame_events(), session.current_projectiles(),
		[session.current_ship()] as Array[ShipState])
	robot_voices.follow(session.current_robots(), session.current_ship().position, session.sim.walls)


## Takes in the events of one session advance and `ship`, the local ship (0)
## after it, a session copy (#618). Every shot that hit it starts the flash on
## its side and pulses that side's hand; every part it picked up pulses both.
## The strongest wall impact of the advance pulses the hand on that wall's side
## (#828), so a corner hit reported twice is still one pulse. Taken heaps and rescued miners show (#1375).
## Call it after every advance, so a frame split for a snap loses no event.
func feed_events(events: Array[SimEvent], ship: ShipState, xr_running: bool) -> void:
	if component_view != null:
		component_view.feed(events)
		miner_view.feed(events)
	if hit_flash != null:
		for side: String in hit_flash.feed(events, 0, ship.orientation, ship.shield, ship.hull):
			hit_haptics.hit(side, xr_running)
	else:
		for event: SimEvent in events:
			if event.ship == 0 and event.kind == SimEvent.Kind.SHIP_HIT:
				hit_haptics.hit(HitFlash.side_for(event.vector, ship.orientation), xr_running)
	for event: SimEvent in events:
		if event.ship == 0 and event.kind == SimEvent.Kind.SALVAGE_COLLECTED:
			hit_haptics.pickup(xr_running)
	var strongest: SimEvent = null
	for event: SimEvent in events:
		if event.ship == 0 and event.kind == SimEvent.Kind.WALL_IMPACT \
				and (strongest == null or event.magnitude > strongest.magnitude):
			strongest = event
	if strongest != null:
		# The normal points back into the tunnel, as a shot from the wall would fly.
		hit_haptics.wall(HitFlash.side_for(strongest.vector, ship.orientation),
			strongest.magnitude, xr_running)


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


## The part `ship`, a session copy, would slot next: its hold's first id, or "".
static func held_part(ship: ShipState) -> String:
	return ship.hold[0] if not ship.hold.is_empty() else ""


## The name of the weapon in each of `ship`'s primary slots, "" for an empty
## slot (#1210): the `name` from the weapon's data file, or its part id made
## readable ("needle_gun" as "Needle Gun") for a file that names none, never
## blank for a filled slot.
static func weapon_names(ship: ShipState) -> Array[String]:
	var names: Array[String] = []
	for slot: int in ship.primary_slots.size():
		var weapon: WeaponDef = ship.primary_slots[slot]
		var id: String = ship.primary_ids[slot] if slot < ship.primary_ids.size() else ""
		if weapon == null:
			names.append("")
		elif not weapon.name.is_empty():
			names.append(weapon.name)
		else:
			names.append(id.capitalize() if not id.is_empty() else "Weapon")
	return names


## How far, in metres, a shot from `ship`'s longest-reaching primary flies (0 with
## both slots empty): both fire together (#1261), so the reticle reaches the furthest.
static func weapon_range(ship: ShipState) -> float:
	var weapon: WeaponDef = ship.aim_primary()
	if weapon == null:
		return 0.0
	return weapon.projectile_speed * weapon.lifetime
