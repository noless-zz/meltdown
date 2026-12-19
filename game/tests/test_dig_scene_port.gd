extends RefCounted

## The hangar's port is a clear opening (#2723, RUN-1, RUN-3, CMF-8, DEV-7): the
## front wall fills the space round it and no more, whatever the port's height,
## and rock shows from its bottom to its top through the whole dig.

const FRAME: float = 1.0 / 72.0
## The shipped half height, a lower port and a higher one.
const HALF_HEIGHTS: Array[float] = [0.8, 0.5, 1.1]


static func _look(half_height: float) -> Dictionary:
	var look: Dictionary = DigScene.load_file()
	look["port_half_height_m"] = half_height
	return look


func test_the_shipped_port_height_is_among_those_tested() -> String:
	var shipped: float = float(DigScene.load_file()["port_half_height_m"])
	return "" if is_equal_approx(shipped, HALF_HEIGHTS[0]) else "the shipped port is %.2f m, not %.2f" % [
		shipped, HALF_HEIGHTS[0]]


func test_no_wall_stands_in_the_port_and_none_is_missing_round_it() -> String:
	for half_height: float in HALF_HEIGHTS:
		var look: Dictionary = _look(half_height)
		var dig: DigScene = DigScene.new(look)
		var dock: DockScene = DockScene.new({}, HubRoom.LAYER_BIT, look)
		var deeper: String = AcceptanceOpenPort.walls(dig.hangar_pieces(), look)
		var home: String = AcceptanceOpenPort.walls(dock.hangar_pieces(), look)
		dig.free()
		dock.free()
		if deeper != "" or home != "":
			return "half height %.1f m: dig: %s; dock: %s" % [half_height, deeper, home]
	return ""


func test_a_panel_over_the_port_or_short_of_it_is_found() -> String:
	var look: Dictionary = DigScene.load_file()
	var dig: DigScene = DigScene.new(look)
	var port_h: float = float(look["port_half_height_m"])
	var floor_y: float = float(look["floor_y_m"])
	var under: BoxMesh = null
	for each: MeshInstance3D in dig.hangar_pieces():
		if DigSceneHangar.kind_of(each) == "Front" and each.position.x == 0.0 and each.position.y < 0.0:
			under = each.mesh as BoxMesh
	under.size.y = port_h - floor_y  # As it was before #2723.
	var over: String = AcceptanceOpenPort.walls(dig.hangar_pieces(), look)
	under.size.y = (-port_h - floor_y) * 0.5
	var short: String = AcceptanceOpenPort.walls(dig.hangar_pieces(), look)
	dig.free()
	if not over.contains("covers the port"):
		return "the old panel over the port's bottom half was not found: '%s'" % over
	return "" if short.contains("hole") else "a panel short of the port was not found: '%s'" % short


func test_rock_shows_from_the_bottom_of_the_port_to_its_top_all_through_the_dig() -> String:
	for preset: int in [1, 2]:
		var dig: DigScene = DigScene.new()
		dig.start(preset, Transform3D.IDENTITY, 1, 2)
		var frames: int = ceili(maxf(dig.motion.min_seconds, dig.motion.stop_end()) / FRAME) + 2
		for frame: int in frames:
			var bare: String = AcceptanceOpenPort.rock(dig.hangar_pieces(), dig.look)
			if bare != "":
				dig.free()
				return "preset %d, frame %d: %s" % [preset, frame, bare]
			dig.advance(FRAME)
			dig.show_frame()
		dig.free()
	return ""


func test_missing_rock_is_found() -> String:
	var dig: DigScene = DigScene.new()
	dig.start(1, Transform3D.IDENTITY, 1, 2)
	var strips: Array[MeshInstance3D] = DigSceneHangar.rock_strips(dig.hangar_pieces())
	var kept: Array[float] = []
	for strip: MeshInstance3D in strips:
		kept.append(strip.position.y)
	var found: Array[String] = []
	# All above the port's middle, all below it, and one gone from the middle.
	for wrong: Callable in [func(y: float) -> float: return absf(y) + 0.5, func(y: float) -> float: return -absf(y) - 0.5,
			func(y: float) -> float: return 9.0 if absf(y) < 0.1 else y]:
		for i: int in strips.size():
			strips[i].position.y = wrong.call(kept[i])
		found.append(AcceptanceOpenPort.rock(dig.hangar_pieces(), dig.look))
	dig.free()
	if not found[0].contains("bottom") or not found[1].contains("top") or not found[2].contains("missing"):
		return "bare stretches of the port gave %s" % [found]
	return ""


## No piece tests depth: the one whose centre is farther from the eye, less its
## sorting offset, is drawn first. The seam must be, wherever the pilot's head is.
func test_the_seam_is_drawn_before_every_strip_from_a_moved_head() -> String:
	var dig: DigScene = DigScene.new()
	dig.start(1, Transform3D.IDENTITY, 1, 2)
	var seam: MeshInstance3D = null
	for each: MeshInstance3D in dig.hangar_pieces():
		if DigSceneHangar.kind_of(each) == "Seam":
			seam = each
	var problem: String = ""
	for eye: Vector3 in [Vector3.ZERO, Vector3(0.0, 0.6, 0.0), Vector3(0.0, -0.6, 0.0), Vector3(0.4, 0.4, -0.5)]:
		for strip: MeshInstance3D in DigSceneHangar.rock_strips(dig.hangar_pieces()):
			if eye.distance_to(strip.position) - strip.sorting_offset >= eye.distance_to(seam.position) - seam.sorting_offset:
				problem = "from %s the seam hides the rock strip at %.2f m" % [eye, strip.position.y]
	dig.free()
	return problem


func test_a_port_taller_than_the_hangar_is_rejected() -> String:
	var path: String = "user://t2723_dig.json"
	var values: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DigScene.DEFAULT_FILE))
	values["port_half_height_m"] = 1.3
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(values))
	file.close()
	var look: Dictionary = DigScene.load_file(path)
	DirAccess.remove_absolute(path)
	return "" if str(look.get("error", "")).contains("taller") else "a port through the floor was accepted"
