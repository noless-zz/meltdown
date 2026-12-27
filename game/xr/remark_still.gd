class_name RemarkStill
extends RefCounted

## Holds the thumbs still while a remark records (#3154, PLT-5, CMF-8, DEV-7).
## A remark is started with both stick clicks, so the thumbs lie on the sticks
## while the pilot talks and lean on them without meaning to. From the frame
## the remark's control is down until the remark ends, both sticks read centred
## and A, B, X and Y released, for everything that reads the controls after
## `RemarkWiring`: flying, walking at the base, menus and the end screens.
##
## A stick or button still held as the remark ends counts again only after it
## was let go, so nothing jerks when the clip stops. A stick is let go once it
## is inside its dead zone, as flight reads it: a worn stick that never comes
## back to exactly zero must not stay dead.
##
## Triggers, grips, hand poses and the menu button are passed on as they are, so
## firing and co-op talk go on. The stick clicks belong to `RemarkHold`. The
## simulation only ever gets neutral input and is told nothing else (ARC-3, MP-2).

const STICKS: Array[String] = ["left_stick", "right_stick"]
const FACE_BUTTONS: Array[String] = ["left_button_lower", "left_button_upper", "right_button_lower", "right_button_upper"]

## The player's mapping, for a layout with a wider dead zone; null uses the default zone.
var mapping: ThumbstickMapping = null
## Stick or button -> true while it is kept neutral.
var _held_back: Dictionary[String, bool] = {}


## This frame's `values` with the thumbs' controls neutral while `still`, and
## after it until each was let go; `values` itself when nothing is held back.
func read(values: Dictionary, still: bool) -> Dictionary:
	if not still and _held_back.is_empty():
		return values
	var buttons: Dictionary = values.get("buttons", {})
	for stick: String in STICKS:
		_note(stick, still, _at_rest(values.get(stick, Vector2.ZERO)))
	for button: String in FACE_BUTTONS:
		_note(button, still, not bool(buttons.get(button, false)))
	if _held_back.is_empty():
		return values
	var calm: Dictionary = values.duplicate()
	var calm_buttons: Dictionary = buttons.duplicate()
	for control: String in _held_back:
		if STICKS.has(control):
			calm[control] = Vector2.ZERO
		else:
			calm_buttons[control] = false
	calm["buttons"] = calm_buttons
	return calm


func _note(control: String, still: bool, let_go: bool) -> void:
	if still:
		_held_back[control] = true
	elif let_go:
		_held_back.erase(control)


func _at_rest(stick: Vector2) -> bool:
	var zone: float = StickDeadZone.DEFAULT
	if mapping != null:
		zone = maxf(zone, mapping.stick_dead_zone)
	return StickDeadZone.apply(stick, zone) == Vector2.ZERO
