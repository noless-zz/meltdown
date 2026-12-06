class_name AcceptancePresetRestore
extends RefCounted

## Puts back the comfort preset the scene had before a step that chose its own (#1890, criterion 1
## of #1854; DEV-6, DEV-8, CMF-1). Without it a step that names no preset flies whatever the step
## before it left, so its result would depend on the order of the suite. `AcceptanceRecovery` restores
## it after the step is recorded, whether it passed, failed, timed out or could not start, so a
## failed step cannot leave its preset behind. A step that names no preset changes nothing here: the first such
## step in a suite flies the scene's current preset, as before.
##
## A step's `custom_file` (#836) chooses a preset too, the custom one, so it is put back the same way.
## Comfort lives in the view and input wiring; the simulation never reads it (ARC-3).


## The preset number to put back once `step` ends, read before the step sets its own, or
## `AcceptanceStep.NO_PRESET` when the step names none or the scene has no comfort wiring.
static func before(main: Node, step: AcceptanceStep) -> int:
	if step.preset == AcceptanceStep.NO_PRESET and step.custom_file == "":
		return AcceptanceStep.NO_PRESET
	var wiring: ComfortWiring = main.get("comfort") as ComfortWiring if main != null else null
	return wiring.number if wiring != null else AcceptanceStep.NO_PRESET


## Sets the preset `step` names, if any, through the scene's own `set_comfort_preset`. Returns
## the preset to put back once the step ends, as `before` does. A `custom_file` is applied later
## by `AcceptanceCustomComfort`, which needs the step's scene ready.
static func choose(main: Node, step: AcceptanceStep) -> int:
	var number: int = before(main, step)
	if step.preset != AcceptanceStep.NO_PRESET:
		main.call("set_comfort_preset", step.preset)
	return number


## Sets `number` back through the scene's own `set_comfort_preset`, as the step chose its own.
## Returns what it did for the log, or "" when there was nothing to put back.
static func restore(main: Node, number: int) -> String:
	if number == AcceptanceStep.NO_PRESET or main == null:
		return ""
	var wiring: ComfortWiring = main.get("comfort") as ComfortWiring
	if wiring == null or wiring.number == number:
		return ""
	main.call("set_comfort_preset", number)
	return "put back comfort preset %d" % number
