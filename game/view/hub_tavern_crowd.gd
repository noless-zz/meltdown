class_name HubTavernCrowd
extends MultiMeshInstance3D

## The rescued miners in the home base's tavern (#1769, part 2 of #1757;
## CRW-1, CRW-2, GFX-2, PRF-1, ARC-4): one figure per miner in the pilot's
## crew, at the tables and the bar first and then standing on the free floor,
## in `HubTavernPlaces`' order. Every figure is an instance of one mesh with one
## material (`HubTavernFigureMesh`), so the whole crowd is one draw call and
## sixty miners cost what one does to submit.
##
## The places and the instances are made once, with the room; `seat` only
## writes each shown instance's transform and custom data (its role colour and
## seat height) and how many are shown, so opening the base makes no node,
## mesh or material (`HubCensus`). It is handed the crew's roles as plain
## strings by the hub wiring, which reads them from the profile through
## `meta/`; nothing here reads or writes the profile or the simulation (MP-2,
## ARC-3).

const NODE_NAME: String = "TavernCrowd"
## The side room the crowd belongs in; a room without one has no crowd.
const ROOM_ID: String = "tavern"
## How far round the places a figure may reach, seated knees and helmet included.
const REACH_M: float = 1.0

var spec: HubTavernCrowdSpec = null
var places: Array[Dictionary] = []
## The roles shown, in crew order; one figure each.
var shown_roles: Array[String] = []
## What each instance was last given as custom data: the role colour and the
## seat height. Kept here because a headless renderer keeps no instance data.
var customs: PackedColorArray = PackedColorArray()


## The crowd for `room`, or null when the room has no tavern or the files do
## not fit it (said once in the log, and the base shows no figures).
static func build(room: HubRoomSpec, layer_bit: int, crowd: HubTavernCrowdSpec = HubTavernCrowdSpec.load_shipped()) -> HubTavernCrowd:
	if not room.side_rooms.any(func(side: Dictionary) -> bool: return side["id"] == ROOM_ID):
		return null
	var planned: Variant = HubTavernPlaces.plan(crowd, room)
	if planned is String:
		print("[meltdown view] the tavern shows no miners: %s" % planned)
		return null
	var made: HubTavernCrowd = HubTavernCrowd.new()
	made.name = NODE_NAME
	made.spec = crowd
	made.places.assign(planned)
	made.layers = layer_bit
	made.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF  # GFX-4: headlight shadows only.
	made.material_override = HubTavernFigureMesh.material(crowd)
	var many: MultiMesh = MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_custom_data = true
	many.mesh = HubTavernFigureMesh.build(crowd)
	many.instance_count = made.places.size()
	made.customs.resize(made.places.size())
	var bounds: AABB = AABB(made.places[0]["position"], Vector3.ZERO)
	for i: int in made.places.size():
		many.set_instance_transform(i, made.placed(i))
		made.customs[i] = Color(crowd.other_role, float(made.places[i]["seat"]))
		many.set_instance_custom_data(i, made.customs[i])
		bounds = bounds.expand(made.places[i]["position"])
	many.visible_instance_count = 0
	made.multimesh = many
	# Seated legs are moved in the shader, past the mesh's own bounds.
	made.custom_aabb = bounds.grow(REACH_M).expand(bounds.end + Vector3(0.0, 2.0, 0.0))
	return made


## Shows one figure for each of `roles` (the crew's, in crew order), each in
## its role's colour, in the places' order. A crew larger than the places is
## shown up to them; returns how many figures stand in the tavern.
func seat(roles: Array[String]) -> int:
	var count: int = mini(roles.size(), places.size())
	shown_roles = roles.slice(0, count)
	for i: int in count:
		multimesh.set_instance_transform(i, placed(i))
		customs[i] = Color(spec.role_color(roles[i]), float(places[i]["seat"]))
		multimesh.set_instance_custom_data(i, customs[i])
	multimesh.visible_instance_count = count
	return count


func shown() -> int:
	return maxi(multimesh.visible_instance_count, 0) if multimesh != null else 0


## Where figure `i` stands, turned and scaled.
func placed(i: int) -> Transform3D:
	var place: Dictionary = places[i]
	var basis: Basis = Basis(Vector3.UP, float(place["yaw"])).scaled(Vector3.ONE * float(place["scale"]))
	return Transform3D(basis, place["position"])
