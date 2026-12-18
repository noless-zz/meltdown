class_name ViewPartTimes
extends RefCounted

## Where the frame's view update goes, by view system (#2583, PRF-1, PRF-2).
## On the Quest 3 the stress scene's view update was 10.23 ms mean while the
## simulator and headless showed a fraction of that, and four rounds of cuts
## chosen from simulator numbers left the headset number where it was. The
## `frame_budget` report could only say "view update"; this splits it.
##
## A view system marks its own work: `begin` where it starts, `lap(part)`
## where it ends (or between two systems it runs one after another). The time
## since the last mark is added to `part`. A frame's `_process` calls run one
## after another on the main thread, so each node's `begin` restarts the
## clock and nothing done between two systems is counted to either; that time
## stays in the report's rest. Every script's `_process` is marked, or listed
## with its reason in `test_view_marks_complete.gd` (#2654). The acceptance sampler turns the marks on for
## a measured step and takes them once per drawn frame (`take`); off, a mark
## is one branch. Reads only the clock, never simulation state (ARC-3, MP-2).

static var enabled: bool = false
static var _mark_usec: int = 0
static var _usec: Dictionary[StringName, int] = {}


## Restarts the clock: what came before is counted to no part.
static func begin() -> void:
	if enabled:
		_mark_usec = Time.get_ticks_usec()


## Adds the time since the last mark to `part` and marks now.
static func lap(part: StringName) -> void:
	if not enabled:
		return
	var now: int = Time.get_ticks_usec()
	_usec[part] = _usec.get(part, 0) + now - _mark_usec
	_mark_usec = now


## Counts `usec` since the last mark to no part: the simulation's ticks run
## inside the main frame's work but are no view work (#2654).
static func skip(usec: int) -> void:
	if enabled:
		_mark_usec += usec


## Adds `usec` to `part` directly; tests feed known times through it.
static func add_usec(part: StringName, usec: int) -> void:
	if enabled:
		_usec[part] = _usec.get(part, 0) + usec


## Microseconds by part since the last `take`, then starts over.
static func take() -> Dictionary[StringName, int]:
	var taken: Dictionary[StringName, int] = _usec.duplicate()
	_usec.clear()
	return taken


## Turns the marks on or off; either way what was gathered is dropped.
static func set_enabled(on: bool) -> void:
	enabled = on
	_usec.clear()
	_mark_usec = Time.get_ticks_usec()
