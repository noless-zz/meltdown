extends RefCounted

## Shared constants and helpers for the fewer-words hub test files. They live in
## a base script rather than in one test file so the cases could be split by
## subject under the 300-line limit (issue #2123) while both files use one copy.


const SHIP_PATH: String = "res://data/ships/default_ship.json"
const ROLES_PATH: String = "res://data/crew/roles.json"


static func _texts(dir: String) -> Dictionary:
	var texts: Dictionary = {}
	for file: String in DirAccess.get_files_at(dir):
		if file.ends_with(".json"):
			texts[file] = FileAccess.get_file_as_string(dir.path_join(file))
	return texts


static func _ship() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(SHIP_PATH))


static func _roles() -> CrewRoles:
	return CrewRoles.parse_json(FileAccess.get_file_as_string(ROLES_PATH))


static func _hub(profile: Profile) -> HubText:
	return HubText.new(HubModel.create(HubConfig.load_shipped(), profile, _roles(),
		ComponentList.parse(_texts(ComponentList.COMPONENTS_DIR)), UpgradeTree.parse(_texts(UpgradeTree.UPGRADES_DIR)),
		Fitting.new(), _ship()))
