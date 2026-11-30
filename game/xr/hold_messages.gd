class_name HoldMessages
extends RefCounted

## Tells, from two frames of a ship's hold and weapon slots, what just
## happened to the hold, so the status panel can say it for a moment (#605):
## a pickup ("Picked up: <part>") or a slotting ("Slotted <part>, dropped
## <old>"). Since #1597 it also tells a dump, and names why a part left the
## hold in `reason`, so the console's Held read-out can say "slotted",
## "replaced" or "dumped" rather than the part just vanishing. Derived from
## session copies of the ship only: nothing in `core/` changes and nothing is
## written back (MP-2).

const PICKED_UP: String = "Picked up: %s"
const SLOTTED: String = "Slotted %s"
const SLOTTED_DROPPED: String = "Slotted %s, dropped %s"
const DUMPED: String = "Dumped %s"

## Values of `reason`.
const NONE: String = ""
const REASON_PICKED_UP: String = "picked_up"
const REASON_SLOTTED: String = "slotted"
const REASON_REPLACED: String = "replaced"
const REASON_DUMPED: String = "dumped"

## What the last `update` saw happen to the hold, one of the reasons above.
var reason: String = NONE
## The part the reason is about: the one picked up, slotted or dumped.
var part: String = ""
## The weapon a replacing part pushed out of its slot; "" otherwise.
var old_part: String = ""

var _primed: bool = false
var _level: int = 0
var _hold: Array[String] = []
var _primary_ids: Array[String] = []
var _secondary_ids: Array[String] = []


## Takes this frame's hold and primary slot ids (and, since #1646, the
## secondary slot ids, which a secondary part slots into) and returns the message for
## what changed since the last call, or "" when nothing worth saying did. The
## first call only remembers, so a level that starts with a full hold says
## nothing; so does the first call for a new `level` (any number that differs
## between levels), because a new level's ship starts with an empty hold that
## nobody dumped. Copies are kept: session copies may share arrays with the sim.
func update(hold: Array[String], primary_ids: Array[String], level: int = 0,
		secondary_ids: Array[String] = []) -> String:
	reason = NONE
	part = ""
	old_part = ""
	if level != _level:
		_primed = false
		_level = level
	var message: String = ""
	if _primed:
		message = _slotted_message(hold, primary_ids + secondary_ids, _primary_ids + _secondary_ids)
		if message == "":
			message = _dumped_message(hold, primary_ids, secondary_ids)
		if message == "" and _hold.is_empty() and not hold.is_empty():
			reason = REASON_PICKED_UP
			part = hold[0]
			message = PICKED_UP % part
	_primed = true
	_hold = hold.duplicate()
	_primary_ids = primary_ids.duplicate()
	_secondary_ids = secondary_ids.duplicate()
	return message


## The slotting message when the held part left the hold and took a weapon
## slot this frame, else "". `ids` and `was` are this frame's and the last
## frame's slot ids, primaries then secondaries.
func _slotted_message(hold: Array[String], ids: Array[String], was: Array[String]) -> String:
	if _hold.is_empty() or (not hold.is_empty() and hold[0] == _hold[0] and hold.size() >= _hold.size()):
		return ""
	var held: String = _hold[0]
	for slot: int in ids.size():
		var old: String = was[slot] if slot < was.size() else ""
		if ids[slot] == held and old != held:
			part = held
			old_part = old
			reason = REASON_SLOTTED if old == "" else REASON_REPLACED
			return SLOTTED % held if old == "" else SLOTTED_DROPPED % [held, old]
	return ""


## The dump message when the hold lost its first part while every slot
## stayed as it was and the primaries or the secondaries are full (a dump
## needs both slots of the part's kind full, decision record 0011), else "".
## A restart that empties the slots says nothing.
func _dumped_message(hold: Array[String], primary_ids: Array[String],
		secondary_ids: Array[String]) -> String:
	if _hold.is_empty() or hold.size() >= _hold.size() or primary_ids != _primary_ids \
			or secondary_ids != _secondary_ids:
		return ""
	if not _full(primary_ids) and not _full(secondary_ids):
		return ""
	part = _hold[0]
	reason = REASON_DUMPED
	return DUMPED % part


static func _full(ids: Array[String]) -> bool:
	return not ids.is_empty() and not ids.has("")
