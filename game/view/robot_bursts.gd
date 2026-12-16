class_name RobotBursts
extends Node3D

## The destruction bursts of `RobotView` (#604, CMB-3), where a robot left the
## array, over `burst_seconds`. Since #1309 a blast has depth: a hot core that
## shrinks fast, a shell in the burst colour that swells to `burst_radii` of
## the robot's radius, bright at its rim and see-through in its middle
## (`blast_glow.gdshader`, added onto the scene so robots behind still show),
## and a burst of sparks. Both balls fade out quickly.
##
## At point-blank range a blast must not blank the view (the owner's playtest
## of 23 Nov): the balls are kept `NEAR_M` short of the viewer set with
## `set_viewer`, and fade as the viewer gets that close. Pooled like the robots.
##
## Since #2443 a blast is sized to the robot as drawn: its collision radius
## times its look's `scale`, through the curve and cap of
## `robot_burst_look.json` (`RobotBurstLook`), so a big robot goes up in a
## big ball of fire and more, faster sparks. Still no light and no extra node
## per blast: the same shell, core and one spark burst (GFX-4, GFX-6).

const NODE_NAME: String = "Bursts"
const SHADER: Shader = preload("res://view/blast_glow.gdshader")
## The balls' surface stays at least this far from the viewer, metres.
const NEAR_M: float = 0.75
## Over this distance beyond `NEAR_M` a blast fades in, so one at the pilot's
## nose is faint rather than a wall of colour.
const NEAR_FADE_M: float = 2.0
## The core's radius at the start, as a share of the robot's, and the share
## of `burst_seconds` it lasts.
const CORE_RADII: float = 1.2
const CORE_SHARE: float = 0.35
## The core is the burst colour this far towards white.
const CORE_WHITEN: float = 0.6
## Sparks of the reference blast; others scale with size (`RobotBurstLook`).
const SPARK_COUNT: int = 18
## Sparks fly this many robot radii per second at their fastest.
const SPARK_RADII_PER_S: float = 9.0

## The boxes drawn this frame (#1382); null draws everything.
var boxes: VisibleBoxes = null
var _shells: Array[MeshInstance3D] = []
var _cores: Array[MeshInstance3D] = []
var _mesh: PrimitiveMesh = RobotView.build_mesh("sphere")
var _sparks: BoltSparks = BoltSparks.new("BlastSparks")
## The bursts that already threw their sparks, by `_key`.
var _sparked: Dictionary[String, bool] = {}
var _viewer: Vector3 = Vector3.ZERO
var _has_viewer: bool = false
var _count: int = 0
## The size curve in use (`RobotBurstLook`).
var _look: Dictionary = RobotBurstLook.load_or_fallback()
## How robot type ids are drawn: a function of the id returning its look
## (`RobotView.look_for`). Taken from the parent when added under a node that
## has one; without it each robot is drawn at its collision radius.
var _look_for: Callable = Callable()


func _init() -> void:
	name = NODE_NAME
	add_child(_sparks)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PARENTED and not _look_for.is_valid() and get_parent().has_method("look_for"):
		_look_for = Callable(get_parent(), "look_for")


## Sizes blasts by `look_for`, a function of the robot type id returning its
## look with a `scale`.
func set_looks(look_for: Callable) -> void:
	_look_for = look_for


## Uses `look` (`RobotBurstLook.parse`) for the size curve.
func set_burst_look(look: Dictionary) -> void:
	_look = look


## The blast radius, metres, of `burst` (`RobotHitTracker.bursts`): its drawn
## size through the curve.
func blast_radius(burst: Dictionary) -> float:
	var scale: float = 1.0
	if _look_for.is_valid():
		var look: Dictionary = _look_for.call(str(burst.get("id", "")))
		scale = float(look.get("scale", 1.0))
	return RobotBurstLook.blast_radius(_look, float(burst["radius"]) * scale)


## Where the camera is, in this node's space; blasts keep clear of it.
func set_viewer(at: Vector3) -> void:
	_viewer = at
	_has_viewer = true


## Draws `bursts` (`RobotHitTracker.bursts`) at time `now` with `effects`.
func show_bursts(bursts: Array[Dictionary], effects: Dictionary, now: float) -> void:
	if bursts.is_empty() and _count == 0 and _sparked.is_empty():
		return  # Nothing shown and nothing to show: no work and no allocation (#2411).
	var seconds: float = effects["burst_seconds"]
	var color: Color = effects["burst_color"]
	while _shells.size() < bursts.size():
		_add_node()
	var keys: Dictionary[String, bool] = {}
	_count = bursts.size()
	for index: int in _shells.size():
		var shell: MeshInstance3D = _shells[index]
		var core: MeshInstance3D = _cores[index]
		shell.visible = index < bursts.size()
		core.visible = shell.visible
		if not shell.visible:
			continue
		var burst: Dictionary = bursts[index]
		var at: Vector3 = burst["position"]
		var radius: float = blast_radius(burst)
		var widest: float = RobotBurstLook.shell_limit(_look, radius, float(effects["burst_radii"]))
		var key: String = _key(burst)
		keys[key] = true
		if not _sparked.has(key):
			_sparks.burst(at, Vector3.UP, RobotBurstLook.spark_count(_look, radius, SPARK_COUNT),
				radius * SPARK_RADII_PER_S, seconds,
				color.lerp(Color.WHITE, CORE_WHITEN * 0.5), true)
		var t: float = clampf((now - float(burst["start"])) / seconds, 0.0, 1.0)
		var room: float = INF if not _has_viewer else maxf(0.0, at.distance_to(_viewer) - NEAR_M)
		var near_fade: float = 1.0 if not _has_viewer else clampf(room / NEAR_FADE_M, 0.0, 1.0)
		# Fast at first and slowing, as a blast does.
		var grow: float = lerpf(0.5, float(effects["burst_radii"]), 1.0 - pow(1.0 - t, 3.0))
		_paint(shell, at, minf(minf(radius * grow, widest), room), color, pow(1.0 - t, 2.0) * near_fade, 0.8)
		var core_t: float = clampf(t / CORE_SHARE, 0.0, 1.0)
		_paint(core, at, minf(minf(radius * CORE_RADII * (1.0 - core_t), widest), room),
			color.lerp(Color.WHITE, CORE_WHITEN), (1.0 - core_t) * near_fade, 0.2)
		if not VisibleBoxes.allows(boxes, at, widest):
			shell.visible = false
			core.visible = false
	_sparked = keys


## Hides blasts, and the sparks they throw, in boxes not drawn (#1382).
func set_boxes(drawn: VisibleBoxes) -> void:
	boxes = drawn
	_sparks.boxes = drawn


## Bursts drawn by the last `show_bursts`.
func visible_count() -> int:
	return _count


## The shell and core of pooled burst `index`, for tests.
func shell(index: int) -> MeshInstance3D:
	return _shells[index]


func core(index: int) -> MeshInstance3D:
	return _cores[index]


## The spark bursts thrown by blasts.
func sparks() -> BoltSparks:
	return _sparks


static func _key(burst: Dictionary) -> String:
	return "%s|%s" % [burst["start"], burst["position"]]


static func _paint(node: MeshInstance3D, at: Vector3, radius: float, color: Color, strength: float,
		hollow: float) -> void:
	node.visible = radius > 0.01 and strength > 0.0
	if not node.visible:
		return
	node.transform = Transform3D(Basis.from_scale(Vector3.ONE * radius), at)
	var material: ShaderMaterial = node.material_override as ShaderMaterial
	material.set_shader_parameter("tint", color)
	material.set_shader_parameter("strength", strength)
	material.set_shader_parameter("hollow", hollow)


func _add_node() -> void:
	for pool: Array[MeshInstance3D] in [_shells, _cores]:
		var instance: MeshInstance3D = MeshInstance3D.new()
		instance.mesh = _mesh
		var material: ShaderMaterial = ShaderMaterial.new()
		material.shader = SHADER
		instance.material_override = material
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(instance)
		pool.append(instance)
