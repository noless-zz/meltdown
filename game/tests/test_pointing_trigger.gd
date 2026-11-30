extends RefCounted

## The pointing hand's trigger as a button (#1538, PLT-5, CRW-2, ARC-3, MP-2):
## the thresholds are data with a lower release, so one pull is one press; at
## the base, the shaft choice, the end screens, the open menu and the checklist
## the pointing hand's trigger confirms as A does and the other trigger does
## not, in both hand modes; in flight neither becomes a button; and a trigger
## held across a change of screen neither confirms the new screen nor fires in
## flight until it has been released once. The scene-level cases are in
## `test_pointing_trigger_places.gd`.

const HANDS: Array[String] = [AimHand.RIGHT, AimHand.LEFT]
const RIG_SCENE: String = "res://xr/xr_rig.tscn"
## Every screen the trigger confirms on, as `DevMenuWhere.screen_of` names them.
const SCREENS: Array[String] = ["menu", "checklist", DevMenuPlaces.BASE, DevMenuPlaces.SHAFT, DevMenuPlaces.END]


static func other(hand: String) -> String:
	return AimHand.LEFT if hand == AimHand.RIGHT else AimHand.RIGHT


## Idle values with `hand`'s trigger at `pull`.
static func pulled(hand: String, pull: float) -> Dictionary:
	var values: Dictionary = ControllerSampler.idle_values()
	values[hand + "_trigger"] = pull
	return values


static func pressed(values: Dictionary, hand: String) -> bool:
	return bool((values.get("buttons", {}) as Dictionary).get(AimHand.trigger_button(hand), false))


func test_the_thresholds_are_data_with_a_lower_release() -> String:
	var loaded: PointingTrigger = PointingTrigger.load_file()
	if loaded.error != "":
		return "the shipped file was rejected: %s" % loaded.error
	if loaded.release >= loaded.press or loaded.press <= 0.0 or loaded.press > 1.0:
		return "press %s, release %s" % [loaded.press, loaded.release]
	var custom: PointingTrigger = PointingTrigger.parse_json('{"press": 0.8, "release": 0.1}')
	if custom.error != "" or custom.press != 0.8 or custom.release != 0.1:
		return "a valid file was not read: %s" % custom.error
	for bad: String in ['{"press": 0.5, "release": 0.5}', '{"press": 0.5}', '{"press": 0.5, "release": 0.2, "x": 1}',
			'{"press": "hard", "release": 0.2}', '[0.5, 0.2]', '{"press": 1.5, "release": 0.2}']:
		var rejected: PointingTrigger = PointingTrigger.parse_json(bad)
		if rejected.error == "":
			return "%s was accepted" % bad
		if rejected.press != PointingTrigger.DEFAULT_PRESS or rejected.release != PointingTrigger.DEFAULT_RELEASE:
			return "%s did not keep the defaults" % bad
	if PointingTrigger.load_file("res://xr/no_such_trigger.json").press != PointingTrigger.DEFAULT_PRESS:
		return "a missing file did not keep the defaults"
	return ""


func test_one_pull_is_one_press() -> String:
	var trigger: PointingTrigger = PointingTrigger.new()
	trigger.read(pulled(AimHand.RIGHT, 0.0), DevMenuPlaces.BASE)
	# A finger resting around the press threshold, then a full release and a second pull.
	var pulls: Array[float] = [0.5, 0.65, 0.55, 0.62, 0.4, 0.31, 0.2, 0.7, 0.0]
	var want: Array[bool] = [false, true, true, true, true, true, false, true, false]
	var presses: int = 0
	var was: bool = false
	for i: int in pulls.size():
		var down: bool = pressed(trigger.read(pulled(AimHand.RIGHT, pulls[i]), DevMenuPlaces.BASE), AimHand.RIGHT)
		if down != want[i]:
			return "pull %s (frame %d): pressed %s" % [pulls[i], i, down]
		if down and not was:
			presses += 1
		was = down
	return "" if presses == 2 else "%d presses from two pulls" % presses


func test_the_pointing_trigger_confirms_on_every_screen_in_both_hand_modes() -> String:
	for hand: String in HANDS:
		for screen: String in SCREENS:
			var trigger: PointingTrigger = PointingTrigger.new()
			trigger.read(ControllerSampler.idle_values(), screen)
			var own: Dictionary = DevMenuWiring.actions(trigger.read(pulled(hand, 1.0), screen), hand)
			if not bool(own[DevMenuModel.CONFIRM]):
				return "%s hand, %s: its trigger does not confirm" % [hand, screen]
			trigger.read(ControllerSampler.idle_values(), screen)
			var others: Dictionary = DevMenuWiring.actions(trigger.read(pulled(other(hand), 1.0), screen), hand)
			if bool(others[DevMenuModel.CONFIRM]):
				return "%s hand, %s: the other trigger confirms" % [hand, screen]
			var a: Dictionary = ControllerSampler.idle_values()
			a["buttons"] = {AimHand.confirm_button(hand): true}
			if not bool(DevMenuWiring.actions(trigger.read(a, screen), hand)[DevMenuModel.CONFIRM]):
				return "%s hand, %s: its lower button no longer confirms" % [hand, screen]
	return ""


func test_the_screens_are_named_from_what_takes_the_controls() -> String:
	var cases: Array = [
		[true, true, DevMenuPlaces.BASE, "menu"], [false, true, DevMenuPlaces.MINE, "checklist"],
		[false, false, DevMenuPlaces.BASE, DevMenuPlaces.BASE], [false, false, DevMenuPlaces.SHAFT, DevMenuPlaces.SHAFT],
		[false, false, DevMenuPlaces.END, DevMenuPlaces.END], [false, false, DevMenuPlaces.MINE, ""],
	]
	for case: Array in cases:
		var got: String = DevMenuWhere.screen_of(bool(case[0]), bool(case[1]), str(case[2]))
		if got != str(case[3]):
			return "menu %s, page %s, at %s: '%s', not '%s'" % [case[0], case[1], case[2], got, case[3]]
	return ""


func test_the_other_trigger_steps_the_seed_up_by_ten_and_the_pointing_one_does_not() -> String:
	for hand: String in HANDS:
		var held: Dictionary = DevMenuWiring.actions(pulled(hand, 1.0), hand)
		if bool(held[DevMenuModel.SEED_UP_FAR]) or bool(held[DevMenuModel.SEED_DOWN_FAR]):
			return "%s hand: the pointing trigger still steps the seed" % hand
		held = DevMenuWiring.actions(pulled(other(hand), 1.0), hand)
		if not bool(held[DevMenuModel.SEED_UP_FAR]) or bool(held[DevMenuModel.SEED_DOWN_FAR]):
			return "%s hand: the other trigger does not step the seed up by ten: %s" % [hand, held]
	return ""


func test_in_flight_the_triggers_stay_triggers() -> String:
	var trigger: PointingTrigger = PointingTrigger.new()
	for pull: float in [0.0, 0.5, 1.0, 0.2, 1.0]:
		var values: Dictionary = trigger.read(pulled(AimHand.RIGHT, pull), "")
		if pressed(values, AimHand.RIGHT) or pressed(values, AimHand.LEFT):
			return "pull %s became a button in flight" % pull
		if float(values["right_trigger"]) != pull:
			return "pull %s reached flight as %s" % [pull, values["right_trigger"]]
		if AimHand.confirm_held(values, AimHand.RIGHT):
			return "pull %s confirms in flight" % pull
	return ""


func test_a_trigger_held_while_a_screen_opens_confirms_only_after_a_release() -> String:
	for hand: String in HANDS:
		for screen: String in SCREENS:
			var trigger: PointingTrigger = PointingTrigger.new()
			trigger.read(pulled(hand, 1.0), "")  # Firing in the mine as the screen opens.
			for frame: int in 3:
				if AimHand.confirm_held(trigger.read(pulled(hand, 1.0 - 0.2 * frame), screen), hand):
					return "%s hand, %s: the held trigger confirmed on frame %d" % [hand, screen, frame]
			trigger.read(pulled(hand, 0.0), screen)
			if not AimHand.confirm_held(trigger.read(pulled(hand, 1.0), screen), hand):
				return "%s hand, %s: a fresh pull after the release did not confirm" % [hand, screen]
	# From one screen to another as well: the end screen's pull must not confirm the base under it.
	var across: PointingTrigger = PointingTrigger.new()
	across.read(pulled(AimHand.RIGHT, 1.0), DevMenuPlaces.END)
	if AimHand.confirm_held(across.read(pulled(AimHand.RIGHT, 1.0), DevMenuPlaces.BASE), AimHand.RIGHT):
		return "the pull that answered the end screen confirmed the base"
	# A pull that starts on the new screen's first frame was not held across the change.
	var fresh: PointingTrigger = PointingTrigger.new()
	fresh.read(pulled(AimHand.RIGHT, 0.0), "")
	if not AimHand.confirm_held(fresh.read(pulled(AimHand.RIGHT, 1.0), "menu"), AimHand.RIGHT):
		return "a pull starting on the screen's first frame did not confirm"
	return ""


func test_a_trigger_held_when_flight_starts_fires_only_after_a_release() -> String:
	for hand: String in HANDS:
		var trigger: PointingTrigger = PointingTrigger.new()
		trigger.read(pulled(hand, 1.0), DevMenuPlaces.BASE)  # The pull that launched.
		for pull: float in [1.0, 0.8, 0.4]:
			var values: Dictionary = trigger.read(pulled(hand, pull), "")
			if float(values[hand + "_trigger"]) != 0.0:
				return "%s hand: the held trigger reached flight at %s" % [hand, pull]
		if not trigger.waiting(hand):
			return "%s hand: the trigger stopped waiting before its release" % hand
		trigger.read(pulled(hand, 0.1), "")
		if float(trigger.read(pulled(hand, 0.9), "")[hand + "_trigger"]) != 0.9:
			return "%s hand: a fresh pull after the release did not reach flight" % hand
	return ""


func test_the_end_screens_restart_on_the_pointing_trigger() -> String:
	for hand: String in HANDS:
		var rig: Node3D = (load(RIG_SCENE) as PackedScene).instantiate() as Node3D
		var mapping: ThumbstickMapping = ThumbstickMapping.new()
		mapping.left_handed = hand == AimHand.LEFT
		rig.set("mapping", mapping)
		var wiring: DestroyedWiring = DestroyedWiring.new()
		wiring.aiming.rig = rig
		var problem: String = ""
		wiring.read_buttons({AimHand.trigger_button(other(hand)): true})
		if bool(wiring.get("_restart_held")):
			problem = "the other trigger restarts"
		wiring.read_buttons({AimHand.trigger_button(hand): true})
		if problem == "" and not bool(wiring.get("_restart_held")):
			problem = "the pointing trigger does not restart"
		rig.free()
		if problem != "":
			return "%s hand: %s" % [hand, problem]
	return ""


func test_the_base_labels_show_the_trigger_beside_a() -> String:
	var labels: BaseLabels = BaseLabels.load_file()
	if labels.error != "":
		return labels.error
	var a: String = str(labels.labels.get("right_button_lower", ""))
	if a == "" or str(labels.labels.get("right_trigger", "")) != a:
		return "the trigger's label is '%s', A's '%s'" % [labels.labels.get("right_trigger", ""), a]
	return "" if labels.mirror_left_handed else "the labels no longer move to the left hand"
