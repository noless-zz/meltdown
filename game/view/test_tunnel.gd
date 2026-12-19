class_name TestTunnel
extends Node3D

## A straight 30 m tunnel built from primitive meshes, used to judge stereo
## depth, scale and head tracking in the headset (gate G0). It is built in
## code so the scene file stays tiny and reviewable.
##
## The player stands at the origin looking down negative z. Reference
## markers sit at known distances so depth errors are easy to spot.
##
## Walls, fog and ambient light come from the same look file as every other
## level (`LevelLook`, #609), so the tunnel reads like the mines do.
##
## It is lit the way a mine tunnel is (#2730, LGT-1): guide strips placed,
## coloured and drawn by the mine's own code (`GuideLights`,
## `LevelViewMeshes`) and the ambient the mine gives a tunnel this wide
## (`AmbientBake`), all from the look file. It has no lamps and no light setting
## of its own, so it cannot drift from the mine.
##
## The long walls, floor and ceiling are cut across the tunnel into pieces
## (#2377, PRF-2): the renderer lights a mesh with every light whose range box
## touches it, and every wall pixel pays for each of those lights whether it is
## in reach or not. Cut, a shot's light down the tunnel costs only the stretch
## it is in, not the wall at the pilot's nose.

const LENGTH: float = 30.0
const WIDTH: float = 4.0
const HEIGHT: float = 4.0
const WALL: float = 0.2
const START_Z: float = 2.0
const STRIPE_SPACING: float = 5.0
const MARKER_DISTANCES: Array[float] = [1.0, 5.0, 20.0]
# Sideways offsets chosen so that no marker hides another at any eye height:
# the 5 m and 20 m markers are about 11 degrees apart, and the wide 20 m label
# stays clear of both walls on the centre line.
const MARKER_OFFSETS_X: Array[float] = [-0.5, 1.0, 0.0]
# Markers nearer than this hang their label below the ball. Above it, the 1 m
# label sat about 34 degrees up from the start eye, outside the preset 1 and 2
# windows (#249); farther labels stay above, where they already fit.
const LABEL_BELOW_UNDER_M: float = 2.0
## How many equal pieces each long box is cut into (#2377).
const LONG_PIECES: int = 4
const STRIPS_NAME: String = "GuideStrips"

## The guide light strips, as a level's (`LevelView.guide_lights`).
var guide_lights: GuideLights = GuideLights.new()
var _built: bool = false
var _look: Dictionary = {}


## The open space inside the walls, floor and ceiling, as the box ships fly in
## (FLT-3), for a tunnel node placed at `offset`. The session's walls come from
## here, so they cannot drift away from the walls drawn by `_add_shell`.
static func interior_box(offset: Vector3 = Vector3.ZERO) -> BoxBounds:
	var low: Vector3 = Vector3(-WIDTH / 2.0, 0.0, START_Z - LENGTH)
	var high: Vector3 = Vector3(WIDTH / 2.0, HEIGHT, START_Z)
	return BoxBounds.new(low + offset, high + offset)


func _ready() -> void:
	build()


## The walls' fine detail follows the view's speed (#1715), as in a level.
func _process(delta: float) -> void:
	ViewPartTimes.begin()
	WallDetailFade.follow_camera(self, delta)
	ViewPartTimes.lap(&"test_tunnel")


## Creates the tunnel once. Public so tests can build it outside the tree, and
## under a `look` of their own; empty takes the mine's.
func build(look: Dictionary = {}) -> void:
	if _built:
		return
	_built = true
	_look = LevelLook.load_or_fallback() if look.is_empty() else look
	_add_environment()
	_add_shell()
	_add_guide_strips()
	_light_as_the_mine()
	_add_markers()


func _add_environment() -> void:
	add_child(LevelLookMaterials.world_environment(_look, "Environment"))


func _add_shell() -> void:
	var shell: Node3D = Node3D.new()
	shell.name = "Shell"
	add_child(shell)
	# Each box is tinted by the way its inner face points, as level walls are.
	var floor_look: Material = LevelLookMaterials.wall_material(_look, LevelLook.tint_for(_look, Vector3.UP))
	var ceiling_look: Material = LevelLookMaterials.wall_material(_look, LevelLook.tint_for(_look, Vector3.DOWN))
	var wall_look: Material = LevelLookMaterials.wall_material(_look, LevelLook.tint_for(_look, Vector3.RIGHT))
	var side_x: float = (WIDTH + WALL) / 2.0
	_add_long_box(shell, "Floor", Vector2(WIDTH + 2.0 * WALL, WALL), Vector2(0.0, -WALL / 2.0), floor_look)
	_add_long_box(shell, "Ceiling", Vector2(WIDTH + 2.0 * WALL, WALL), Vector2(0.0, HEIGHT + WALL / 2.0), ceiling_look)
	_add_long_box(shell, "LeftWall", Vector2(WALL, HEIGHT), Vector2(-side_x, HEIGHT / 2.0), wall_look)
	_add_long_box(shell, "RightWall", Vector2(WALL, HEIGHT), Vector2(side_x, HEIGHT / 2.0), wall_look)
	_add_shell_box(shell, "FarEnd", Vector3(WIDTH, HEIGHT, WALL), Vector3(0.0, HEIGHT / 2.0, START_Z - LENGTH - WALL / 2.0), wall_look)
	_add_shell_box(shell, "NearEnd", Vector3(WIDTH, HEIGHT, WALL), Vector3(0.0, HEIGHT / 2.0, START_Z + WALL / 2.0), wall_look)
	# Floor stripes every few metres give a steady depth cue along the tunnel.
	var stripe_color: Color = Color(0.9, 0.75, 0.1)
	var stripe_count: int = int(LENGTH / STRIPE_SPACING)
	for i: int in stripe_count:
		var z: float = -STRIPE_SPACING * float(i + 1)
		if z < START_Z - LENGTH:
			break
		_add_box(shell, "Stripe%d" % i, Vector3(WIDTH, 0.02, 0.2), Vector3(0.0, 0.01, z), stripe_color)


## The strips the mine's rules give a level of this one box, in the mine's material.
func _add_guide_strips() -> void:
	guide_lights = GuideLights.for_look(_union(), _look, null)
	if guide_lights.error != "":
		push_warning("TestTunnel draws no guide lights; %s" % guide_lights.error)
	var material: ShaderMaterial = LevelLookMaterials.bevel_material(_look)
	guide_lights.use_in(material)
	var none: Array[Dictionary] = []
	var strips: MeshInstance3D = LevelViewMeshes.bevels(none, material, null, guide_lights.strips_of(0), guide_lights.color_of(0))
	strips.name = STRIPS_NAME
	add_child(strips)


## Gives every wall the ambient the mine bakes for a tunnel of this size. One box
## blends into no other, so it is the same everywhere and needs no vertices.
func _light_as_the_mine() -> void:
	var baked: Dictionary = AmbientBake.for_look(_union(), _look, null)
	if baked["error"] != "":
		push_warning("TestTunnel uses the global ambient; %s" % baked["error"])
	var bake: AmbientBake = baked["bake"]
	if bake == null:
		return
	var ambient: Color = bake.ambients[0]
	for node: Node in find_children("*", "MeshInstance3D", true, false):
		var material: ShaderMaterial = (node as MeshInstance3D).get_active_material(0) as ShaderMaterial
		if material != null:
			material.set_shader_parameter("ambient_light", Vector3(ambient.r, ambient.g, ambient.b))


## The tunnel as the mine's code takes a level: a union of its one box.
static func _union() -> BoxUnion:
	var boxes: Array[BoxBounds] = [interior_box()]
	return BoxUnion.new(boxes)


## Where the long boxes are cut, as z values from the near end to the far end,
## the tunnel's ends included.
static func shell_cuts() -> Array[float]:
	var cuts: Array[float] = []
	for i: int in LONG_PIECES + 1:
		cuts.append(START_Z - LENGTH * float(i) / float(LONG_PIECES))
	return cuts


## One long box along the tunnel, `section` wide and high, centred on `at`
## (x, y), in pieces between `shell_cuts`. The first piece keeps `box_name`.
func _add_long_box(parent: Node3D, box_name: String, section: Vector2, at: Vector2, material: Material) -> void:
	var cuts: Array[float] = shell_cuts()
	for i: int in cuts.size() - 1:
		var piece_name: String = box_name if i == 0 else "%s%d" % [box_name, i + 1]
		var length: float = cuts[i] - cuts[i + 1]
		var mid_z: float = (cuts[i] + cuts[i + 1]) / 2.0
		_add_shell_box(parent, piece_name, Vector3(section.x, section.y, length), Vector3(at.x, at.y, mid_z), material)


func _add_markers() -> void:
	var markers: Node3D = Node3D.new()
	markers.name = "Markers"
	add_child(markers)
	for i: int in MARKER_DISTANCES.size():
		var distance: float = MARKER_DISTANCES[i]
		var marker: Node3D = Node3D.new()
		marker.name = "Marker%d" % i
		marker.position = Vector3(MARKER_OFFSETS_X[i], 1.4, -distance)
		markers.add_child(marker)

		var material: StandardMaterial3D = StandardMaterial3D.new()
		material.albedo_color = Color(1.0, 1.0, 1.0)
		material.emission_enabled = true
		material.emission = Color(0.9, 0.9, 0.9)
		var mesh: SphereMesh = SphereMesh.new()
		mesh.radius = 0.15
		mesh.height = 0.3
		mesh.material = material
		var ball: MeshInstance3D = MeshInstance3D.new()
		ball.name = "Ball"
		ball.mesh = mesh
		marker.add_child(ball)

		var label: Label3D = Label3D.new()
		label.name = "Label"
		label.text = "%d m" % int(distance)
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.pixel_size = 0.004 * maxf(1.0, distance / 2.0)
		var label_rise: float = 0.3 + 0.05 * distance
		if distance < LABEL_BELOW_UNDER_M:
			label_rise = -label_rise
		label.position = Vector3(0.0, label_rise, 0.0)
		marker.add_child(label)


func _add_box(parent: Node3D, box_name: String, size: Vector3, at: Vector3, color: Color) -> void:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.9
	_add_shell_box(parent, box_name, size, at, material)


func _add_shell_box(parent: Node3D, box_name: String, size: Vector3, at: Vector3, material: Material) -> void:
	var mesh: BoxMesh = BoxMesh.new()
	mesh.size = size
	mesh.material = material
	var box: MeshInstance3D = MeshInstance3D.new()
	box.name = box_name
	box.layers = LevelView.WALLS_LAYER_BIT  # As a level's walls (#2621).
	box.mesh = mesh
	box.position = at
	parent.add_child(box)
