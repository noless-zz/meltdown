class_name DevMenuSpec
extends RefCounted

## The in-headset development menu's data file, `res://xr/dev_menu.json`
## (#753, ARC-4): which entries it shows and in what order, the control
## schemes the controls entry offers (#778), the words its entries show, and
## where it opens. The panel corner entry is retired (#1462).
##
##     {"entries": [{"kind": "comfort", "label": "Comfort"}, ...],
##      "schemes": ["thumbsticks", "gripped"],
##      "tunnel_text": "Test tunnel",
##      "seed_text": "Seed {seed}", "random_text": "Random seed"}
##
## `kind` is one of `KINDS`, each at most once. A missing or rejected file
## gives `fallback()`: the built-in entries. Each entry's built-in label, the
## texts it shows and what they mean are in its section's file (#2034):
## `DevMenuSpecTop` (the entries in no section and the menu-wide texts),
## `DevMenuSpecComfort`, `DevMenuSpecControls`, `DevMenuSpecMine`,
## `DevMenuSpecDisplay` and `DevMenuSpecTeam` (#3111; its kinds are there too). A new entry adds its kind here and its label and
## texts there, with a variable here for each text. `schemes` is optional and
## defaults to every `ControlSchemeSwitch.SCHEMES`; each must be one of them,
## at most once.
## `distance_m` (a number over 0) and `offset_m` (`[right, up]`) say where the
## menu opens from the head (#1206): its centre that far along the head's
## forward direction, then moved across the view; both optional.
## Each entry's optional `places` list says where it shows (#1450, `DevMenuPlaces`).
## `sections` (#1301, optional) groups entries under a row each:
## `[{"label": "Comfort", "entries": ["comfort", "break", ...]}, ...]`. Each
## named kind must be an entry, in at most one section; entries in no section
## stay on the top list after the section rows. `max_rows_visible` rows
## show at once and the list scrolls with the highlight; a label and its value
## should fit `max_row_chars` (a check for the shipped file, not a cut).
## `icons` (#1458, optional) names the base icon each row shows (`DevMenuIcons`).

const DEFAULT_FILE: String = "res://xr/dev_menu.json"
const KIND_LEVEL: String = "level"
const KIND_RESTART: String = "restart"
const KIND_CLOSE: String = "close"
const KIND_UPDATE: String = "update"
const KIND_CHECK_UPDATE: String = "check_update"  # Asks for a newer build now (DEV-8).
const KIND_CONTROLS: String = "controls"
const KIND_HANDS: String = "hands"
const KIND_PITCH: String = "pitch"
const KIND_COMFORT: String = "comfort"
const KIND_BREAK: String = "break"
const KIND_FLIGHT_TEST: String = "flight_test"
const KIND_REFRESH: String = "refresh"
const KIND_SWIVEL: String = "swivel"
const KIND_FOVEATION: String = "foveation"
const KIND_AUTO_LEVEL: String = "auto_level"
const KIND_RETURN: String = "return"
const KIND_MAP_PLACE: String = "map_place"
const KIND_MAP_TURN: String = "map_turn"
const KIND_CHECKLIST: String = "checklist"
const KIND_RENDER_SCALE: String = "render_scale"  # Shows the render scale; read-only (#1417).
const KIND_SKIN: String = "skin"
const KIND_LABELS: String = "labels"
const KIND_ACCEL: String = "accel_vignette"
const KIND_ACCEL_STRENGTH: String = "accel_strength"
const KIND_ROCK_SOFTEN: String = "rock_soften"  # The rock soften test switch (#2274).
const KIND_REMARKS: String = "remarks"  # Opens the Remarks page (#2831).
const KINDS: Array[String] = [KIND_LEVEL, KIND_RESTART, KIND_CLOSE, KIND_UPDATE, KIND_CHECK_UPDATE,
	KIND_CONTROLS, KIND_HANDS, KIND_PITCH, KIND_COMFORT, KIND_BREAK, KIND_FLIGHT_TEST,
	KIND_REFRESH, KIND_SWIVEL, KIND_FOVEATION, KIND_AUTO_LEVEL, KIND_RETURN, KIND_MAP_PLACE,
	KIND_MAP_TURN, KIND_CHECKLIST, KIND_RENDER_SCALE, KIND_SKIN, KIND_LABELS, KIND_ACCEL, KIND_ACCEL_STRENGTH,
	KIND_ROCK_SOFTEN, KIND_REMARKS,
	DevMenuSpecTeam.KINDS[0], DevMenuSpecTeam.KINDS[1], DevMenuSpecTeam.KINDS[2], DevMenuSpecTeam.KINDS[3]]
const COUNT_KEYS: Array[String] = ["max_rows_visible", "max_row_chars"]
## Each section file's built-in labels and texts (#2034), the top list's first.
const SECTION_LABELS: Array[Dictionary] = [DevMenuSpecTop.LABELS, DevMenuSpecComfort.LABELS,
	DevMenuSpecControls.LABELS, DevMenuSpecMine.LABELS, DevMenuSpecDisplay.LABELS,
	DevMenuSpecTeam.LABELS]
const SECTION_TEXTS: Array[Dictionary] = [DevMenuSpecTop.TEXTS, DevMenuSpecComfort.TEXTS,
	DevMenuSpecControls.TEXTS, DevMenuSpecMine.TEXTS, DevMenuSpecDisplay.TEXTS,
	DevMenuSpecTeam.TEXTS]
const PLACE_KEYS: Array[String] = ["distance_m", "offset_m"]

## Each entry as `{"kind": ..., "label": ...}`, top to bottom.
var entries: Array[Dictionary] = []
var schemes: Array[String] = ControlSchemeSwitch.SCHEMES.duplicate()
## The texts; `_init` sets each to its section file's built-in value.
var tunnel_text: String = ""
var seed_text: String = ""
var random_text: String = ""
var cancel_update_text: String = ""
var retry_update_text: String = ""
var right_handed_text: String = ""
var left_handed_text: String = ""
var normal_pitch_text: String = ""
var inverted_pitch_text: String = ""
var break_on_text: String = ""
var break_off_text: String = ""
var custom_text: String = ""
var refresh_90_text: String = ""
var refresh_120_text: String = ""
var refresh_note_text: String = ""
var swivel_on_text: String = ""
var swivel_off_text: String = ""
var swivel_custom_text: String = ""
var auto_level_on_text: String = ""
var auto_level_off_text: String = ""
var auto_level_preset_text: String = ""
var foveation_off_text: String = ""
var foveation_dynamic_text: String = ""
var foveation_note_text: String = ""
var map_hand_text: String = ""
var map_cockpit_text: String = ""
var map_fixed_text: String = ""
var map_follows_text: String = ""
var skin_refused_text: String = ""
var skin_in_use_text: String = ""
var skin_loading_text: String = ""
var labels_auto_text: String = ""
var labels_shown_text: String = ""
var labels_hidden_text: String = ""
var remarks_title_text: String = ""
var remarks_empty_text: String = ""
var remarks_clip_text: String = ""
var remarks_no_clip_text: String = ""
var remarks_delete_text: String = ""
var remarks_delete_all_text: String = ""
var remarks_confirm_text: String = ""
var remarks_no_clip_note_text: String = ""
var remarks_no_picture_note_text: String = ""
var remarks_share_text: String = ""
var remarks_shared_text: String = ""
var remarks_share_refused_text: String = ""
var remarks_share_unpacked_text: String = ""
var remarks_share_off_text: String = ""
var distance_m: float = 1.0
var offset_m: Vector2 = Vector2.ZERO
var info_title_text: String = ""
var confirm_return_text: String = ""
var confirm_leave_team_text: String = ""
var confirm_end_game_text: String = ""
var unmute_pilot_text: String = ""
var back_text: String = ""
## Each section as `{"label": ..., "kinds": [...]}`, top to bottom (#1301).
var sections: Array[Dictionary] = []
## Row to icon name: `back`, `section:<label>` or an entry kind (#1458).
var icons: Dictionary[String, String] = {}
## How many rows show at once, and how long a row's label and value may be (#1301).
var max_rows_visible: int = 6
var max_row_chars: int = 28
## Why the file was rejected; empty when it was read.
var error: String = ""


func _init() -> void:
	for texts: Dictionary in SECTION_TEXTS:
		for key: String in texts:
			set(key, texts[key])


## The built-in menu: every entry in `KINDS` order and the default place.
static func fallback() -> DevMenuSpec:
	var spec: DevMenuSpec = DevMenuSpec.new()
	for kind: String in KINDS:
		spec.entries.append({"kind": kind, "label": built_in_label(kind), DevMenuPlaces.KEY: DevMenuPlaces.ALL.duplicate()})
	return spec


## The label `kind` has in its section file, or "" for an unknown kind.
static func built_in_label(kind: String) -> String:
	for labels: Dictionary in SECTION_LABELS:
		if labels.has(kind):
			return labels[kind]
	return ""


## Every text key the file may set, section by section.
static func text_keys() -> Array[String]:
	var keys: Array[String] = []
	for texts: Dictionary in SECTION_TEXTS:
		keys.append_array(texts.keys())
	return keys


## Reads `path`; a missing or rejected file gives `fallback()` with `error`
## set and a warning naming the field.
static func load_file(path: String = DEFAULT_FILE) -> DevMenuSpec:
	var spec: DevMenuSpec = parse(FileAccess.get_file_as_string(path)) \
		if FileAccess.file_exists(path) else null
	var problem: String = "file not found" if spec == null else spec.error
	if problem == "":
		return spec
	push_warning("DevMenu uses the built-in entries; %s: %s" % [path, problem])
	var built_in: DevMenuSpec = fallback()
	built_in.error = problem
	return built_in


## Parses the text of a menu file; on a problem `error` names the field.
static func parse(text: String) -> DevMenuSpec:
	var spec: DevMenuSpec = DevMenuSpec.new()
	var json: JSON = JSON.new()
	if json.parse(text) != OK or typeof(json.data) != TYPE_DICTIONARY:
		spec.error = "not a JSON object"
		return spec
	var data: Dictionary = json.data
	var texts: Array[String] = text_keys()
	for key: Variant in data:
		if not (["entries", "schemes", "sections", "icons"] + PLACE_KEYS + texts
				+ COUNT_KEYS).has(str(key)):
			spec.error = "unknown key \"%s\"" % str(key)
			return spec
	spec.error = spec._read_entries(data.get("entries"))
	if spec.error == "" and data.has("schemes"):
		spec.error = DevMenuLists.read_schemes(data["schemes"], spec.schemes)
	if spec.error == "":
		spec.error = DevMenuLists.read_place(data, spec)
	if spec.error == "" and data.has("sections"):
		spec.error = spec._read_sections(data["sections"])
	if spec.error == "" and data.has("icons"):
		var kinds: Array[String] = []
		for entry: Dictionary in spec.entries:
			kinds.append(str(entry["kind"]))
		spec.error = DevMenuIcons.read(data["icons"], spec.sections, kinds, spec.icons)
	for key: String in COUNT_KEYS:
		if spec.error == "" and data.has(key):
			if not (data[key] is float or data[key] is int) or int(data[key]) < 1 \
					or float(data[key]) != float(int(data[key])):
				spec.error = "\"%s\" must be a whole number of at least 1" % key
			else:
				spec.set(key, int(data[key]))
	for key: String in texts:
		if spec.error == "" and data.has(key):
			if typeof(data[key]) != TYPE_STRING or (data[key] as String).strip_edges() == "":
				spec.error = "\"%s\" must be a non-empty string" % key
			else:
				spec.set(key, data[key])
	return spec


func _read_entries(value: Variant) -> String:
	if typeof(value) != TYPE_ARRAY or (value as Array).is_empty():
		return "\"entries\" must be a non-empty list"
	for item: Variant in value:
		if typeof(item) != TYPE_DICTIONARY:
			return "every entry must be an object"
		var entry: Dictionary = item
		if entry.keys().size() != (3 if entry.has(DevMenuPlaces.KEY) else 2) or not entry.has("kind") \
				or not entry.has("label"):
			return "an entry must have exactly \"kind\", \"label\" and optional \"places\""
		var kind: String = str(entry["kind"])
		if not KINDS.has(kind):
			return "unknown entry kind \"%s\"" % kind
		for seen: Dictionary in entries:
			if seen["kind"] == kind:
				return "entry kind \"%s\" given twice" % kind
		if typeof(entry["label"]) != TYPE_STRING or (entry["label"] as String).strip_edges() == "":
			return "entry \"%s\" needs a non-empty label" % kind
		var places: Array[String] = []
		var refused: String = DevMenuPlaces.read(entry, places)
		if refused != "":
			return refused
		entries.append({"kind": kind, "label": entry["label"], DevMenuPlaces.KEY: places})
	return ""


## The kind of every entry in a section; the rest belong to the top list.
func sectioned_kinds() -> Array[String]:
	var kinds: Array[String] = []
	for section: Dictionary in sections:
		kinds.append_array(section["kinds"])
	return kinds


func _read_sections(value: Variant) -> String:
	var listed: Array[String] = []
	for entry: Dictionary in entries:
		listed.append(str(entry["kind"]))
	return DevMenuSections.read(value, listed, sections)

