class_name HubWalkCosts
extends RefCounted

## What the opening walk expects each kind of step to cost, in microseconds
## (#2440, PRF-2): the larger of the last two steps of that kind.
## `HubStationKeep` names a kind by what the step does, and a drawing also by
## its station, since a Workbench row costs about twice a Crew row. The last
## step of any kind, as the walk guessed before, let a dear step start after a
## cheap one; the most a kind ever cost would let one slow frame keep every
## later step of that kind alone in its frame.

## Per kind: [the last cost, the one before it].
var _last: Dictionary[String, Vector2i] = {}


func clear() -> void:
	_last.clear()


## Notes that a step of `kind` cost `usec`.
func note(kind: String, usec: int) -> void:
	var seen: Vector2i = _last.get(kind, Vector2i(-1, -1))
	_last[kind] = Vector2i(maxi(usec, 0), seen.x)


## What a step of `kind` is expected to cost, or -1 when none was timed.
func expected(kind: String) -> int:
	var seen: Vector2i = _last.get(kind, Vector2i(-1, -1))
	return maxi(seen.x, seen.y)


## Whether a step of `kind` is expected to fit in `left_usec`: never for a kind not yet timed.
func fits(kind: String, left_usec: int) -> bool:
	var cost: int = expected(kind)
	return cost >= 0 and cost <= left_usec
