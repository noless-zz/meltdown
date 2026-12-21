extends RefCounted

## `AcceptanceDockPieces` (#2653, CRW-2, CMF-8, DEV-6): the shipped docking
## scene passes on a still and a flying preset, and a bay that lost a piece,
## hides one, or leaves one short of its place is failed by the piece's name.
## A piece taken out of the file itself is failed by its role's count (#2722).

const FRAME: float = 1.0 / 72.0
const PRESETS: Array[int] = [1, 2]
const BayStandIn: GDScript = preload("res://tests/dock_bay_stand_in.gd")
const COPY_PATH: String = "user://t2722_dock_scene_copy.json"


## The whole scene on `preset` after `change`: [the first undrawn line, the misplaced line].
static func _play(preset: int, change: Callable = Callable(), look: Dictionary = {}) -> Array[String]:
	var bay: AcceptanceDockPieces = AcceptanceDockPieces.new()
	var dock: DockScene = DockScene.new(look)
	if change.is_valid():
		change.call(dock)
	dock.start(preset, Transform3D(Basis(Vector3.UP, 0.7), Vector3(1.0, 1.6, 2.0)))
	var undrawn: String = bay.undrawn(dock)
	while not dock.motion.done(false):
		dock.advance(FRAME)
		dock.show_at(1.0)
		if undrawn == "":
			undrawn = bay.undrawn(dock)
	var found: Array[String] = [undrawn, bay.misplaced(dock)]
	dock.free()
	return found


func test_the_shipped_scene_passes_and_every_required_role_is_looked_for() -> String:
	var bay: AcceptanceDockPieces = AcceptanceDockPieces.new()
	if bay.error != "":
		return bay.error
	for role: String in DockScenePieces.REQUIRED_ROLES:
		if DockScenePieces.named(bay.pieces, role).is_empty():
			return "no %s is looked for" % role
	for preset: int in PRESETS:
		var found: Array[String] = _play(preset)
		if found[0] + found[1] != "":
			return "preset %d: %s" % [preset, found]
	return ""


func test_a_removed_piece_is_named_whichever_it_is() -> String:
	var bay: AcceptanceDockPieces = AcceptanceDockPieces.new()
	for piece: Dictionary in bay.pieces:
		var want: String = "%s '%s' is missing" % [piece["role"], piece["name"]]
		for preset: int in PRESETS:
			var found: Array[String] = _play(preset, BayStandIn.remove.bind(piece["name"]))
			if found[0] != want or found[1] != want:
				return "preset %d without %s: %s" % [preset, piece["name"], found]
	return ""


func test_a_piece_stopped_half_way_is_named_though_it_is_drawn() -> String:
	var bay: AcceptanceDockPieces = AcceptanceDockPieces.new()
	for piece: Dictionary in bay.pieces:
		var found: Array[String] = _play(2, BayStandIn.stop_half_way.bind(piece["name"]))
		if found[0] != "" or not found[1].begins_with("%s '%s' ended " % [piece["role"], piece["name"]]):
			return "%s stopped half way: %s" % [piece["name"], found]
	return ""


func test_a_piece_that_is_there_but_does_not_show_is_named() -> String:
	var door: String = "Bay door left"
	var hides: Dictionary[String, Callable] = {
		"is hidden": func(dock: DockScene) -> void: BayStandIn.node(dock, door).visible = false,
		"render layers 1,": func(dock: DockScene) -> void: BayStandIn.node(dock, door).layers = 1,
		"in size": func(dock: DockScene) -> void: BayStandIn.node(dock, door).scale = Vector3.ONE * 0.01,
		"is see-through": func(dock: DockScene) -> void: BayStandIn.node(dock, door).material_override = null,
	}
	for words: String in hides:
		var found: Array[String] = _play(1, hides[words])
		if not found[0].begins_with("bay_door '%s' " % door) or not found[0].contains(words):
			return "%s: %s" % [words, found]
	return ""


## The file itself lost a leaf, so nothing lists it; the port shows the hole.
func test_doors_that_do_not_cover_the_port_are_failed() -> String:
	var bay: AcceptanceDockPieces = AcceptanceDockPieces.new()
	bay.pieces = []
	for gone: Array in [["Bay door left", "from -1.40 to -0.03 m"], ["Bay door right", "from 0.03 to 1.40 m"]]:
		var look: Dictionary = DockScene.load_file()
		look["pieces"] = (look["pieces"] as Array).filter(func(p: Dictionary) -> bool: return p["name"] != gone[0])
		var dock: DockScene = DockScene.new(look)
		dock.start(1, Transform3D.IDENTITY)
		dock.advance(dock.motion.flight_seconds)
		dock.show_at(1.0)
		var found: String = bay.misplaced(dock)
		dock.free()
		if not found.begins_with("the bay doors leave the port open") or not found.contains(gone[1]):
			return "without %s in the file: \"%s\"" % [gone[0], found]
	return ""


## A piece taken out of a copy of the scene's file leaves fewer of its role
## than the step's data says the bay has (#2722): the check names both counts.
func test_a_piece_taken_out_of_the_file_is_failed_by_its_role_and_both_counts() -> String:
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DockScene.DEFAULT_FILE))
	var counts: Variant = AcceptanceDockPieces.load_counts()
	if counts is String:
		return counts
	var problem: String = ""
	for piece: Dictionary in raw["pieces"]:
		var role: String = piece["role"]
		if problem != "" or not DockScenePieces.REQUIRED_ROLES.has(role):
			continue
		var copy: Dictionary = raw.duplicate(true)
		copy["pieces"] = (copy["pieces"] as Array).filter(func(p: Dictionary) -> bool: return p["name"] != piece["name"])
		_write(COPY_PATH, JSON.stringify(copy))
		var found: String = AcceptanceDockPieces.new(COPY_PATH).error
		var want: String = "%s has %d %s pieces, the bay has %d" % [COPY_PATH, int(counts[role]) - 1, role, counts[role]]
		if found != want:
			problem = "without %s: \"%s\", not \"%s\"" % [piece["name"], found, want]
	DirAccess.remove_absolute(COPY_PATH)
	return problem


func test_the_counts_match_the_shipped_bay_and_a_bad_count_is_named() -> String:
	var counts: Variant = AcceptanceDockPieces.load_counts()
	var bay: AcceptanceDockPieces = AcceptanceDockPieces.new()
	for role: String in DockScenePieces.REQUIRED_ROLES:
		if counts is String or int(counts[role]) != DockScenePieces.named(bay.pieces, role).size():
			return "the step's counts %s do not match the shipped bay" % [counts]
	var problem: String = ""
	for text: String in ["{}", "{\"bay_pieces\": {\"cradle\": 4, \"clamp\": 2}}",
			"{\"bay_pieces\": {\"cradle\": 4, \"clamp\": 0, \"bay_door\": 4}}",
			"{\"bay_pieces\": {\"cradle\": 4, \"clamp\": 1.5, \"bay_door\": 4}}"]:
		_write(COPY_PATH, text)
		var read: Variant = AcceptanceDockPieces.load_counts(COPY_PATH)
		if not read is String or not (read as String).contains("bay_pieces"):
			problem = "%s was read as %s" % [text, read]
		elif AcceptanceDockPieces.new(DockScene.DEFAULT_FILE, COPY_PATH).error != read:
			problem = "a bay judged with %s is not rejected" % text
	DirAccess.remove_absolute(COPY_PATH)
	return problem


static func _write(path: String, text: String) -> void:
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()
