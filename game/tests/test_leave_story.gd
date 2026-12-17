extends RefCounted

## One story for leaving a level (#2543, RUN-1, RUN-3, CRW-2, CMF-8, ARC-3,
## MP-2): going deeper (`DigScene`) and going home (`DockScene`) open on the
## same hangar pieces (`DigSceneHangar`), on every comfort preset, and each
## ends in its own ending: the depth dug down to with the rock stopped, or the
## clamps shut under "Returning to base" with the rock never moving.

const FRAME: float = 1.0 / 72.0


static func _dig(preset: int) -> DigScene:
	var dig: DigScene = DigScene.new()
	dig.start(preset, Transform3D.IDENTITY, 1, 2)
	return dig


static func _dock(preset: int) -> DockScene:
	var dock: DockScene = DockScene.new()
	dock.start(preset, Transform3D.IDENTITY)
	return dock


func test_the_shipped_files_load() -> String:
	var dock: Dictionary = DockScene.load_file()
	if dock.has("error"):
		return "the shipped dock scene is rejected: %s" % dock["error"]
	var hangar: Dictionary = DigScene.load_file()
	if hangar.has("error"):
		return "the shipped dig scene is rejected: %s" % hangar["error"]
	return ""


func test_both_paths_open_on_the_same_hangar_pieces_on_every_preset() -> String:
	for preset: int in [1, 2, 3, 4]:
		var dig: DigScene = _dig(preset)
		var dock: DockScene = _dock(preset)
		var deeper: Array[String] = DigSceneHangar.describe(dig.hangar_pieces())
		var home: Array[String] = DigSceneHangar.describe(dock.hangar_pieces())
		var hangar: Node3D = dock.get_node("Hangar") as Node3D
		var problem: String = ""
		if deeper.is_empty() or deeper != home:
			problem = "preset %d: the paths open on %d and %d pieces, %s" % [preset, deeper.size(), home.size(),
				"first apart: %s against %s" % [deeper[0], home[0]] if not deeper.is_empty() and not home.is_empty() else ""]
		elif hangar.transform != Transform3D.IDENTITY or (dig.get_node("Hangar") as Node3D).position != Vector3.ZERO:
			problem = "preset %d: a hangar stands off the head point on its first frame" % preset
		for kind: String in DigSceneHangar.PIECE_NAMES:
			if problem == "" and not deeper.any(func(shown: String) -> bool: return shown.begins_with(kind + " ")):
				problem = "the hangar has no %s" % kind
		dig.free()
		dock.free()
		if problem != "":
			return problem
	return ""


func test_going_deeper_ends_on_the_depth_with_the_rock_stopped() -> String:
	var dig: DigScene = _dig(3)
	var first: Array[String] = DigSceneHangar.describe(dig.hangar_pieces())
	var t: float = 0.0
	while not dig.motion.done(false) and t < 10.0:
		dig.advance(FRAME)
		dig.show_frame()
		t += FRAME
	var problem: String = ""
	if not dig.motion.done(false):
		problem = "the dig never ended"
	elif dig.readout_text() != "DEPTH 2" or dig.motion.speed() != 0.0:
		problem = "the dig ends on %s with the rock at %.2f m/s" % [dig.readout_text(), dig.motion.speed()]
	elif DigSceneHangar.describe(dig.hangar_pieces()) == first:
		problem = "the rock never streamed going deeper"
	dig.free()
	return problem


func test_going_home_ends_on_the_clamps_shut_under_its_sign_and_the_rock_holds() -> String:
	for preset: int in [1, 3]:
		var dock: DockScene = _dock(preset)
		var first: Array[String] = DigSceneHangar.describe(dock.hangar_pieces())
		var t: float = 0.0
		var problem: String = ""
		while not dock.motion.done(false) and t < 10.0:
			dock.advance(FRAME)
			dock.show_at(1.0)
			t += FRAME
			if DigSceneHangar.describe(dock.hangar_pieces()) != first:
				problem = "preset %d at %.2f s: the hangar or its rock moved going home" % [preset, t]
				break
		if problem == "" and dock.motion.clamps() < 1.0:
			problem = "preset %d: the scene may end with the clamps %.2f shut" % [preset, dock.motion.clamps()]
		if problem == "" and dock.sign_text() != "RETURNING TO BASE":
			problem = "the sign reads %s" % dock.sign_text()
		dock.free()
		if problem != "":
			return problem
	return ""


## The renderer's back-to-front key for a piece without the depth test: the
## eye's distance to its box centre less its `sorting_offset`; a smaller key
## draws later, on top. The scene starts at the eye, so its origin is the eye.
static func _sort_key(scene: Node3D, shown: MeshInstance3D) -> float:
	var to_scene: Transform3D = shown.transform
	var parent: Node = shown.get_parent()
	while parent != scene and parent is Node3D:
		to_scene = (parent as Node3D).transform * to_scene
		parent = parent.get_parent()
	return (to_scene * shown.get_aabb().get_center()).length() - shown.sorting_offset


## Going home, every guide light and clamp draws over the hangar, from the
## clamps' first pose to their last (#2543 review): with one priority and no
## depth test, the floor's nearer centre painted over the lights beyond it.
func test_the_clamps_and_guide_lights_draw_over_the_hangar() -> String:
	for preset: int in [1, 3]:
		var dock: DockScene = _dock(preset)
		var problem: String = ""
		var channel: Array[MeshInstance3D] = dock.channel_pieces()
		if channel.size() != 2 + int(dock.look["light_count"]):
			problem = "preset %d: %d clamps and lights" % [preset, channel.size()]
		for end: String in ["first", "last"]:
			if end == "last":
				var t: float = 0.0
				while not dock.motion.done(false) and t < 10.0:
					dock.advance(FRAME)
					t += FRAME
				dock.show_at(1.0)
			var nearest_hangar: float = INF
			for wall: MeshInstance3D in dock.hangar_pieces():
				nearest_hangar = minf(nearest_hangar, _sort_key(dock, wall))
			for each: MeshInstance3D in channel:
				if problem == "" and _sort_key(dock, each) >= nearest_hangar:
					problem = "preset %d, %s pose: %s sorts behind a hangar piece" % [preset, end, each.name]
		dock.free()
		if problem != "":
			return problem
	return ""


func test_the_sign_clamps_and_lights_stand_inside_the_hangar() -> String:
	var look: Dictionary = DockScene.load_file()
	var hangar: Dictionary = DigScene.load_file()
	var port: float = float(hangar["port_distance_m"])
	if float(look["sign_distance_m"]) >= port:
		return "the sign stands %.2f m away, beyond the port at %.2f m" % [look["sign_distance_m"], port]
	if absf(float(look["sign_y_m"])) > float(hangar["port_half_height_m"]):
		return "the sign is not in the port"
	if float(look["dock_distance_m"]) + float(look["flight_m"]) > port:
		return "the clamps start beyond the hangar's front wall"
	if float(look["channel_half_width_m"]) + 0.6 + 0.35 > float(hangar["hangar_half_width_m"]):
		return "the open clamps reach into the side walls"
	return ""


func test_a_flight_longer_than_the_least_time_is_rejected() -> String:
	var path: String = "user://t2543_dock.json"
	var values: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DockScene.DEFAULT_FILE))
	values["flight_seconds"] = float(values["min_seconds"]) + 1.0
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(values))
	file.close()
	var look: Dictionary = DockScene.load_file(path)
	DirAccess.remove_absolute(path)
	if not look.has("error") or not "flight_seconds" in str(look["error"]):
		return "a flight past the least time was accepted: %s" % look.get("error", "")
	return ""


## The scenes are views: nothing in them names the simulation, the run or a session (ARC-3, MP-2).
func test_the_scenes_write_no_simulation_state() -> String:
	for path: String in ["res://xr/dig_scene_hangar.gd", "res://xr/dock_scene.gd", "res://xr/dig_scene.gd"]:
		var source: String = FileAccess.get_file_as_string(path)
		for name: String in ["Sim", "RunState", "RunWiring", "LocalSession", "ShipState"]:
			var found: RegEx = RegEx.create_from_string("\\b%s\\b" % name)
			if found.search(source) != null:
				return "%s names %s" % [path, name]
	return ""
