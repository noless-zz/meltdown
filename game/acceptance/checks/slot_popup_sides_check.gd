extends RefCounted

## The `slot_popup_sides` check (#1799, SLV-1, PLT-5, DEV-6, decision records
## 0005 and 0011), lane-c's file under `acceptance/checks/`. In
## `suites/m6/ship.json`:
##
##     {"id": "slot_popup_sides", "replay": "res://acceptance/replays/slot_choice_replace.replay",
##      "checks": ["final_hash", "ship_alive", "slot_popup_sides", "no_script_errors"], ...}
##
## After the flight, on each of the four presets the scene's own
## `set_comfort_preset` builds that cockpit. On its console the read-out of the
## slot stick left replaces must sit left of the one stick right replaces, for
## primaries and secondaries, and a slot popup shown beside the scene's camera
## must word each side with that read-out's label. Before that, on the preset in
## force, the popup is opened above the console for a primary and for a
## secondary part and photographed: `<step id>_primary.png` and
## `<step id>_secondary.png` under `m6/`. Each picture is its own step after the
## popup opened, and no cockpit is built until both are taken, so the popup and
## the console have their words (`AcceptanceDrawnBase`, #3303). The popup is view
## only; the simulation never notices (the step's `final_hash`).

const CHECK: String = "slot_popup_sides"
## Where the photographed popup floats, seen from the eye: above the PRI
## read-outs (pitch -28 degrees) and between them.
const SHOT_YAW_DEG: float = 4.5
const SHOT_PITCH_DEG: float = -17.0
const SHOT_DISTANCE_M: float = 0.38
const READOUTS_CHECK: GDScript = preload("res://acceptance/checks/console_readouts_check.gd")
const KINDS: Array[String] = ["primary", "secondary"]


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func frame_work() -> Dictionary[String, Callable]:
	return {CHECK: _start}


## Takes the two pictures over drawn frames, before the judge builds the other cockpits.
static func _start(step: AcceptanceStep, runner: AcceptanceRunner, frames: AcceptanceFrameHook) -> void:
	var base: AcceptanceDrawnBase = AcceptanceDrawnBase.begin(CHECK, runner, frames)
	var camera: Node3D = runner.main.get_node_or_null("XRRig/Camera") as Node3D
	if base.problem != "" or camera == null or camera.get_parent() == null:
		return  # The judge says what is missing.
	var popup: SlotPopup = SlotPopup.new()
	camera.get_parent().add_child(popup)
	frames.on_end(popup.free)
	var steps: Array[Callable] = []
	for kind: String in KINDS:
		steps.append_array(AcceptancePicture.show_and_take(base, READOUTS_CHECK.SHOT_FOLDER, "%s_%s.png" % [step.id, kind],
			"screenshot_%s" % kind, _open_popup.bind(base, popup, camera, kind)))
	steps.append(func() -> String:
		popup.show_open(false, camera)
		return "")
	base.run(frames, steps)


## Opens the photographed popup above the console for a `kind` part.
static func _open_popup(base: AcceptanceDrawnBase, popup: SlotPopup, camera: Node3D, kind: String) -> String:
	var eye: Vector3 = CockpitGeometry.direction(SHOT_YAW_DEG, SHOT_PITCH_DEG) * SHOT_DISTANCE_M
	popup.position = camera.position + camera.basis * eye
	popup.show_open(true, camera, kind == "secondary")
	base.measured["shot_%s_words" % kind] = [popup.left_label.text, popup.right_label.text]
	return ""


static func _judge(_step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	if not runner.flown():
		return [AcceptanceReport.RESULT_FAIL, "no replay was flown"]
	var main: Node = runner.main
	var comfort: ComfortWiring = main.get("comfort") as ComfortWiring
	var camera: Node3D = main.get_node_or_null("XRRig/Camera") as Node3D
	if comfort == null or camera == null or camera.get_parent() == null:
		return [AcceptanceReport.RESULT_FAIL, "the scene has no comfort wiring or no camera under its rig"]
	var pictures: Array = AcceptanceDrawnBase.judge(CHECK, runner, measurements)
	if pictures[0] != AcceptanceReport.RESULT_PASS:
		return pictures
	return judge_presets(camera, func(number: int) -> void: main.call("set_comfort_preset", number),
		comfort.number, measurements)


## The verdict for the rig holding `camera`, with `set_preset` and `before` as in
## `console_readouts_check.gd`.
static func judge_presets(camera: Node3D, set_preset: Callable, before: int, measurements: Dictionary) -> Array:
	var popup: SlotPopup = SlotPopup.new()
	camera.get_parent().add_child(popup)
	var problem: String = ""
	for number: int in range(1, ComfortPresetFiles.PATHS.size() + 1):
		set_preset.call(number)
		var found: String = _preset_problem(camera, popup, number, measurements)
		if problem == "" and found != "":
			problem = "preset %d: %s" % [number, found]
	set_preset.call(before)
	popup.get_parent().remove_child(popup)
	popup.free()
	if problem != "":
		return [AcceptanceReport.RESULT_FAIL, problem]
	return [AcceptanceReport.RESULT_PASS,
		"on all four presets stick left names and replaces the read-out on the left, for PRI and SEC"]


static func _preset_problem(camera: Node3D, popup: SlotPopup, number: int, measurements: Dictionary) -> String:
	var console: ConsoleReadouts = ConsoleReadouts.of_frame(MapPlacement.cockpit_frame(camera.get_parent()))
	if console == null:
		return "the cockpit has no console read-outs"
	var crossed: String = SlotPopupSides.crossed_problem(console.readouts)
	if crossed != "":
		return crossed
	for secondary: bool in [false, true]:
		popup.show_open(true, camera, secondary)
		var kind: String = "secondary" if secondary else "primary"
		measurements["preset%d_%s_words" % [number, kind]] = [popup.left_label.text, popup.right_label.text]
		for side: String in [SlotPopupSides.LEFT, SlotPopupSides.RIGHT]:
			var readout: CockpitReadout = SlotPopupSides.readout_for(console.readouts, side, secondary)
			var label: Label3D = popup.left_label if side == SlotPopupSides.LEFT else popup.right_label
			if readout == null:
				return "no %s read-out for the %s choice" % [kind, side]
			if not label.text.contains(readout.label):
				return "the %s %s choice reads '%s', the console says %s" % [side, kind, label.text, readout.label]
	popup.show_open(false, camera)
	return ""
