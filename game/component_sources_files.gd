class_name ComponentSourcesFiles
extends RefCounted

## Reads the shipped data files into `ComponentSources` (#1540, CRF-1, CRF-7),
## because `core/` and `gen/` never open files: the robot files, the first run
## depth `data/gen/robots.json` places each type at, and the reactor's grant in
## `data/components/pickup.json`. It sits beside `SeedLevel`, whose readers it
## uses, so the answer is drawn from exactly the files a run's levels are
## built from. Read only (MP-2).
##
## Repair kinds (#1601, `ComponentDef.repair_amount`) are left out: a hull
## patch is spent when it is taken, never banked or crafted with, so it is no
## component a pilot needs a source for.

const PICKUP_FILE: String = "res://data/components/pickup.json"

## The sources; empty when a file was rejected.
var sources: ComponentSources = ComponentSources.new()
## The first rejected file as "<file name>: <its message>"; "" when all were read.
var error: String = ""


## `overrides` maps a `res://` path to the text to use in its place, so a test
## can break or change one file (`SeedLevel.read_text`).
static func load_shipped(overrides: Dictionary = {}) -> ComponentSourcesFiles:
	var loaded: ComponentSourcesFiles = ComponentSourcesFiles.new()
	var texts: Dictionary = SeedLevel.robot_texts(overrides)
	var plan: RobotPlan = RobotPlan.parse_json(SeedLevel.read_text(SeedLevel.ROBOTS_FILE, overrides), texts)
	if plan.error != "":
		loaded.error = "%s: %s" % [SeedLevel.ROBOTS_FILE.get_file(), plan.error]
		return loaded
	var pickup: ComponentPickup = ComponentPickup.parse_json(SeedLevel.read_text(PICKUP_FILE, overrides))
	if pickup.error != "":
		loaded.error = "%s: %s" % [PICKUP_FILE.get_file(), pickup.error]
		return loaded
	var kinds: ComponentList = _kinds(overrides)
	if kinds.error != "":
		loaded.error = kinds.error
		return loaded
	var robots: Array[RobotDef] = []
	for id: String in plan.all_types:
		# `RobotPlan.parse_json` already refused a type whose file does not parse.
		robots.append(RobotDef.parse_json(texts[id]))
	loaded.sources = ComponentSources.build(robots, plan.first_level_by_id(), pickup.reactor_grant,
		kinds.repairs.keys())
	return loaded


## Every kind file in the components folder, with `overrides` applied.
static func _kinds(overrides: Dictionary) -> ComponentList:
	var texts: Dictionary = {}
	for file: String in DirAccess.get_files_at(ComponentList.COMPONENTS_DIR):
		if file.ends_with(".json"):
			texts[file] = SeedLevel.read_text(ComponentList.COMPONENTS_DIR.path_join(file), overrides)
	return ComponentList.parse(texts)
