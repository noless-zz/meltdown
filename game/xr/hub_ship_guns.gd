class_name HubShipGuns
extends RefCounted

## The guns fitted on the cradle ship drawn as the guns dropped in the mine
## (#2565, CRF-4, GFX-2, SKN-1, ARC-4): the owner saw "just a grey box" at the
## gun mount and asked for the model of the floating dropped gun. A fitted
## primary or secondary whose weapon has a `model` in `view/salvage_look.json`
## is drawn with that model (`PickupModel`, as `SalvageView` draws it), its
## body in the `weapons` skin target and its core glowing in the weapon's
## colour, at the mount's point moved by the kind's `model_at_m`, the muzzle to
## the nose, at the kind's `model_m` (`ShipLookMounts`). A weapon the file gives no model keeps the
## kind's plain piece, as before.
##
## Every model's meshes and materials are made with the mounts (`kept_meshes`,
## `kept_materials`), so fitting a gun makes none in that frame (`HubCensus`,
## PRF-4). Presentation only: reads no profile or simulation state (MP-2).

## The node a gun's model hangs under, on the mount's piece (`PickupModel`'s).
const MODEL_NAME: String = PickupModel.NODE_NAME

var _models: PickupModel = PickupModel.new()
## Weapon id to its dropped look's model, for the weapons that have one.
var _looks: Dictionary[String, Dictionary] = {}
## Weapon id to its core's glowing material.
var _glows: Dictionary[String, StandardMaterial3D] = {}
var _kept_materials: Array[Material] = []
var _kept_meshes: Array[Mesh] = []


## The guns of the look file at `path` (the dropped guns' own). A refused
## file gives no models, so every gun keeps the plain piece.
func _init(path: String = SalvageView.DEFAULT_LOOK_FILE) -> void:
	_models.skin_target = Skins.WEAPONS_TARGET
	var values: Dictionary = SalvageView.parse_look(FileAccess.get_file_as_string(path)) \
			if FileAccess.file_exists(path) else {"error": "missing"}
	if values.has("error"):
		return
	var parts: Dictionary = values["parts"]
	for id: String in parts:
		var model: Dictionary = parts[id].get(SalvageView.MODEL_KEY, {})
		if model.is_empty():
			continue
		_looks[id] = model
		_glows[id] = _glow(parts[id]["emission_color"])
		_keep(id)


## The model weapon `item` is dropped as; {} for none.
func model_of(item: String) -> Dictionary:
	return _looks.get(item, {})


## Draws `piece` (a mount's) as weapon `item`'s dropped model at mount point
## `at`, `size_m` across in ship metres, the mesh of its own taken off. False
## (and any model taken off) when the item has no model or `size_m` is 0: the
## caller draws the plain piece.
func lay(piece: MeshInstance3D, item: String, at: Vector3, size_m: float) -> bool:
	var model: Dictionary = model_of(item) if size_m > 0.0 else {}
	_models.dress(piece, item, model, _glows.get(item, null))
	if model.is_empty():
		return false
	piece.mesh = null
	piece.material_override = null
	# The room's camera draws only the room's layers; the model's parts are new nodes.
	for part: Node in PickupModel.model_of(piece).get_children():
		(part as MeshInstance3D).layers = piece.layers
	piece.transform = Transform3D(Basis.from_scale(Vector3.ONE * size_m), at)
	return true


func kept_materials() -> Array[Material]:
	return _kept_materials


func kept_meshes() -> Array[Mesh]:
	return _kept_meshes


## Builds weapon `id`'s model once on a scratch node, so its meshes and
## materials exist before any gun is fitted, and keeps them.
func _keep(id: String) -> void:
	var scratch: Node3D = Node3D.new()
	_models.dress(scratch, id, _looks[id], _glows[id])
	for part: Node in PickupModel.model_of(scratch).get_children():
		var drawn: MeshInstance3D = part as MeshInstance3D
		if not _kept_materials.has(drawn.material_override):
			_kept_materials.append(drawn.material_override)
		if not _kept_meshes.has(drawn.mesh):
			_kept_meshes.append(drawn.mesh)
	scratch.free()


## As `SalvageView` makes a part's glow: emissive, so the core reads in the
## base's light as in the dark (LGT-1).
static func _glow(color: Color) -> StandardMaterial3D:
	var made: StandardMaterial3D = StandardMaterial3D.new()
	made.albedo_color = color
	made.emission_enabled = true
	made.emission = color
	made.emission_energy_multiplier = SalvageView.EMISSION_ENERGY
	return made
