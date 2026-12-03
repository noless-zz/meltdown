extends RefCounted

## The m6 `skin_from_storage` step (#1725, SKN-4, DEV-6, decision record 0005):
## after m6's flight a pack is written into the game's storage, listed, applied
## by id and screenshotted, then `default` comes back and the pack's folder is
## removed. The flight and the screenshot need the real scene; here the step's
## place in the suite and the check's pack handling are driven directly, with
## the storage folder pointed at a scratch folder.

const CHECK: GDScript = preload("res://acceptance/checks/skin_from_storage_check.gd")
const PART_PATH: String = "res://acceptance/suites/m6/look.json"
const SCRATCH: String = "user://meltdown_test_skin_from_storage"


static func _step(id: String) -> AcceptanceStep:
	var suites: Array[AcceptanceSuite] = AcceptanceSuite.load_named("m6")
	if suites.size() != 1 or suites[0].error != "":
		return null
	for found: AcceptanceStep in suites[0].steps:
		if found.id == id:
			return found
	return null


func test_the_check_is_registered_and_the_step_flies_m6s_flight() -> String:
	if not AcceptanceCheckFiles.judges().has(CHECK.CHECK):
		return "no check file judges %s: %s" % [CHECK.CHECK, AcceptanceCheckFiles.problem()]
	if not FileAccess.get_file_as_string(PART_PATH).contains("\"id\": \"%s\"" % CHECK.CHECK):
		return "%s has no step %s" % [PART_PATH, CHECK.CHECK]
	var found: AcceptanceStep = _step(CHECK.CHECK)
	var walls: AcceptanceStep = _step("wall_material")
	if found == null or walls == null:
		return "steps found: %s %s, wall_material %s" % [CHECK.CHECK, found, walls]
	if found.replay_path != walls.replay_path or found.expected_hash != walls.expected_hash:
		return "the step flies %s to %d, not wall_material's flight" % [found.replay_path, found.expected_hash]
	for needed: String in ["final_hash", CHECK.CHECK, "no_script_errors"]:
		if not found.has_check(needed):
			return "the step does not check %s: %s" % [needed, found.checks]
	return ""


func test_the_pack_written_to_storage_is_listed_applied_and_removed() -> String:
	SkinRoots.storage = SCRATCH
	var dir: String = SCRATCH.path_join(CHECK.PACK_ID)
	var written: String = CHECK.write_pack(dir)
	var measurements: Dictionary = {}
	var verdict: Array = CHECK.judge_pack(measurements) if written == "" else []
	var active: String = Skins.active_id()
	Skins.apply(Skins.DEFAULT_ID)
	CHECK.remove_pack(dir)
	var left: bool = DirAccess.dir_exists_absolute(dir)
	DirAccess.remove_absolute(SCRATCH)
	SkinRoots.storage = SkinRoots.STORAGE_ROOT
	if written != "":
		return "the pack was not written: %s" % written
	if verdict[0] != AcceptanceReport.RESULT_PASS:
		return "the check judged %s" % [verdict]
	if active != CHECK.PACK_ID:
		return "%s was in use after the check" % active
	return "" if not left else "the pack's folder was left behind"


func test_a_refused_pack_fails_the_check() -> String:
	SkinRoots.storage = SCRATCH
	var dir: String = SCRATCH.path_join(CHECK.PACK_ID)
	CHECK.write_pack(dir)
	DirAccess.remove_absolute(dir.path_join("albedo.png"))
	var verdict: Array = CHECK.judge_pack({})
	Skins.apply(Skins.DEFAULT_ID)
	CHECK.remove_pack(dir)
	DirAccess.remove_absolute(SCRATCH)
	SkinRoots.storage = SkinRoots.STORAGE_ROOT
	if verdict[0] != AcceptanceReport.RESULT_FAIL or not String(verdict[1]).contains("is missing"):
		return "a pack missing its texture was judged %s" % [verdict]
	return ""
