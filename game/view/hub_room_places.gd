class_name HubRoomPlaces
extends RefCounted

## The prop ids of the home base room that other parts find by name (#1767,
## CRW-2, ARC-4): where the stations will move to and where the pilot will
## walk. A misspelt one would leave a later part with nothing to find, so the
## room file is refused, with the field named, when an id is not snake_case,
## is given twice, or is not one of `ANCHOR_IDS` but reads like one. An anchor
## must be a prop, not a detail: details are merged into one mesh per material
## and cannot be found on their own.

const ANCHOR_IDS: Array[String] = ["workbench_bench", "log_billboard", "hangar_door", "tavern_doorway"]
## How alike (`String.similarity`, 0..1) an id may be to an anchor id before
## it is taken for a misspelling of it.
const MISSPELT_SIMILARITY: float = 0.8

static var _snake: RegEx = RegEx.create_from_string("^[a-z][a-z0-9_]*$")


## "" when the ids of `props` and `details` are sound; otherwise the first fault.
## A piece the file gives no id (`"named": false`) takes its field as its id
## and is found by no one, so only named pieces are judged.
static func problem(props: Array[Dictionary], details: Array[Dictionary]) -> String:
	var seen: Dictionary[String, String] = {}
	for key: String in ["props", "details"]:
		var pieces: Array[Dictionary] = props if key == "props" else details
		for i: int in pieces.size():
			var field: String = "%s[%d]" % [key, i]
			if not pieces[i].get("named", false):
				continue
			var found: String = id_problem(str(pieces[i]["id"]), key == "props")
			if found == "" and seen.has(pieces[i]["id"]):
				found = "is given twice (also %s)" % seen[pieces[i]["id"]]
			if found != "":
				return "%s: \"id\" \"%s\" %s" % [field, pieces[i]["id"], found]
			seen[pieces[i]["id"]] = field
	return ""


## "" when `id` may name a piece (a prop when `is_prop`), or what is wrong with it.
static func id_problem(id: String, is_prop: bool) -> String:
	if _snake.search(id) == null:
		return "must be snake_case: lower-case letters, digits and _"
	if ANCHOR_IDS.has(id):
		return "" if is_prop else "names a place: it must be a prop, not a detail"
	for anchor: String in ANCHOR_IDS:
		if id.begins_with(anchor + "_"):
			continue  # A piece of that place, such as its frame.
		if id.similarity(anchor) >= MISSPELT_SIMILARITY or id.replace("_", "") == anchor.replace("_", ""):
			return "is not a known place; is it a misspelt \"%s\"?" % anchor
	return ""
