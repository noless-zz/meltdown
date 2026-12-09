class_name DevMenuInput
extends RefCounted

## The controls the open dev menu reads (#753, split from `DevMenuWiring` by
## #2034). The pointing hand's stick, lower button and trigger (`AimHand`: the
## left ones when left-handed, #1496, #1538), B, Y and the other trigger drive
## the menu's named actions; the rest of the frame gets idle values but for
## the menu button, so a hold still resets (#162) and the ship drifts to a stop.

## A stick pushed this far counts as a menu step; well past drift, short of the rim.
const STICK_STEP: float = 0.6
## The other hand's trigger pulled this far steps the seed up by ten; the pointing one confirms (#1538).
const TRIGGER_STEP: float = 0.5
## Button -> menu action beside the pointing hand's confirm: B and Y step the seed in both hand modes,
## and the flat build's Minus steps it down as Y does (#1569).
const BUTTON_ACTIONS: Dictionary[String, String] = {
	"right_button_upper": DevMenuModel.SEED_UP,
	"left_button_upper": DevMenuModel.SEED_DOWN,
	KeyboardSampler.SEED_DOWN_BUTTON: DevMenuModel.SEED_DOWN,
}


## The menu's named actions held in `values`; `hand` steps and confirms (`AimHand`, #1496).
static func actions(values: Dictionary, hand: String = AimHand.RIGHT) -> Dictionary:
	var stick: Vector2 = AimHand.stick_in(values, hand)
	var buttons: Dictionary = values.get("buttons", {})
	var held: Dictionary = {
		DevMenuModel.UP: stick.y >= STICK_STEP,
		DevMenuModel.DOWN: stick.y <= -STICK_STEP,
		DevMenuModel.LEFT: stick.x <= -STICK_STEP,
		DevMenuModel.RIGHT: stick.x >= STICK_STEP,
		DevMenuModel.CONFIRM: AimHand.confirm_held(values, hand),
		DevMenuModel.SEED_UP_FAR: float(values.get(AimHand.other(hand) + "_trigger", 0.0)) >= TRIGGER_STEP,
		DevMenuModel.SEED_DOWN_FAR: false,  # Y steps down; down by ten lost its trigger to confirming (#1538).
	}
	for button: String in BUTTON_ACTIONS:
		held[BUTTON_ACTIONS[button]] = bool(buttons.get(button, false))
	return held


## Idle values keeping only the menu button (and its flat-build key).
static func neutral(values: Dictionary) -> Dictionary:
	var idle: Dictionary = ControllerSampler.idle_values()
	var buttons: Dictionary = values.get("buttons", {})
	for button: String in [ResetHold.BUTTON, ResetHold.KEYBOARD_BUTTON]:
		if bool(buttons.get(button, false)):
			idle["buttons"][button] = true
	return idle
