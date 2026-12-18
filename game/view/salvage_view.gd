class_name SalvageView
extends SalvageViewLook

## Draws the parts floating in the mine (SLV-1), so the player can see what a
## destroyed robot dropped. Placeholder shapes like `RobotView`, but in shapes
## no robot uses (rings and rods) and brighter, so a part reads in a dark
## tunnel (LGT-1) and is never mistaken for a robot.
##
## It only reads the items it is given and never writes to them (MP-2). The
## slow spin is the view's own clock and is never written back. Meshes are
## pooled, as in `RobotView`. Parsing the look file is `SalvageViewLook`'s,
## the class this one extends.
##
## The look per part lives in `res://view/salvage_look.json`, keyed by the
## part's data file id, so a new part needs a new entry there and no code
## (ARC-4). An entry's optional `model` (#1308, see `PickupModel`) draws the
## part as its weapon family's few primitives, a lit body round a core glowing
## in the part's colour; without one the part is its single glowing shape.

const NODE_NAME: String = "SalvageView"
const MESH_PREFIX: String = "Salvage"
const DEFAULT_LOOK_FILE: String = "res://view/salvage_look.json"

## Slow enough to read as floating, fast enough to catch the eye.
const SPIN_RADIANS_PER_SECOND: float = 1.2
## Tilt of the spin axis off vertical, so a ring shows its hole while turning.
const TILT_RADIANS: float = 0.5
## Brighter than robots, so a part stands out as a pickup.
const EMISSION_ENERGY: float = 2.0

## As in `RobotView`: an item further from its partner than it could have
## moved in this many ticks (plus the margin) is a different item; an earlier
## one was picked up and the array shifted.
const JUMP_TICKS: float = 2.0
const JUMP_MARGIN_M: float = 0.1

## Look used for an id the file does not list, and when the file is rejected.
const FALLBACK_LOOK: Dictionary = {"shape": "torus", "scale": 1.0, "emission_color": Color(0.9, 0.9, 0.9)}

## Set when the last look file was rejected; empty otherwise.
var look_error: String = ""
## Current spin about the tilted axis, in radians. View state only.
var spin_angle: float = 0.0

var _looks: Dictionary[String, Dictionary] = {}
var _default_look: Dictionary = FALLBACK_LOOK
## One shared mesh per part id (and "" for the default), built on first use.
var _meshes: Dictionary[String, PrimitiveMesh] = {}
## The boxes drawn this frame (#1382); null draws everything.
var boxes: VisibleBoxes = null
var _nodes: Array[MeshInstance3D] = []
var _models: PickupModel = SalvageView._gun_models()


func _init() -> void:
	name = NODE_NAME
	load_look()


func _process(delta: float) -> void:
	ViewPartTimes.begin()
	advance_spin(delta)
	ViewPartTimes.lap(&"salvage")


## Turns the spin on by `seconds` of view time, wrapped to one turn.
func advance_spin(seconds: float) -> void:
	spin_angle = fposmod(spin_angle + SPIN_RADIANS_PER_SECOND * seconds, TAU)


## Applies the look file at `path`. A missing or rejected file leaves every
## part with the fallback look, sets `look_error` and pushes a warning naming
## the field. Returns `look_error`.
func load_look(path: String = DEFAULT_LOOK_FILE) -> String:
	var values: Dictionary = {}
	if FileAccess.file_exists(path):
		values = parse_look(FileAccess.get_file_as_string(path))
	else:
		values = _rejected("file not found")
	_looks.clear()
	_meshes.clear()
	_models = _gun_models()
	for instance: MeshInstance3D in _nodes:
		_models.dress(instance, "", {}, null)
	_default_look = FALLBACK_LOOK
	look_error = ""
	if values.has("error"):
		look_error = "%s: %s" % [path, values["error"]]
		push_warning("SalvageView uses the fallback look; %s" % look_error)
	else:
		_default_look = values["default"]
		var parts: Dictionary = values["parts"]
		for id: String in parts:
			_looks[id] = parts[id]
	return look_error


## The look drawn for part `id`: its own entry, or the default.
func look_for(id: String) -> Dictionary:
	return _looks.get(id, _default_look)


## Ids the loaded look file lists.
func looked_ids() -> Array[String]:
	var ids: Array[String] = []
	ids.assign(_looks.keys())
	return ids


## Draws one mesh per item in `current`, `alpha` (0..1) of the way from its
## position in `previous` to its position in `current`. Both are copies of
## `Sim.salvage` on consecutive ticks, paired by index; an item with no
## partner is drawn where it is. Never writes to either array (MP-2).
func show_salvage(previous: Array[SalvageItem], current: Array[SalvageItem], alpha: float) -> void:
	var blend: float = clampf(alpha, 0.0, 1.0)
	var spin: Basis = Basis(Vector3.RIGHT, TILT_RADIANS) * Basis(Vector3.UP, spin_angle)
	while _nodes.size() < current.size():
		_add_node()
	for index: int in current.size():
		var item: SalvageItem = current[index]
		var node: MeshInstance3D = _nodes[index]
		if item == null:
			node.visible = false
			continue
		var before: SalvageItem = previous[index] if index < previous.size() else null
		if not is_same_item(before, item):
			before = item
		var look: Dictionary = look_for(item.part_id)
		var size: float = SalvageItem.RADIUS * float(look["scale"])
		var mesh: PrimitiveMesh = _mesh_for(item.part_id)
		var model: Dictionary = look.get(MODEL_KEY, {})
		node.mesh = mesh if model.is_empty() else null
		_models.dress(node, item.part_id if _looks.has(item.part_id) else "", model, mesh.material)
		node.transform = Transform3D(spin.scaled(Vector3.ONE * size),
				before.position.lerp(item.position, blend))
		node.visible = VisibleBoxes.allows(boxes, node.position, size)
	for index: int in range(current.size(), _nodes.size()):
		_nodes[index].visible = false


## Whether `before` can be the previous tick's copy of `item`: same part, and
## no further away than either copy's speed could carry it.
static func is_same_item(before: SalvageItem, item: SalvageItem) -> bool:
	if before == null or before.part_id != item.part_id:
		return false
	var speed: float = maxf(before.velocity.length(), item.velocity.length())
	var reach: float = speed * ShipState.TICK_DT * JUMP_TICKS + JUMP_MARGIN_M
	return before.position.distance_to(item.position) <= reach


## Number of mesh nodes in the pool, shown or hidden.
func node_count() -> int:
	return _nodes.size()


## Models whose bodies a skin pack dresses: every part dropped here is a gun
## (#1986).
static func _gun_models() -> PickupModel:
	var models: PickupModel = PickupModel.new()
	models.skin_target = Skins.WEAPONS_TARGET
	return models


## The pooled mesh node at `index`, for tests.
func node(index: int) -> MeshInstance3D:
	return _nodes[index]


## A unit-sized mesh for `shape`: about 1 m from the centre to the surface
## along its widest axes, so the node's scale is the item's size directly.
static func build_mesh(shape: String) -> PrimitiveMesh:
	match shape:
		"cylinder":
			var cylinder: CylinderMesh = CylinderMesh.new()
			cylinder.top_radius = 0.35
			cylinder.bottom_radius = 0.35
			cylinder.height = 2.0
			cylinder.radial_segments = 10
			cylinder.rings = 1
			return cylinder
		"torus":
			var torus: TorusMesh = TorusMesh.new()
			torus.inner_radius = 0.6
			torus.outer_radius = 1.0
			torus.rings = 16
			torus.ring_segments = 8
			return torus
	return RobotView.build_mesh(shape)


func _mesh_for(id: String) -> PrimitiveMesh:
	var key: String = id if _looks.has(id) else ""
	if _meshes.has(key):
		return _meshes[key]
	var look: Dictionary = look_for(id)
	var mesh: PrimitiveMesh = build_mesh(look["shape"])
	var material: StandardMaterial3D = StandardMaterial3D.new()
	var color: Color = look["emission_color"]
	# Emissive so the part reads in the dark with no light on it (LGT-1).
	material.albedo_color = color
	material.emission_enabled = true
	material.emission = color
	material.emission_energy_multiplier = EMISSION_ENERGY
	mesh.material = material
	_meshes[key] = mesh
	return mesh


func _add_node() -> void:
	var instance: MeshInstance3D = MeshInstance3D.new()
	instance.name = "%s%d" % [MESH_PREFIX, _nodes.size()]
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.visible = false
	add_child(instance)
	_nodes.append(instance)
