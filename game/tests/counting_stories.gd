extends CrewStories

## The shipped stories, counting how often a crew's were worked out (#3367).

var asked: int = 0


func _init() -> void:
	var file: CrewStories = CrewStories.shipped(CrewRoles.parse_json(FileAccess.get_file_as_string(CrewRoles.ROLES_FILE)))
	texts = file.texts
	story_roles = file.story_roles


func of_roles(from_seed: int, roles: Array[String], brought: Dictionary[int, String],
		empty_places: Array[Dictionary]) -> Array[String]:
	asked += 1
	return super.of_roles(from_seed, roles, brought, empty_places)
