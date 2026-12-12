extends RefCounted

## The reset gesture's rules without the main scene (#90, #162): which button
## or key it is and how the fade follows its stated timings. FLT-1, CMF-8,
## ARC-3. Split from `test_reset_hold.gd` (#2150) to keep that file under the
## 300-line limit; the main-scene tests and their helpers stay there.

const Main := preload("res://tests/test_reset_hold.gd")


func test_the_gesture_is_the_left_menu_button_or_the_key() -> String:
	if ResetHold.BUTTON != "left_menu" or ResetHold.BUTTON != ControllerSampler.MENU_BUTTON:
		return "the reset button is '%s', not the sampler's left menu button" % ResetHold.BUTTON
	if not ResetHold.is_held(Main._values(Vector2.ZERO, Main.MENU)):
		return "the left menu button is not the gesture"
	if ResetHold.is_held(Main._values(Vector2.ZERO, Main.BOTH_CLICKS)) \
			or ResetHold.is_held(Main._values(Vector2.ZERO, {"left_stick_click": true})):
		return "stick clicks are still the gesture"
	if ResetHold.is_held(Main._values(Vector2.ZERO, {"right_menu": true})):
		return "a right menu button is the gesture"
	if not ResetHold.is_held(Main._values(Vector2.ZERO, Main.KEY)):
		return "the keyboard button is not the gesture"
	if ResetHold.KEYBOARD_KEY != KEY_BACKSPACE or ResetHold.RESET_HOLD_SECONDS != 1.0 \
			or ResetHold.FADE_SECONDS != 0.25:
		return "the key, hold time or fade time changed"
	return ""


func test_fade_follows_the_stated_timings() -> String:
	var hold: ResetHold = ResetHold.new()
	hold.press(true)
	var step: float = 0.01
	for i: int in 99:
		hold.advance(step)
	if hold.phase != ResetHold.Phase.IDLE or hold.alpha != 0.0:
		return "faded before the hold reached a second"
	hold.advance(step)
	if hold.phase != ResetHold.Phase.FADING_OUT or not is_equal_approx(hold.alpha, 0.04):
		return "the firing step left alpha %.3f in phase %d" % [hold.alpha, hold.phase]
	for i: int in 9:
		hold.advance(step)
	if not is_equal_approx(hold.alpha, 0.4):
		return "0.1 s into the fade out alpha is %.3f, not 0.4" % hold.alpha
	for i: int in 14:
		hold.advance(step)
	if hold.reset_due() or hold.alpha >= 1.0:
		return "black before 0.25 s"
	hold.advance(step)
	if not hold.reset_due() or hold.alpha != 1.0:
		return "not black after 0.25 s (alpha %.3f)" % hold.alpha
	hold.advance(1.0)
	if not hold.reset_due():
		return "the view cleared before the reset was flown"
	hold.reset_flown()
	for i: int in 10:
		hold.advance(step)
	if not is_equal_approx(hold.alpha, 0.6):
		return "0.1 s into the fade in alpha is %.3f, not 0.6" % hold.alpha
	for i: int in 15:
		hold.advance(step)
	if hold.phase != ResetHold.Phase.IDLE or hold.alpha != 0.0:
		return "not clear 0.25 s after the reset (alpha %.3f)" % hold.alpha
	return ""
