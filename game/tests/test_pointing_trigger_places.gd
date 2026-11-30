extends RefCounted

## The pointing trigger as a button in the wired places (#1538, PLT-5, CRW-2,
## ARC-3, MP-2), in both hand modes: the open menu confirms Close with it, but
## not with a trigger already held as the tap opened it; the checklist page
## confirms its choice with it; the end screen's pull opens the base through
## `main.gd`; and the pull that closed the menu does not fire when flight
## starts. The filter's own cases are in `test_pointing_trigger.gd`.

const Menu := preload("res://tests/test_dev_menu_wiring.gd")
const Pointing := preload("res://tests/test_left_handed_pointing.gd")
const Checklists := preload("res://tests/test_checklist_wiring.gd")
const HubMain := preload("res://tests/test_hub_wiring.gd")
const Trigger := preload("res://tests/test_pointing_trigger.gd")
const HANDS: Array[String] = [AimHand.RIGHT, AimHand.LEFT]


## Idle values with `hand`'s trigger at `pull` and `buttons` down.
static func _pull(hand: String, pull: float, buttons: Dictionary = {}) -> Dictionary:
	var values: Dictionary = Trigger.pulled(hand, pull)
	values["buttons"] = buttons.duplicate()
	return values


static func _to_close(model: DevMenuModel) -> bool:
	return DevMenuWalk.select(model, DevMenuSpec.KIND_CLOSE, func(action: String) -> void:
		model.press({action: true})
		model.press({}))


func test_the_menu_confirms_with_the_pointing_trigger_but_not_one_held_as_it_opens() -> String:
	for hand: String in HANDS:
		var restarts: Array[String] = []
		var wiring: DevMenuWiring = Pointing._menu(Pointing._mapping(hand), restarts)
		var problem: String = _check_menu(wiring, hand)
		Menu.done(wiring)
		if problem != "":
			return "%s hand: %s" % [hand, problem]
	return ""


static func _check_menu(wiring: DevMenuWiring, hand: String) -> String:
	# Firing as the tap opens the menu, and still pulled with Close highlighted.
	wiring.read(_pull(hand, 1.0, {ControllerSampler.MENU_BUTTON: true}), 1.0)
	wiring.read(_pull(hand, 1.0), 1.2)
	if not wiring.is_open():
		return "the tap with a trigger held did not open the menu"
	if not _to_close(wiring.menu.model):
		return "the menu has no Close entry to walk to"
	for frame: int in 5:
		wiring.read(_pull(hand, 1.0), 1.3 + frame * Menu.FRAME)
	if not wiring.is_open():
		return "the trigger held since the tap confirmed Close"
	wiring.read(_pull(hand, 0.0), 2.0)
	wiring.read(_pull(Pointing._other(hand), 1.0), 2.1)
	wiring.read(_pull(hand, 0.0), 2.2)
	if not wiring.is_open():
		return "the other hand's trigger confirmed Close"
	wiring.read(_pull(hand, 1.0), 2.3)
	return "" if not wiring.is_open() else "a fresh pull of the pointing trigger did not confirm Close"


func test_the_checklist_page_confirms_with_the_pointing_trigger() -> String:
	var applied: Array[String] = []
	var pair: Array = Checklists.wired(applied)
	var menu: DevMenuWiring = pair[0]
	var checklist: ChecklistWiring = pair[1]
	checklist.open()
	checklist.read(menu.read(Menu.pad_values(), 1.0))
	checklist.model.choice = checklist.model.choices().find(ChecklistPageModel.DO)
	checklist.read(menu.read(_pull(AimHand.LEFT, 1.0), 1.1))
	checklist.read(menu.read(Menu.pad_values(), 1.2))
	var problem: String = ""
	if not applied.is_empty():
		problem = "the other hand's trigger confirmed: %s" % [applied]
	else:
		checklist.read(menu.read(_pull(AimHand.RIGHT, 1.0), 1.3))
		checklist.read(menu.read(Menu.pad_values(), 1.4))
		if applied != ["comfort:1"]:
			problem = "the pointing trigger did not confirm the step's choice: %s" % [applied]
	Checklists.done(pair)
	return problem


func test_the_end_screens_pointing_trigger_opens_the_base_through_main() -> String:
	for hand: String in HANDS:
		var runs: RefCounted = HubMain.new()
		var main: Node = runs.call("_run_main")
		(main.get("mapping") as ThumbstickMapping).left_handed = hand == AimHand.LEFT
		var problem: String = _check_end_screen(runs, main, hand)
		runs.call("_done", main)
		if problem != "":
			return "%s hand: %s" % [hand, problem]
	return ""


static func _frames(main: Node, values: Dictionary, count: int = 1) -> void:
	for i: int in count:
		main.call("apply_controls", values)
		main.call("advance_frame", HubMain.FRAME)


static func _check_end_screen(runs: RefCounted, main: Node, hand: String) -> String:
	var hub: HubWiring = main.get("hub")
	var destroyed: DestroyedWiring = main.get("destroyed")
	runs.call("_fly", main, 0.1)
	(main.get("session") as LocalSession).sim.ships[0].hull = 0.0
	runs.call("_fly", main, 5.0)
	_frames(main, _pull(Pointing._other(hand), 1.0))
	_frames(main, _pull(hand, 0.0))
	if hub.is_open() or not destroyed.end_screen_up():
		return "the other hand's trigger answered the end screen"
	_frames(main, _pull(hand, 1.0))
	_frames(main, _pull(hand, 0.0))
	return "" if hub.is_open() else "the pointing trigger did not open the base"


func test_the_pull_that_closes_the_menu_does_not_fire_in_flight() -> String:
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	main.get_node("XRRig").call("build")
	main.call("_ready")
	var wiring: DevMenuWiring = main.get("dev_menu")
	var input_source: LatestInputSource = main.get("input_source")
	_frames(main, _pull(AimHand.RIGHT, 0.0, {ControllerSampler.MENU_BUTTON: true}))
	_frames(main, _pull(AimHand.RIGHT, 0.0))
	var problem: String = ""
	if not wiring.is_open() or not _to_close(wiring.menu.model):
		problem = "the menu did not open on Close"
	else:
		_frames(main, _pull(AimHand.RIGHT, 1.0))
		if wiring.is_open():
			problem = "the pointing trigger did not confirm Close"
	if problem == "":
		_frames(main, _pull(AimHand.RIGHT, 1.0), 10)
		if input_source.latest_input().fire_primary:
			problem = "the trigger that closed the menu fired as flight began"
		elif wiring.trigger.waiting(AimHand.RIGHT) == false:
			problem = "the trigger was not held back after the menu closed"
	if problem == "":
		_frames(main, _pull(AimHand.RIGHT, 0.0))
		_frames(main, _pull(AimHand.RIGHT, 1.0))
		if not input_source.latest_input().fire_primary:
			problem = "a fresh pull after the release did not fire"
	main.free()
	return problem
