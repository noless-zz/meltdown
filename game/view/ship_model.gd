class_name ShipModel
extends Node3D

## A ship's exterior built from a `ShipLook` (#1362, GFX-2, PRF-4, MP-2): one
## primitive per piece, the look's shared lit materials, and an engine glow
## that brightens with thrust. The base cradle, the stress scene's extra ships
## and later the co-op view each hang one and move it with `show_at`.
##
## It is handed a transform and a thrust value and nothing else: it reads no
## simulation object and writes none (MP-2), so drawing other ships can never
## change the simulation. It adds no light of its own (GFX-4); the glow is
## emission only.
##
## Its canopy is the one of a cockpit style (#1770, `ShipLookCanopy`): the
## look's default until `use_canopy` names the pilot's.

## The look's material that a skin pack's ship hull slot dresses (#1648).
const HULL: String = "hull"

## One mesh per shape, shared by every ship model.
static var _meshes: Dictionary[String, PrimitiveMesh] = {}

var _look: ShipLook = null
var _engine: StandardMaterial3D = StandardMaterial3D.new()
var _pieces: Array[MeshInstance3D] = []
var _canopy: Array[MeshInstance3D] = []
var _style: String = ""
var _thrust: float = 0.0


## A model of `look` (the shipped file when null), its engine at idle.
static func create(look: ShipLook = null) -> ShipModel:
	var model: ShipModel = ShipModel.new()
	model.name = "ShipModel"
	model.build(look if look != null else ShipLook.load_file())
	return model


## Builds the pieces of `look`, replacing any built before, with the canopy
## of the style last asked for.
func build(look: ShipLook) -> void:
	for piece: MeshInstance3D in _pieces:
		remove_child(piece)
		piece.free()
	_pieces.clear()
	_canopy.clear()
	_look = look
	var engine: Dictionary = look.look["engine"]
	_engine = StandardMaterial3D.new()
	_engine.albedo_color = engine["color"]
	_engine.emission_enabled = true
	_engine.emission = engine["color"]
	for spec: Dictionary in look.look["pieces"]:
		_add_piece(spec)
	_style = look.canopy_style(_style)
	for spec: Dictionary in look.canopy_pieces(_style):
		_canopy.append(_add_piece(spec))
	set_thrust(_thrust)


## Draws the canopy of the cockpit style `style` (#1770), the look's default
## for a name it does not hold. Every piece is built again, so a caller that
## set the pieces' layers sets them again. False when nothing changed.
func use_canopy(style: String) -> bool:
	if _look == null or _look.canopy_style(style) == _style:
		return false
	_style = _look.canopy_style(style)
	build(_look)
	return true


## The cockpit style whose canopy is drawn; "" for a look without canopies.
func canopy_style() -> String:
	return _style


## The canopy's pieces: the glass first, then the frame's.
func canopy_pieces() -> Array[MeshInstance3D]:
	return _canopy


## Places the ship at `pose` with its engines at `thrust` (0 idle, 1 full).
func show_at(pose: Transform3D, thrust: float) -> void:
	transform = pose
	set_thrust(thrust)


func set_thrust(thrust: float) -> void:
	_thrust = clampf(thrust, 0.0, 1.0)
	if _look == null:
		return
	var engine: Dictionary = _look.look["engine"]
	_engine.emission_energy_multiplier = lerpf(engine["idle_energy"], engine["full_energy"], _thrust)


func thrust() -> float:
	return _thrust


func engine_energy() -> float:
	return _engine.emission_energy_multiplier


func engine_material() -> StandardMaterial3D:
	return _engine


## The material of the look's hull, the surface a skin pack dresses on the
## own ship (#1648), or null when the look has none. It is this model's own:
## each model is built from its own `ShipLook`, unless one is handed in.
func hull_material() -> StandardMaterial3D:
	if _look == null or not (_look.look["materials"] as Dictionary).has(HULL):
		return null
	return _look.material(HULL)


func pieces() -> Array[MeshInstance3D]:
	return _pieces


## The look this model was built from, or null before `build`; read only,
## for what is drawn on the ship besides its pieces (its mounts, #1776).
func ship_look() -> ShipLook:
	return _look


## What one ship costs to draw: a draw call per piece, the distinct materials
## they share, and triangles.
func cost() -> Dictionary:
	var materials: Array[Material] = []
	var triangles: int = 0
	for piece: MeshInstance3D in _pieces:
		if not materials.has(piece.material_override):
			materials.append(piece.material_override)
		triangles += triangles_of(piece.mesh)
	return {"pieces": _pieces.size(), "draw_calls": _pieces.size(), "materials": materials.size(),
		"triangles": triangles}


func _add_piece(spec: Dictionary) -> MeshInstance3D:
	var piece: MeshInstance3D = MeshInstance3D.new()
	var turn: Vector3 = spec["turn"] * (PI / 180.0)
	piece.transform = Transform3D(Basis.from_euler(turn) * Basis.from_scale(spec["size"]), spec["offset"])
	# A skin pack's hull image lies along the ship, not in each piece's own space (#1905).
	piece.mesh = ShipHullUV.mesh_for(spec["shape"], piece.transform) if spec["material"] == HULL \
			else mesh_for(spec["shape"])
	piece.material_override = _engine if spec["material"] == ShipLook.ENGINE else _look.material(spec["material"])
	piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_pieces.append(piece)
	add_child(piece)
	return piece


static func mesh_for(shape: String) -> PrimitiveMesh:
	if not _meshes.has(shape):
		_meshes[shape] = RobotMeshes.build_mesh(shape)
	return _meshes[shape]


static func triangles_of(mesh: Mesh) -> int:
	var arrays: Array = mesh.surface_get_arrays(0)
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	if not indices.is_empty():
		return indices.size() / 3
	return (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
