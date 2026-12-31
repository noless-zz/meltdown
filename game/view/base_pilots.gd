class_name BasePilots
extends Node3D

## The teammates who are in the same home base as this pilot (#3298; COOP-7, MP-10,
## CRW-2, PRF-4): a body for each of the three there can be, made with the room and
## shown when somebody comes. A child of the room, drawn on its layer. It is handed
## ids, numbers and places and knows no lobby and no simulation (MP-2, ARC-3).

const NODE_NAME: String = "Pilots"
## A lobby's four pilots without this one, who is never drawn.
const MOST: int = 3

var look: BasePilotLook = null
var bodies: Array[BasePilot] = []
var _floor_y: float = 0.0


func _init(room: HubRoom, p_look: BasePilotLook = BasePilotLook.new()) -> void:
	name = NODE_NAME
	look = p_look
	if look.error != "":
		return
	_floor_y = -room.spec.eye_height
	var shared: ArrayMesh = BasePilotMesh.build(look)
	for i: int in MOST:
		bodies.append(BasePilot.new(look, shared, HubRoom.LAYER_BIT))
		add_child(bodies[i])


## One frame of `seconds`: `poses` holds the head, left and right hand of everyone in
## this base by lobby id, `numbers` who has which number, `eye` is the own eye, all in
## the room's space.
func show_pilots(poses: Dictionary[int, Array], numbers: Dictionary[int, int], eye: Vector3, seconds: float) -> void:
	for id: int in poses:
		if body_of(id) == null:
			var empty: BasePilot = body_of(0)
			if empty != null:  # None is while one who left still fades; he waits for it.
				empty.take(id, numbers.get(id, 0))
	for body: BasePilot in bodies:
		if body.id == 0:
			continue
		if numbers.has(body.id):
			body.show_number(numbers[body.id])
		var pose: Array[Transform3D] = []
		pose.assign(poses.get(body.id, []))
		body.follow(pose, eye, _floor_y, seconds)


## Everyone is gone at once: this pilot is in another base, or the base has closed.
func clear() -> void:
	for body: BasePilot in bodies:
		body.free_up()


## The body of lobby player `id`, or a free one for 0; null when there is none.
func body_of(id: int) -> BasePilot:
	for body: BasePilot in bodies:
		if body.id == id:
			return body
	return null
