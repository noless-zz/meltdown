class_name RemarkHold
extends RefCounted

## When a remark records (#2548, DEV-7) and what the chord's buttons fly
## meanwhile. The control is `RemarkRules.chord`, both stick clicks held
## together, or `RemarkRules.keyboard_key` in the flat build.
##
## Each stick click already does something alone (the map and labels on the
## left, slotting a part on the right), and two thumbs never land in the same
## frame. So a click pressed alone is held back from flying for up to
## `chord_window_seconds`, waiting for its partner:
## - the partner comes: the chord records, and both clicks read released for
##   flying until each is let go, so nothing toggles and nothing slots;
## - the click is let go first: it is handed on pressed for that one frame, and
##   released on the next, a whole click a fraction of a second late;
## - the window runs out: the click flies as itself, and no chord can form
##   until both are let go, so a long map press stays a long press.
## Once the chord formed, the remark goes on while either click is still held.
##
## The grips are never read or changed, so co-op talk (`VoiceTalkHold`, both
## grips) works while a remark records. This only decides what reaches the
## flight mapping; it never touches the ship's state (ARC-3, MP-2). The sticks and
## the face buttons are held still by `RemarkStill`, which reads after this.

## The button name `RemarkWiring` sets while the keyboard key is held. No
## mapping binds it, so it flies nothing.
const KEYBOARD_BUTTON: String = "remark_key"

## Whether a remark records, as of the last `read`.
var recording: bool = false

var _rules: RemarkRules = null
## Button -> true while it is kept released for flying until let go.
var _latched: Dictionary[String, bool] = {}
## When the click waiting for its partner went down, or -1.
var _waiting_since: float = -1.0
## The click waiting for its partner, or "".
var _waiting: String = ""
## Set once a click flew alone; no chord forms until both are let go.
var _solo: bool = false


func _init(rules: RemarkRules = null) -> void:
	_rules = rules if rules != null else RemarkRules.new()
	for button: String in _rules.chord:
		_latched[button] = false


## Reads this frame's sampled `values` at `now` (steady seconds), sets
## `recording`, and returns the values to fly with: `values` itself, or a copy
## with the chord's buttons changed as above.
func read(values: Dictionary, now: float) -> Dictionary:
	var buttons: Dictionary = values.get("buttons", {})
	var first: String = _rules.chord[0]
	var second: String = _rules.chord[1]
	var down: Dictionary[String, bool] = {
		first: bool(buttons.get(first, false)),
		second: bool(buttons.get(second, false)),
	}
	var change: Dictionary[String, bool] = {}
	for button: String in down:
		if not down[button]:
			_latched[button] = false
	if not down[first] and not down[second]:
		_solo = false
	if down[first] and down[second] and not _solo and not (_latched[first] or _latched[second]):
		_latched[first] = true
		_latched[second] = true
		_waiting = ""
		_waiting_since = -1.0
	elif _waiting != "" and not down[_waiting]:
		change[_waiting] = true  # Let go before its partner came: one late click.
		_waiting = ""
		_waiting_since = -1.0
	elif _waiting != "" and now - _waiting_since >= _rules.chord_window_seconds:
		_solo = true  # Waited long enough: it flies as itself from now on.
		_waiting = ""
		_waiting_since = -1.0
	elif _waiting == "" and not _solo and not (_latched[first] or _latched[second]):
		for button: String in [first, second]:
			if down[button] and _waiting == "":
				_waiting = button
				_waiting_since = now
	if _waiting != "":
		change[_waiting] = false
	for button: String in _latched:
		if _latched[button]:
			change[button] = false
	# A thumb that slips off one click mid-sentence does not cut the remark.
	var chord_held: bool = (_latched[first] and down[first]) or (_latched[second] and down[second])
	recording = chord_held or bool(buttons.get(KEYBOARD_BUTTON, false))
	if change.is_empty():
		return values
	var flying: Dictionary = values.duplicate()
	var flying_buttons: Dictionary = buttons.duplicate()
	for button: String in change:
		flying_buttons[button] = change[button]
	flying["buttons"] = flying_buttons
	return flying
