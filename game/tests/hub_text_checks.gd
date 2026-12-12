extends RefCounted

## Shared constants and helpers for the hub text test files. They live in a
## base script rather than in one test file so the cases could be split by
## subject under the 300-line limit (issue #2123) while both files use one copy.

const SHIP_PATH: String = "res://data/ships/default_ship.json"
const ROLES_PATH: String = "res://data/crew/roles.json"


static func _texts(dir: String) -> Dictionary:
	var texts: Dictionary = {}
	for file: String in DirAccess.get_files_at(dir):
		if file.ends_with(".json"):
			texts[file] = FileAccess.get_file_as_string(dir.path_join(file))
	return texts


static func _ship_data() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(SHIP_PATH))


static func _hub(profile: Profile = Profile.new(), config: HubConfig = HubConfig.load_shipped()) -> HubText:
	return HubText.new(HubModel.create(
		config,
		profile,
		CrewRoles.parse_json(FileAccess.get_file_as_string(ROLES_PATH)),
		ComponentList.parse(_texts(ComponentList.COMPONENTS_DIR)),
		UpgradeTree.parse(_texts(UpgradeTree.UPGRADES_DIR)),
		Fitting.new(),
		_ship_data()))


## Turns `hub` to page `id`.
static func _to_page(hub: HubText, id: String) -> void:
	while hub.page_id() != id:
		hub.turn_page(1)


## Moves the selection to the row whose action names `key` = `value`; false if none.
static func _select(hub: HubText, key: String, value: String, action: String = "") -> bool:
	hub.move(-1000)
	for i: int in 200:
		var picked: Dictionary = hub.selected()
		if picked.get(key, null) == value and (action == "" or picked.get("action") == action):
			return true
		var before: int = hub.selected_line()
		hub.move(1)
		if hub.selected_line() == before:
			return false
	return false
