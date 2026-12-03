extends RefCounted

## The `skin_from_storage` check (#1725, SKN-4, SKN-3, ARC-3, DEV-6, decision
## records 0005 and 0014), lane-a's file under `acceptance/checks/`. In
## `suites/m6/look.json` it has its own step:
##
##     {"id": "skin_from_storage", "replay": "res://acceptance/replays/frame_budget_flight.replay",
##      "checks": ["final_hash", "skin_from_storage", "no_script_errors"], "expected_hash": ...}
##
## After the replay a small pack is written into the game's storage
## (`user://meltdown_skins/<PACK_ID>`), as `tools/push_skin.ps1` would leave it: a
## manifest and one generated PNG, made here because the build carries no test
## files and imported PNGs are not readable as plain files. It must be listed
## by `Skins.available()` without a reason, applied by id alone and dress the
## mine walls. The view is saved as `<step id>_pack.png` under `m6/`; then
## `default` is put back and the pack's folder removed, whatever happened.
## A screenshot that cannot be taken (headless) is noted and never fails the
## step. The pack is view only, so `final_hash` shows the simulation is untouched.

const CHECK: String = "skin_from_storage"
const PACK_ID: String = "acceptance_storage_skin"
const SLOT: String = "mine_wall_rock.albedo"
const SHOT_FOLDER: String = "m6"
## Small, square and a power of two: well inside the slot list's limits.
const TEXTURE_PX: int = 64


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func _judge(step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	if not runner.flown():
		return [AcceptanceReport.RESULT_FAIL, "no replay was flown"]
	var dir: String = SkinRoots.storage.path_join(PACK_ID)
	var written: String = write_pack(dir)
	var verdict: Array = [AcceptanceReport.RESULT_FAIL, "cannot write the pack: %s" % written]
	if written == "":
		verdict = judge_pack(measurements)
		if verdict[0] == AcceptanceReport.RESULT_PASS:
			measurements["screenshot"] = _shot(runner, "%s_pack.png" % step.id)
			verdict[1] = "%s; screenshot: %s" % [verdict[1], measurements["screenshot"]]
	Skins.apply(Skins.DEFAULT_ID)
	remove_pack(dir)
	measurements["active_after"] = Skins.active_id()
	if Skins.active_id() != Skins.DEFAULT_ID and verdict[0] == AcceptanceReport.RESULT_PASS:
		return [AcceptanceReport.RESULT_FAIL, "default did not come back: %s is in use" % Skins.active_id()]
	return verdict


## Whether the pack written to storage is listed, taken by id and on the walls.
static func judge_pack(measurements: Dictionary) -> Array:
	var listed: Dictionary = {}
	for entry: Dictionary in Skins.available():
		if entry["id"] == PACK_ID and entry["source"] == SkinRoots.SOURCE_STORAGE:
			listed = entry
	measurements["listed"] = listed
	if listed.is_empty():
		return [AcceptanceReport.RESULT_FAIL, "%s is not listed from %s" % [PACK_ID, SkinRoots.storage]]
	if listed["reason"] != "":
		return [AcceptanceReport.RESULT_FAIL, "listed but refused: %s" % listed["reason"]]
	var reason: String = Skins.apply(PACK_ID)
	measurements["active"] = Skins.active_id()
	if reason != "":
		return [AcceptanceReport.RESULT_FAIL, "refused when applied: %s" % reason]
	if Skins.active_id() != PACK_ID:
		return [AcceptanceReport.RESULT_FAIL, "%s is in use, not %s" % [Skins.active_id(), PACK_ID]]
	if Skins.texture(SLOT) == null:
		return [AcceptanceReport.RESULT_FAIL, "the pack's %s texture did not load" % SLOT]
	return [AcceptanceReport.RESULT_PASS, "%s from %s listed as \"%s\" and applied" % [
		PACK_ID, SkinRoots.storage, listed["name"]]]


## Writes the test pack into `dir`; "" or what failed.
static func write_pack(dir: String) -> String:
	remove_pack(dir)
	var error: Error = DirAccess.make_dir_recursive_absolute(dir)
	if error != OK:
		return "cannot make %s: %s" % [dir, error_string(error)]
	var image: Image = Image.create(TEXTURE_PX, TEXTURE_PX, false, Image.FORMAT_RGB8)
	for y: int in TEXTURE_PX:
		for x: int in TEXTURE_PX:
			# Wide stripes, so the screenshot shows at a glance the walls changed.
			image.set_pixel(x, y, Color(0.85, 0.25, 0.6) if ((x >> 4) + (y >> 4)) % 2 == 0 else Color(0.15, 0.8, 0.75))
	error = image.save_png(dir.path_join("albedo.png"))
	if error != OK:
		return "cannot write albedo.png: %s" % error_string(error)
	var manifest: Dictionary = {"id": PACK_ID, "name": "Acceptance pack from storage", "slots": {
		SLOT: {"file": "albedo.png", "source": "stripes drawn by skin_from_storage_check.gd (#1725)",
			"generator": "Godot Image.save_png, no image model", "licence": "CC0-1.0"}}}
	var out: FileAccess = FileAccess.open(dir.path_join(SkinPack.MANIFEST), FileAccess.WRITE)
	if out == null:
		return "cannot write %s: %s" % [SkinPack.MANIFEST, error_string(FileAccess.get_open_error())]
	out.store_string(JSON.stringify(manifest, "\t"))
	out.close()
	return ""


## Removes the test pack's files and folder; other packs in storage stay.
static func remove_pack(dir: String) -> void:
	if not DirAccess.dir_exists_absolute(dir):
		return
	for file: String in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(file))
	DirAccess.remove_absolute(dir)


static func _shot(runner: AcceptanceRunner, file: String) -> String:
	if DisplayServer.get_name() == "headless":
		return "skipped %s: headless display, nothing is drawn" % file
	RenderingServer.force_draw(true, 0.0)
	var got: Variant = runner.screenshots.grab.call() if runner.screenshots.grab.is_valid() else "nothing to take it with"
	if not got is Image:
		return "skipped %s: %s" % [file, str(got)]
	var folder: String = runner.screenshots.dir.path_join(SHOT_FOLDER)
	DirAccess.make_dir_recursive_absolute(folder)
	var path: String = folder.path_join(file)
	var error: Error = (got as Image).save_png(path)
	return path if error == OK else "skipped %s: cannot write %s: %s" % [file, path, error_string(error)]
