extends RefCounted

## The `console_readouts` check (#1462, GFX-2, CMF-8, PLT-5, SLV-1, CMB-1,
## ARC-4, DEV-6, decision record 0005), lane-c's file under
## `acceptance/checks/`. In `suites/m6/look.json`:
##
##     {"id": "console_readouts", "replay": "res://acceptance/replays/slot_choice_replace.replay",
##      "checks": ["final_hash", "ship_alive", "console_readouts", "no_script_errors"], ...}
##
## The replay is the m2 `slot_choice_replace` step's: the bot picks parts up
## and slots them into both primary slots. The console's read-outs are fed by
## the scene's own frames (`CombatWiring.update`); the check fails unless they
## were and unless a part was slotted. Then on each of the four presets the
## scene's own `set_comfort_preset` builds that cockpit, this frame's values
## are shown on it, and every weapon slot, the held part and the carried count
## must read what the core holds, each read-out in the same place and span as
## on preset 1. No plate may meet another, and no caption, value or bar may
## run off its own plate or meet another part (`ConsoleBoxes.overlap_problem`,
## #1684, #1689). No node of the floating status
## panel may draw. The preset in force before is put back; the simulation never
## notices (the step's `final_hash`). Before that each preset is photographed
## (`AcceptanceCockpitPictures`), as `<step id>_preset<n>.png` under `m6/`.

const CHECK: String = "console_readouts"
const SHOT_FOLDER: String = "m6"
const ANGLE_TOLERANCE_DEG: float = 0.2


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func frame_work() -> Dictionary[String, Callable]:
	return {CHECK: _start}


static func _start(step: AcceptanceStep, runner: AcceptanceRunner, frames: AcceptanceFrameHook) -> void:
	var gauges: ShipGauges = AcceptanceCockpitPictures.flown_gauges(runner)
	var views: Array[Dictionary] = []
	for number: int in range(1, ComfortPresetFiles.PATHS.size() + 1):
		views.append({"file": _file(step, number), "preset": number, "gauges": gauges})
	AcceptanceCockpitPictures.start(CHECK, SHOT_FOLDER, views, runner, frames)


static func _file(step: AcceptanceStep, number: int) -> String:
	return "%s_preset%d.png" % [step.id, number]


static func _judge(step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	if not runner.flown():
		return [AcceptanceReport.RESULT_FAIL, "no replay was flown"]
	var main: Node = runner.main
	var comfort: ComfortWiring = main.get("comfort") as ComfortWiring
	var session: LocalSession = main.get("session") as LocalSession
	var panel: StatusPanel = main.get("status_panel") as StatusPanel
	if comfort == null or comfort.cockpit_frame == null or session == null:
		return [AcceptanceReport.RESULT_FAIL, "the scene has no cockpit frame or no session"]
	return judge_presets(comfort.cockpit_frame, session, panel, measurements,
		func(number: int) -> void: main.call("set_comfort_preset", number), comfort.number,
		func(number: int) -> String: return AcceptanceCockpitPictures.noted(CHECK, runner, _file(step, number)))


## The verdict for the console of `frame` after a flight of `session` with
## `panel`; `set_preset`, `before` and `shoot` as in `canopy_bars_check.gd`.
static func judge_presets(frame: CockpitFrame, session: LocalSession, panel: StatusPanel,
		measurements: Dictionary, set_preset: Callable, before: int, shoot: Callable) -> Array:
	var flown: ConsoleReadouts = ConsoleReadouts.of_frame(frame)
	if flown == null:
		return [AcceptanceReport.RESULT_FAIL, "the cockpit in force has no console read-outs"]
	var ship: ShipState = session.current_ship()
	var core_primary: Array[String] = CombatWiring.weapon_names(ship)
	measurements["frames_shown_in_flight"] = flown.updates
	measurements["core_primary"] = ", ".join(PackedStringArray(core_primary))
	measurements["core_hold"] = CombatWiring.held_part(ship)
	var problem: String = ""
	if flown.updates == 0:
		problem = "the scene's frames never fed the console's read-outs"
	elif core_primary.count("") == core_primary.size():
		problem = "no part was slotted in the flight"
	var drawn: Array[String] = panel_nodes_drawn(panel)
	measurements["panel_nodes_drawn"] = ", ".join(PackedStringArray(drawn))
	if problem == "" and not drawn.is_empty():
		problem = "the floating status panel still draws %s" % ", ".join(PackedStringArray(drawn))
	var gauges: ShipGauges = ShipGauges.take(ship, SessionSnapshots.reactor(session.sim.reactor))
	var values: ConsoleReadoutValues = ConsoleReadoutValues.take(ship, panel, gauges)
	var want: Dictionary[String, String] = expected(ship, session, values)
	var first: Dictionary = {}
	var shots: Array[String] = []
	for number: int in range(1, ComfortPresetFiles.PATHS.size() + 1):
		set_preset.call(number)
		var console: ConsoleReadouts = ConsoleReadouts.of_frame(frame)
		ConsoleReadouts.feed(frame, values)
		var found: String = _preset_problem(console, want, first, number, measurements)
		if found == "" and console != null:
			found = ConsoleBoxes.overlap_problem(ConsoleBoxes.boxes(ConsoleGauges.of_frame(frame), console))
			measurements["preset%d_overlap" % number] = found
		if problem == "" and found != "":
			problem = "preset %d: %s" % [number, found]
		shots.append(str(shoot.call(number)))
	set_preset.call(before)
	measurements["screenshots"] = ", ".join(PackedStringArray(shots))
	if problem != "":
		return [AcceptanceReport.RESULT_FAIL, problem]
	return [AcceptanceReport.RESULT_PASS,
		"the slots, the held part and the carried count read the core's in the same place on all four presets; no floating panel draws"]


## What each checked read-out must say, by id-free key "<shows><slot>", from
## the core's own lists: the slots, the hold and the components collected.
static func expected(ship: ShipState, session: LocalSession, values: ConsoleReadoutValues) -> Dictionary[String, String]:
	var want: Dictionary[String, String] = {}
	var primary: Array[String] = CombatWiring.weapon_names(ship)
	for index: int in primary.size():
		want["primary%d" % (index + 1)] = primary[index] if primary[index] != "" else ConsoleReadoutValues.EMPTY
	var secondary: Array[String] = ConsoleReadoutValues.slot_names(ship.secondary_slots)
	for index: int in secondary.size():
		want["secondary%d" % (index + 1)] = secondary[index] if secondary[index] != "" else ConsoleReadoutValues.EMPTY
	# A hold message may stand in for the part for a few seconds; the part otherwise.
	var part: String = CombatWiring.held_part(ship).capitalize()
	if values.held == part:
		want["held0"] = part if part != "" else ConsoleReadoutValues.EMPTY
	else:
		want["held0"] = values.held  # The hold row's message, worded by the panel.
	var tally: StatusPanelTally = StatusPanelTally.new(StatusPanelLook.shared(), StatusPanelTally.shipped_names())
	want["carried0"] = tally.items_text(StatusPanelTally.counts_of(session.sim.collected))
	return want


## Names of the status panel's nodes that would draw: visible and on a layer.
static func panel_nodes_drawn(panel: StatusPanel) -> Array[String]:
	var drawn: Array[String] = []
	if panel == null or not panel.visible:
		return drawn
	for child: Node in panel.find_children("*", "VisualInstance3D", true, false):
		var node: VisualInstance3D = child as VisualInstance3D
		if node.layers != 0 and _shown_under(node, panel):
			drawn.append(String(node.name))
	return drawn


## Whether `node` and every parent up to `top` are visible; works out of the tree too.
static func _shown_under(node: Node3D, top: Node3D) -> bool:
	var at: Node = node
	while at != null and at != top:
		if at is Node3D and not (at as Node3D).visible:
			return false
		at = at.get_parent()
	return true


static func _preset_problem(console: ConsoleReadouts, want: Dictionary[String, String], first: Dictionary,
		number: int, measurements: Dictionary) -> String:
	if console == null:
		return "the cockpit declares no console read-outs"
	for key: String in want:
		var shows: String = key.rstrip("0123456789")
		var slot: int = int(key.substr(shows.length()))
		var readout: CockpitReadout = console.readout_showing(shows, slot)
		if readout == null:
			return "no read-out shows %s" % key
		var index: int = console.readouts.find(readout)
		var text: String = console.shown.get(readout.id, "")
		var at: Vector3 = place_and_span(console, index)
		measurements["preset%d_%s" % [number, readout.id]] = [text, snappedf(at.x, 0.1), snappedf(at.y, 0.1),
			snappedf(at.z, 0.1)]
		if text != want[key]:
			return "%s reads \"%s\", the core has \"%s\"" % [readout.id, text, want[key]]
		if not console.is_drawn(index):
			return "%s is not drawn" % readout.id
		if not first.has(readout.id):
			first[readout.id] = at
		elif (first[readout.id] as Vector3).distance_to(at) > ANGLE_TOLERANCE_DEG:
			return "%s sits at yaw %.1f, pitch %.1f, %.1f degrees wide; on preset 1 at %s" % [
				readout.id, at.x, at.y, at.z, first[readout.id]]
	return ""


## Yaw and pitch of read-out `index`'s plate seen from the eye, and its width in degrees.
static func place_and_span(console: ConsoleReadouts, index: int) -> Vector3:
	var readout: CockpitReadout = console.readouts[index]
	var seen: Vector2 = CockpitGeometry.yaw_pitch(console.place(index).origin)
	return Vector3(seen.x, seen.y, readout.seen_rect().size.x)


## The scene as it is now, for the checks beside this one.
static func _shot(runner: AcceptanceRunner, file: String) -> String:
	return AcceptancePicture.note(runner, SHOT_FOLDER, file, true)
