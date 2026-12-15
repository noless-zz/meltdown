class_name RobotView
extends RobotViewPool

## Draws the simulation's robots as placeholder shapes, one look per robot type
## (CMB-3): a body and extra parts for a silhouette that reads at 20 m, a lean
## or skid drawn from the robot's velocity and an eye that dims when it loses
## sight of its target (`RobotTells`, #638), a surface pattern in an accent
## colour and a face plate on its forward side (`RobotSkin`, #661), a flash on every hit, a dim sputter below
## half hull, a glow that grows over the wind-up before a burst of fire and a
## burst where one is destroyed (#604). With a `finish` the body is lit metal
## and only its accent lines glow, and thruster parts glow with its speed
## (`RobotFinish`, #1307). A skin pack's `robots` target dresses the lit
## body's bare metal (`Skins`, #1984); the type's lines, face, eye, thrusters
## and tells are drawn over it.
##
## It only reads the robots it is given and never writes to them, so the view
## cannot change what the authoritative simulation decided (MP-2). Nodes are
## pooled: robots appearing and disappearing reuse hidden nodes instead of
## creating and freeing them every frame.
##
## The look per type lives in `res://view/robot_look.json` (`RobotLook`), keyed
## by the robot data file's id, so a new robot type needs a new entry there and
## no code (ARC-4). The node pool and its materials are in `RobotViewPool`
## (#2145).

const NODE_NAME: String = "RobotView"
const DEFAULT_LOOK_FILE: String = "res://view/robot_look.json"
const SHAPES: Array[String] = RobotLook.SHAPES
## Look used for an id the file does not list, and when the file is rejected.
const FALLBACK_LOOK: Dictionary = RobotLook.FALLBACK
## How bright an eye part is while its robot sleeps (not yet awake).
const ASLEEP_EYE: float = 0.08
## A hit flash adds up to this much emission energy, so it reads in the dark.
const FLASH_ENERGY: float = 3.0

## Set when the last look file was rejected; empty otherwise.
var look_error: String = ""
## Seconds on the clock the flashes and bursts run on. Negative: the engine's
## clock. Tests set it to step time by hand.
var clock_s: float = -1.0

var _looks: Dictionary[String, Dictionary] = {}
var _default_look: Dictionary = FALLBACK_LOOK
var _effects: Dictionary = RobotLook.DEFAULT_EFFECTS
## One shared unit mesh per shape, built on first use.
var _meshes: Dictionary[String, PrimitiveMesh] = {}
## One mesh per robot type id, its body and parts merged (`RobotPartsMesh`,
## #1855), built on first use and shared by every robot of that type.
var _merged: Dictionary[String, ArrayMesh] = {}
## The boxes drawn this frame (#1382); null draws everything.
var boxes: VisibleBoxes = null
## Where the eye looks this frame, in this node's space (#2237); null draws
## everything. A robot wholly outside it is hidden and not posed or painted.
var view_cone: ViewCone = null
## Robots posed and painted on the last `show_robots`; read by tests.
var updated_last: int = 0
## Of those, the robots whose transform or paint changed and was written (#2411).
var posed_last: int = 0
var painted_last: int = 0
var _bursts: RobotBursts = RobotBursts.new()
var _tracker: RobotHitTracker = RobotHitTracker.new()


func _init() -> void:
	name = NODE_NAME
	add_child(_bursts)
	load_look()


## See `RobotLook.parse`.
static func parse_look(text: String) -> Dictionary:
	return RobotLook.parse(text)


## Applies the look file at `path`. A missing or rejected file leaves every
## robot with the fallback look, sets `look_error` and pushes a warning naming
## the field. Returns `look_error`.
func load_look(path: String = DEFAULT_LOOK_FILE) -> String:
	var values: Dictionary = {}
	if FileAccess.file_exists(path):
		values = parse_look(FileAccess.get_file_as_string(path))
	else:
		values = {"error": "file not found"}
	_looks.clear()
	_merged.clear()
	_node_ids.fill("")
	_default_look = FALLBACK_LOOK
	_effects = RobotLook.DEFAULT_EFFECTS
	look_error = ""
	if values.has("error"):
		look_error = "%s: %s" % [path, values["error"]]
		push_warning("RobotView uses the fallback look; %s" % look_error)
	else:
		_default_look = values["default"]
		_effects = values["effects"]
		var robots: Dictionary = values["robots"]
		for id: String in robots:
			_looks[id] = robots[id]
	return look_error


## The look drawn for robot type `id`: its own entry, or the default.
func look_for(id: String) -> Dictionary:
	return _looks.get(id, _default_look)


## The flash, damage and burst settings in use.
func effects() -> Dictionary:
	return _effects


## Ids the loaded look file lists.
func looked_ids() -> Array[String]:
	var ids: Array[String] = []
	ids.assign(_looks.keys())
	return ids


## Draws every robot in `current`, `alpha` (0..1) of the way from its pose in
## `previous` to its pose in `current`. Both are copies of the simulation's
## ordered robot array on consecutive ticks. A robot with no partner in
## `previous` (new, or too far from any) is drawn where it is; a robot of
## `previous` with none in `current` was destroyed and bursts. Never writes to
## either array (MP-2).
func show_robots(previous: Array[RobotState], current: Array[RobotState], alpha: float) -> void:
	var now: float = now_s()
	var blend: float = clampf(alpha, 0.0, 1.0)
	_tracker.observe(previous, current, now)
	updated_last = 0
	posed_last = 0
	painted_last = 0
	while _nodes.size() < current.size():
		_add_node()
	for index: int in current.size():
		var robot: RobotState = current[index]
		var node: MeshInstance3D = _nodes[index]
		if robot == null or robot.def == null:
			node.visible = false
			continue
		var at: int = _tracker.partner(index)
		var before: RobotState = previous[at] if at >= 0 and at < previous.size() else robot
		var look: Dictionary = look_for(robot.def.id)
		var size: float = robot.def.radius * float(look["scale"])
		var drawn_at: Vector3 = before.position.lerp(robot.position, blend)
		# Behind the pilot or in a box not drawn nothing shows, so the pose and
		# paint wait until it can (#2237). Parts reach past the body: twice its size.
		if not VisibleBoxes.allows(boxes, drawn_at, size) or not ViewCone.holds(view_cone, drawn_at, size * 2.0):
			node.visible = false
			continue
		updated_last += 1
		if _node_ids[index] != robot.def.id:
			_build_parts(index, robot.def.id, look)
			_node_ids[index] = robot.def.id
		var from_rotation: Quaternion = before.orientation.orthonormalized().get_rotation_quaternion()
		var to_rotation: Quaternion = robot.orientation.orthonormalized().get_rotation_quaternion()
		var rotation: Quaternion = from_rotation.slerp(to_rotation, blend)
		var leaned: Basis = RobotTells.drawn_basis(rotation, robot, look["tell"])
		_pose(index, Transform3D(leaned.scaled(Vector3.ONE * size), drawn_at))
		var hull_fraction: float = robot.hull / robot.def.hull if robot.def.hull > 0.0 else 1.0
		# A still, unhurt robot keeps its paint: only a changed value is written (#2411).
		var paint: Vector4 = Vector4(RobotHitTracker.flash_share(_effects, _tracker.since_hit(index, now)),
				RobotHitTracker.brightness(_effects, hull_fraction, now), RobotHitTracker.windup_fraction(robot),
				RobotTells.eye_share(robot, look["tell"]) if robot.awake else -1.0)
		if paint != _painted[index]:
			_painted[index] = paint
			painted_last += 1
			_paint(index, look, paint)
		var thrust: float = RobotFinish.thrust_energy(look["thrust"], robot.velocity.length())
		if thrust != _thrusted[index]:
			_thrusted[index] = thrust
			RobotFinish.paint_thruster(_thruster_materials[index], look["emission_color"], thrust)
		node.visible = true
	for index: int in range(current.size(), _nodes.size()):
		_nodes[index].visible = false
	_tracker.prune_bursts(now, _effects["burst_seconds"])
	_bursts.set_boxes(boxes)
	_bursts.show_bursts(_tracker.bursts, _effects, now)


## Seconds on the flash and burst clock.
func now_s() -> float:
	return clock_s if clock_s >= 0.0 else Time.get_ticks_usec() / 1_000_000.0


## See `RobotTells.lean_degrees`.
static func lean_degrees(robot: RobotState, tell: Dictionary) -> Vector2:
	return RobotTells.lean_degrees(robot, tell)


## See `RobotHitTracker.is_same_robot`.
static func is_same_robot(before: RobotState, robot: RobotState) -> bool:
	return RobotHitTracker.is_same_robot(before, robot)


## Bursts drawn on the last `show_robots`.
func visible_burst_count() -> int:
	return _bursts.visible_count()


## See `RobotMeshes.build_mesh`.
static func build_mesh(shape: String) -> PrimitiveMesh:
	return RobotMeshes.build_mesh(shape)


func _mesh(shape: String) -> PrimitiveMesh:
	if not _meshes.has(shape):
		_meshes[shape] = RobotMeshes.build_mesh(shape)
	return _meshes[shape]


## Gives node `index` the merged mesh of type `id` drawn as `look`, and this
## robot's own material on each of its surfaces: one draw per material.
func _build_parts(index: int, id: String, look: Dictionary) -> void:
	var root: MeshInstance3D = _nodes[index]
	RobotSkin.apply(_body_materials[index], look["skin"])
	RobotFinish.apply(_body_materials[index], look["finish"])
	if not _merged.has(id):
		_merged[id] = RobotPartsMesh.build(look, _mesh)
	root.mesh = _merged[id]
	_painted[index] = Vector4(NAN, NAN, NAN, NAN)  # The new look's colours paint afresh.
	_thrusted[index] = NAN
	var roles: Array[String] = RobotPartsMesh.roles(look)
	for surface: int in roles.size():
		root.set_surface_override_material(surface, _role_material(index, roles[surface]))
	_node_roles[index] = roles


func _role_material(index: int, role: String) -> Material:
	match role:
		RobotPartsMesh.EYE:
			return _eye_materials[index]
		RobotPartsMesh.THRUSTER:
			return _thruster_materials[index]
	return _body_materials[index]


## Writes `transform` to node `index` only when it differs from the last one
## written: a write tells the node and the renderer even when nothing moved.
func _pose(index: int, transform: Transform3D) -> void:
	if transform == _posed[index]:
		return
	_posed[index] = transform
	_nodes[index].transform = transform
	posed_last += 1


## Paints node `index` drawn as `look` with `paint`: the hit flash, the body's
## brightness and the wind-up (0..1 each, `RobotHitTracker`), and the eye's
## share when awake (`RobotTells.eye_share`) or below 0 while asleep.
func _paint(index: int, look: Dictionary, paint: Vector4) -> void:
	var base: Color = look["emission_color"]
	var flash: float = paint.x
	var flash_color: Color = _effects["hit_flash_color"]
	# The glow grows over the wind-up, so the pilot sees a burst coming (#612).
	var windup: float = paint.z * float(_effects["windup_energy"])
	RobotSkin.paint(_body_materials[index], base, paint.y, flash, flash_color,
			1.0 + FLASH_ENERGY * flash + windup)
	var eye: Color = look["eye_color"]
	_eye_materials[index].emission = eye * paint.w if paint.w >= 0.0 else eye * ASLEEP_EYE
	_eye_materials[index].albedo_color = _eye_materials[index].emission
	_eye_materials[index].emission_energy_multiplier = 1.0 + 2.0 * windup
