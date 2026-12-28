class_name WatchControls
extends RefCounted

## What a co-op pilot who is out asks for with the controls (#3198, MP-1, PLT-5): a
## press, and one step of the stick to the side or up or down. Either stick does, as
## neither flies anything now.
##
## A button held or a stick pushed since before the pilot was out asks for nothing
## until it was let go: the afterburner is on the confirm button.

var pressed: bool = false
## One step in x (right is 1) or in y (up is 1), or zero.
var step: Vector2i = Vector2i.ZERO

var _on: float
var _off: float
var _held: bool = true
var _pushed: bool = true


func _init(rules: Dictionary = WatchRules.FALLBACK) -> void:
	_on = rules["stick_on"]
	_off = rules["stick_off"]


## Reads one frame's `values`; `hand` is the one that confirms. Called on every
## frame, watching or not, so what is held already is known.
func read(values: Dictionary, hand: String) -> void:
	var held: bool = AimHand.confirm_held(values, hand)
	pressed = held and not _held
	_held = held
	step = Vector2i.ZERO
	var left: Vector2 = AimHand.stick_in(values, AimHand.LEFT)
	var right: Vector2 = AimHand.stick_in(values, AimHand.RIGHT)
	var stick: Vector2 = left if left.length() > right.length() else right
	if stick.length() <= _off:
		_pushed = false
	elif stick.length() >= _on and not _pushed:
		_pushed = true
		step = Vector2i(roundi(signf(stick.x)), 0) if absf(stick.x) >= absf(stick.y) \
			else Vector2i(0, roundi(signf(stick.y)))


## `values` while the room is up: they fly, open and choose nothing but the menu.
## The grips stay, as both held talk to the team (MP-9).
static func kept(values: Dictionary) -> Dictionary:
	var idle: Dictionary = DevMenuInput.neutral(values)
	for hand: String in [AimHand.LEFT, AimHand.RIGHT]:
		var grip: String = "%s_grip" % hand
		if values.has(grip):
			idle[grip] = values[grip]
	return idle
