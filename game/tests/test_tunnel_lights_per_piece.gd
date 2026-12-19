extends RefCounted

## The test tunnel's walls are cut so that a light costs only the stretch of
## wall it is in (#2377, PRF-2, GFX-1). The renderer lights a mesh with every
## light whose range box touches the mesh's box, and each of those lights is
## worked out on every pixel of it. The tunnel has no lamps of its own since
## #2730; the lights that move through it (shots, flares) still pay by this.

## The longest stretch one light down the tunnel may cost.
const MAX_PIECE_M: float = 10.0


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


func test_no_wall_piece_is_as_long_as_the_tunnel() -> String:
	var tunnel: TestTunnel = _built()
	var result: String = ""
	for piece: MeshInstance3D in _wall_pieces(tunnel):
		if result == "" and _box_of(piece).size.z > MAX_PIECE_M:
			result = "%s is %.1f m long, at most %.1f" % [piece.name, _box_of(piece).size.z, MAX_PIECE_M]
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
