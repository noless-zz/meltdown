extends RefCounted

## The mark over a talking pilot's ship is never hidden by a wall or the cockpit (#3340,
## MP-9, MP-10), and the check the other signs share (`remark_mark_checks.gd`) notices
## each part that could be. Those signs are held to it in the main scene, by
## `test_voice_sign_everywhere.gd` and `test_remark_everywhere.gd`.

const MARK_CHECKS: GDScript = preload("res://tests/remark_mark_checks.gd")


func test_the_word_and_the_loudspeaker_over_a_ship() -> String:
	var crew: CrewMarks = CrewMarks.create(ShipLook.load_file())
	var mark: PilotMark = crew.mark()
	var problem: String = ""
	for state: String in [PilotMark.AWAY, PilotMark.DROPPED]:
		for how: String in [PilotMark.HEARD, PilotMark.TOO_FAR]:
			crew.show_mark(state)
			crew.show_talking(how)
			for part: GeometryInstance3D in [mark, mark.speaker] as Array[GeometryInstance3D]:
				if problem == "":
					problem = MARK_CHECKS.depth_problem(part) if MARK_CHECKS.is_shown(part) else "%s is not shown" % part.name
	crew.free()
	return problem


func test_a_part_that_a_wall_could_hide_is_noticed() -> String:
	var label: Label3D = Label3D.new()
	var over: StandardMaterial3D = StandardMaterial3D.new()
	over.no_depth_test = true
	var behind: StandardMaterial3D = StandardMaterial3D.new()
	var box: BoxMesh = BoxMesh.new()
	var part: MeshInstance3D = MeshInstance3D.new()
	part.mesh = box
	var problem: String = "" if MARK_CHECKS.depth_problem(label) != "" else "words"
	if MARK_CHECKS.depth_problem(part) == "":
		problem = "a mesh without a material"
	box.material = behind
	if MARK_CHECKS.depth_problem(part) == "":
		problem = "a mesh's own material"
	box.material = over
	if MARK_CHECKS.depth_problem(part) != "":
		return _freed([label, part], "a mesh drawn over all is called hidden")
	part.material_override = behind  # It hides the mesh's own.
	if MARK_CHECKS.depth_problem(part) == "":
		problem = "a material over the mesh's own"
	over.next_pass = behind
	part.material_override = over
	if MARK_CHECKS.depth_problem(part) == "":
		problem = "a second pass"
	return _freed([label, part], "" if problem == "" else "not noticed: %s" % problem)


static func _freed(nodes: Array[Node], problem: String) -> String:
	for node: Node in nodes:
		node.free()
	return problem
