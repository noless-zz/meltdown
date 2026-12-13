extends RefCounted

## The stress scene's view update cuts (#2237, PRF-2, PRF-8): a robot outside
## the eye's cone or in a box not drawn is neither posed nor painted, a console
## read-out whose numbers did not change is not laid out again, and the robot
## voices build a mix only for the voices that sound. Each keeps what is drawn
## or heard the same; only the work for nothing new is skipped.

const ROBOTS_DIR: String = "res://data/robots"
const VOICES: String = """{"max_voices": 3, "reference_m": 2, "far_cutoff_hz": 2000,
	"muffle_cutoff_hz": 600, "voices": {
	"drone": {"sound": "res://d.wav", "volume_db": -6, "pitch_min": 1.0, "pitch_max": 1.5,
		"range_m": 100, "muffle_db": -10}}}"""


static func _robot(position: Vector3) -> RobotState:
	return RobotState.new(RobotDef.parse_json(FileAccess.get_file_as_string("%s/drone.json" % ROBOTS_DIR)), position)


static func _voice_robot(position: Vector3) -> RobotState:
	var def: RobotDef = RobotDef.new()
	def.id = "drone"
	def.max_speed = 8.0
	return RobotState.new(def, position)


static func _list(robots: Array) -> Array[RobotState]:
	var typed: Array[RobotState] = []
	typed.assign(robots)
	return typed


func test_the_cone_holds_what_is_ahead_and_not_what_is_behind() -> String:
	var cone: ViewCone = ViewCone.new(Vector3.ZERO, Vector3.FORWARD)
	if not ViewCone.holds(cone, Vector3(0, 0, -10), 0.5):
		return "a point straight ahead is outside the cone"
	if not ViewCone.holds(cone, Vector3(10, 0, -2), 0.5):
		return "a point 79 degrees off centre is outside the cone"
	if ViewCone.holds(cone, Vector3(0, 0, 10), 0.5):
		return "a point straight behind is inside the cone"
	if ViewCone.holds(cone, Vector3(10, 0, 3), 0.5):
		return "a small thing 107 degrees off centre is inside the cone"
	if not ViewCone.holds(cone, Vector3(10, 0, 3), 6.0):
		return "a large thing reaching into the cone is outside it"
	if not ViewCone.holds(cone, Vector3(0, 0, 0.2), 0.5):
		return "a thing around the eye is outside the cone"
	if not ViewCone.holds(null, Vector3(0, 0, 10), 0.0):
		return "no cone must hold everything"
	return ""


func test_the_cone_is_wider_than_any_eye_sees() -> String:
	# The Quest 3 sees about 55 degrees off centre at most; both eyes share one cone.
	if ViewCone.HALF_ANGLE_DEG < 70.0:
		return "half angle %.0f leaves too little margin" % ViewCone.HALF_ANGLE_DEG
	return ""


func test_a_camera_cone_looks_along_the_cameras_minus_z() -> String:
	var turned: Transform3D = Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(1, 2, 3))
	var cone: ViewCone = ViewCone.of_camera(turned)
	if cone.eye.distance_to(Vector3(1, 2, 3)) > 1e-5 or cone.forward.distance_to(Vector3.LEFT) > 1e-5:
		return "camera cone at %s looking %s" % [cone.eye, cone.forward]
	return ""


func test_a_robot_behind_the_eye_is_hidden_and_not_posed_or_painted() -> String:
	var view: RobotView = RobotView.new()
	view.view_cone = ViewCone.new(Vector3.ZERO, Vector3.FORWARD)
	var robots: Array[RobotState] = _list([_robot(Vector3(0, 0, -10)), _robot(Vector3(0, 0, 10))])
	view.show_robots(robots, robots, 1.0)
	var behind_pose: Transform3D = view.node(1).transform
	robots[1].position = Vector3(0, 0, 12)
	view.show_robots(robots, robots, 1.0)
	var problem: String = ""
	if not view.node(0).visible:
		problem = "the robot ahead is hidden"
	elif view.node(1).visible:
		problem = "the robot behind is drawn"
	elif view.updated_last != 1:
		problem = "%d robots posed and painted; only the one ahead should be" % view.updated_last
	elif view.node(1).transform != behind_pose:
		problem = "the robot behind was posed"
	if problem == "":
		view.view_cone = null
		view.show_robots(robots, robots, 1.0)
		if not view.node(1).visible or view.node(1).position.distance_to(Vector3(0, 0, 12)) > 1e-4:
			problem = "the robot behind is not drawn where it is once it is in view"
	view.free()
	return problem


func test_a_robot_in_a_box_not_drawn_is_not_painted() -> String:
	var view: RobotView = RobotView.new()
	var level: Array[BoxBounds] = [BoxBounds.new(Vector3(-5, -5, -5), Vector3(5, 5, 5)),
		BoxBounds.new(Vector3(40, -5, -5), Vector3(60, 5, 5))]
	view.boxes = VisibleBoxes.new(BoxUnion.new(level))
	view.boxes.set_flags([true, false] as Array[bool])
	var robots: Array[RobotState] = _list([_robot(Vector3(0, 0, 0)), _robot(Vector3(50, 0, 0))])
	view.show_robots(robots, robots, 1.0)
	var problem: String = ""
	if not view.node(0).visible or view.node(1).visible:
		problem = "drawn: inside %s, outside %s" % [view.node(0).visible, view.node(1).visible]
	elif view.updated_last != 1:
		problem = "%d robots painted; the one in the hidden box should not be" % view.updated_last
	view.free()
	return problem


func test_an_unchanged_read_out_is_not_laid_out_again() -> String:
	var console: ConsoleReadouts = ConsoleReadouts.new(CockpitSpec.for_preset(ComfortPresetFiles.load_number(1)).readouts)
	var ship: ShipState = ShipState.new()
	ship.secondary_slots[0] = WeaponDef.parse_json(FileAccess.get_file_as_string("res://data/weapons/wisp_seeker.json"))
	ship.secondary.ids[0] = "wisp_seeker"
	ship.secondary.ammo[0] = 5
	var index: int = console.readouts.find(console.readout_showing(CockpitReadout.SECONDARY, 1))
	var face: ConsoleFaceView = console.face_view(index)
	console.show_values(ConsoleReadoutValues.take(ship, null, null))
	var laid: int = face.layouts
	for frame: int in 5:
		console.show_values(ConsoleReadoutValues.take(ship, null, null))
	var problem: String = ""
	if face.layouts != laid:
		problem = "five unchanged frames laid the row out %d more times" % (face.layouts - laid)
	ship.secondary.ammo[0] = 4
	console.show_values(ConsoleReadoutValues.take(ship, null, null))
	if problem == "" and face.layouts != laid + 1:
		problem = "a round spent laid the row out %d times, not once" % (face.layouts - laid)
	elif problem == "" and face.count_labels()[0].text != "4":
		problem = "the count shows %s after a round was spent" % face.count_labels()[0].text
	console.free()
	return problem


func test_only_the_voices_that_sound_are_built() -> String:
	var table: RobotVoiceTable = RobotVoiceTable.parse(VOICES)
	var list: Array = []
	for index: int in 20:
		list.append(_voice_robot(Vector3(float(20 - index), 0, 0)))
	var robots: Array[RobotState] = _list(list)
	var before: int = RobotVoicePicker.mixes_made
	var mixes: Array[RobotVoiceMix] = RobotVoicePicker.pick(table, robots, Vector3.ZERO, null)
	if RobotVoicePicker.mixes_made - before != 3:
		return "%d mixes built for 3 voices" % (RobotVoicePicker.mixes_made - before)
	if mixes.size() != 3 or mixes[0].robot_index != 19 or mixes[1].robot_index != 18 or mixes[2].robot_index != 17:
		return "voices %s; the three nearest are 19, 18, 17" % [mixes.map(func(m: RobotVoiceMix) -> int: return m.robot_index)]
	return ""


func test_equal_distances_still_go_to_the_lower_index() -> String:
	var table: RobotVoiceTable = RobotVoiceTable.parse(VOICES)
	var robots: Array[RobotState] = _list([_voice_robot(Vector3(9, 0, 0)), _voice_robot(Vector3(0, 5, 0)),
		_voice_robot(Vector3(5, 0, 0)), _voice_robot(Vector3(0, 0, 5)), _voice_robot(Vector3(1, 0, 0))])
	var mixes: Array[RobotVoiceMix] = RobotVoicePicker.pick(table, robots, Vector3.ZERO, null)
	var order: Array = mixes.map(func(m: RobotVoiceMix) -> int: return m.robot_index)
	if order != [4, 1, 2]:
		return "voices %s; nearest first with ties to the lower index is [4, 1, 2]" % [order]
	return ""
