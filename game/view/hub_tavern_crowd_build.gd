class_name HubTavernCrowdBuild
extends RefCounted

## Makes the tavern's crowd once, with the room (#1769, #2536; CRW-2, GFX-2,
## GFX-4, PRF-1): the places, the two multimeshes with their one material, the
## walkers, and each place's own moment, transform and spot. Nothing is made
## after it: `HubTavernCrowd` only seats, moves and splits what is here. Its own
## file, so the crowd keeps under the 300-line limit (#3026).

## How far round the places a figure may reach, seated knees and helmet included.
const REACH_M: float = 1.0
const FAR_NODE_NAME: String = "FarCrowd"


## The crowd for `room`, or null when the room has no tavern or the files do
## not fit it (said once in the log, and the base shows no figures).
static func build(room: HubRoomSpec, layer_bit: int, crowd: HubTavernCrowdSpec) -> HubTavernCrowd:
	if not room.side_rooms.any(func(side: Dictionary) -> bool: return side["id"] == HubTavernCrowd.ROOM_ID):
		return null
	var planned: Variant = HubTavernPlaces.plan(crowd, room)
	if planned is String:
		print("[meltdown view] the tavern shows no miners: %s" % planned)
		return null
	var made: HubTavernCrowd = HubTavernCrowd.new()
	made.name = HubTavernCrowd.NODE_NAME
	made.spec = crowd
	made.places.assign(planned)
	made.layers = layer_bit
	made.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF  # GFX-4: headlight shadows only.
	made.material_override = HubTavernFigureMesh.material(crowd)
	crowd.motion.dress(made.material_override)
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
	made.walkers = HubTavernWalkers.build(crowd, room, made.places)
	var bounds: AABB = AABB(made.places[0]["position"], Vector3.ZERO)
	var in_group: Dictionary[int, int] = {}
	for i: int in made.places.size():
		var group: int = made.places[i]["group"]
		in_group[group] = in_group.get(group, 0) + 1
		made.moments.append(posmod(group * 3 + in_group[group] * 5, HubTavernBadges.MOMENTS))
		made.customs[i] = crowd.custom("", float(made.places[i]["seat"]), 0, made.moments[i])
		made.transforms.append(made.placed(i))
		made.spots.append(Vector2(made.places[i]["position"].x, made.places[i]["position"].z))
		bounds = bounds.expand(made.places[i]["position"])
	# Seated legs are moved in the shader, past the mesh's own bounds.
	made.custom_aabb = bounds.grow(REACH_M).expand(bounds.end + Vector3(0.0, 2.0, 0.0))
	made.far.custom_aabb = made.custom_aabb
	return made


static func _instances(mesh: Mesh, count: int) -> MultiMesh:
	var many: MultiMesh = MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_custom_data = true
	many.mesh = mesh
	many.instance_count = count
	many.visible_instance_count = 0
	return many
