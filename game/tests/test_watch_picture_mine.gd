extends RefCounted

## What of the mine is shown for a watched teammate, and that the pilot's own
## view is as before when the watching ends (#3196, MP-10, GFX-3, GFX-4, GEN-5).
## A generated level, its robots and lamps, with the pilot's ship at the start and
## the watched one with the robot farthest from it.

const Levels := preload("res://tests/bot_sweep_levels.gd")
const LEVEL_SEED: int = 3
const TICK: float = 1.0 / 90.0


## The game's budget, whose `_process` finds the eye itself. Only the lights are
## handed over: outside a tree there is no group to read them from.
class HandedBudget extends LightBudget:
	var lamps: Array[Light3D] = []

	func advance(seconds: float, viewer: Vector3) -> void:
		step(lamps, seconds, viewer)


## The pilot's mine. Outside a tree no view finds the head camera by itself, so
## `frame` hands it over.
class Mine extends RefCounted:
	var world: Node3D = Node3D.new()
	var head: Camera3D = Camera3D.new()
	var view: LevelView = LevelView.new()
	var combat: CombatWiring = CombatWiring.new()
	var budget: HandedBudget = HandedBudget.new()
	var picture: WatchPicture = WatchPicture.new()
	var session: LocalSession = null
	var lamps: Array[Light3D] = []
	var walls: ShaderMaterial = null
	var far: int = -1
	var frames: int = 5000

	func _init() -> void:
		var levels: Levels = Levels.new(true)
		session = LocalSession.for_level(levels.level_of(levels.generate(LEVEL_SEED)))
		var rig: Node3D = Node3D.new()
		rig.name = "XRRig"
		head.name = "Camera"
		rig.add_child(head)
		world.add_child(rig)
		world.add_child(view)
		world.add_child(picture)
		view.build(session.sim.walls)
		combat.attach(world)
		rig.position = session.current_ship().position
		walls = view.walls_of(0).mesh.surface_get_material(0) as ShaderMaterial
		if walls == null:
			walls = view.walls_of(0).get_active_material(0) as ShaderMaterial
		var most: float = -1.0
		for index: int in session.current_robots().size():
			var away: float = session.current_robots()[index].position.distance_to(rig.position)
			if away > most:
				most = away
				far = index
		for at: Vector3 in [rig.position, there()]:
			for index: int in budget.slots() + 2:
				var lamp: OmniLight3D = OmniLight3D.new()
				lamp.position = at + Vector3(0.2 * index, 0.0, 0.0)
				world.add_child(lamp)
				LightBudget.want(lamp, 1.0)
				lamps.append(lamp)
		budget.lamps = lamps
		WallDetailFade.reset()

	func there() -> Vector3:
		return session.current_robots()[far].position

	## What the main scene does in a frame, in its order.
	func frame() -> void:
		var eye: Camera3D = WatchEye.instead_of(head) as Camera3D
		view.cull_from(eye)
		combat.update(session, head, null, TICK)
		budget.step(lamps, TICK, NodePoints.point_in(world, eye))
		frames += 1
		WallDetailFade.follow_from(eye, TICK, frames)

	func watch(watched_view: String) -> void:
		if not picture.is_watching():
			picture.start(world, world.get_node("XRRig"), WatchCameraRoom.new(session.sim.walls))
		picture.follow(1, Transform3D(Basis.IDENTITY, there()), watched_view, TICK)

	func boxes() -> Array[bool]:
		var flags: Array[bool] = []
		for index: int in view.box_count():
			flags.append(view.box_node(index).visible)
		return flags

	func lit() -> Array[float]:
		var levels: Array[float] = []
		for lamp: Light3D in lamps:
			levels.append(lamp.light_energy)
		return levels

	## Everything but the cameras: its layers, and where it is and its light
	## unless it is hidden, when neither can be seen.
	func shown() -> Dictionary:
		var found: Dictionary = {"walls": walls.get_shader_parameter(WallDetailFade.PARAMETER)}
		for node: Node in world.find_children("*", "Node3D", true, false):
			if node is Camera3D:
				continue
			var drawn: Node3D = node as Node3D
			var layers: int = (drawn as VisualInstance3D).layers if drawn is VisualInstance3D else 0
			var energy: float = (drawn as Light3D).light_energy if drawn is Light3D else 0.0
			var hidden: bool = false
			var up: Node = drawn
			while up is Node3D:
				hidden = hidden or not (up as Node3D).visible
				up = up.get_parent()
			found[world.get_path_to(drawn)] = [layers, "hidden"] if hidden else [layers, drawn.transform, energy]
		return found

	func done() -> void:
		world.free()
		budget.free()
		WallDetailFade.reset()


func test_the_rooms_are_the_ones_the_watching_camera_sees() -> String:
	var mine: Mine = Mine.new()
	mine.frame()
	var own: Array[bool] = mine.boxes()
	var problem: String = ""
	for view: String in WatchCameraLook.VIEWS:
		mine.watch(view)
		mine.frame()
		var eye: Transform3D = mine.picture.camera.transform
		var wanted: Array[bool] = LevelVisibility.new(mine.session.sim.walls).visible(eye.origin, eye.basis)
		if problem == "" and mine.boxes() != wanted:
			problem = "%s shows %d rooms, the camera sees %d" % [view, mine.boxes().count(true), wanted.count(true)]
		if problem == "" and (wanted == own or wanted.count(true) == wanted.size()):
			problem = "%s sees the rooms the pilot sees; the test shows nothing" % view
	mine.done()
	return problem


func test_robots_and_lights_are_chosen_for_the_watching_camera() -> String:
	var mine: Mine = Mine.new()
	mine.frame()
	var problem: String = ""
	if mine.combat.robot_view.is_drawn(mine.far):
		problem = "the pilot sees the far robot from the start; the test shows nothing"
	mine.watch(WatchCameraLook.SEAT)
	mine.frame()
	var half: int = mine.lamps.size() / 2
	if problem == "" and not mine.combat.robot_view.is_drawn(mine.far):
		problem = "the robot beside the watched ship is not drawn"
	if problem == "" and (mine.lit().slice(0, half).max() > 0.0 or mine.lit().slice(half).count(1.0) != mine.budget.slots()):
		problem = "on the first frame the lamps are at %s" % [mine.lit()]
	mine.done()
	return problem


## The three tests below call what the running game calls, `_process`, which has
## to find the watching camera itself: `frame` hands the eye over.
func test_the_level_asks_for_the_watching_camera_itself() -> String:
	var mine: Mine = Mine.new()
	mine.frame()
	var own: Array[bool] = mine.boxes()
	mine.watch(WatchCameraLook.SEAT)
	mine.view._process(TICK)
	var eye: Transform3D = mine.picture.camera.transform
	var wanted: Array[bool] = LevelVisibility.new(mine.session.sim.walls).visible(eye.origin, eye.basis)
	var shown: Array[bool] = mine.boxes()
	mine.done()
	if wanted == own:
		return "the camera sees the rooms the pilot sees; the test shows nothing"
	return "" if shown == wanted else "the level shows %d rooms, the watching camera sees %d" % [
			shown.count(true), wanted.count(true)]


func test_the_light_budget_asks_for_the_watching_camera_itself() -> String:
	var mine: Mine = Mine.new()
	for index: int in 60:
		mine.frame()
	var half: int = mine.lamps.size() / 2
	var before: Array[float] = mine.lit()
	mine.watch(WatchCameraLook.SEAT)
	mine.budget._process(TICK)
	var after: Array[float] = mine.lit()
	var slots: int = mine.budget.slots()
	mine.done()
	if before.slice(0, half).count(1.0) != slots or before.slice(half).max() > 0.0:
		return "the pilot's lamps are not the lit ones to begin with: %s" % [before]
	return "" if after.slice(half).count(1.0) == slots and after.slice(0, half).max() == 0.0 \
			else "the lamps by the watching camera are at %s" % [after]


func test_the_walls_detail_asks_for_the_watching_camera_itself() -> String:
	var mine: Mine = Mine.new()
	mine.frame()
	var rest: float = mine.walls.get_shader_parameter(WallDetailFade.PARAMETER)
	# As the pilot's ship at speed leaves them.
	mine.walls.set_shader_parameter(WallDetailFade.PARAMETER, 0.2)
	WallDetailFade.speed_mps = 7.0
	mine.watch(WatchCameraLook.SEAT)
	mine.view._process(TICK)
	var detail: float = mine.walls.get_shader_parameter(WallDetailFade.PARAMETER)
	var eye: Vector3 = WallDetailFade._eye
	var camera: Vector3 = mine.picture.camera.position
	mine.done()
	if rest == 0.2 or not is_equal_approx(detail, rest):
		return "the walls' detail is %s for the new eye, at rest it is %s" % [detail, rest]
	return "" if eye.is_equal_approx(camera) else "the walls follow %s, the camera is at %s" % [eye, camera]


func test_the_pilots_view_is_as_before_on_the_first_frame_after() -> String:
	var mine: Mine = Mine.new()
	for index: int in 60:
		mine.frame()  # The lamps have faded in.
	var before: Dictionary = mine.shown()
	var problem: String = ""
	for view: String in WatchCameraLook.VIEWS:
		for index: int in 5:
			mine.watch(view)
			mine.frame()
		# As a ship at speed leaves them.
		mine.walls.set_shader_parameter(WallDetailFade.PARAMETER, 0.2)
		var during: Dictionary = mine.shown()
		if problem == "" and during == before:
			problem = "%s changes nothing; the test shows nothing" % view
		mine.picture.stop()
		mine.frame()
		var after: Dictionary = mine.shown()
		for key: Variant in before:
			if problem == "" and str(after.get(key)) != str(before[key]):
				problem = "after %s, %s is %s and was %s" % [view, key, after.get(key), before[key]]
	mine.done()
	return problem


func test_a_cut_is_no_speed_for_the_walls() -> String:
	var mine: Mine = Mine.new()
	mine.frame()
	var ship: Transform3D = Transform3D(Basis.IDENTITY, mine.there())
	mine.watch(WatchCameraLook.BEHIND)
	mine.frame()
	WallDetailFade.speed_mps = 7.0
	mine.picture.follow(2, ship.translated(Vector3(0.5, 0.0, 0.0)), WatchCameraLook.SEAT, TICK)
	mine.frame()
	var speed: float = WallDetailFade.speed_mps
	mine.done()
	return "" if speed == 7.0 else "a cut to another ship reads as %.1f m/s" % speed
