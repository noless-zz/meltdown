extends RefCounted

## A level file names its rooms (#2366, ARC-4, GEN-5): the optional `rooms`
## key reads into `module_ids` and `box_modules` as a generated level fills
## them, so g2 and the stress level are dressed like a generated mine; a bad
## entry is rejected naming the problem. Kept apart from `test_room_props.gd`
## so each file stays small.


func test_a_level_file_names_its_rooms() -> String:
	var level: LevelDef = LevelDef.parse_json(FileAccess.get_file_as_string("res://data/levels/g2_level.json"))
	if level.error != "":
		return "g2: %s" % level.error
	if str(level.module_ids) != str(["room_four_way", "room_four_way"]) \
			or str(level.box_modules) != str([-1, -1, -1, 0, 1, -1]):
		return "g2 reads modules %s over boxes %s" % [level.module_ids, level.box_modules]
	var stress: LevelDef = LevelDef.parse_json(FileAccess.get_file_as_string("res://data/levels/stress_level.json"))
	if stress.error != "" or str(stress.module_ids) != str(["room_four_way"]):
		return "the stress level reads modules %s (%s)" % [stress.module_ids, stress.error]
	var view: LevelView = LevelView.new()
	view.build(level.union, null, level.box_modules, level.module_ids)
	var result: String = ""
	for index: int in view.box_count():
		if (view.props_of(index) != null) != (index == 3 or index == 4):
			result = "g2 box %d props: %s" % [index, view.props_of(index) != null]
	view.free()
	return result


func test_bad_rooms_in_a_level_file_name_the_problem() -> String:
	var good: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/levels/g2_level.json"))
	var cases: Array[Array] = [
		["rooms", {"module": "room_four_way", "boxes": [3]}, "must be a list"],
		["rooms", [{"module": "room_four_way", "boxes": [9]}], "not a box of the level"],
		["rooms", [{"module": "room_four_way", "boxes": [3]}, {"module": "room_six_way", "boxes": [3]}],
				"already in a room"],
		["rooms", [{"module": "", "boxes": [3]}], "module id"],
		["rooms", [{"module": "room_four_way", "boxes": []}], "box indices"],
		["rooms", [{"module": "room_four_way", "boxes": [3], "turn": 1}], "turn"],
	]
	for case: Array in cases:
		var data: Dictionary = good.duplicate(true)
		data[case[0]] = case[1]
		var level: LevelDef = LevelDef.parse_json(JSON.stringify(data))
		if level.error == "" or not level.error.contains(case[2]):
			return "%s gave \"%s\", not naming %s" % [JSON.stringify(case[1]), level.error, case[2]]
	return ""
