extends RefCounted

## The flat build's own confirm and seed keys (#1569, PLT-4, PLT-5, DEV-1):
## Enter confirms in the dev menu, at the base, at the shaft choice and on the
## end screens in both hand modes, whatever the layout binds to A and X; the
## key that pressed the pointing hand's confirm button before still confirms;
## Minus steps the seed down in the open menu; and neither key changes the
## ship's input in flight. The flight keys of record 0013 are pinned in
## `test_face_button_layout.gd`.

const Menu := preload("res://tests/test_dev_menu_wiring.gd")
const Pointing := preload("res://tests/test_left_handed_pointing.gd")
const HubMain := preload("res://tests/test_hub_wiring.gd")
const Stations := preload("res://tests/test_hub_stations.gd")
const HANDS: Array[String] = [AimHand.RIGHT, AimHand.LEFT]
const LAYOUTS: Array[String] = [ThumbstickMapping.DEFAULT_LAYOUT_FILE, ThumbstickMapping.PAIRED_LAYOUT_FILE]
## The key that presses each hand's confirm button: F is A, Shift is X (record 0013).
const HAND_KEYS: Dictionary[String, int] = {AimHand.RIGHT: KEY_F, AimHand.LEFT: KEY_SHIFT}


static func _keys(pressed: Array[int]) -> Dictionary:
	return KeyboardSampler.new().sample(pressed)


static func _input_text(input: ShipInput) -> String:
	return "%s %s %s %s %s %s %s %s %s" % [input.thrust_q, input.turn_q, input.afterburner, input.reset_to_start,
		input.fire_primary, input.fire_secondary, input.slot_held, input.slot_choice, input.aim_q]


static func _close_highlighted(wiring: DevMenuWiring) -> bool:
	var model: DevMenuModel = wiring.menu.model
	return DevMenuWalk.select(model, DevMenuSpec.KIND_CLOSE, func(action: String) -> void:
		model.press({action: true})
		model.press({}))


func test_enter_and_minus_set_buttons_only_the_menus_read() -> String:
	for key: int in [KEY_ENTER, KEY_KP_ENTER]:
		var buttons: Dictionary = _keys([key])["buttons"]
		if buttons != {AimHand.KEYBOARD_CONFIRM: true}:
			return "%s sets %s" % [OS.get_keycode_string(key), buttons]
	var minus: Dictionary = _keys([KeyboardSampler.SEED_DOWN_KEY])["buttons"]
	if minus != {KeyboardSampler.SEED_DOWN_BUTTON: true}:
		return "Minus sets %s" % minus
	for button: String in KeyboardSampler.MENU_BUTTONS:
		if ThumbstickMapping.BUTTONS.has(button):
			return "%s is a button a layout can bind" % button
	for hand: String in HANDS:
		if not AimHand.confirm_held(_keys([KEY_ENTER]), hand):
			return "%s hand: Enter does not confirm" % hand
		if AimHand.confirm_held(_keys([KeyboardSampler.SEED_DOWN_KEY]), hand):
			return "%s hand: Minus confirms" % hand
	return ""


func test_enter_and_minus_change_no_ship_input_in_flight() -> String:
	var flying: Array[int] = [KEY_W, KEY_D, KEY_UP, KEY_SPACE]
	for path: String in LAYOUTS:
		for hand: String in HANDS:
			var mapping: ThumbstickMapping = ThumbstickMapping.from_file(path)
			mapping.left_handed = hand == AimHand.LEFT
			var alone: String = _input_text(ControllerSampler.map_values(mapping, _keys(flying)))
			for key: int in [KEY_ENTER, KEY_KP_ENTER, KeyboardSampler.SEED_DOWN_KEY]:
				var with_key: Array[int] = flying.duplicate()
				with_key.append(key)
				var got: String = _input_text(ControllerSampler.map_values(mapping, _keys(with_key)))
				if got != alone:
					return "%s, %s hand: %s changed the ship's input from %s to %s" % [
						path, hand, OS.get_keycode_string(key), alone, got]
	return ""


func test_enter_and_the_hands_old_key_confirm_in_the_dev_menu() -> String:
	for hand: String in HANDS:
		for key: int in [KEY_ENTER, HAND_KEYS[hand]]:
			var restarts: Array[String] = []
			var wiring: DevMenuWiring = Pointing._menu(Pointing._mapping(hand), restarts)
			Menu.tap(wiring, 1.0)
			var problem: String = ""
			if not wiring.is_open() or not _close_highlighted(wiring):
				problem = "the menu did not open on Close"
			else:
				Menu.press(wiring, _keys([key]), 2.0)
				if wiring.is_open():
					problem = "%s did not confirm Close" % OS.get_keycode_string(key)
			Menu.done(wiring)
			if problem != "":
				return "%s hand: %s" % [hand, problem]
	return ""


func test_minus_steps_the_seed_down_and_r_still_steps_it_up() -> String:
	var restarts: Array[String] = []
	var wiring: DevMenuWiring = Menu.wired("seed:5", restarts)
	Menu.tap(wiring, 1.0)
	var now: float = Menu.select(wiring, DevMenuSpec.KIND_LEVEL, 1.5)
	var levels: DevMenuLevels = wiring.menu.model.levels
	var problem: String = ""
	if levels.choice() != DevMenuLevels.CHOICE_SEED or levels.level_seed != 5:
		problem = "the menu did not open on seed 5: %s %d" % [levels.choice(), levels.level_seed]
	else:
		Menu.press(wiring, _keys([KeyboardSampler.SEED_DOWN_KEY]), now + 0.5)
		Menu.press(wiring, _keys([KeyboardSampler.SEED_DOWN_KEY]), now + 1.0)
		var after_minus: int = levels.level_seed
		Menu.press(wiring, _keys([KEY_R]), now + 1.5)
		if after_minus != 3 or levels.level_seed != 4:
			problem = "Minus twice gave seed %d, then R gave %d; want 3 then 4" % [after_minus, levels.level_seed]
		elif not restarts.is_empty() or not wiring.is_open():
			problem = "stepping the seed flew %s or closed the menu" % [restarts]
	Menu.done(wiring)
	return problem


func test_enter_confirms_at_the_shaft_choice() -> String:
	for hand: String in HANDS:
		var rig: Node3D = Pointing._rig(hand)
		var run: RunWiring = RunWiring.new(Pointing.RUN_SEED, null, func() -> int: return 77)
		var choice: ShaftChoiceWiring = ShaftChoiceWiring.new()
		choice.attach(rig)
		choice.dig = null  # Drives the panel alone, without the dig before it (#1959, test_dig_scene.gd).
		var problem: String = ""
		if not choice.open(run, {}):
			problem = "the shaft choice did not open"
		else:
			var first: String = choice.model.selected()
			Pointing._shaft_frame(choice, run, _keys([]))
			if not Pointing._shaft_frame(choice, run, _keys([KEY_ENTER])):
				problem = "Enter did not take a shaft"
			elif choice.is_open() or run.state.current_shaft() != first:
				problem = "after Enter: open %s, shaft '%s'" % [choice.is_open(), run.state.current_shaft()]
		rig.free()
		if problem != "":
			return "%s hand: %s" % [hand, problem]
	return ""


func test_enter_confirms_at_the_base() -> String:
	for hand: String in HANDS:
		var rig: Node3D = Pointing._rig(hand)
		var hub: HubWiring = HubWiring.new()
		hub.panel = HubPanel.new()
		hub.text = Stations._hub(Stations._rich_profile())
		hub.stations = Stations._open(hub.text)
		hub.room = hub.stations.get_parent() as HubRoom
		hub.aiming.rig = rig
		AimHand.script_pose(rig, hand, Pointing._aim(Vector3(0.2, -0.4, -0.3), hub.room.station_points()["logbook"]))
		Pointing._hub_frame(hub, _keys([]))
		var problem: String = ""
		if hub.stations.highlighted_id() != "logbook":
			problem = "pointing picked %s, not the logbook" % hub.stations.highlighted_id()
		else:
			Pointing._hub_frame(hub, _keys([KEY_ENTER]))
			if hub.stations.in_use != "logbook":
				problem = "Enter took '%s' into use, not the logbook" % hub.stations.in_use
		Stations._free(hub.stations)
		hub.panel.free()
		rig.free()
		if problem != "":
			return "%s hand: %s" % [hand, problem]
	return ""


func test_enter_answers_the_end_screen_through_main() -> String:
	for hand: String in HANDS:
		var runs: RefCounted = HubMain.new()
		var main: Node = runs.call("_run_main")
		(main.get("mapping") as ThumbstickMapping).left_handed = hand == AimHand.LEFT
		var hub: HubWiring = main.get("hub")
		runs.call("_fly", main, 0.1)
		(main.get("session") as LocalSession).sim.ships[0].hull = 0.0
		runs.call("_fly", main, 5.0)
		var shown: bool = (main.get("destroyed") as DestroyedWiring).end_screen_up() and not hub.is_open()
		runs.call("_fly", main, HubMain.FRAME, {AimHand.KEYBOARD_CONFIRM: true})
		runs.call("_fly", main, HubMain.FRAME)
		var opened: bool = hub.is_open()
		runs.call("_done", main)
		if not shown or not opened:
			return "%s hand: end screen up %s, the base opened on Enter %s" % [hand, shown, opened]
	return ""
