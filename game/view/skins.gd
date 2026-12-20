class_name Skins
extends RefCounted

## The skin pack in use and the materials it dresses (SKN-1, SKN-3, #1561,
## #1648). Materials register here when built: the mine walls
## (`LevelLookMaterials.wall_material`), the cockpit's surfaces
## (`CockpitMaterials`), the ship on its cradle (`HubRoomShip`), the home
## base walls and floor (`HubRoom`), every robot's body (`RobotView`, #1984)
## the reactor machine and its wreck (`ReactorMachine`, #1985), and the
## dropped guns' bodies and the shots' cores (`WeaponSkin`, `ShotSkin`,
## #1986), and the component heaps' bodies and the salvage ring
## (`PickupModel` under `ComponentView`, `RingSkin`, #1987), and the meltdown
## debris and fire (`HazardSkin` under `DebrisView`, #1988), and the exit
## iris's blades and the exit sign's ring (`ExitSkin`, #1989), the miners'
## pods and the crew's suits (#1990), and the base's props (`HubRoomSkin`,
## #1991), and the mine rooms' props (`RoomPropMeshes`, #2451). So `apply`
## changes the ones already drawn as well as the ones built later.
## The hangar behind the exit iris borrows the base walls' and floor's pictures
## (`ExitIrisHangar`, `dress_pictures`, #2658).
## Presentation only: nothing here reads or writes simulation state (ARC-3,
## SKN-2), and only targets in the slot list are reachable; on a robot only the bare metal (`robot_skin.gdshader`), on the
## reactor only its housing and pipes, never its core, glow or flames
## (`skin_object.gdshader`); on a gun only its body, and on a shot only the
## brightness along its core, never its colour, trail or flash (`skin_shot.gdshader`);
## on a component heap only its body, never its kind's glowing pieces, and on
## the salvage ring only its metal, never its glow (`skin_ring.gdshader`); on
## fallen debris only its surface, never a warning or a held shell, and on a
## fire only the brightness pattern of its glow, never its colour or below its
## flicker's floor (`skin_hazard.gdshader`, `skin_flame.gdshader`); on the
## exit only the iris's blades and the brightness of the sign's ring, never
## the ring's colour, the sign's text or how open the iris stands
## (`skin_exit_ring.gdshader`).
##
## `default` is the look shipped before skins (no textures, the walls' values
## as in `level_wall_material.json`, no value overrides on the other surfaces),
## so with it every surface draws as before.

const ROOT: String = "res://data/skins"
const DEFAULT_ID: String = "default"
## The one mine theme so far; walls do not yet say which theme they belong to.
const WALL_TARGET: String = "mine_wall_rock"
const COCKPIT_TARGET: String = "cockpit"
const SHIP_TARGET: String = "ship_hull"
const BASE_WALLS_TARGET: String = "base_walls"
const BASE_FLOOR_TARGET: String = "base_floor"
## Every robot type's hull; one target shared by all types (#1984).
const ROBOTS_TARGET: String = "robots"
## The reactor machine's housing and pipes, live and wrecked (#1985).
const REACTOR_TARGET: String = "reactor"
## The gun bodies, dropped (`PickupModel` under `SalvageView`), and the
## pattern along the shots' cores (`ShotSkin`), #1986.
const WEAPONS_TARGET: String = "weapons"
## The component heaps' bodies (`PickupModel` under `ComponentView`) and the
## salvage ring round a dropped part (`RingSkin`), #1987.
const PICKUPS_TARGET: String = "pickups"
## The fallen rock and slabs of cave-ins and debris, and the pattern on a
## burning fire (`HazardSkin` under `DebrisView`), #1988.
const HAZARDS_TARGET: String = "hazards"
## The exit iris's blades (`ExitIris`) and the ring of the exit sign it stands
## in (`ExitMarker`), #1989.
const EXIT_TARGET: String = "exit"
## The trapped miners' pods' bodies (`MinerPod`) and the crew figures' suits
## in the base's tavern (`HubTavernFigureMesh`), #1990.
const MINERS_TARGET: String = "miners"
## The home base's marked props: the cradle, the tool racks, the stations'
## pedestals and the shaft mouth's frame (`HubRoomSkin`), #1991.
const BASE_PROPS_TARGET: String = "base_props"
## The mine rooms' girders, pipes, machinery and rock outcrops
## (`RoomPropMeshes`), #2451.
const MINE_PROPS_TARGET: String = "mine_props"
## The material whose meshes carry UVs laid along the ship (`ShipHullUV`, #1905).
const LAID_MATERIAL: String = "ship_hull"
## The tile size when the slot list gives none.
const FALLBACK_TILE_M: float = 2.0

static var _slots: Dictionary = {}
static var _default: Dictionary = {}
static var _active: Dictionary = {}
## Slot name to the `ImageTexture` made from the active pack's image.
static var _textures: Dictionary = {}
## {"ref": WeakRef to the material, "target": String, "values": bool (walls
## only), "plain": its own values (`SkinStandard`, plain materials only),
## "own": its own values (`SkinValues`, shader materials past the walls only)}.
static var _dressed: Array[Dictionary] = []


## The slot list (`SkinSlots`), read once.
static func slot_list() -> Dictionary:
	if _slots.is_empty():
		_slots = SkinSlots.load_list()
	return _slots


## The id of the pack in use.
static func active_id() -> String:
	return String(_pack()["id"])


## Puts pack `id` in use and redresses every live material. Without `root`
## the pack is looked for in the build, then in the game's storage
## (`SkinRoots`, SKN-4); with it, in folder `root` only, except that a storage
## copy of a built-in pack is refused. Returns "" or the reason the pack was
## refused; a refused pack leaves `default` in use (SKN-3). `default` always
## comes from `ROOT`. It reads the pictures at once and so holds up the view:
## while the game is shown, `SkinLoader` does it instead (#2784).
static func apply(id: String, root: String = "") -> String:
	var pack: Dictionary = _default_pack() if id == DEFAULT_ID else _load(id, root)
	var reason: String = ""
	if pack.has("error"):
		reason = String(pack["error"])
		push_warning("%s; the default skin stays" % reason)
		pack = _default_pack()
	_use(pack)
	return reason


## Puts `pack`, as `SkinPack.load_dir` gives it, in use with `made`, its
## textures by slot, and redresses every live material in this one frame.
static func put_on(pack: Dictionary, made: Dictionary) -> void:
	_active = pack
	_textures = made
	for entry: Dictionary in _dressed:
		_dress(entry)


## Pack `id` as `apply` would read it, without putting it in use: the loaded
## pack, or its refusal with the `SkinPack.CHECK_*` that failed (#1816, for the
## skin preview's pass / fail panel).
static func check(id: String, root: String = "") -> Dictionary:
	return _default_pack() if id == DEFAULT_ID else _load(id, root)


## Every pack in the build and in storage, for the dev menu's list (#1726):
## [{"id", "name", "source": "build" | "storage", "reason"}], `default` first,
## then by id. No picture is read (#2783): `reason` is the manifest's fault or
## the one `apply` last found, so a pack listed with "" can still be refused
## by `apply` (`SkinRoots`).
static func available() -> Array[Dictionary]:
	return SkinRoots.available(ROOT, slot_list(), DEFAULT_ID)


## The wall values (a `LevelWallMaterial` theme) of `target` in the pack in
## use, or `default`'s when the pack gives none.
static func wall_values(target: String = WALL_TARGET) -> Dictionary:
	var values: Dictionary = _pack()["values"]
	if values.has(target):
		return values[target]
	var fallback: Dictionary = _default_pack()["values"]
	return fallback[target] if fallback.has(target) else LevelWallMaterial.load_theme()


## The value overrides (`SkinValues`) of surface `target` in the pack in use,
## or `default`'s when the pack gives none: {} under `default`.
static func surface_values(target: String) -> Dictionary:
	var values: Dictionary = _pack()["values"]
	if values.has(target):
		return values[target]
	return (_default_pack()["values"] as Dictionary).get(target, {})


## The texture the pack in use puts in `slot`, or null for the shader's own pattern.
static func texture(slot: String) -> Texture2D:
	_pack()
	return _textures.get(slot) as Texture2D


## Dresses wall `material` in the pack in use and keeps it dressed after later
## `apply` calls. With `take_values` the pack's wall values are set as well;
## without, the caller's own values stay and only the textures follow the pack.
static func dress_wall(material: ShaderMaterial, take_values: bool, target: String = WALL_TARGET) -> void:
	_register({"ref": weakref(material), "values": take_values, "target": target})


## Dresses `material` of `target` in the pack's textures and value overrides
## (`SkinValues`), and keeps it dressed after later `apply` calls (#1648). Call
## it once the material holds its own values: they are what a key the pack
## leaves out, and `default`, put back. A `ShaderMaterial` takes the textures
## through its `skin_*` uniforms, as the walls do; a `StandardMaterial3D`
## through `SkinStandard`.
static func dress(material: Material, target: String) -> void:
	var entry: Dictionary = {"ref": weakref(material), "values": false, "target": target}
	if material is StandardMaterial3D:
		entry["plain"] = SkinStandard.plain(material as StandardMaterial3D)
	elif material is ShaderMaterial:
		entry["own"] = SkinValues.own_shader(material as ShaderMaterial, _material_kind(target))
	_register(entry)


## Lays only `target`'s pictures of `kinds` (`SkinSlots.TEXTURE_KINDS`) on
## `material`, and keeps them following the pack in use: through the uniforms
## `<prefix>_<kind>`, `<prefix>_use_<kind>` and `<prefix>_tile`. For a surface
## that borrows another target's pictures and keeps its own values, and for one
## material drawing two targets, each under its own prefix (#2658).
static func dress_pictures(material: ShaderMaterial, target: String, prefix: String, kinds: Array[String]) -> void:
	_register({"ref": weakref(material), "values": false, "target": target, "prefix": prefix, "kinds": kinds})


## How many registered materials are still alive; for tests.
static func dressed_count() -> int:
	_prune()
	return _dressed.size()


static func _register(entry: Dictionary) -> void:
	_prune()
	_dressed.append(entry)
	_dress(entry)


static func _prune() -> void:
	_dressed = _dressed.filter(func(entry: Dictionary) -> bool: return (entry["ref"] as WeakRef).get_ref() != null)


static func _dress(entry: Dictionary) -> void:
	var material: Material = (entry["ref"] as WeakRef).get_ref() as Material
	if material == null:
		return
	var target: String = String(entry["target"])
	if bool(entry["values"]):
		LevelWallMaterial.apply(material as ShaderMaterial, wall_values(target))
	var spec: Dictionary = (slot_list()["targets"] as Dictionary).get(target, {})
	var tile: float = float(spec.get("tile_m", FALLBACK_TILE_M))
	var textures: Dictionary = {}
	for kind: String in SkinSlots.TEXTURE_KINDS:
		textures[kind] = texture("%s.%s" % [target, kind])
	if material is StandardMaterial3D:
		var own: Dictionary = SkinValues.over_standard(entry["plain"], surface_values(target))
		SkinStandard.dress(material as StandardMaterial3D, textures, tile, own,
				_material_kind(target) == LAID_MATERIAL)
		return
	var shaded: ShaderMaterial = material as ShaderMaterial
	if entry.has("own"):
		SkinValues.apply_shader(shaded, _material_kind(target), surface_values(target), entry["own"])
	var prefix: String = String(entry.get("prefix", "skin"))
	shaded.set_shader_parameter("%s_tile" % prefix, tile)
	for kind: String in entry.get("kinds", SkinSlots.TEXTURE_KINDS):
		shaded.set_shader_parameter("%s_use_%s" % [prefix, kind], textures[kind] != null)
		shaded.set_shader_parameter("%s_%s" % [prefix, kind], textures[kind])


## The slot list's `material` of `target`, or "" for a target it lacks.
static func _material_kind(target: String) -> String:
	return String(((slot_list()["targets"] as Dictionary).get(target, {}) as Dictionary).get("material", ""))


## Pack `id`, checked, from `root` or, without one, from where `SkinRoots`
## finds it; or {"error"} with the reason.
static func _load(id: String, root: String) -> Dictionary:
	var found: Dictionary = {"dir": root.path_join(id)}
	if root == "":
		found = SkinRoots.find(id, ROOT)
	elif root == SkinRoots.storage and SkinRoots.ids_in(ROOT).has(id):
		return {"error": SkinRoots.shadow_reason(id, ROOT)}
	if found.has("error"):
		return found
	var dir: String = String(found["dir"])
	var pack: Dictionary = SkinPack.load_dir(dir, slot_list())
	SkinRoots.remember(dir, String(pack.get("error", "")))
	return pack


static func _pack() -> Dictionary:
	if _active.is_empty():
		_use(_default_pack())
	return _active


static func _use(pack: Dictionary) -> void:
	var made: Dictionary = {}
	var images: Dictionary = pack["images"]
	for slot: String in images:
		made[slot] = ImageTexture.create_from_image(SkinPack.ready_image(images[slot] as Image))
	put_on(pack, made)


## `default`, read once. If its files are broken, the look before skins.
static func _default_pack() -> Dictionary:
	if _default.is_empty():
		_default = SkinPack.load_dir(ROOT.path_join(DEFAULT_ID), slot_list())
		if _default.has("error"):
			push_warning("%s; the walls keep the look before skins" % _default["error"])
			_default = {"id": DEFAULT_ID, "name": "Default", "images": {}, "bytes": 0,
					"values": {WALL_TARGET: LevelWallMaterial.load_theme()}}
	return _default
