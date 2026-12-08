extends RefCounted

## Left-handed mode where pointing selects (#1496, PLT-5, CRW-2, ARC-3, ARC-4,
## MP-2): the home base, the shaft choice, the end screens and the open menu
## read the pointing hand's stick, lower button and aim, which is the left
## hand's (left stick, X) in left-handed mode and the right hand's (right
## stick, A) otherwise; the other hand's twin does nothing there; and the menu
## tap and the reset hold stay on the left menu button in both modes.

const Menu := preload("res://tests/test_dev_menu_wiring.gd")
const Stations := preload("res://tests/test_hub_stations.gd")
const HubMain := preload("res://tests/test_hub_wiring.gd")
const RIG_SCENE: String = "res://xr/xr_rig.tscn"
const RUN_SEED: int = 12345
const PINNED_OFFER: Array[String] = ["crawl", "steady", "deep"]
const HANDS: Array[String] = [AimHand.RIGHT, AimHand.LEFT]
const DOWN: Vector2 = Vector2(0.0, -1.0)


static func _other(hand: String) -> String:
	return AimHand.LEFT if hand == AimHand.RIGHT else AimHand.RIGHT


static func _mapping(hand: String) -> ThumbstickMapping:
	var mapping: ThumbstickMapping = ThumbstickMapping.new()
	mapping.left_handed = hand == AimHand.LEFT
	return mapping


static func _rig(hand: String) -> Node3D:
	var rig: Node3D = (load(RIG_SCENE) as PackedScene).instantiate() as Node3D
	rig.set("mapping", _mapping(hand))
	return rig


## Idle values with `hand`'s stick at `stick` and, with `confirm`, its lower button down.
static func _values(hand: String, stick: Vector2 = Vector2.ZERO, confirm: bool = false) -> Dictionary:
	var values: Dictionary = ControllerSampler.idle_values()
	values[hand + "_stick"] = stick
	values["buttons"] = {hand + "_button_lower": true} if confirm else {}
	return values


static func _aim(from: Vector3, target: Vector3) -> Transform3D:
	return Transform3D.IDENTITY.looking_at(target - from, Vector3.UP).translated(from)


func test_the_helper_names_the_pointing_hands_stick_and_confirm() -> String:
	if AimHand.hand_for(null) != AimHand.RIGHT or AimHand.hand_for(_mapping(AimHand.RIGHT)) != AimHand.RIGHT \
			or AimHand.hand_for(_mapping(AimHand.LEFT)) != AimHand.LEFT:
		return "the pointing hand does not follow the mapping's hand mode"
	if AimHand.stick_name(AimHand.RIGHT) != "right_stick" or AimHand.stick_name(AimHand.LEFT) != "left_stick":
		return "sticks %s / %s" % [AimHand.stick_name(AimHand.RIGHT), AimHand.stick_name(AimHand.LEFT)]
	if AimHand.confirm_button(AimHand.RIGHT) != "right_button_lower" \
			or AimHand.confirm_button(AimHand.LEFT) != "left_button_lower":
		return "confirm is not A right-handed and X left-handed"
	if AimHand.confirm_button(AimHand.RIGHT) != DestroyedWiring.RESTART_BUTTON:
		return "right-handed, confirm is no longer the restart button"
	for name: String in [AimHand.stick_name(AimHand.LEFT), AimHand.stick_name(AimHand.RIGHT)]:
		if not ControllerSampler.idle_values().has(name):
			return "%s is not a sampled value" % name
	for hand: String in HANDS:
		if not ThumbstickMapping.BUTTONS.has(AimHand.confirm_button(hand)):
			return "%s is not a sampled button" % AimHand.confirm_button(hand)
		var values: Dictionary = _values(hand, Vector2(0.3, -0.8), true)
		if AimHand.stick_in(values, hand) != Vector2(0.3, -0.8) or not AimHand.confirm_held(values, hand):
			return "the %s hand's own stick and button are not read" % hand
		if AimHand.stick_in(values, _other(hand)) != Vector2.ZERO or AimHand.confirm_held(values, _other(hand)):
			return "the %s hand's stick or button reads as the other hand's" % hand
	if AimHand.stick_in({}, AimHand.LEFT) != Vector2.ZERO or AimHand.confirm_held({}, AimHand.LEFT):
		return "empty values read as pressed"
	return ""


func test_the_menu_actions_come_from_the_pointing_hand_only() -> String:
	var pushes: Dictionary = {DevMenuModel.UP: Vector2(0.0, 1.0), DevMenuModel.DOWN: DOWN,
		DevMenuModel.LEFT: Vector2(-1.0, 0.0), DevMenuModel.RIGHT: Vector2(1.0, 0.0)}
	for hand: String in HANDS:
		for action: String in pushes:
			if not bool(DevMenuWiring.actions(_values(hand, pushes[action]), hand)[action]):
				return "%s hand: its stick does not give %s" % [hand, action]
			if bool(DevMenuWiring.actions(_values(_other(hand), pushes[action]), hand)[action]):
				return "%s hand: the other stick gives %s" % [hand, action]
		if not bool(DevMenuWiring.actions(_values(hand, Vector2.ZERO, true), hand)[DevMenuModel.CONFIRM]):
			return "%s hand: its lower button does not confirm" % hand
		if bool(DevMenuWiring.actions(_values(_other(hand), Vector2.ZERO, true), hand)[DevMenuModel.CONFIRM]):
			return "%s hand: the other hand's lower button confirms" % hand
		# The seed steps are not the pointing hand's: B and Y in both modes, and the other trigger (#1538).
		var seeds: Dictionary = ControllerSampler.idle_values()
		seeds["buttons"] = {"right_button_upper": true}
		seeds[_other(hand) + "_trigger"] = 1.0
		var held: Dictionary = DevMenuWiring.actions(seeds, hand)
		if not bool(held[DevMenuModel.SEED_UP]) or bool(held[DevMenuModel.SEED_DOWN]) \
				or bool(held[DevMenuModel.SEED_DOWN_FAR]) or not bool(held[DevMenuModel.SEED_UP_FAR]):
			return "%s hand: the seed steps moved: %s" % [hand, held]
		for action: String in DevMenuModel.ACTIONS:
			if not held.has(action):
				return "%s hand: action %s is missing" % [hand, action]
	if DevMenuWiring.actions(_values(AimHand.RIGHT, DOWN, true)) \
			!= DevMenuWiring.actions(_values(AimHand.RIGHT, DOWN, true), AimHand.RIGHT):
		return "with no hand named the actions are not the right hand's"
	return ""


## A menu wiring over `mapping`, with no rig, as `test_dev_menu_wiring.gd` builds one.
static func _menu(mapping: ThumbstickMapping, restarts: Array[String]) -> DevMenuWiring:
	var level_start: LevelStart = LevelStart.new()
	level_start.source = "seed:5"
	var wiring: DevMenuWiring = DevMenuWiring.new(null, mapping)
	var restart: Callable = func() -> void: restarts.append(level_start.source)
	var levels: Array[String] = ["res://data/levels/g2_level.json"]
	wiring.attach(null, null, level_start, restart, null, null, DevMenu.new(DevMenuSpec.load_file(), levels))
	return wiring


func test_the_open_menu_steps_and_confirms_with_the_pointing_hand() -> String:
	var problem: String = ""
	for hand: String in HANDS:
		var restarts: Array[String] = []
		var wiring: DevMenuWiring = _menu(_mapping(hand), restarts)
		problem = _check_menu(wiring, hand)
		Menu.done(wiring)
		if problem != "":
			return "%s hand: %s" % [hand, problem]
	return ""


static func _check_menu(wiring: DevMenuWiring, hand: String) -> String:
	if ResetHold.BUTTON != "left_menu":
		return "the reset and tap button is %s" % ResetHold.BUTTON
	Menu.tap(wiring, 1.0)  # The left menu button, in both modes (records 0004, 0009).
	if not wiring.is_open():
		return "a tap of the left menu button did not open the menu"
	var model: DevMenuModel = wiring.menu.model
	var first: int = model.selected
	Menu.press(wiring, _values(_other(hand), DOWN), 2.0)
	if model.selected != first:
		return "the other hand's stick stepped the menu"
	Menu.press(wiring, _values(hand, DOWN), 3.0)
	if model.selected == first:
		return "the pointing hand's stick did not step the menu"
	# Onto Close through the model alone, so only the confirm goes through the wiring.
	if not DevMenuWalk.select(model, DevMenuSpec.KIND_CLOSE, func(action: String) -> void:
			model.press({action: true})
			model.press({})):
		return "the menu has no Close entry to walk to"
	Menu.press(wiring, _values(_other(hand), Vector2.ZERO, true), 4.0)
	if not wiring.is_open():
		return "the other hand's lower button confirmed Close"
	Menu.press(wiring, _values(hand, Vector2.ZERO, true), 5.0)
	if wiring.is_open():
		return "the pointing hand's lower button did not confirm Close"
	var held: Dictionary = Menu.pad_values({ResetHold.BUTTON: true})
	if not ResetHold.is_held(wiring.read(held, 6.0)):
		return "the held left menu button no longer reaches the reset"
	return ""


static func _shaft_frame(choice: ShaftChoiceWiring, run: RunWiring, values: Dictionary) -> bool:
	choice.read(values)
	return choice.update(run, false, Transform3D.IDENTITY, false)


func test_the_shaft_choice_is_stepped_pointed_and_confirmed_by_the_pointing_hand() -> String:
	var problem: String = ""
	for hand: String in HANDS:
		var rig: Node3D = _rig(hand)
		problem = _check_shaft_choice(rig, hand)
		rig.free()
		if problem != "":
			return "%s hand: %s" % [hand, problem]
	return ""


static func _check_shaft_choice(rig: Node3D, hand: String) -> String:
	var run: RunWiring = RunWiring.new(RUN_SEED, null, func() -> int: return 77)
	var choice: ShaftChoiceWiring = ShaftChoiceWiring.new()
	choice.attach(rig)
	choice.dig = null  # Drives the panel alone, without the dig before it (#1959, test_dig_scene.gd).
	if not choice.open(run, {}) or choice.model.kinds != PINNED_OFFER:
		return "the panel did not open on the pinned offer"
	_shaft_frame(choice, run, _values(hand))
	if _shaft_frame(choice, run, _values(_other(hand), DOWN)) or choice.model.highlight != 0:
		return "the other hand's stick moved the highlight"
	_shaft_frame(choice, run, _values(hand))
	if _shaft_frame(choice, run, _values(hand, DOWN)) or choice.model.highlight != 1:
		return "the pointing hand's stick left the highlight on %d" % choice.model.highlight
	_shaft_frame(choice, run, _values(hand))
	# Each hand points at a different shaft: only the pointing hand's is picked.
	var at: Dictionary[String, Vector3] = {}
	for kind: String in PINNED_OFFER:
		at[kind] = choice.panel.transform * choice.panel.entry_points()[kind]
	var side: float = -0.15 if hand == AimHand.LEFT else 0.15
	var origin: Vector3 = choice.panel.transform * Vector3(side, -0.35, 0.6)
	var other_origin: Vector3 = choice.panel.transform * Vector3(-side, -0.35, 0.6)
	AimHand.script_pose(rig, hand, _aim(origin, at["steady"]))
	AimHand.script_pose(rig, _other(hand), _aim(other_origin, at["deep"]))
	_shaft_frame(choice, run, _values(hand))
	if choice.model.selected() != "steady":
		return "pointing picked %s, not the pointing hand's steady" % choice.model.selected()
	if _shaft_frame(choice, run, _values(_other(hand), Vector2.ZERO, true)) or not choice.is_open():
		return "the other hand's lower button took a shaft"
	_shaft_frame(choice, run, _values(hand))
	if not _shaft_frame(choice, run, _values(hand, Vector2.ZERO, true)):
		return "the pointing hand's lower button did not confirm"
	if choice.is_open() or run.state.current_shaft() != "steady":
		return "after the confirm: open %s, shaft '%s'" % [choice.is_open(), run.state.current_shaft()]
	return ""


static func _hub_frame(hub: HubWiring, values: Dictionary) -> void:
	hub.read(values)
	hub.update(false, Transform3D.IDENTITY, 1.0 / 60.0)


func test_the_base_is_stepped_pointed_and_confirmed_by_the_pointing_hand() -> String:
	var problem: String = ""
	for hand: String in HANDS:
		var rig: Node3D = _rig(hand)
		var hub: HubWiring = HubWiring.new()
		hub.panel = HubPanel.new()
		hub.text = Stations._hub(Stations._rich_profile())
		hub.stations = Stations._open(hub.text)
		hub.room = hub.stations.get_parent() as HubRoom
		hub.aiming.rig = rig
		problem = _check_base(hub, rig, hand)
		Stations._free(hub.stations)
		hub.panel.free()
		rig.free()
		if problem != "":
			return "%s hand: %s" % [hand, problem]
	return ""


static func _check_base(hub: HubWiring, rig: Node3D, hand: String) -> String:
	var stations: HubStations = hub.stations
	var passed: Dictionary = hub.read(_values(hand, Vector2(1.0, 0.0), true))
	if passed[hand + "_stick"] != Vector2.ZERO or not (passed["buttons"] as Dictionary).is_empty():
		return "the open base passed %s on to the ship" % passed
	_hub_frame(hub, _values(hand))
	var first: String = stations.highlighted_id()
	_hub_frame(hub, _values(_other(hand), Vector2(1.0, 0.0)))
	_hub_frame(hub, _values(hand))
	if stations.highlighted_id() != first:
		return "the other hand's stick stepped the stations"
	_hub_frame(hub, _values(hand, Vector2(1.0, 0.0)))
	_hub_frame(hub, _values(hand))
	if stations.highlighted_id() == first:
		return "the pointing hand's stick did not step the stations"
	# Each hand points at a different station: only the pointing hand's is picked.
	var points: Dictionary[String, Vector3] = hub.room.station_points()
	var side: float = -0.2 if hand == AimHand.LEFT else 0.2
	AimHand.script_pose(rig, hand, _aim(Vector3(side, -0.4, -0.3), points["logbook"]))
	AimHand.script_pose(rig, _other(hand), _aim(Vector3(-side, -0.4, -0.3), points["crew"]))
	_hub_frame(hub, _values(hand))
	if stations.highlighted_id() != "logbook":
		return "pointing picked %s, not the pointing hand's logbook" % stations.highlighted_id()
	_hub_frame(hub, _values(_other(hand), Vector2.ZERO, true))
	_hub_frame(hub, _values(hand))
	if stations.in_use != "":
		return "the other hand's lower button took %s into use" % stations.in_use
	_hub_frame(hub, _values(hand, Vector2.ZERO, true))
	if stations.in_use != "logbook":
		return "the pointing hand's lower button took '%s' into use, not the logbook" % stations.in_use
	return ""


func test_the_end_screens_press_is_the_pointing_hands_lower_button() -> String:
	var wiring: DestroyedWiring = DestroyedWiring.new()
	if wiring.restart_button() != DestroyedWiring.RESTART_BUTTON:
		return "without a rig the restart button is %s" % wiring.restart_button()
	var problem: String = ""
	for hand: String in HANDS:
		var runs: RefCounted = HubMain.new()
		var main: Node = runs.call("_run_main")
		(main.get("mapping") as ThumbstickMapping).left_handed = hand == AimHand.LEFT
		problem = _check_end_screen(runs, main, hand)
		runs.call("_done", main)
		if problem != "":
			return "%s hand: %s" % [hand, problem]
	return ""


## Loses the run's ship in the real main scene, then presses each hand's lower
## button once the prompt shows: only the pointing hand's opens the base.
static func _check_end_screen(runs: RefCounted, main: Node, hand: String) -> String:
	var hub: HubWiring = main.get("hub")
	var destroyed: DestroyedWiring = main.get("destroyed")
	if destroyed.restart_button() != AimHand.confirm_button(hand):
		return "the restart button is %s" % destroyed.restart_button()
	runs.call("_fly", main, 0.1)
	var lost: LocalSession = main.get("session")
	lost.sim.ships[0].hull = 0.0
	runs.call("_fly", main, 5.0)
	runs.call("_fly", main, HubMain.FRAME, {AimHand.confirm_button(_other(hand)): true})
	runs.call("_fly", main, HubMain.FRAME)
	if hub.is_open() or not destroyed.end_screen_up():
		return "the other hand's lower button answered the end screen"
	runs.call("_fly", main, HubMain.FRAME, {AimHand.confirm_button(hand): true})
	runs.call("_fly", main, HubMain.FRAME)
	if not hub.is_open() or main.get("session") != lost:
		return "the pointing hand's lower button did not open the base (open %s)" % hub.is_open()
	return ""
