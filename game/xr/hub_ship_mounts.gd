class_name HubShipMounts
extends Node3D

## The fitting slots as mounts on the ship on the cradle (#1776, CRF-4, CRF-5,
## CMB-1, CRW-2): hung on the room's `ShipModel`, it draws at each weapon and
## utility slot's point (`ShipLookMounts`, the ship look's data, ARC-4) a mark
## while the Fitting Bay is in use, the selected slot's mark larger and in the
## stations' frame colour, and, at the bay or not, one piece of the slot
## kind's shape wherever something is fitted. The aim picks a mount with the
## stations' own pick (`HubStationAim.pick`), so the hub text selects that
## slot's row and the A press fits through the bay's rows as before.
##
## It draws the hub text's `ship_mounts()` data and nothing else: it reads no
## profile, writes no simulation state (MP-2) and reads no comfort setting
## (ARC-3). Each mark and piece is made once and then only shown or hidden.
##
## A fitted primary or secondary is a gun, so its piece wears the gun body's
## material (`WeaponSkin`) and a skin pack's `weapons` target dresses it, not
## the hull's trim (#2012, SKN-1, SKN-6): one material per gun kind, made with
## the mounts and shared by both slots of the kind (PRF-4), in the values of
## the look's material for that kind, so under `default` it draws as before.
## The picture is laid in the gun's own space: the mount's point is its
## origin and the ship's axes its own, so the muzzle points to the nose (-Z).
## Utility pieces keep the hull's material.

const NODE_NAME: String = "Mounts"
## The selected slot's mark against the others'.
const SELECTED_GROW: float = 1.6
## The mount kinds whose fitted piece is a gun, dressed by the `weapons` target.
const GUN_KINDS: Array[String] = ["primary", "secondary"]

## Slot name to its mark and to its fitted piece.
var marks: Dictionary[String, MeshInstance3D] = {}
var pieces: Dictionary[String, MeshInstance3D] = {}
## Whether the aim may pick a mount now, and the slot shown selected ("" for none).
var pointable: bool = false
var selected: String = ""

var _look: ShipLook
var _mounts: Dictionary
var _layers: int
var _mark: StandardMaterial3D
var _chosen: StandardMaterial3D
## Gun kind to the one body material its fitted pieces share.
var _guns: Dictionary[String, ShaderMaterial] = {}


## The mounts hung on `room`'s ship, or null when the room has no ship or its
## look places no mounts. `screen` is the stations' look, for its frame colour.
static func on(room: HubRoom, screen: Dictionary) -> HubShipMounts:
	var ship: ShipModel = room.ship() if room != null and room.is_built() else null
	if ship == null or ship.ship_look() == null or ship.ship_look().mounts().is_empty():
		return null
	var made: HubShipMounts = HubShipMounts.new(ship.ship_look(), screen.get("frame_color", Color.WHITE), HubRoom.LAYER_BIT)
	ship.add_child(made)
	return made


## The mounts on the ship of `room` (a `HubRoom`), or null.
static func of(room: Node) -> HubShipMounts:
	var ship: ShipModel = (room as HubRoom).ship() if room is HubRoom else null
	return ship.get_node_or_null(NODE_NAME) as HubShipMounts if ship != null else null


## Draws hub text `hub`'s `ship_mounts()` on the mounts of `room`'s ship,
## hanging them there first (`on`); nothing without a ship, mounts or hub.
## The stations call it on every redraw, as they draw the billboard.
static func draw_in(room: HubRoom, hub: Object, screen: Dictionary) -> void:
	if hub == null or not hub.has_method("ship_mounts"):
		return
	var mounts: HubShipMounts = of(room)
	if mounts == null:
		mounts = on(room, screen)
	if mounts != null:
		mounts.show_mounts(hub.call("ship_mounts"))


func _init(look: ShipLook, chosen_color: Color, layers: int) -> void:
	name = NODE_NAME
	_look = look
	_mounts = look.mounts()
	_layers = layers
	_mark = _flat(look.material(_mounts["mark"]).albedo_color)
	_chosen = _flat(chosen_color)
	for kind: String in GUN_KINDS:
		if (_mounts["kinds"] as Dictionary).has(kind):
			_guns[kind] = WeaponSkin.make_material(_body_of(look.material(_mounts["kinds"][kind]["material"])))


## The materials the marks swap between and the guns' bodies, made with the
## mounts, so `HubCensus` counts them before a mark first wears the chosen
## one or a gun is first fitted.
func kept_materials() -> Array[Material]:
	var kept: Array[Material] = [_mark, _chosen]
	for kind: String in GUN_KINDS:
		if _guns.has(kind):
			kept.append(_guns[kind])
	return kept


## The body material the fitted pieces of `kind` wear: the guns' shared one
## for a gun kind, the look's own otherwise.
func material_of(kind: String) -> Material:
	if _guns.has(kind):
		return _guns[kind]
	return _look.material(_mounts["kinds"][kind]["material"])


## Shows `drawing` (`HubFitMounts.drawing`): a mark per mount while marked,
## a piece on every filled one.
func show_mounts(drawing: Dictionary) -> void:
	pointable = bool(drawing.get("pointable", false))
	var marked: bool = bool(drawing.get("marked", false))
	selected = ""
	for node: MeshInstance3D in marks.values() + pieces.values():
		node.visible = false
	for mount: Dictionary in drawing.get("mounts", []):
		var slot: String = mount["slot"]
		var at: Variant = ShipLookMounts.point(_mounts, mount["kind"], int(mount["index"]))
		if at == null:
			continue
		var chosen: bool = bool(mount["selected"])
		var mark: MeshInstance3D = _mark_for(slot, at)
		mark.visible = marked
		mark.material_override = _chosen if chosen else _mark
		mark.scale = Vector3.ONE * (float(_mounts["mark_m"]) * 0.5 * (SELECTED_GROW if chosen else 1.0))
		if chosen and marked:
			selected = slot
		if bool(mount["filled"]):
			_piece_for(slot, mount).visible = true


## The slot whose mount the ray from `origin` along `direction` (in the space
## of `room`, which holds the ship) passes nearest, within the look's pick
## radius at the ship's scale; "" when none, or while no mount may be picked.
func pick(origin: Vector3, direction: Vector3, room: Node) -> String:
	if not can_point():
		return ""
	var points: Dictionary[String, Vector3] = {}
	for slot: String in marks:
		if marks[slot].visible:
			points[slot] = place(slot, room)
	var grown: float = HubScreenMeasure.in_space_of(self, room).basis.get_scale().x
	return HubStationAim.pick(origin, direction, points, float(_mounts["pick_radius_m"]) * grown)


## Whether the aim can pick a mount here now.
func can_point() -> bool:
	return pointable and is_visible_in_tree()


## Where slot `slot`'s mount is, in the space of `room`.
func place(slot: String, room: Node) -> Vector3:
	return HubScreenMeasure.in_space_of(marks[slot], room).origin


## A mount's angle in degrees off the ray from `origin` along `direction`
## (in `room`'s space); INF for a slot with no mark shown.
func miss_of(room: Node, origin: Vector3, direction: Vector3) -> Callable:
	return func(slot: String) -> float:
		if not marks.has(slot) or not marks[slot].visible:
			return INF
		return rad_to_deg(direction.angle_to(place(slot, room) - origin))


func _mark_for(slot: String, at: Vector3) -> MeshInstance3D:
	if not marks.has(slot):
		var mark: MeshInstance3D = _mesh("Mark_%s" % _safe(slot), "sphere")
		mark.position = at
		marks[slot] = mark
	return marks[slot]


func _piece_for(slot: String, mount: Dictionary) -> MeshInstance3D:
	if not pieces.has(slot):
		var spec: Dictionary = ShipLookMounts.fitted_piece(_mounts, mount["kind"], int(mount["index"]))
		var piece: MeshInstance3D = _mesh("Fitted_%s" % _safe(slot), spec["shape"])
		var turn: Vector3 = (spec["turn"] as Vector3) * (PI / 180.0)
		piece.transform = Transform3D(Basis.from_euler(turn) * Basis.from_scale(spec["size"]), spec["offset"])
		piece.material_override = material_of(mount["kind"])
		if _guns.has(mount["kind"]):
			WeaponSkin.lay(piece, Transform3D(piece.transform.basis, Vector3.ZERO))
		pieces[slot] = piece
	return pieces[slot]


func _mesh(node_name: String, shape: String) -> MeshInstance3D:
	var made: MeshInstance3D = MeshInstance3D.new()
	made.name = node_name
	made.mesh = ShipModel.mesh_for(shape)
	made.layers = _layers
	made.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(made)
	return made


## A look material's values in `WeaponSkin`'s body form.
static func _body_of(material: StandardMaterial3D) -> Dictionary:
	return {"albedo": material.albedo_color, "roughness": material.roughness, "metallic": material.metallic}


static func _safe(slot: String) -> String:
	return slot.replace("[", "_").replace("]", "")


## Unshaded, so a mark reads in the room's light from any side.
static func _flat(color: Color) -> StandardMaterial3D:
	var made: StandardMaterial3D = StandardMaterial3D.new()
	made.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	made.albedo_color = color
	return made
