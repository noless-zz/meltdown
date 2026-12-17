class_name ChecklistSwitch
extends RefCounted

## Which gate's checklist the board's switch button goes to next (#2389,
## DEV-6): the file after the one shown in name order, round again to the
## first, so G6 goes to G5 and G5 back to G6. Plain file names in, no nodes.


## The file after `shown` in `paths`, or "" when there is no other.
static func next_path(paths: Array[String], shown: String) -> String:
	if paths.size() < 2:
		return ""
	var at: int = paths.find(shown)
	return paths[(at + 1) % paths.size()] if at >= 0 else paths[0]


## The short name a button shows for `path`: "res://data/checklists/g5.json" is "G5"; "" for "".
static func short_name(path: String) -> String:
	return path.get_file().get_basename().to_upper()
