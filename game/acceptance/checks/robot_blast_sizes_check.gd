extends RefCounted

## The `robot_blast_sizes` check (#2443, GFX-4, GFX-6, CMB-3, decision record
## 0005), lane-a's file under `acceptance/checks/`. The look benchmark found a
## robot's blast small next to its target; since #2443 it is sized to the
## robot as drawn (`RobotBurstLook`).
##
## At the end of the step's replay its frame work sets off the blast of the
## smallest and then of the largest robot type (by drawn size) `AHEAD_M` in
## front of the pilot's eye, `SHARE` of the way through, waits for a drawn
## frame of each and saves it under `m6/` as `<step>_blast_small.png` and
## `<step>_blast_large.png`. It passes when the large blast is the bigger and
## both pictures are saved. How big a blast looks is read from the pictures
## and on the headset; the curve, the cap, the eye rule and the draw cost are
## held by `test_robot_blast_size.gd`. The blasts are a view node of their
## own, taken out again: the simulation is untouched and the step's pinned
## hash holds it (ARC-1, MP-2).

const CHECK: String = "robot_blast_sizes"
const SHOT_FOLDER: String = "m6"
const ROBOTS_DIR: String = "res://data/robots"
const AHEAD_M: float = 10.0
## How far through the blast each picture is: the shell well swollen while
## the hot core still shows.
const SHARE: float = 0.2
const ORDER: Array[String] = ["small", "large"]


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func frame_work() -> Dictionary[String, Callable]:
	return {CHECK: _start}


static func _start(step: AcceptanceStep, runner: AcceptanceRunner, frames: AcceptanceFrameHook) -> void:
	var work: Dictionary = {"error": "", "skipped": "", "done": false, "sizes": {}, "robots": {}, "shots": {}}
	frames.results[CHECK] = work
	var main: Node = runner.main if runner != null else null
	var camera: Camera3D = main.get_viewport().get_camera_3d() if main != null and main.is_inside_tree() else null
	if camera == null:
		work["error"] = "the scene has no camera"
		return
	var view: RobotView = main.find_child(RobotView.NODE_NAME, true, false) as RobotView
	if view == null:
		view = RobotView.new()
		frames.on_end(func() -> void: view.free())
	var picked: Dictionary = pick_robots(view)
	if picked.is_empty():
		work["error"] = "no two robot types to compare"
		return
	var sizer: RobotBursts = RobotBursts.new()
	sizer.set_looks(view.look_for)
	for which: String in ORDER:
		work["robots"][which] = picked[which]["id"]
		work["sizes"][which] = sizer.blast_radius(picked[which])
	sizer.free()
	if not frames.draws:
		work["skipped"] = "headless display: nothing is drawn"
		return
	var shown: Array[RobotBursts] = []
	frames.on_end(func() -> void: _drop(shown))
	var folder: String = runner.screenshots.dir.path_join(SHOT_FOLDER)
	var show: Dictionary = {"camera": camera, "look_for": view.look_for, "effects": view.effects(),
		"picked": picked, "folder": folder, "step": step.id, "runner": runner}
	_show(work, show, 0, shown, frames)


## The smallest and largest robot types as bursts `{"position", "radius",
## "start", "id"}` at the origin, from the robot data files and `view`'s looks,
## or empty when fewer than two types load.
static func pick_robots(view: RobotView) -> Dictionary:
	var found: Array[Dictionary] = []
	for file: String in DirAccess.get_files_at(ROBOTS_DIR):
		if not file.ends_with(".json"):
			continue
		var def: RobotDef = RobotDef.parse_json(FileAccess.get_file_as_string(ROBOTS_DIR.path_join(file)))
		if def != null:
			var drawn: float = def.radius * float(view.look_for(def.id)["scale"])
			found.append({"position": Vector3.ZERO, "radius": def.radius, "start": 0.0, "id": def.id, "drawn": drawn})
	if found.size() < 2:
		return {}
	found.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["drawn"]) < float(b["drawn"]))
	return {"small": found[0], "large": found[found.size() - 1]}


## Sets off blast `ORDER[index]` in a node of its own, so the first one's
## sparks are not in the second picture, and waits for its frame.
static func _show(work: Dictionary, show: Dictionary, index: int, shown: Array[RobotBursts],
		frames: AcceptanceFrameHook) -> void:
	_drop(shown)
	var camera: Camera3D = show["camera"]
	var eye: Transform3D = camera.global_transform
	var burst: Dictionary = (show["picked"][ORDER[index]] as Dictionary).duplicate()
	burst["position"] = eye * Vector3(0.0, 0.0, -AHEAD_M)
	var bursts: Array[Dictionary] = [burst]
	var effects: Dictionary = show["effects"]
	var blast: RobotBursts = RobotBursts.new()
	blast.name = "BlastSizesCheck"
	blast.set_looks(show["look_for"])
	camera.get_viewport().add_child(blast)
	shown.append(blast)
	blast.set_viewer(eye.origin)
	blast.show_bursts(bursts, effects, float(effects["burst_seconds"]) * SHARE)
	frames.next_drawn_frame(func(_drawn: bool, _at: int) -> void: _shot(work, show, index, shown, frames))


static func _shot(work: Dictionary, show: Dictionary, index: int, shown: Array[RobotBursts],
		frames: AcceptanceFrameHook) -> void:
	var runner: AcceptanceRunner = show["runner"]
	var got: Variant = runner.screenshots.grab.call() if runner.screenshots.grab.is_valid() else "nothing to take it with"
	var missing: String = AcceptanceEyeImage.missing_reason(got)
	if missing != "":
		work["skipped"] = "no image to save: %s" % missing
	else:
		var path: String = _save(got, show["folder"], "%s_blast_%s.png" % [show["step"], ORDER[index]])
		if path.begins_with("not saved"):
			work["error"] = path
		work["shots"][ORDER[index]] = path
	if index + 1 < ORDER.size() and work["skipped"] == "" and work["error"] == "":
		_show(work, show, index + 1, shown, frames)
		return
	_drop(shown)
	work["done"] = true


static func _drop(shown: Array[RobotBursts]) -> void:
	for blast: RobotBursts in shown:
		if is_instance_valid(blast):
			if blast.get_parent() != null:
				blast.get_parent().remove_child(blast)
			blast.free()
	shown.clear()


static func _judge(step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	var hook: AcceptanceFrameHook = runner.frame_hook() if runner != null else null
	var work: Dictionary = hook.results.get(CHECK, {}) if hook != null else {}
	if work.is_empty():
		return [AcceptanceReport.RESULT_FAIL, "no blast was set off: the check's frame work did not run"]
	if work["error"] != "":
		return [AcceptanceReport.RESULT_FAIL, work["error"]]
	measurements["robots"] = work["robots"]
	measurements["blast_radius_m"] = work["sizes"]
	var named: String = "%s blast %.2f m, %s blast %.2f m" % [work["robots"]["small"], work["sizes"]["small"],
		work["robots"]["large"], work["sizes"]["large"]]
	if float(work["sizes"]["large"]) <= float(work["sizes"]["small"]):
		return [AcceptanceReport.RESULT_FAIL, "the large robot's blast is not the bigger: %s" % named]
	if work["skipped"] != "":
		return AcceptanceEyeImage.missing_verdict(step, "%s; %s" % [work["skipped"], named])
	if not work["done"]:
		return [AcceptanceReport.RESULT_FAIL, "the blasts were not both drawn: %s" % named]
	measurements["blast_shots"] = work["shots"]
	var saved: PackedStringArray = []
	for which: String in ORDER:
		saved.append(str(work["shots"][which]).get_file())
	return [AcceptanceReport.RESULT_PASS, "%s, %.0f m ahead: %s" % [named, AHEAD_M, ", ".join(saved)]]


static func _save(image: Image, folder: String, file_name: String) -> String:
	DirAccess.make_dir_recursive_absolute(folder)
	var path: String = folder.path_join(file_name)
	var error: Error = image.save_png(path)
	return path if error == OK else "not saved: cannot write %s: %s" % [path, error_string(error)]
