class_name AcceptanceRockSoften
extends RefCounted

## A step's `rock_soften` (#2274, CMF-1, CMF-6, GFX-6, DEV-6): fly the step with
## the dev menu's rock soften test on, so its screenshots show fast flight with
## rock grain softened towards the edges of the view, for the owner to compare
## with the same flight off in the headset. The switch is set in memory only;
## when the step ends it is put back as the scene had it. View only: the step's
## pinned hash shows the simulation is untouched (ARC-3).
##
## In a suite: `"rock_soften": true`, with a replay.

const KEY: String = "rock_soften"

## The switch before the step.
var _before: bool = false


## Reads `rock_soften` from a step's JSON into `step`; "" or the problem, with
## the field named.
static func parse_step(data: Dictionary, field: String, step: AcceptanceStep) -> String:
	if not data.has(KEY):
		return ""
	var where: String = "%s.%s" % [field, KEY]
	if typeof(data[KEY]) != TYPE_BOOL:
		return "%s: must be true or false" % where
	if step.replay_path == "":
		return "%s: only used with a replay, which the step does not list" % where
	step.rock_soften = data[KEY]
	return ""


## Turns the switch on for `step`, or returns null when the step does not ask.
static func apply(step: AcceptanceStep) -> AcceptanceRockSoften:
	if not step.rock_soften:
		return null
	var held: AcceptanceRockSoften = AcceptanceRockSoften.new()
	held._before = WallDetailFade.rock_soften_on
	WallDetailFade.rock_soften_on = true
	return held


## When the step ends: the switch as it was before.
func restore() -> void:
	WallDetailFade.rock_soften_on = _before
