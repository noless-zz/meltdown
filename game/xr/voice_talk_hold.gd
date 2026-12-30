class_name VoiceTalkHold
extends RefCounted

## When this player's microphone goes out in co-op (MP-9, #2310): while both
## grips are squeezed past half way, or `KEYBOARD_KEY` is held in the flat
## build. Every face button, trigger and stick click already flies something,
## so the talk hold borrows the grips, and while they talk they fly nothing in
## any layout: `read` hands the flight controls both grips released, even an
## uneven squeeze that would otherwise roll (default layout) or roll and lift
## (paired layout). Each grip stays released for flying until it is let go,
## so ending a talk with one grip still squeezed never jerks the ship.
##
## The gripped scheme (#739) holds its stick and throttle with the grips, so
## there the microphone is open and the grips fly as always.
##
## This only decides whether to send voice and which grips fly. It never
## touches the ship's state (ARC-3).

const HANDS: Array[String] = ["left", "right"]
## Half a squeeze, as `ThumbstickMapping.BUTTON_THRESHOLD` treats a grip.
const GRIP_THRESHOLD: float = 0.5
## A grip that talked flies again once it is let go below this.
const RELEASE_THRESHOLD: float = 0.1
## The flat build's stand-in, a physical key (T is the skin preview's).
const KEYBOARD_KEY: Key = KEY_V
## The button name `VoiceWiring` sets while `KEYBOARD_KEY` is held.
const KEYBOARD_BUTTON: String = "talk_key"

## Open microphone: voice goes out whenever the player speaks.
var open_mic: bool = false
## Whether voice goes out, as of the last `read`.
var talking: bool = false
## Whether the microphone is open without a hold, as of the last `read`.
var always_open: bool = false

## Hand -> true while that grip talked and has not been let go since.
var _latched: Dictionary[String, bool] = {"left": false, "right": false}


## Reads this frame's sampled `values` (`ControllerSampler` or
## `KeyboardSampler`), sets `talking`, and returns the values to fly with:
## `values` itself, or a copy with the grips that talk released.
func read(values: Dictionary, gripped: bool) -> Dictionary:
	always_open = gripped or open_mic
	if always_open:
		talking = true
		return values
	var squeezed: bool = true
	for hand: String in HANDS:
		var grip: float = float(values.get(hand + "_grip", 0.0))
		if grip < RELEASE_THRESHOLD:
			_latched[hand] = false
		squeezed = squeezed and grip >= GRIP_THRESHOLD
	var grips_talk: bool = squeezed or (_latched["left"] and _latched["right"])
	if grips_talk:
		_latched["left"] = true
		_latched["right"] = true
	var buttons: Dictionary = values.get("buttons", {})
	talking = grips_talk or bool(buttons.get(KEYBOARD_BUTTON, false))
	if not (_latched["left"] or _latched["right"]):
		return values
	var flying: Dictionary = values.duplicate()
	for hand: String in HANDS:
		if _latched[hand]:
			flying[hand + "_grip"] = 0.0
	return flying
