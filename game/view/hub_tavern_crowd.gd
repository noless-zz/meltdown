class_name HubTavernCrowd
extends MultiMeshInstance3D

## The rescued miners in the home base's tavern (#1769, part 2 of #1757;
## CRW-1, CRW-2, GFX-2, PRF-1, ARC-4): one figure per miner in the pilot's
## crew, at the tables and the bar first and then standing on the free floor,
## in `HubTavernPlaces`' order. Every figure is an instance of one mesh with one
## material (`HubTavernFigureMesh`), so the near crowd is one draw call.
##
## A full hall (#2536) holds up to the spec's `hall.max_miners`. Miners far
## from the viewer are drawn by the child `FarCrowd`, one instance each of the
## hall's low-detail stand-in with the same material, so the whole crowd is two
## draw calls at any size (`HubTavernHallSpec`). Which miner is near is decided
## again when the viewer has moved a step (`split`).
##
## The places and the instances are made once, with the room; `seat` only
## works out each shown miner's custom data (its role colour, seat height and
## badge, `HubTavernCrowdSpec.custom`) and which slot shows it, so opening the
## base makes no node, mesh or material (`HubCensus`). The instances are
## written over the next frames, at most the hall's `instances_per_frame` a
## frame (`HubTavernCrowdWrites`, #2584): written in one go, a full hall's
## opening and every walk back from a station wrote up to 1000 of them in one
## frame. It is handed the crew's roles as plain
## strings by the hub wiring, which reads them from the profile through
## `meta/`; nothing here reads or writes the profile or the simulation (MP-2,
## ARC-3).

const NODE_NAME: String = "TavernCrowd"
## The side room the crowd belongs in; a room without one has no crowd.
const ROOM_ID: String = "tavern"
## How far round the places a figure may reach, seated knees and helmet included.
const REACH_M: float = 1.0
const FAR_NODE_NAME: String = "FarCrowd"
## Bits of a split key that hold the place index; the hall caps miners at 2000.
const PLACE_BITS: int = 16

var spec: HubTavernCrowdSpec = null
var places: Array[Dictionary] = []
## The roles shown, in crew order; one figure each.
var shown_roles: Array[String] = []
## What each instance was last given as custom data: the role colour, and the
## seat height with the badge's number (`HubTavernBadges.pack`). Kept here because a headless renderer keeps no instance data.
var customs: PackedColorArray = PackedColorArray()
## The far miners' stand-ins, a child sharing this node's material.
var far: MultiMeshInstance3D = null
## Where the viewer stood, in this node's space, at the last split.
var split_from: Vector3 = Vector3.ZERO
## How many of the shown miners are drawn as full figures and as stand-ins.
var near_count: int = 0
var far_count: int = 0
## The place each full figure's and each stand-in's instance shows, by slot.
## Kept here because a headless renderer keeps no instance data.
var near_places: PackedInt32Array = PackedInt32Array()
var far_places: PackedInt32Array = PackedInt32Array()
## Each place's transform, made once so a split only copies them.
var transforms: Array[Transform3D] = []
## Each place in plan as (x, z), for the split's distance test.
var spots: PackedVector2Array = PackedVector2Array()
## The instance writes still to do, spread over frames (#2584).
var writes: HubTavernCrowdWrites = null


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
	made.multimesh = _instances(HubTavernFigureMesh.build(crowd), made.places.size())
	made.far = MultiMeshInstance3D.new()
	made.far.name = FAR_NODE_NAME
	made.far.layers = layer_bit
	made.far.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	made.far.material_override = made.material_override
	made.far.multimesh = _instances(HubTavernFigureMesh.build(crowd, crowd.hall.stand_in), made.places.size())
	made.add_child(made.far)
	made.customs.resize(made.places.size())
	made.writes = HubTavernCrowdWrites.new(made.places.size())
	var bounds: AABB = AABB(made.places[0]["position"], Vector3.ZERO)
	for i: int in made.places.size():
		made.customs[i] = crowd.custom("", float(made.places[i]["seat"]))
		made.transforms.append(made.placed(i))
		made.spots.append(Vector2(made.places[i]["position"].x, made.places[i]["position"].z))
		bounds = bounds.expand(made.places[i]["position"])
	# Seated legs are moved in the shader, past the mesh's own bounds.
	made.custom_aabb = bounds.grow(REACH_M).expand(bounds.end + Vector3(0.0, 2.0, 0.0))
	made.far.custom_aabb = made.custom_aabb
	return made


## Shows one figure for each of `roles` (the crew's, in crew order), each in
## its role's uniform and badge, in the places' order. A crew larger than the places or
## the hall's cap is shown up to them; returns how many figures stand in the
## tavern. They are drawn over the next frames (`work`).
func seat(roles: Array[String]) -> int:
	var count: int = mini(mini(roles.size(), places.size()), spec.hall.max_miners)
	shown_roles = roles.slice(0, count)
	for i: int in count:
		var look: Color = spec.custom(roles[i], float(places[i]["seat"]))
		if look != customs[i]:
			customs[i] = look
			writes.restyled[i] = 1
	split(split_from)
	return count


## One frame's instance writes (`HubTavernCrowdWrites.step`); how many were written.
func work() -> int:
	return writes.step(self, spec.hall.instances_per_frame)


## Whether every shown miner is drawn where the last split put it.
func settled() -> bool:
	return not writes.pending(self)


## Writes everything still to write now, for a picture taken at once.
func settle() -> void:
	writes.step(self, places.size() * 2)


## Draws each shown miner within the hall's `near_m` of `viewer` (in this
## node's space), up to the `max_near` nearest of them, as the full figure and
## the rest as stand-ins. Nearest first, so no stand-in stands nearer the
## viewer than a full figure (a crowded hall has far more than `max_near`
## within reach); equal distances go to the lower place, so a split is the
## same every time. Only decides which slot shows which miner; `work` draws it.
func split(viewer: Vector3) -> void:
	split_from = viewer
	near_count = 0
	far_count = 0
	near_places.clear()
	far_places.clear()
	var from: Vector2 = Vector2(viewer.x, viewer.z)
	var is_near: PackedByteArray = _nearest(from)
	for i: int in shown_roles.size():
		if is_near[i] == 1:
			near_count += 1
			near_places.append(i)
		else:
			far_count += 1
			far_places.append(i)
	writes.restart()
	# Fewer shown hides the rest at once; more show as their slots are written.
	multimesh.visible_instance_count = mini(multimesh.visible_instance_count, near_count)
	far.multimesh.visible_instance_count = mini(far.multimesh.visible_instance_count, far_count)


## For each shown miner, 1 when it is one of the `max_near` nearest `from`
## within `near_m`, else 0.
func _nearest(from: Vector2) -> PackedByteArray:
	var is_near: PackedByteArray = PackedByteArray()
	is_near.resize(shown_roles.size())
	is_near.fill(0)
	var reach: float = spec.hall.near * spec.hall.near
	# Each key is the squared distance in 0.1 mm² steps above the place index,
	# so the engine's own sort orders by distance and then by place; a sort with
	# a script comparator cost about ten times as much.
	var keys: PackedInt64Array = PackedInt64Array()
	for i: int in shown_roles.size():
		var gap: float = spots[i].distance_squared_to(from)
		if gap <= reach:
			keys.append((int(gap * 10000.0) << PLACE_BITS) | i)
	if keys.size() > spec.hall.max_near:
		keys.sort()
		keys.resize(spec.hall.max_near)
	for key: int in keys:
		is_near[key & ((1 << PLACE_BITS) - 1)] = 1
	return is_near


func _process(_delta: float) -> void:
	if not settled():
		work()  # Hidden or not: the base opens under a cover (#2584).
	var camera: Camera3D = get_viewport().get_camera_3d() if is_inside_tree() else null
	if camera == null or not is_visible_in_tree() or shown_roles.is_empty():
		return
	var viewer: Vector3 = to_local(camera.global_position)
	if Vector2(viewer.x - split_from.x, viewer.z - split_from.z).length() >= spec.hall.reload_step:
		split(viewer)


## The draw calls the crowd costs at any size: the near figures and the stand-ins.
func draw_calls() -> int:
	var count: int = 1
	for child: Node in get_children():
		if child is MultiMeshInstance3D or child is MeshInstance3D:
			count += 1
	return count


func shown() -> int:
	return shown_roles.size()


## Where figure `i` stands, turned and scaled.
func placed(i: int) -> Transform3D:
	var place: Dictionary = places[i]
	var basis: Basis = Basis(Vector3.UP, float(place["yaw"])).scaled(Vector3.ONE * float(place["scale"]))
	return Transform3D(basis, place["position"])


static func _instances(mesh: Mesh, count: int) -> MultiMesh:
	var many: MultiMesh = MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_custom_data = true
	many.mesh = mesh
	many.instance_count = count
	many.visible_instance_count = 0
	return many
