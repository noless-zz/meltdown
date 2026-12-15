class_name CanopyWeapons
extends Node3D

## The weapon each trigger fires, as a small panel on the canopy frame beside
## the aim point (#2450, CMB-1, CMB-2, CMF-8, ARC-4): the weapon's picture and
## its rounds in the weapon's colour, so the pilot sees what is armed and how
## much is left without looking down at the console. The cockpit frame builds
## one of these from its file's `canopy_weapons` list as a child, beside the
## shield and energy bars (`CanopyBars`), so the panels move only with the
## frame, never with the head. The console's read-outs stay.
##
## All panels are one mesh built here, unshaded with vertex colours, so they
## add one draw call: per panel a dark plate, the icon's flat shapes (the
## console's `HubIcon` parts, pressed into the mesh and tinted by the weapon's
## colour, lighter parts lighter) and up to three seven-segment digits. The
## mesh is built again only when a face changes (a weapon slotted, a round
## fired), so nothing blinks (CMF-3).
##
## View only: `show_values` takes this frame's `ConsoleReadoutValues`, the
## snapshot the console's read-outs get, and nothing here reads or writes the
## simulation (ARC-3, MP-2).

const NODE_NAME: String = "CanopyWeapons"
const PLATE_COLOR: Color = ConsoleGauges.BEZEL_COLOR
## Space round the icon and the digits, as a share of the panel's height.
const MARGIN_SHARE: float = 0.1
## The icon and digits sit this far in front of the plate, metres; each icon
## part a step further, as `HubIcon` stacks them.
const LIFT_M: float = 0.0015
## The darkest an icon part is drawn, as a share of the weapon's colour.
const PART_FLOOR: float = 0.45
const DIGITS: int = 3

var panels: Array[CockpitCanopyWeapon] = []
var look: ConsoleReadoutLook
## Frames shown since built.
var updates: int = 0
## Times the mesh was built, the first included; read by tests.
var builds: int = 0
## What each panel shows now, by id.
var faces: Dictionary[String, CanopyWeaponFace] = {}
## The colours each panel's icon parts were drawn in, by id; read by tests.
var part_colors: Dictionary[String, Array] = {}
## Lit segments of each panel's rounds, by id.
var lit_segments: Dictionary[String, int] = {}

static var _material: StandardMaterial3D = null

var _mesh: MeshInstance3D = null
var _key: String = ""
var _vertices: PackedVector3Array = PackedVector3Array()
var _colors: PackedColorArray = PackedColorArray()
var _indices: PackedInt32Array = PackedInt32Array()


func _init(list: Array[CockpitCanopyWeapon] = [], p_look: ConsoleReadoutLook = null) -> void:
	name = NODE_NAME
	panels = list
	look = p_look if p_look != null else ConsoleReadoutLook.shared()
	if panels.is_empty():
		return
	_mesh = MeshInstance3D.new()
	_mesh.name = "Panels"
	_mesh.material_override = shared_material()
	_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_mesh)
	show_values(null)
	updates = 0


## The panels child of `frame`, or null when its file declares none.
static func of_frame(frame: Node3D) -> CanopyWeapons:
	return frame.get_node_or_null(NODE_NAME) as CanopyWeapons if frame != null else null


## Shows `values` on the panels of `frame`, if it has any.
static func feed(frame: Node3D, values: ConsoleReadoutValues) -> void:
	var canopy: CanopyWeapons = of_frame(frame)
	if canopy != null and values != null:
		canopy.show_values(values)


## Draws this frame's `values`; the mesh is built again only when a face changed.
func show_values(values: ConsoleReadoutValues) -> void:
	updates += 1
	var keys: PackedStringArray = []
	for panel: CockpitCanopyWeapon in panels:
		var face: CanopyWeaponFace = CanopyWeaponFace.of(panel.trigger, values)
		faces[panel.id] = face
		keys.append(face.key())
	var key: String = ";".join(keys)
	if key != _key:
		_key = key
		_build()


## The panel showing `trigger`, or null.
func panel_for(trigger: String) -> CockpitCanopyWeapon:
	for panel: CockpitCanopyWeapon in panels:
		if panel.trigger == trigger:
			return panel
	return null


## The geometry nodes this draws, one draw call per surface.
func draw_nodes() -> Array[GeometryInstance3D]:
	var found: Array[GeometryInstance3D] = []
	for child: Node in get_children():
		if child is GeometryInstance3D:
			found.append(child)
	return found


## The mesh all panels are drawn with.
func panel_mesh() -> ArrayMesh:
	return _mesh.mesh as ArrayMesh if _mesh != null else null


static func shared_material() -> StandardMaterial3D:
	if _material == null:
		_material = StandardMaterial3D.new()
		_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_material.vertex_color_use_as_albedo = true
		_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _material


func _build() -> void:
	builds += 1
	_vertices = PackedVector3Array()
	_colors = PackedColorArray()
	_indices = PackedInt32Array()
	for panel: CockpitCanopyWeapon in panels:
		_draw_panel(panel, faces[panel.id])
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _vertices
	arrays[Mesh.ARRAY_COLOR] = _colors
	arrays[Mesh.ARRAY_INDEX] = _indices
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_mesh.mesh = mesh


func _draw_panel(panel: CockpitCanopyWeapon, face: CanopyWeaponFace) -> void:
	var place: Transform3D = panel.place()
	var margin: float = panel.size_m.y * MARGIN_SHARE
	_quad(place, Vector2.ZERO, panel.size_m, 0.0, PLATE_COLOR)
	var side: float = panel.size_m.y - 2.0 * margin
	var icon_at: Vector2 = Vector2(-panel.size_m.x * 0.5 + margin + side * 0.5, 0.0)
	part_colors[panel.id] = _draw_icon(place, look.icon(face.icon), icon_at, side, face.color)
	var lit: int = 0
	if face.rounds >= 0:
		var left: float = icon_at.x + side * 0.5 + margin
		var right: float = panel.size_m.x * 0.5 - margin
		var digit_w: float = panel.digit_m * CockpitCanopyBar.DIGIT_WIDTH_SHARE
		var step: float = digit_w + panel.digit_m * CockpitCanopyBar.DIGIT_GAP_SHARE
		var text: String = str(face.rounds).lpad(DIGITS)
		var centre: float = (left + right) * 0.5
		for d: int in DIGITS:
			if text[d] == " ":
				continue
			var at: Vector2 = Vector2(centre + (d - (DIGITS - 1) * 0.5) * step, 0.0)
			var segments: Array[Rect2] = CanopyBars._segment_rects(at, digit_w, panel.digit_m)
			for s: int in 7:
				if CanopyBars.SEGMENTS[int(text[d])].contains("abcdefg"[s]):
					_quad(place, segments[s].position, segments[s].size, LIFT_M, face.color)
					lit += 1
	lit_segments[panel.id] = lit


## Presses `icon`'s parts into the mesh, `side` across centred on `at`, each
## part in `tint` scaled by how light its own colour is; returns their colours.
func _draw_icon(place: Transform3D, icon: Dictionary, at: Vector2, side: float, tint: Color) -> Array[Color]:
	var parts: Array = icon.get("parts", [])
	var lightest: float = 0.0
	for part: Dictionary in parts:
		lightest = maxf(lightest, (part["color"] as Color).get_luminance())
	var drawn: Array[Color] = []
	for i: int in parts.size():
		var part: Dictionary = parts[i]
		var share: float = 1.0
		if lightest > 0.0:
			share = lerpf(PART_FLOOR, 1.0, (part["color"] as Color).get_luminance() / lightest)
		var color: Color = Color(tint.r * share, tint.g * share, tint.b * share)
		drawn.append(color)
		var spread: Vector2 = part["size"] * side
		# As `HubIcon` lays each part: a torus pressed flat, round shapes stood on Z.
		var depth: float = HubIcon.THICK_M / (0.5 - HubIcon.RING_INNER) if part["shape"] == "ring" else 1.0
		var flat: Basis = Basis.from_scale(Vector3(spread.x, spread.y, depth))
		if part["shape"] in ["disc", "ring"]:
			flat = flat * Basis(Vector3.RIGHT, PI * 0.5)
		var turn: Basis = Basis(Vector3.BACK, deg_to_rad(part["turn_deg"]))
		var offset: Vector2 = at + (part["at"] as Vector2) * side
		var local: Transform3D = Transform3D(turn * flat,
			Vector3(offset.x, offset.y, LIFT_M + HubIcon.LAYER_STEP_M * i))
		_add_mesh(place * local, HubIcon._mesh(part["shape"]) as PrimitiveMesh, color)
	return drawn


func _add_mesh(transform: Transform3D, mesh: PrimitiveMesh, color: Color) -> void:
	var arrays: Array = mesh.get_mesh_arrays()
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var base: int = _vertices.size()
	for vertex: Vector3 in vertices:
		_vertices.append(transform * vertex)
		_colors.append(color)
	var indices: Variant = arrays[Mesh.ARRAY_INDEX]
	if indices is PackedInt32Array and not (indices as PackedInt32Array).is_empty():
		for index: int in indices:
			_indices.append(base + index)
	else:
		for index: int in vertices.size():
			_indices.append(base + index)


## A flat rectangle `size` across centred on `at` in the panel's face, `lift` in front of it.
func _quad(place: Transform3D, at: Vector2, size: Vector2, lift: float, color: Color) -> void:
	var base: int = _vertices.size()
	var half: Vector2 = size * 0.5
	for corner: Vector2 in [Vector2(-half.x, -half.y), Vector2(half.x, -half.y), Vector2(half.x, half.y),
			Vector2(-half.x, half.y)]:
		_vertices.append(place * Vector3(at.x + corner.x, at.y + corner.y, lift))
		_colors.append(color)
	for index: int in [0, 1, 2, 0, 2, 3]:
		_indices.append(base + index)
