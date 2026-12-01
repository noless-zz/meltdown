class_name ConsoleReadoutLook
extends RefCounted

## How the console's read-outs draw their values as pictures (#1686, playtest
## #1653, GFX-2, CMB-1, SLV-1, ARC-4): the owner asked for "more graphic
## representation", pictures first and words only as short captions, as on the
## home base (#1539). Read from `res://xr/console_readout_look.json`:
##
##     {"icon_deg": 1.7, "row_y_share": 0.16, "caption_y_share": -0.22,
##      "count_gap_share": 0.15, "item_gap_share": 0.45, "mark_share": 0.5,
##      "min_scale": 0.6, "text_limit": 8, "carried_max": 3,
##      "empty_rounds_color": [r, g, b],
##      "fire_mark": <icon>, "empty_slot": <icon>, "miner": <icon>}
##
## Sizes are angles or shares, so every cockpit draws them alike at its own
## distance. The weapons, parts and components draw the home base's own icons
## (`HubIcons`), so a weapon looks the same in the Fitting bay and on the
## console; the three icons here are the ones the home base has no use for.
## Each is a `HubIconParts` icon. A rejected file keeps the defaults below and
## names the problem in `error`. View only (ARC-3).

const DEFAULT_FILE: String = "res://xr/console_readout_look.json"
const SHIP_PARTS_DIR: String = "res://data/ship_parts"
## Each number's key and its allowed range.
const RANGES: Dictionary[String, Array] = {
	"icon_deg": [0.8, 3.0],
	"row_y_share": [-0.5, 0.5],
	"caption_y_share": [-0.5, 0.5],
	"count_gap_share": [0.0, 1.0],
	"item_gap_share": [0.0, 2.0],
	"mark_share": [0.2, 1.0],
	"min_scale": [0.3, 1.0],
	"text_limit": [3.0, 12.0],
	"carried_max": [1.0, 6.0],
}
const ICON_KEYS: Array[String] = ["fire_mark", "empty_slot", "miner"]
## Icon keys the read-outs ask for besides the home base's "group/id".
const MINER: String = "look/miner"
const EMPTY_SLOT: String = "look/empty_slot"

var numbers: Dictionary[String, float] = {
	"icon_deg": 1.7, "row_y_share": 0.16, "caption_y_share": -0.22, "count_gap_share": 0.15,
	"item_gap_share": 0.45, "mark_share": 0.5, "min_scale": 0.6, "text_limit": 8.0, "carried_max": 3.0,
}
var empty_rounds_color: Color = Color(1.0, 0.45, 0.3)
## By `ICON_KEYS`, as `HubIconParts.parse` gives them.
var icons: Dictionary[String, Dictionary] = {}
## The home base's icon set the weapons, parts and components are drawn from.
var hub_icons: HubIcons = null
## Set when the file was rejected; empty otherwise.
var error: String = ""

static var _shared: ConsoleReadoutLook = null
static var _part_kinds: Dictionary[String, String] = {}


func _init() -> void:
	for key: String in ICON_KEYS:
		icons[key] = {"color": Color(0.7, 0.72, 0.75), "parts": [{"shape": "ring", "size": Vector2(0.7, 0.7),
			"at": Vector2.ZERO, "turn_deg": 0.0, "color": Color(0.7, 0.72, 0.75)}]}


## The shipped look and icon set, read once.
static func shared() -> ConsoleReadoutLook:
	if _shared == null:
		_shared = load_file()
		if _shared.error != "":
			push_warning("The console draws its default read-outs; %s" % _shared.error)
	return _shared


static func load_file(path: String = DEFAULT_FILE) -> ConsoleReadoutLook:
	var look: ConsoleReadoutLook = ConsoleReadoutLook.new()
	if not FileAccess.file_exists(path):
		look.error = "no file at %s" % path
	else:
		look = parse_json(FileAccess.get_file_as_string(path))
	look.hub_icons = HubIcons.load_file()
	return look


static func parse_json(text: String) -> ConsoleReadoutLook:
	var look: ConsoleReadoutLook = ConsoleReadoutLook.new()
	var json: JSON = JSON.new()
	if json.parse(text) != OK or typeof(json.data) != TYPE_DICTIONARY:
		look.error = "not a JSON object"
		return look
	var problem: String = look._read(json.data)
	if problem != "":
		look = ConsoleReadoutLook.new()
		look.error = problem
	return look


## The longest text a read-out may draw as a line: a count or a caption.
func text_limit() -> int:
	return int(numbers["text_limit"])


## The icon for `key`: `MINER` or `EMPTY_SLOT` from this file, else a home
## base "group/id" (the set's plain marker when it has none).
func icon(key: String) -> Dictionary:
	if key.begins_with("look/"):
		return icons.get(key.substr(5), icons["empty_slot"])
	var icon_set: HubIcons = hub_icons if hub_icons != null else HubIcons.parse("")
	var parts: PackedStringArray = key.split("/", true, 1)
	return icon_set.icon(parts[0], parts[1] if parts.size() > 1 else "")


## The home base icon key of held part `id`: its weapon, its utility module or
## its ship part family, in that order; a weapon key for an id none knows, so
## it still draws the set's plain marker.
func held_key(id: String) -> String:
	var icon_set: HubIcons = hub_icons if hub_icons != null else HubIcons.parse("")
	if icon_set.has_icon("weapon", id):
		return "weapon/" + id
	if icon_set.has_icon("utility", id):
		return "utility/" + id
	var kind: String = part_kinds().get(id, "")
	if kind != "" and icon_set.has_icon("part_family", kind):
		return "part_family/" + kind
	return "weapon/" + id


## The shipped ship parts' kinds by id, read once.
static func part_kinds() -> Dictionary[String, String]:
	if _part_kinds.is_empty() and DirAccess.dir_exists_absolute(SHIP_PARTS_DIR):
		for file: String in DirAccess.get_files_at(SHIP_PARTS_DIR):
			if not file.ends_with(".json"):
				continue
			var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(SHIP_PARTS_DIR.path_join(file)))
			if data is Dictionary and (data as Dictionary).has("kind"):
				_part_kinds[str(data.get("id", file.get_basename()))] = str(data["kind"])
	return _part_kinds


func _read(data: Dictionary) -> String:
	var known: Array = RANGES.keys() + ICON_KEYS + ["empty_rounds_color"]
	for key: Variant in data:
		if not known.has(str(key)):
			return "unknown key \"%s\"" % str(key)
	for key: Variant in known:
		if not data.has(key):
			return "missing key \"%s\"" % key
	for key: String in RANGES:
		var bounds: Array = RANGES[key]
		var value: Variant = data[key]
		if not HubIconParts.is_number(value) or float(value) < float(bounds[0]) or float(value) > float(bounds[1]):
			return "\"%s\" must be a number within %s..%s" % [key, bounds[0], bounds[1]]
		numbers[key] = float(value)
	for key: String in ["text_limit", "carried_max"]:
		if numbers[key] != floorf(numbers[key]):
			return "\"%s\" must be a whole number" % key
	var color: Variant = HubIconParts.color_of(data["empty_rounds_color"])
	if color == null:
		return "\"empty_rounds_color\" must be [red, green, blue], each within 0..1"
	empty_rounds_color = color
	for key: String in ICON_KEYS:
		var parsed: Dictionary = HubIconParts.parse(key, data[key])
		if parsed.has("error"):
			return parsed["error"]
		icons[key] = parsed
	return ""
