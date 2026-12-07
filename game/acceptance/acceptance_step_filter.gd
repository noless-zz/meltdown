class_name AcceptanceStepFilter
extends RefCounted

## Runs only the named steps of the suites asked for (#1937, DEV-6, DEV-8). On the headset the
## owner needed one number from m6, `steep_view_frames`, and it is step 98 of 98: the whole suite
## had to fly before it. `--acceptance-steps=a,b` (or the intent extra) keeps only those steps,
## in suite order, and drops a suite left with none, so its report and the summary table name
## only the steps asked for.
##
## A step run alone starts as the runner starts it in the full suite: its own preset, level, run
## or seed and replay, with the scene put back after the step before (`AcceptanceRecovery`,
## `AcceptancePresetRestore`). A step that names none of those looks at whatever scene the runner
## has at that moment, so in the full suite it can see what an earlier step left.
##
## A name no suite asked for holds is an error said before anything flies: the filter returns one
## suite whose `error` names it, which `AcceptanceRunner` reports as it does a broken suite file.

## Desktop: `godot --path game -- --acceptance=m6 --acceptance-steps=steep_view_frames`.
const ARG_PREFIX: String = "--acceptance-steps="
## Headset: `adb shell am start ... --es meltdown_acceptance_steps steep_view_frames`.
const INTENT_EXTRA: String = "meltdown_acceptance_steps"
const SEPARATOR: String = ","


## The step names asked for, in the order given and each once, or none when the switch is off.
## A command-line argument wins over the intent extra; the last `--acceptance-steps=` counts.
static func requested(user_args: PackedStringArray, intent_value: String) -> PackedStringArray:
	var asked: String = ""
	for arg: String in user_args:
		if arg.begins_with(ARG_PREFIX):
			asked = arg.substr(ARG_PREFIX.length())
	return split(asked if asked.strip_edges() != "" else intent_value)


## The names from this launch: the command line, then the headset's intent extra on `runtime`.
static func from_launch(runtime: Object) -> PackedStringArray:
	var extra: String = InstallerProbe.intent_extra(runtime, INTENT_EXTRA) if runtime != null else ""
	return requested(OS.get_cmdline_user_args(), extra)


## The suite to load: the one asked for, or `all` when only step names were given.
static func suite_for(suite_name: String, names: PackedStringArray) -> String:
	return AcceptanceSuite.ALL if suite_name == "" and not names.is_empty() else suite_name


## `text` split at commas, spaces trimmed, empty pieces and repeats left out.
static func split(text: String) -> PackedStringArray:
	var names: PackedStringArray = PackedStringArray()
	for piece: String in text.split(SEPARATOR, false):
		var step_name: String = piece.strip_edges()
		if step_name != "" and not names.has(step_name):
			names.append(step_name)
	return names


## `found` with only the steps in `names`, each suite's steps in its own order, and the suites
## left with none dropped. With no names, `found` as it is. When a suite could not be read,
## `found` as it is too, so the runner reports that suite's error. When a name is in no suite,
## one suite whose `error` names it and the suites searched. `say`, when given, hears `announce` first.
static func keep(found: Array[AcceptanceSuite], names: PackedStringArray, say: Callable = Callable()) -> Array[AcceptanceSuite]:
	if say.is_valid():
		announce(names, say)
	if names.is_empty() or found.is_empty() or AcceptanceSuite.unreadable(found) != "":
		return found
	var missing: PackedStringArray = PackedStringArray()
	for step_name: String in names:
		if not _any_has(found, step_name):
			missing.append(step_name)
	if not missing.is_empty():
		var failed: Array[AcceptanceSuite] = [_failed(missing, found)]
		return failed
	var kept: Array[AcceptanceSuite] = []
	for suite: AcceptanceSuite in found:
		var steps: Array[AcceptanceStep] = []
		for step: AcceptanceStep in suite.steps:
			if names.has(step.id):
				steps.append(step)
		if steps.is_empty():
			continue
		suite.steps = steps
		kept.append(suite)
	return kept


## The log line saying which steps the run is limited to, or "" when it is not.
static func describe(names: PackedStringArray) -> String:
	if names.is_empty():
		return ""
	return "only steps %s, in suite order" % ", ".join(names)


## Says `describe` through `say` (the runner's log) when the run is limited, before anything loads.
static func announce(names: PackedStringArray, say: Callable) -> void:
	if not names.is_empty():
		say.call("%s: %s" % [AcceptanceRunner.LOG_PREFIX, describe(names)])


static func _any_has(found: Array[AcceptanceSuite], step_name: String) -> bool:
	for suite: AcceptanceSuite in found:
		for step: AcceptanceStep in suite.steps:
			if step.id == step_name:
				return true
	return false


static func _failed(missing: PackedStringArray, found: Array[AcceptanceSuite]) -> AcceptanceSuite:
	var searched: PackedStringArray = PackedStringArray()
	for suite: AcceptanceSuite in found:
		searched.append(suite.name)
	var suite: AcceptanceSuite = AcceptanceSuite.new()
	suite.error = "steps: no step named %s in %s" % [
		", ".join(_quoted(missing)), ", ".join(searched)]
	return suite


static func _quoted(names: PackedStringArray) -> PackedStringArray:
	var quoted: PackedStringArray = PackedStringArray()
	for step_name: String in names:
		quoted.append("'%s'" % step_name)
	return quoted
