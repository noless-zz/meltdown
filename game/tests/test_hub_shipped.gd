extends RefCounted

## `HubShipped` (#2262, PRF-2, CRW-2): the home base's shipped files are read
## once, before the opening, and a second opening reads none of them; what is
## kept is what reading them afresh gives.

const THREE_LEVELS: String = "{\"first_levels\": 3, \"cap\": 3, \"curve\": \"plus_one\", \"seed_salt\": 2654435769}"
const PROFILE_PATH: String = "user://t2262_profile.json"
const FITTING_PATH: String = "user://t2262_fitting.json"
const SCRATCH_DIR: String = "user://t2262_upgrades"


func _clean() -> void:
	for path: String in [PROFILE_PATH, FITTING_PATH]:
		for each: String in [path, SafeFileWrite.temp_path(path)]:
			if FileAccess.file_exists(each):
				DirAccess.remove_absolute(each)
	if DirAccess.dir_exists_absolute(SCRATCH_DIR):
		for file: String in DirAccess.get_files_at(SCRATCH_DIR):
			DirAccess.remove_absolute(SCRATCH_DIR.path_join(file))
		DirAccess.remove_absolute(SCRATCH_DIR)


func _run() -> RunWiring:
	_clean()
	var run: RunWiring = RunWiring.new(12345, ProfileStore.new(PROFILE_PATH),
		func() -> int: return 77, THREE_LEVELS, false)
	run.ship.fittings = FittingStore.new(FITTING_PATH)
	return run


func _reads() -> Dictionary[String, int]:
	var copy: Dictionary[String, int] = {}
	copy.assign(HubShipped.reads)
	return copy


func test_warm_reads_each_shipped_file_once() -> String:
	HubShipped.forget()
	var before: Dictionary[String, int] = _reads()
	HubShipped.warm()
	HubShipped.warm()
	for kind: String in ["config", "parts", "tree", "components"]:
		var read: int = HubShipped.reads.get(kind, 0) - before.get(kind, 0)
		if read != 1:
			return "warming twice read the %s %d times, not once" % [kind, read]
	if HubShipped.config() != HubShipped.config() or HubShipped.parts() != HubShipped.parts():
		return "the kept hub file or part facts are not the same object each time"
	return ""


func test_the_opening_after_warming_reads_nothing() -> String:
	HubShipped.forget()
	HubShipped.warm()
	var config: HubConfig = HubShipped.config()
	if config.error != "":
		return "the shipped hub file is rejected: %s" % config.error
	var before: Dictionary[String, int] = _reads()
	var first: HubModel = HubOpening.model_for(_run(), config, ComponentList.COMPONENTS_DIR)
	var second: HubModel = HubOpening.model_for(_run(), HubShipped.config(), ComponentList.COMPONENTS_DIR)
	_clean()
	if _reads() != before:
		return "two openings after warming read files: %s, before %s" % [HubShipped.reads, before]
	if first.tree != second.tree or first.parts != second.parts or first.components != second.components:
		return "the second opening did not reuse the kept tree, part facts and components"
	if first.profile == second.profile:
		return "two runs' openings share a profile"
	return ""


func test_kept_files_match_a_fresh_read() -> String:
	HubShipped.forget()
	var tree: UpgradeTree = HubShipped.tree(UpgradeTree.UPGRADES_DIR)
	var fresh: UpgradeTree = UpgradeTree.parse(RunShip.upgrade_texts(UpgradeTree.UPGRADES_DIR))
	if tree.error != "" or tree.upgrades.size() != fresh.upgrades.size() or tree.upgrades.is_empty():
		return "the kept tree has %d upgrades (%s), a fresh read %d" % [tree.upgrades.size(), tree.error,
			fresh.upgrades.size()]
	var components: ComponentList = HubShipped.components(ComponentList.COMPONENTS_DIR)
	if components.ids() != ComponentList.parse(RunShip.upgrade_texts(ComponentList.COMPONENTS_DIR)).ids():
		return "the kept components differ from a fresh read"
	var parts: HubPartInfo = HubShipped.parts()
	var sources: ComponentSources = ComponentSourcesFiles.load_shipped().sources
	if parts.sources.kinds() != sources.kinds() or parts.sources.kinds().is_empty():
		return "the kept part facts give sources for %s, a fresh read %s" % [parts.sources.kinds(), sources.kinds()]
	if parts.weapons.keys() != HubPartInfo.load_shipped().weapons.keys():
		return "the kept part facts name other weapons than a fresh read"
	return ""


func test_a_folder_outside_res_is_read_each_time() -> String:
	_clean()
	DirAccess.make_dir_recursive_absolute(SCRATCH_DIR)
	var before: int = HubShipped.reads.get("tree", 0)
	HubShipped.tree(SCRATCH_DIR)
	HubShipped.tree(SCRATCH_DIR)
	var read: int = HubShipped.reads.get("tree", 0) - before
	_clean()
	if read != 2:
		return "a user:// folder's tree was read %d times in two calls, not afresh each time" % read
	return ""


func test_forget_reads_again() -> String:
	HubShipped.warm()
	var kept: HubConfig = HubShipped.config()
	HubShipped.forget()
	var again: HubConfig = HubShipped.config()
	HubShipped.warm()
	if again == kept:
		return "after forget the hub file was not read again"
	return ""
