class_name ExitIrisLaunch
extends Node3D

## The launch through the iris (#2364, RUN-3, CMF-3, CMF-8, ARC-3, ARC-4): a
## still view from the cockpit of the carrier's hangar iris opening onto the
## mine, shown before the launch's fade. It reuses the exit's iris
## (`ExitIris`, #2230) set into a hangar wall in the hangar's plating
## (`ExitIrisHangarLook`, #2231), with the mine's dark rock beyond the ring.
## Here the pilot is inside the hangar looking out, so the wall faces him and
## the blades stand on his side of it, as they face the pilot in the mine.
##
## It is drawn on `layers` over a covered room, as the docking scene is: every
## piece is unshaded, without the depth test, at the top render priority, one
## step above the fade quads. What is in front is set by sorting offsets (rock,
## then wall, then blades) and, among the blades, by their instance order,
## which is their order out from the wall. Each blade takes a tint of its own
## so the overlapping blades read apart without light.
##
## The wall takes the home base's `base_walls` pictures from the skin pack in use
## (#2725, SKN-1, SKN-6), 2 m a repeat from the iris's middle, so leaving looks
## like leaving the same ship. It keeps its plain material beside the dressed
## one and is drawn with that under `default` or a pack without those pictures.
## Rim, blades and rock stay the game's.
##
## It stands where `start` puts it, at the pilot's head, turned only about the
## vertical, and never moves after: only the blades turn (CMF-3, CMF-8). The
## caller hands it how open the iris stands and its opacity each frame; it
## reads and writes no simulation state (MP-2). Sizes and colours come from
## `exit_iris_launch.json` (ARC-4).

const NODE_NAME: String = "ExitIrisLaunch"
const DEFAULT_FILE: String = "res://view/exit_iris_launch.json"
## Above the fade quads (`FadeOverlay.RENDER_PRIORITY`), so it shows over the covered room.
const RENDER_PRIORITY: int = Material.RENDER_PRIORITY_MAX
const WALL_SHADER: Shader = preload("res://view/exit_iris_launch_wall.gdshader")
## The shader's names for the pack's pictures start with this.
const SKIN_PREFIX: String = "skin"
## The pictures an unshaded surface has a use for.
const SKIN_KINDS: Array[String] = ["albedo", "emission"]
## `skin_light` is how bright a white pack picture is drawn on the wall, under
## the rim and the blades so the opening still reads (SKN-2).
const RANGES: Dictionary[String, Vector2] = {
	"distance_m": Vector2(2.5, 12.0),
	"height_m": Vector2(-1.5, 1.5),
	"wall_radius_m": Vector2(3.0, 20.0),
	"rock_depth_m": Vector2(0.5, 20.0),
	"blade_tint_low": Vector2(0.5, 1.0),
	"skin_light": Vector2(0.0, 1.0),
}
const COLOR_KEYS: Array[String] = ["rock_color", "rock_edge_color", "rim_color"]
const FALLBACK: Dictionary = {"distance_m": 4.6, "height_m": 0.0, "wall_radius_m": 16.0, "rock_depth_m": 3.0,
	"blade_tint_low": 0.78, "skin_light": 0.15, "rock_color": Color(0.11, 0.095, 0.08), "rock_edge_color": Color(0.03, 0.026, 0.022),
	"rim_color": Color(0.45, 0.5, 0.55)}
const SEGMENTS: int = 48
## How far an eye may stand from the head `start` was given, either eye of the
## pair and a little lean, in any direction: the rock is sized for it (#2786).
const EYE_REACH_M: float = 0.1

var look: Dictionary
var iris: ExitIris
var wall: MeshInstance3D
## Rock, wall and rim, then the blades: every material whose opacity is set.
var _materials: Array[StandardMaterial3D] = []
var _blade_material: StandardMaterial3D
## The wall in a pack's pictures, drawn in place of its plain material.
var _wall_dressed: ShaderMaterial
var _layers: int


func _init(p_look: Dictionary = {}, layers: int = 1) -> void:
	name = NODE_NAME
	look = p_look if not p_look.is_empty() else load_file()
	_layers = layers
	_build()
	visible = false


## The look in `path`, colours as Colors; `FALLBACK` when it is missing or
## rejected, with the reason pushed as a warning.
static func load_file(path: String = DEFAULT_FILE) -> Dictionary:
	var parsed: Dictionary = parse(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) \
		else {"error": "file not found"}
	if parsed.has("error"):
		push_warning("The launch iris uses its built-in look; %s: %s" % [path, parsed["error"]])
		return FALLBACK
	return parsed


## The look in `text`, or a dictionary holding only `"error"`, which names the field.
static func parse(text: String) -> Dictionary:
	var data: Variant = JSON.parse_string(text)
	if not data is Dictionary:
		return {"error": "top level must be a JSON object"}
	var values: Dictionary = {}
	for key: Variant in data:
		if not (RANGES.has(key) or COLOR_KEYS.has(key)):
			return {"error": "unknown key \"%s\"" % str(key)}
	for key: String in RANGES:
		var value: Variant = data.get(key)
		if typeof(value) != TYPE_FLOAT and typeof(value) != TYPE_INT:
			return {"error": "\"%s\" must be a number" % key}
		var range_: Vector2 = RANGES[key]
		if float(value) < range_.x or float(value) > range_.y:
			return {"error": "\"%s\" is %s, must be within %s..%s" % [key, value, range_.x, range_.y]}
		values[key] = float(value)
	for key: String in COLOR_KEYS:
		var raw: Variant = data.get(key)
		if not raw is Array or (raw as Array).size() != 3:
			return {"error": "\"%s\" must be [r, g, b]" % key}
		values[key] = Color(float(raw[0]), float(raw[1]), float(raw[2]))
	var problem: String = rock_problem(values)
	return {"error": problem} if problem != "" else values


## "" when the rock the look `values` needs behind the iris (the shared exit
## ring's radius) stays within its wall, else why not (#2838). Each value can be
## in range while together they push the rock out past the wall, where it would
## float outside the hangar; such a file is refused rather than drawn with a gap.
static func rock_problem(values: Dictionary) -> String:
	var needed: float = rock_radius(float(EscapeCueLook.shared()["exit_ring_radius_m"]), values)
	var wall_edge: float = float(values["wall_radius_m"])
	if needed <= wall_edge:
		return ""
	return ("the rock behind the opening needs %.2f m, past the wall's %.2f m edge: raise \"wall_radius_m\" " \
		+ "or \"distance_m\", or lower \"rock_depth_m\" or \"height_m\"") % [needed, wall_edge]


## Stands the view in front of `eye` (the head in the rig), level and turned
## only about the vertical, the iris shut and the view hidden until `show_at`.
func start(eye: Transform3D) -> void:
	var forward: Vector3 = -eye.basis.z
	var yaw: float = atan2(-forward.x, -forward.z) if Vector2(forward.x, forward.z).length() > 0.001 else 0.0
	transform = Transform3D(Basis(Vector3.UP, yaw), eye.origin)
	show_at(0.0, 0.0)


## Shows the iris `openness` open (0 shut, 1 open) at `alpha` opacity; hidden at 0.
func show_at(openness: float, alpha: float) -> void:
	iris.show_openness(openness)
	var opacity: float = clampf(alpha, 0.0, 1.0)
	for material: StandardMaterial3D in _materials:
		material.albedo_color.a = opacity
	_wall_dressed.set_shader_parameter("opacity", opacity)
	var worn: Material = _wall_dressed if _has_wall_picture() else null
	if wall.material_override != worn:
		wall.material_override = worn
	visible = opacity > 0.0


## Hides the view.
func finish() -> void:
	show_at(0.0, 0.0)


## The picture's (u, v) in metres at `point` on the wall, in the iris's space:
## the home base's rule (`SkinFaceUV`) counted from the iris's middle. The
## shader's rule in GDScript; change both together.
static func wall_uv(point: Vector3) -> Vector2:
	return SkinFaceUV.uv(point, Vector3.FORWARD)


## The rock disc's radius behind an opening of `opening` m in the look
## `values`: every ray from an eye within `EYE_REACH_M` of the head through the
## opening lands on it, so the covered room never shows round the rim (#2786).
## A ray through the edge from an eye `off` m off the iris's axis and `near` m
## from the wall spreads `(opening + off) * depth / near` beyond the edge by the
## rock; the disc is a polygon, so its sides stand inside its corners by the cosine.
static func rock_radius(opening: float, values: Dictionary) -> float:
	var off: float = absf(float(values["height_m"])) + EYE_REACH_M
	var near: float = float(values["distance_m"]) - EYE_REACH_M
	var reach: float = opening + (opening + off) * float(values["rock_depth_m"]) / near
	return reach / cos(PI / SEGMENTS)


## The rock disc's radius as drawn: `rock_radius`, but never past the wall's
## outer corners (#2838). The disc's corners stand at the wall's corner angles,
## so within that radius it sits inside the wall's polygon, and from any eye
## inside the wall it stays inside the wall's outline, however deep it lies. A
## file is refused before this bites (`rock_problem`); it guards a look handed
## in directly or an exit ring changed in its own file.
static func rock_size(opening: float, values: Dictionary) -> float:
	return minf(rock_radius(opening, values), float(values["wall_radius_m"]))


## Whether the pack in use gives the base's walls a picture this wall can show.
static func _has_wall_picture() -> bool:
	return SKIN_KINDS.any(func(kind: String) -> bool:
		return Skins.texture("%s.%s" % [Skins.BASE_WALLS_TARGET, kind]) != null)


## The pieces under a gate turned to face the pilot: the iris's -Z side, where
## its blades stand, towards him.
func _build() -> void:
	var gate: Node3D = Node3D.new()
	gate.name = "Gate"
	gate.transform = Transform3D(Basis(Vector3.UP, PI),
		Vector3(0.0, float(look["height_m"]), -float(look["distance_m"])))
	add_child(gate)
	iris = ExitIris.new()
	gate.add_child(iris)
	var radius: float = iris.radius
	var hangar: Dictionary = ExitIrisHangarLook.shared()
	var rock_disc: ArrayMesh = _disc(rock_size(radius, look), look["rock_color"], look["rock_edge_color"])
	var rock: MeshInstance3D = _piece("Rock", rock_disc, Vector3(0.0, 0.0, float(look["rock_depth_m"])), -2.0)
	wall = _piece("Wall", _ring(radius, float(look["wall_radius_m"]), hangar["wall_color"]),
		Vector3.ZERO, -1.0)
	_wall_dressed = _dressed_wall(hangar["wall_color"])
	var rim: MeshInstance3D = _piece("Rim", _ring(radius, radius + 0.12, look["rim_color"]), Vector3(0.0, 0.0, -0.005), -0.5)
	for each: MeshInstance3D in [rock, wall, rim]:
		gate.add_child(each)
	_tint_blades()


## Each blade a step lighter than the last, as one draw call, unshaded.
func _tint_blades() -> void:
	var old: MultiMesh = iris.blades.multimesh
	var tinted: MultiMesh = MultiMesh.new()
	tinted.transform_format = MultiMesh.TRANSFORM_3D
	tinted.use_colors = true
	tinted.mesh = old.mesh
	tinted.instance_count = old.instance_count
	var low: float = float(look["blade_tint_low"])
	for i: int in tinted.instance_count:
		var shade: float = lerpf(low, 1.0, float(i % 3) / 2.0)
		tinted.set_instance_color(i, Color(shade, shade, shade, 1.0))
	iris.blades.multimesh = tinted
	_blade_material = _material(iris.look["blade_color"])
	_blade_material.vertex_color_use_as_albedo = true
	_blade_material.cull_mode = BaseMaterial3D.CULL_BACK
	iris.blades.material_override = _blade_material
	iris.blades.layers = _layers
	iris.blades.sorting_offset = 1.0
	iris.show_openness(0.0)


func _piece(piece_name: String, mesh: Mesh, at: Vector3, sorting: float) -> MeshInstance3D:
	var piece: MeshInstance3D = MeshInstance3D.new()
	piece.name = piece_name
	piece.mesh = mesh
	piece.position = at
	piece.layers = _layers
	piece.sorting_offset = sorting
	piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return piece


## The wall's second material, made with the scene and kept dressed by `Skins`,
## so nothing is made or loaded while the launch plays.
func _dressed_wall(own: Color) -> ShaderMaterial:
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = WALL_SHADER
	material.render_priority = RENDER_PRIORITY
	material.set_shader_parameter("own_color", own)
	material.set_shader_parameter("light", float(look["skin_light"]))
	Skins.dress_pictures(material, Skins.BASE_WALLS_TARGET, SKIN_PREFIX, SKIN_KINDS)
	return material


## A flat ring between `inner` and `outer` in the plane Z = 0, facing -Z.
func _ring(inner: float, outer: float, color: Color) -> ArrayMesh:
	var tool: SurfaceTool = SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i: int in SEGMENTS:
		var a: Vector2 = Vector2.from_angle(TAU * i / SEGMENTS)
		var b: Vector2 = Vector2.from_angle(TAU * (i + 1) / SEGMENTS)
		var quad: Array[Vector2] = [a * inner, a * outer, b * outer, b * inner]
		for index: int in [0, 2, 1, 0, 3, 2]:
			tool.add_vertex(Vector3(quad[index].x, quad[index].y, 0.0))
	tool.set_material(_material(color))
	return tool.commit()


## A disc of `radius`, `middle` at its centre fading to `edge`, facing -Z.
func _disc(radius: float, middle: Color, edge: Color) -> ArrayMesh:
	var tool: SurfaceTool = SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i: int in SEGMENTS:
		var a: Vector2 = Vector2.from_angle(TAU * i / SEGMENTS) * radius
		var b: Vector2 = Vector2.from_angle(TAU * (i + 1) / SEGMENTS) * radius
		tool.set_color(middle)
		tool.add_vertex(Vector3.ZERO)
		tool.set_color(edge)
		tool.add_vertex(Vector3(b.x, b.y, 0.0))
		tool.set_color(edge)
		tool.add_vertex(Vector3(a.x, a.y, 0.0))
	var material: StandardMaterial3D = _material(Color.WHITE)
	material.vertex_color_use_as_albedo = true
	tool.set_material(material)
	return tool.commit()


## Unshaded and over the depth already drawn, so the covered room cannot hide it.
func _material(color: Color) -> StandardMaterial3D:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.no_depth_test = true
	material.render_priority = RENDER_PRIORITY
	# Flat pieces seen from either side; the blades keep their back faces culled.
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.albedo_color = color
	_materials.append(material)
	return material
