class_name Skins
extends RefCounted

## The skin pack in use and the materials it dresses (SKN-1, SKN-3, #1561).
## Wall materials register here when built (`LevelLookMaterials.wall_material`),
## so `apply` changes the walls already drawn as well as the ones built later.
## Presentation only: nothing here reads or writes simulation state (ARC-3,
## SKN-2), and only targets in the slot list are reachable, which are mine
## walls, never hazards, pickups or robots.
##
## `default` is the look shipped before skins (no textures, the walls' values
## as in `level_wall_material.json`), so with it the walls draw as before.

const ROOT: String = "res://data/skins"
const DEFAULT_ID: String = "default"
## The one mine theme so far; walls do not yet say which theme they belong to.
const WALL_TARGET: String = "mine_wall_rock"
## The wall shader's tile size when the slot list gives none.
const FALLBACK_TILE_M: float = 2.0

static var _slots: Dictionary = {}
static var _default: Dictionary = {}
static var _active: Dictionary = {}
## Slot name to the `ImageTexture` made from the active pack's image.
static var _textures: Dictionary = {}
## {"ref": WeakRef to a ShaderMaterial, "values": bool, "target": String}.
static var _walls: Array[Dictionary] = []


## The slot list (`SkinSlots`), read once.
static func slot_list() -> Dictionary:
	if _slots.is_empty():
		_slots = SkinSlots.load_list()
	return _slots


## The id of the pack in use.
static func active_id() -> String:
	return String(_pack()["id"])


## Puts pack `id` from folder `root` in use and redresses every live wall
## material. Returns "" or the reason the pack was refused; a refused pack
## leaves `default` in use (SKN-3). `default` always comes from `ROOT`.
static func apply(id: String, root: String = ROOT) -> String:
	var pack: Dictionary = _default_pack() if id == DEFAULT_ID \
			else SkinPack.load_dir(root.path_join(id), slot_list())
	var reason: String = ""
	if pack.has("error"):
		reason = String(pack["error"])
		push_warning("%s; the default skin stays" % reason)
		pack = _default_pack()
	_use(pack)
	return reason


## The wall values (a `LevelWallMaterial` theme) of `target` in the pack in
## use, or `default`'s when the pack gives none.
static func wall_values(target: String = WALL_TARGET) -> Dictionary:
	var values: Dictionary = _pack()["values"]
	if values.has(target):
		return values[target]
	var fallback: Dictionary = _default_pack()["values"]
	return fallback[target] if fallback.has(target) else LevelWallMaterial.load_theme()


## The texture the pack in use puts in `slot`, or null for the shader's own pattern.
static func texture(slot: String) -> Texture2D:
	_pack()
	return _textures.get(slot) as Texture2D


## Dresses wall `material` in the pack in use and keeps it dressed after later
## `apply` calls. With `take_values` the pack's wall values are set as well;
## without, the caller's own values stay and only the textures follow the pack.
static func dress_wall(material: ShaderMaterial, take_values: bool, target: String = WALL_TARGET) -> void:
	_walls = _walls.filter(func(entry: Dictionary) -> bool: return (entry["ref"] as WeakRef).get_ref() != null)
	_walls.append({"ref": weakref(material), "values": take_values, "target": target})
	_dress(material, take_values, target)


static func _dress(material: ShaderMaterial, take_values: bool, target: String) -> void:
	if take_values:
		LevelWallMaterial.apply(material, wall_values(target))
	var spec: Dictionary = (slot_list()["targets"] as Dictionary).get(target, {})
	material.set_shader_parameter("skin_tile", float(spec.get("tile_m", FALLBACK_TILE_M)))
	for kind: String in SkinSlots.TEXTURE_KINDS:
		var image: Texture2D = texture("%s.%s" % [target, kind])
		material.set_shader_parameter("skin_use_%s" % kind, image != null)
		material.set_shader_parameter("skin_%s" % kind, image)


static func _pack() -> Dictionary:
	if _active.is_empty():
		_use(_default_pack())
	return _active


static func _use(pack: Dictionary) -> void:
	_active = pack
	_textures = {}
	var images: Dictionary = pack["images"]
	for slot: String in images:
		var image: Image = (images[slot] as Image).duplicate() as Image
		image.generate_mipmaps()
		_textures[slot] = ImageTexture.create_from_image(image)
	for entry: Dictionary in _walls:
		var material: ShaderMaterial = (entry["ref"] as WeakRef).get_ref() as ShaderMaterial
		if material != null:
			_dress(material, bool(entry["values"]), String(entry["target"]))


## `default`, read once. If its files are broken, the look before skins.
static func _default_pack() -> Dictionary:
	if _default.is_empty():
		_default = SkinPack.load_dir(ROOT.path_join(DEFAULT_ID), slot_list())
		if _default.has("error"):
			push_warning("%s; the walls keep the look before skins" % _default["error"])
			_default = {"id": DEFAULT_ID, "name": "Default", "images": {}, "bytes": 0,
					"values": {WALL_TARGET: LevelWallMaterial.load_theme()}}
	return _default
