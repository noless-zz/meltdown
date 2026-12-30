extends RefCounted

## One teammate drawn in a home base (#3298; MP-10, CMF-8, PRF-4, PRF-5): he glides
## between poses ten times a second, fades and never slides when he hops, comes or
## goes, is gone at the own eye, and costs one draw call.

const FRAME: float = 1.0 / 72.0
const FAR: Vector3 = Vector3(0.0, 0.0, 50.0)
const FLOOR_Y: float = -1.2
const MOST_TRIANGLES: int = 6000


func _pilot() -> BasePilot:
	var look: BasePilotLook = BasePilotLook.new()
	var body: BasePilot = BasePilot.new(look, BasePilotMesh.build(look), HubRoom.LAYER_BIT)
	body.take(7, 2)
	return body


func _pose(at: Vector3, yaw: float = 0.0) -> Array[Transform3D]:
	var head: Transform3D = Transform3D(Basis(Vector3.UP, yaw), at)
	return [head, head * Transform3D(Basis.IDENTITY, Vector3(-0.3, -0.4, -0.3)),
		head * Transform3D(Basis.IDENTITY, Vector3(0.3, -0.4, -0.3))]


func _stand(body: BasePilot, at: Vector3, eye: Vector3 = FAR) -> void:
	for frame: int in 60:
		body.follow(_pose(at), eye, FLOOR_Y, FRAME)


func test_he_walks_without_a_jump_when_poses_come_unevenly() -> String:
	var body: BasePilot = _pilot()
	_stand(body, Vector3.ZERO)
	var speed: float = 1.4
	var problem: String = ""
	var given: Array[Transform3D] = _pose(Vector3.ZERO)
	var next: float = 0.0
	var late: int = 0
	for frame: int in 360:
		var now: float = frame * FRAME
		if now >= next:
			given = _pose(Vector3(speed * now, 0.0, 0.0), 0.3 * now)
			late += 1
			next += 0.1 + (0.03 if late % 2 == 0 else -0.03)
		var before: Vector3 = body.drawn[0].origin
		body.follow(given, FAR, FLOOR_Y, FRAME)
		var step: float = body.drawn[0].origin.distance_to(before)
		if step > speed * FRAME * 2.0 or body.opacity() < 1.0:
			problem = "frame %d: a step of %.3f m at opacity %.2f" % [frame, step, body.opacity()]
			break
		if frame > 20 and body.drawn[0].origin.distance_to(given[0].origin) > speed * 0.14:
			problem = "frame %d: %.2f m behind" % [frame, body.drawn[0].origin.distance_to(given[0].origin)]
			break
	if problem == "" and body.drawn[0].origin.x < 5.0:
		problem = "he never walked"
	body.free()
	return problem


func test_a_hop_fades_out_and_in_and_never_slides() -> String:
	var body: BasePilot = _pilot()
	var from: Vector3 = Vector3.ZERO
	var to: Vector3 = Vector3(4.0, 0.0, 2.0)
	_stand(body, from)
	var opacities: Array[float] = []
	var problem: String = ""
	for frame: int in ceili(0.7 / FRAME):
		body.follow(_pose(to), FAR, FLOOR_Y, FRAME)
		opacities.append(body.shown)
		var at: Vector3 = body.drawn[0].origin
		if at != from and not at.is_equal_approx(to):
			problem = "he is drawn on the way, at %s" % at
		if frame * FRAME < 0.28 and at != from:
			problem = "he left before he had faded"
	if problem == "" and (opacities.min() > 0.0 or opacities[-1] < 1.0 or opacities[ceili(0.15 / FRAME)] in [0.0, 1.0]):
		problem = "the hop faded as %s" % [opacities]
	body.free()
	return problem


func test_a_second_hop_on_the_way_ends_at_the_last_place() -> String:
	var body: BasePilot = _pilot()
	_stand(body, Vector3.ZERO)
	body.follow(_pose(Vector3(4.0, 0.0, 0.0)), FAR, FLOOR_Y, FRAME)
	for frame: int in 60:
		body.follow(_pose(Vector3(-5.0, 0.0, 0.0)), FAR, FLOOR_Y, FRAME)
		if body.visible and body.drawn[0].origin.x > 0.1:
			body.free()
			return "he shows at a place he has left"
	var good: bool = body.drawn[0].origin.is_equal_approx(Vector3(-5.0, 0.0, 0.0)) and body.opacity() == 1.0
	body.free()
	return "" if good else "he did not come to the last place"


func test_who_comes_and_goes_fades_where_he_stands() -> String:
	var body: BasePilot = _pilot()
	var at: Vector3 = Vector3(1.0, 0.0, 1.0)
	var gone: Array[Transform3D] = []
	body.follow(_pose(at), FAR, FLOOR_Y, FRAME)
	var problem: String = "" if body.opacity() > 0.0 and body.opacity() < 0.1 else "he comes in at opacity %.2f" % body.opacity()
	for frame: int in ceili(0.3 / FRAME):
		body.follow(_pose(at), FAR, FLOOR_Y, FRAME)
	if problem == "" and body.opacity() < 1.0:
		problem = "he is not there after 0.3 s"
	body.follow(gone, FAR, FLOOR_Y, FRAME)
	if problem == "" and (body.opacity() < 0.9 or body.opacity() >= 1.0 or body.drawn[0].origin != at):
		problem = "he left at once"
	for frame: int in ceili(0.3 / FRAME):
		body.follow(gone, FAR, FLOOR_Y, FRAME)
	if problem == "" and (body.visible or body.id != 0):
		problem = "he is still there after 0.3 s"
	body.free()
	return problem


func test_he_is_gone_within_half_a_metre_of_the_eye() -> String:
	var body: BasePilot = _pilot()
	var problem: String = ""
	var last: float = 0.0
	for step: int in 21:
		var apart: float = step * 0.05
		_stand(body, Vector3.ZERO, Vector3(0.0, 0.0, -apart))
		if apart <= 0.5 and body.visible:
			problem = "at %.2f m he is drawn at opacity %.2f" % [apart, body.opacity()]
		if body.opacity() < last:
			problem = "he fades as he goes away"
		last = body.opacity()
	if problem == "" and last < 1.0:
		problem = "a metre away he is not whole"
	_stand(body, Vector3.ZERO, Vector3(0.0, -0.5, 0.35))
	if problem == "" and body.visible:
		problem = "an eye before his chest sees him from inside"
	body.free()
	return problem


func test_only_a_pilot_who_fades_is_drawn_with_the_fading_shader() -> String:
	var body: BasePilot = _pilot()
	body.follow(_pose(Vector3.ZERO), FAR, FLOOR_Y, FRAME)
	var coming: Shader = (body.material_override as ShaderMaterial).shader
	_stand(body, Vector3.ZERO)
	var there: Shader = (body.material_override as ShaderMaterial).shader
	body.free()
	return "" if coming == BasePilotMesh.FADING and there == BasePilotMesh.SOLID else "the wrong shader is worn"


func test_the_body_turns_after_the_head_only_past_its_free_turn() -> String:
	var body: BasePilot = _pilot()
	_stand(body, Vector3.ZERO)
	for frame: int in 30:
		body.follow(_pose(Vector3.ZERO, 0.5), FAR, FLOOR_Y, FRAME)
	var small: float = body.body_yaw
	for frame: int in 30:
		body.follow(_pose(Vector3.ZERO, 2.0), FAR, FLOOR_Y, FRAME)
	var large: float = body.body_yaw
	body.free()
	if small != 0.0:
		return "a glance turned the body by %.2f" % small
	return "" if absf(large - (2.0 - deg_to_rad(35.0))) < 0.01 else "the body stands at %.2f under a head at 2" % large


func test_he_costs_one_draw_call_and_few_triangles_and_blocks_nothing() -> String:
	var body: BasePilot = _pilot()
	var surfaces: int = body.mesh.get_surface_count()
	var triangles: int = (body.mesh as ArrayMesh).surface_get_array_index_len(0) / 3
	var children: int = body.get_child_count()
	var layers: int = body.layers
	body.free()
	print("  a pilot in the base: %d draw call, %d triangles" % [surfaces, triangles])
	if surfaces != 1 or triangles > MOST_TRIANGLES:
		return "%d draw calls and %d triangles" % [surfaces, triangles]
	return "" if children == 0 and layers == HubRoom.LAYER_BIT else "he has %d parts on layers %d" % [children, layers]
