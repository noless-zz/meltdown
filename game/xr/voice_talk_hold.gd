class_name VoiceTalkHold
extends RefCounted

## When this player's microphone goes out in co-op (MP-9, #2310): while both
## grips are squeezed past half way, or `KEYBOARD_KEY` is held in the flat
## build. Every face button, trigger and stick click already flies something,
## but the two grips roll in opposite directions, so squeezing both cancels out
## and flies nothing new. The gripped scheme (#739) holds its stick and throttle
## with the grips, so there the microphone is open instead.
##
## This only decides whether to send voice. It never touches the ship (ARC-3).

## Half a squeeze, as `ThumbstickMapping.BUTTON_THRESHOLD` treats a grip.
const GRIP_THRESHOLD: float = 0.5
## The flat build's stand-in, a physical key (T is the skin preview's).
const KEYBOARD_KEY: Key = KEY_V
## The button name `VoiceWiring` sets while `KEYBOARD_KEY` is held.
const KEYBOARD_BUTTON: String = "talk_key"

## Open microphone: voice goes out whenever the player speaks.
var open_mic: bool = false


## Whether voice goes out this frame, from the sampled controller `values`
## (`ControllerSampler` or `KeyboardSampler`) and whether the gripped scheme flies.
func is_talking(values: Dictionary, gripped: bool) -> bool:
	if open_mic or gripped:
		return true
	var buttons: Dictionary = values.get("buttons", {})
	if buttons.get(KEYBOARD_BUTTON, false):
		return true
	return float(values.get("left_grip", 0.0)) >= GRIP_THRESHOLD \
			and float(values.get("right_grip", 0.0)) >= GRIP_THRESHOLD
