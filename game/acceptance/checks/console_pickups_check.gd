extends RefCounted

## The `console_pickups` check (#1597, CRF-1, CRF-2, SLV-1, SLV-3, DEV-6,
## decision record 0005), lane-c's file (#1861) under `acceptance/checks/`. In
## `suites/m6/look.json` it follows a run flight that picks up components and
## rescues a miner (the `crew_joins` replay):
##
##     {"id": "console_pickups", "run": 12345, "replay": "res://acceptance/replays/crew_joins.replay",
##      "checks": ["final_hash", "outcome", "no_script_errors", "console_pickups", "crew_joins"], ...}
##
## `crew_joins` comes last: it turns the run's drops and rescue on for the
## flight (`AcceptanceRunStep.RULES_CHECKS`) and moves the scene on after.
##
## The scene's own frames feed `ConsoleCues`; the check reads every cue they
## started. Each rescue must have cued the Miners line in its words with the
## count going up one by one, each component pickup the Carried line with its
## kind and count, and the Held line only for the hold's own moments, never in
## a miner's or a component's words. It reads after the flight and changes
## nothing, so the simulation never notices (the step's `final_hash`).
##
## The cues and the tally's confirmations count from the step's start
## (`AcceptancePickupCounts`, #1861): on the headset an earlier step's rescue
## once made this step's cues read "Miner aboard: 1" twice. The cue log is
## bounded (#1994), so the check reads from the step's mark and fails, saying
## so, when the step started more cues than the log keeps.

const CHECK: String = "console_pickups"


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func _judge(_step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	if not runner.flown():
		return [AcceptanceReport.RESULT_FAIL, "no replay was flown"]
	var combat: CombatWiring = runner.main.get("combat") as CombatWiring
	var panel: StatusPanel = runner.main.get("status_panel") as StatusPanel
	if combat == null or panel == null:
		return [AcceptanceReport.RESULT_FAIL, "the scene has no combat wiring or no status panel"]
	var tally: StatusPanelTally = panel.tally_row.tally
	var cues: ConsoleCues = combat.console_cues
	var own: Array[String] = cues.since(cues.step_mark)
	measurements["cues"] = ", ".join(PackedStringArray(own))
	measurements["miner_confirmations"] = tally.miner_confirmations
	measurements["collected_confirmations"] = tally.collected_confirmations
	var too_many: String = overflow(cues)
	if too_many != "":
		return [AcceptanceReport.RESULT_FAIL, too_many]
	return judge(own, cues.look, tally.miner_confirmations, tally.collected_confirmations)


## [result, why] for the cues `started` in `look`'s words, against the tally's
## count of confirmed rescues and pickup rises.
static func judge(started: Array[String], look: ConsoleCueLook, rescues: int, rises: int) -> Array:
	if rescues < 1 or rises < 1:
		return [AcceptanceReport.RESULT_FAIL, "the flight must pick up a component and rescue a miner; %d rises, %d rescues"
			% [rises, rescues]]
	var miners: Array[String] = _of(started, CockpitReadout.MINERS)
	var carried: Array[String] = _of(started, CockpitReadout.CARRIED)
	var held: Array[String] = _of(started, CockpitReadout.HELD)
	if miners.size() != rescues:
		return [AcceptanceReport.RESULT_FAIL, "%d Miners cues for %d rescues" % [miners.size(), rescues]]
	for index: int in miners.size():
		var want: String = look.texts["miners_text"].replace("{count}", str(index + 1))
		if miners[index] != want:
			return [AcceptanceReport.RESULT_FAIL, "Miners cue %d reads \"%s\", not \"%s\"" % [index + 1, miners[index], want]]
	if carried.is_empty():
		return [AcceptanceReport.RESULT_FAIL, "no component pickup was cued on the Carried line"]
	for words: String in carried:
		if not matches(look.texts["carried_text"], words):
			return [AcceptanceReport.RESULT_FAIL, "the Carried cue \"%s\" is not in the look's words" % words]
	for words: String in held:
		if matches(look.texts["miners_text"], words) or matches(look.texts["carried_text"], words):
			return [AcceptanceReport.RESULT_FAIL, "the Held line said \"%s\", a miner's or a component's cue" % words]
		var known: bool = false
		for key: String in ["picked_up_text", "slotted_text", "replaced_text", "dumped_text"]:
			known = known or matches(look.texts[key], words)
		if not known:
			return [AcceptanceReport.RESULT_FAIL, "the Held line said \"%s\", not a reason of the hold" % words]
	return [AcceptanceReport.RESULT_PASS, "%d rescues on Miners, %d pickups on Carried, %d hold moments on Held"
		% [miners.size(), carried.size(), held.size()]]


## Why the step's own cues cannot all be read, or "" when the log still
## holds every cue started since the step's mark (#1994).
static func overflow(cues: ConsoleCues) -> String:
	var missed: int = cues.missed_since(cues.step_mark)
	if missed == 0:
		return ""
	return "the step started %d cues, more than the %d the log keeps; raise max_logged" \
		% [cues.since(cues.step_mark).size() + missed, cues.look.max_logged]


## Whether `words` could be `template` with its `{tags}` filled in.
static func matches(template: String, words: String) -> bool:
	var pieces: PackedStringArray = template.split("{")
	var pattern: String = "^" + _escaped(pieces[0])
	for index: int in range(1, pieces.size()):
		# Each later piece is "tag}literal": the tag may be any words.
		pattern += ".+" + _escaped(pieces[index].substr(pieces[index].find("}") + 1))
	return RegEx.create_from_string(pattern + "$").search(words) != null


## The words of the cues on the line showing `kind`, in order.
static func _of(started: Array[String], kind: String) -> Array[String]:
	var found: Array[String] = []
	for entry: String in started:
		if entry.begins_with(kind + ": "):
			found.append(entry.substr(kind.length() + 2))
	return found


static func _escaped(text: String) -> String:
	var out: String = ""
	for character: String in text:
		out += ("\\" + character) if "\\^$.|?*+()[]{}".contains(character) else character
	return out
