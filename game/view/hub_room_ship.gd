class_name HubRoomShip
extends RefCounted

## The pilot's ship on its cradle in the home base room (#1369, CRW-2, GFX-2,
## ARC-4): the optional `ship` object of `data/hub/room.json`,
##
##     "ship": {"position_m": [x, y, z], "facing_deg": 0..90, "scale": 0.5..3}
##
## drawn by `ShipModel` from the shipped `ShipLook`, so the base shows the same
## ship the pilot flies. `facing_deg` turns the nose away from pointing
## straight at the seat, about the vertical: 0 is nose-on, which hides the
## ship's shape; around 35 is the three-quarter view in which its silhouette
## reads. The ship is scenery: it reads no simulation state and its engine
## stays at idle (MP-2).
##
## It stands on the look's landing gear (#2565, `ShipLookGear`), the feet on
## the cradle pad: the owner saw it floating on top of the cradle's blocks. The
## gear hangs under the model as `GEAR_NAME`, apart from its pieces, so a flown
## ship, built by `ShipModel` alone, never has it.
##
## Its canopy is the one of the pilot's cockpit style (#1770): each frame the
## rig's views (`RigViews.place_guarded`) hand `follow_in` the cockpit file the
## comfort preset flies with. Only its name is read and only the look changes,
## and the hub's own wiring still reads no comfort setting (ARC-3). From
## the seat the whole ship, nose to engines, lies within `VIEW_HALF_ANGLE_DEG`
## of straight ahead, so it is seen without turning the head.

const NODE_NAME: String = "Ship"
const GEAR_NAME: String = "Gear"
const DEFAULT_FACING_DEG: float = 35.0
const DEFAULT_SCALE: float = 1.0
## The default view from the seat: a cone this wide about straight ahead (-Z).
## Inside the headset's own field (about 48 degrees up and down from the
## middle on Quest 3), with room for the head to sit a little off centre.
const VIEW_HALF_ANGLE_DEG: float = 40.0


## The ship in `raw` as {"position": Vector3, "facing_deg", "scale"}; an empty
## dictionary for no ship; a String naming the bad field.
static func parse(raw: Variant) -> Variant:
	if typeof(raw) != TYPE_DICTIONARY:
		return "\"ship\" must be an object"
	var data: Dictionary = raw
	if data.is_empty():
		return {}
	for key: Variant in data:
		if not ["position_m", "facing_deg", "scale"].has(key):
			return "ship: unknown key \"%s\"" % str(key)
	if not HubRoomValues.is_vector(data.get("position_m"), 3, -30.0, 30.0):
		return "ship: \"position_m\" must be [x, y, z]"
	var position: Vector3 = HubRoomValues.vector3(data["position_m"])
	if Vector2(position.x, position.z).length() < 0.5:
		return "ship: \"position_m\" is on the seat"
	if not HubRoomValues.is_number(data.get("facing_deg", DEFAULT_FACING_DEG), 0.0, 90.0):
		return "ship: \"facing_deg\" must be 0..90"
	if not HubRoomValues.is_number(data.get("scale", DEFAULT_SCALE), 0.5, 3.0):
		return "ship: \"scale\" must be 0.5..3"
	return {"position": position, "facing_deg": float(data.get("facing_deg", DEFAULT_FACING_DEG)),
		"scale": float(data.get("scale", DEFAULT_SCALE))}


## Where the ship stands: at its position, nose (-Z) turned `facing_deg` away
## from the seat (the eye point, the room's origin), level, at its scale.
static func pose(data: Dictionary) -> Transform3D:
	var at: Vector3 = data["position"]
	var to_seat: Vector3 = Vector3(-at.x, 0.0, -at.z)
	var facing: Basis = Basis(Vector3.UP, deg_to_rad(float(data["facing_deg"]))) * Basis.looking_at(to_seat)
	return Transform3D(facing.scaled(Vector3.ONE * float(data["scale"])), at)


## The ship model for `data`, every piece drawn on `layers` only, its engine
## at idle, its hull dressed in the skin pack in use (#1648). Named `NODE_NAME`.
## Its canopy is of the cockpit style `style`, the look's default when "".
static func build(data: Dictionary, layers: int, style: String = "") -> ShipModel:
	var model: ShipModel = ShipModel.create()
	model.name = NODE_NAME
	var hull: StandardMaterial3D = model.hull_material()
	if hull != null:
		Skins.dress(hull, Skins.SHIP_TARGET)
	model.use_canopy(style)
	_add_gear(model)
	model.show_at(pose(data), 0.0)
	_set_layers(model, layers)
	return model


## Gives `model` the canopy of the cockpit flown with `cockpit_file` (its name,
## `xr/cockpits/<style>.json`), keeping every piece on `layers`. Nothing
## happens without a model or when the style is already drawn.
static func follow(model: ShipModel, cockpit_file: String, layers: int) -> void:
	if model != null and model.use_canopy(style_of(cockpit_file)):
		_set_layers(model, layers)


## Gives the cradle ship of the home base room hung under `rig` the canopy of
## `cockpit_file`, as `follow` does; nothing without a built room under it.
static func follow_in(rig: Node, cockpit_file: String) -> void:
	var room: HubRoom = rig.get_node_or_null(HubRoom.NODE_NAME) as HubRoom if rig != null else null
	if room != null and room.is_built():
		follow(room.ship(), cockpit_file, HubRoom.LAYER_BIT)


## The cockpit style of `cockpit_file`: the file's name without its folder
## and extension; "" for none.
static func style_of(cockpit_file: String) -> String:
	return cockpit_file.get_file().get_basename()


## The widest angle in degrees, from the seat at the room's origin, between
## straight ahead (-Z) and any corner of the box round any piece of `model`.
static func view_angle_deg(model: ShipModel) -> float:
	var widest: float = 0.0
	for piece: MeshInstance3D in model.pieces() + gear_of(model):
		var to_room: Transform3D = model.transform * piece.transform
		var box: AABB = piece.mesh.get_aabb()
		for corner: int in 8:
			widest = maxf(widest, rad_to_deg((to_room * box.get_endpoint(corner)).angle_to(Vector3.FORWARD)))
	return widest


static func _set_layers(model: ShipModel, layers: int) -> void:
	for piece: MeshInstance3D in model.pieces() + gear_of(model):
		piece.layers = layers


## The gear hung under `model` (one mesh, #2565); empty for a model without.
static func gear_of(model: ShipModel) -> Array[MeshInstance3D]:
	var found: Array[MeshInstance3D] = []
	var gear: MeshInstance3D = model.get_node_or_null(GEAR_NAME) as MeshInstance3D
	if gear != null:
		found.append(gear)
	return found


## Hangs the look's gear under `model` as one mesh in the look's shared
## material; nothing for a look without gear. Built once: a new canopy
## rebuilds only the pieces.
static func _add_gear(model: ShipModel) -> void:
	var look: ShipLook = model.ship_look()
	var mesh: ArrayMesh = ShipLookGear.mesh(look.gear()) if look != null else null
	if mesh == null:
		return
	var gear: MeshInstance3D = MeshInstance3D.new()
	gear.name = GEAR_NAME
	gear.mesh = mesh
	gear.material_override = look.material(look.gear()["material"])
	gear.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	model.add_child(gear)


## The angle in degrees, about the vertical, between the nose of `model` and
## the line from it to the seat.
static func facing_angle_deg(model: Node3D) -> float:
	var nose: Vector3 = -model.transform.basis.z
	nose.y = 0.0
	var to_seat: Vector3 = -model.position
	to_seat.y = 0.0
	return rad_to_deg(nose.angle_to(to_seat))
