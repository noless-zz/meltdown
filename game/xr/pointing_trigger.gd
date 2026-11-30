class_name PointingTrigger
extends RefCounted

## The trigger as a button where pointing selects (#1538, PLT-5, CRW-2). The
## owner's words: "The trigger should function like a button." At the home
## base, the shaft choice, the end screens, the open menu and the test
## checklist, a pull of the pointing hand's trigger (`AimHand`: the right one,
## or the left one in left-handed mode) does what A does there. It becomes the
## button `AimHand.trigger_button` in a frame's values, and `AimHand.confirm_held`
## reads it beside A, so every place that confirms gets it at once.
##
## One pull is one press: it counts as pulled past `press` and stays pulled
## until it falls to `release` (data, `pointing_trigger.json`), so a finger
## resting near the threshold does not press twice.
##
## A trigger still pulled when the screen changes is held back until it is
## released once: a pull that fired in the mine does not confirm the screen that
## opens under it, and the pull that confirmed a launch or a menu row does not
## fire when flight starts. In flight (`screen` "") the triggers keep their
## weapon roles and never become the button.
##
## Input only: it reads a frame's sampled values and returns a changed copy,
## reads no comfort setting and writes no simulation state (ARC-3, MP-2).

const DEFAULT_FILE: String = "res://xr/pointing_trigger.json"
const HANDS: Array[String] = [AimHand.LEFT, AimHand.RIGHT]
const DEFAULT_PRESS: float = 0.6
const DEFAULT_RELEASE: float = 0.3

## A trigger pulled this far presses.
var press: float = DEFAULT_PRESS
## A pressed trigger stays pressed until it falls to this.
var release: float = DEFAULT_RELEASE
## Why the file was rejected and the defaults kept; empty otherwise.
var error: String = ""

var _pulled: Dictionary[String, bool] = {}
var _waiting: Dictionary[String, bool] = {}
var _last: Dictionary[String, float] = {}  # Each trigger's pull on the frame before.
var _screen: String = ""


## Parses the text of a thresholds file. A rejected file keeps the defaults and sets `error`.
static func parse_json(text: String) -> PointingTrigger:
	var result: PointingTrigger = PointingTrigger.new()
	var data: Variant = JSON.parse_string(text)
	if typeof(data) != TYPE_DICTIONARY:
		result.error = "top level must be a JSON object"
		return result
	for key: Variant in data:
		if str(key) != "press" and str(key) != "release":
			result.error = "unknown key \"%s\"" % str(key)
			return result
	var p: Variant = data.get("press", null)
	var r: Variant = data.get("release", null)
	if typeof(p) != TYPE_FLOAT or typeof(r) != TYPE_FLOAT:
		result.error = "\"press\" and \"release\" must both be numbers"
	elif float(p) <= 0.0 or float(p) > 1.0 or float(r) < 0.0 or float(r) >= float(p):
		result.error = "need 0 <= release < press <= 1, got press %s, release %s" % [p, r]
	else:
		result.press = float(p)
		result.release = float(r)
	return result


## Reads the file at `path`; a missing or rejected file keeps the defaults and warns.
static func load_file(path: String = DEFAULT_FILE) -> PointingTrigger:
	if not FileAccess.file_exists(path):
		var missing: PointingTrigger = PointingTrigger.new()
		missing.error = "file %s not found" % path
		push_warning(missing.error)
		return missing
	var loaded: PointingTrigger = parse_json(FileAccess.get_file_as_string(path))
	if loaded.error != "":
		push_warning("%s: %s; using press %s, release %s" % [path, loaded.error, loaded.press, loaded.release])
	return loaded


## Once per frame, before anything reads the controls. `screen` names what
## takes the controls now ("" while flying); a change of it holds back a pulled
## trigger. Returns a copy of `values`: on a screen with each hand's trigger
## press as a button, in flight with a held-back trigger reading 0.
func read(values: Dictionary, screen: String) -> Dictionary:
	var changed: bool = screen != _screen
	_screen = screen
	var out: Dictionary = values.duplicate(true)
	var buttons: Dictionary = out.get("buttons", {})
	for hand: String in HANDS:
		var value: float = float(values.get(hand + "_trigger", 0.0))
		_pulled[hand] = value > release if _pulled.get(hand, false) else value >= press
		if changed:  # Held across the change only if it was already pulled the frame before.
			_waiting[hand] = value > release and _last.get(hand, 0.0) > release
		elif value <= release:
			_waiting[hand] = false
		_last[hand] = value
		if screen == "":
			if waiting(hand):
				out[hand + "_trigger"] = 0.0
		elif _pulled[hand] and not waiting(hand):
			buttons[AimHand.trigger_button(hand)] = true
	out["buttons"] = buttons
	return out


## True while `hand`'s trigger is held back since the last change of screen.
func waiting(hand: String) -> bool:
	return _waiting.get(hand, false)
