extends RefCounted

## The test tunnel's walls are cut so that no wall pixel pays for a tunnel
## light out of its reach (#2377, PRF-2, GFX-1). The renderer lights a mesh
## with every light whose range box touches the mesh's box, and each of those
## lights is worked out on every pixel of it. These tests pin the count per
## piece, and that the cut changes no light a wall pixel actually receives.


func _built() -> TestTunnel:
	var tunnel: TestTunnel = TestTunnel.new()
	tunnel.build()
	return tunnel


## The tunnel's walls, floor and ceiling: every shell piece in the wall shader.
func _wall_pieces(tunnel: TestTunnel) -> Array[MeshInstance3D]:
	var pieces: Array[MeshInstance3D] = []
	for child: Node in tunnel.get_node("Shell").get_children():
		var box: MeshInstance3D = child as MeshInstance3D
		if box != null and (box.mesh as BoxMesh).material is ShaderMaterial:
			pieces.append(box)
	return pieces


func _box_of(piece: MeshInstance3D) -> AABB:
	var size: Vector3 = (piece.mesh as BoxMesh).size
	return AABB(piece.position - size / 2.0, size)


func _lights(tunnel: TestTunnel) -> Array[OmniLight3D]:
	var lights: Array[OmniLight3D] = []
	for child: Node in tunnel.get_node("Lights").get_children():
		lights.append(child as OmniLight3D)
	return lights


## Touching counts: stricter than the renderer, so the count is never low.
func _touches(light: OmniLight3D, box: AABB) -> bool:
	var reach: Vector3 = Vector3.ONE * light.omni_range
	var light_box: AABB = AABB(light.position - reach, reach * 2.0)
	for axis: int in 3:
		if light_box.position[axis] > box.end[axis] or box.position[axis] > light_box.end[axis]:
			return false
	return true


func test_no_wall_piece_is_lit_by_more_than_two_tunnel_lights() -> String:
	var tunnel: TestTunnel = _built()
	var result: String = ""
	var pieces: Array[MeshInstance3D] = _wall_pieces(tunnel)
	if pieces.size() < 6:
		result = "only %d wall pieces" % pieces.size()
	for piece: MeshInstance3D in pieces:
		var count: int = 0
		for light: OmniLight3D in _lights(tunnel):
			if _touches(light, _box_of(piece)):
				count += 1
		if result == "" and count > TestTunnel.MAX_TUNNEL_LIGHTS_PER_PIECE:
			result = "%s is lit by %d tunnel lights, at most %d" % [piece.name, count, TestTunnel.MAX_TUNNEL_LIGHTS_PER_PIECE]
	if result == "" and TestTunnel.MAX_TUNNEL_LIGHTS_PER_PIECE > 2:
		result = "the limit rose to %d" % TestTunnel.MAX_TUNNEL_LIGHTS_PER_PIECE
	tunnel.free()
	return result


func test_a_light_left_off_a_piece_cannot_reach_any_of_it() -> String:
	var tunnel: TestTunnel = _built()
	var result: String = ""
	for piece: MeshInstance3D in _wall_pieces(tunnel):
		var box: AABB = _box_of(piece)
		for light: OmniLight3D in _lights(tunnel):
			if _touches(light, box):
				continue
			var nearest: Vector3 = light.position.clamp(box.position, box.end)
			if result == "" and light.position.distance_to(nearest) < light.omni_range:
				result = "%s loses %s, which reaches it" % [piece.name, light.name]
	tunnel.free()
	return result


func test_the_pieces_run_the_whole_tunnel_without_gaps() -> String:
	var tunnel: TestTunnel = _built()
	var result: String = ""
	for base: String in ["Floor", "Ceiling", "LeftWall", "RightWall"]:
		var spans: Array[Vector2] = []
		for piece: MeshInstance3D in _wall_pieces(tunnel):
			var name: String = String(piece.name)
			if name == base or (name.begins_with(base) and name.substr(base.length()).is_valid_int()):
				var box: AABB = _box_of(piece)
				spans.append(Vector2(box.end.z, box.position.z))
		spans.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x > b.x)
		var at: float = TestTunnel.START_Z
		for span: Vector2 in spans:
			if result == "" and not is_equal_approx(span.x, at):
				result = "%s has a gap or overlap at z %.3f" % [base, at]
			at = span.y
		if result == "" and not is_equal_approx(at, TestTunnel.START_Z - TestTunnel.LENGTH):
			result = "%s stops at z %.3f" % [base, at]
		if result == "" and spans.size() < 2:
			result = "%s is not cut" % base
	tunnel.free()
	return result


func test_the_lights_reach_as_far_as_the_cuts_assume() -> String:
	var tunnel: TestTunnel = _built()
	var result: String = ""
	var lights: Array[OmniLight3D] = _lights(tunnel)
	if lights.size() != TestTunnel.LIGHT_POSITIONS_Z.size():
		result = "%d tunnel lights" % lights.size()
	for light: OmniLight3D in lights:
		if result == "" and light.omni_range != TestTunnel.LIGHT_RANGE:
			result = "%s reaches %.2f m, the cuts assume %.2f" % [light.name, light.omni_range, TestTunnel.LIGHT_RANGE]
	tunnel.free()
	return result
