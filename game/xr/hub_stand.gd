class_name HubStand
extends RefCounted

## The home base's place that has no station (#3004; CRW-5, CRW-2, CMF-3,
## CMF-8): a spot inside the tavern the pilot of preset 1 hops to, so that he
## can ask the miners for their stories. Read by `HubPlaces` from its file:
##
##     "stand": {"id": its name in the hops' order, "label": the words of its
##       sign, "spot_m": [x, z] where the pilot stands, "facing_deg": as a
##       station's place has it, "sign_m": [x, y, z] the sign's middle,
##       "sign_pixel_size": the sign's `Label3D.pixel_size`}
##
## Room space, as `HubRoom`. It is one more stop of the stick, after the last
## station, and the aim chooses it by its sign (`HubStations`). There is nothing to
## take into use there. The presets that walk do not need it: it is offered
## (`offer`) only while the pilot hops, and its sign shows only then.
##
## Presentation only (ARC-3, MP-2): it writes no simulation, profile or fitting state.

const KEYS: Array[String] = ["id", "label", "spot_m", "facing_deg", "sign_m", "sign_pixel_size"]
const NODE_PREFIX: String = "Stand_"

var id: String = ""
var label: String = ""
var spot: Vector2 = Vector2.ZERO
var facing_deg: float = 0.0
var sign_at: Vector3 = Vector3.ZERO
var pixel_size: float = 0.0
## Whether the pilot may choose it now.
var offered: bool = false
## Its sign in the room; null before `hang`.
var sign: Label3D = null
## "" when it was read; otherwise the first fault, naming the field.
var error: String = ""


## The stand in `raw` for room `spec`; check `error`.
static func read(raw: Variant, spec: HubRoomSpec) -> HubStand:
	var stand: HubStand = HubStand.new()
	stand.error = stand._read(raw, spec)
	return stand


func _read(raw: Variant, spec: HubRoomSpec) -> String:
	if typeof(raw) != TYPE_DICTIONARY:
		return "\"stand\" must be an object"
	var data: Dictionary = raw
	for key: Variant in data:
		if not KEYS.has(key):
			return "stand: unknown key \"%s\"" % str(key)
	id = str(data.get("id", ""))
	label = str(data.get("label", ""))
	if id == "" or spec.stations.any(func(each: Dictionary) -> bool: return each["id"] == id):
		return "stand: \"id\" must be a name no station has"
	if label == "":
		return "stand: \"label\" must be the sign's words"
	if not HubRoomValues.is_vector(data.get("spot_m"), 2, -60.0, 60.0):
		return "stand: \"spot_m\" must be [x, z]"
	spot = Vector2(float(data["spot_m"][0]), float(data["spot_m"][1]))
	if not HubPlaces.on_floor(spot, spec):
		return "stand: \"spot_m\" is not on the room's walkable floor"
	if not _within(data.get("facing_deg"), -180.0, 180.0):
		return "stand: \"facing_deg\" must be a number within -180..180"
	facing_deg = float(data["facing_deg"])
	if not HubRoomValues.is_vector(data.get("sign_m"), 3, -60.0, 60.0):
		return "stand: \"sign_m\" must be [x, y, z]"
	sign_at = Vector3(float(data["sign_m"][0]), float(data["sign_m"][1]), float(data["sign_m"][2]))
	var sizes: Vector2 = HubStationSignLift.PIXEL_SIZE_RANGE
	if not _within(data.get("sign_pixel_size"), sizes.x, sizes.y):
		return "stand: \"sign_pixel_size\" must be a number within %s..%s" % [sizes.x, sizes.y]
	pixel_size = float(data["sign_pixel_size"])
	return ""


static func _within(value: Variant, least: float, most: float) -> bool:
	return (typeof(value) == TYPE_FLOAT or typeof(value) == TYPE_INT) and float(value) >= least and float(value) <= most


## The pilot's eye at the stand in room space, at the seat's eye height.
func eye() -> Transform3D:
	return Transform3D(Basis(Vector3.UP, deg_to_rad(facing_deg)), Vector3(spot.x, 0.0, spot.y))


## Hangs its sign in `room`, turned to the seat as the stations' high signs are
## and hidden until it is offered.
func hang(room: HubRoom) -> void:
	sign = HubRoomParts.sign_label({"label": label}, HubRoom.LAYER_BIT)
	sign.name = NODE_PREFIX + id
	sign.pixel_size = pixel_size
	sign.position = sign_at
	sign.basis = Basis.looking_at(Vector3(sign_at.x, 0.0, sign_at.z))  # Its back to the seat, so it reads from there.
	sign.visible = false
	room.add_child(sign)


## Offers the stand to the pilot, or takes it away; its sign shows while it is
## offered and the pilot uses no station (`free`).
func offer(on: bool, free: bool) -> void:
	offered = on
	if sign != null:
		sign.visible = on and free


## Whether the ray from `origin` along `direction` (room space) is on its sign.
func aimed(origin: Vector3, direction: Vector3) -> bool:
	var points: Dictionary[String, Vector3] = {id: sign_at}
	return offered and HubStationAim.pick(origin, direction, points, HubStations.POINT_RADIUS_M) == id
