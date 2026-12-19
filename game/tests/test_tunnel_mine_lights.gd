extends RefCounted

## The test tunnel is lit by the mine's own data (#2730, LGT-1, GFX-4, ARC-4):
## a level of the same one box gets the same strips, colour, energy and ambient,
## changing that data changes both, and the tunnel has no lamps of its own.


## What lights the tunnel and a mine level of the same box under `look`:
## [[strip vertices, strip colours, strip energy, wall ambient] for each].
func _lit(look: Dictionary) -> Array[Array]:
	var tunnel: TestTunnel = TestTunnel.new()
	tunnel.build(look)
	var strips: MeshInstance3D = tunnel.get_node(TestTunnel.STRIPS_NAME) as MeshInstance3D
	var wall: MeshInstance3D = tunnel.get_node("Shell/LeftWall") as MeshInstance3D
	var ours: Array = _glow(strips)
	ours.append((wall.mesh as BoxMesh).material.get_shader_parameter("ambient_light"))
	var boxes: Array[BoxBounds] = [TestTunnel.interior_box()]
	var level: LevelView = LevelView.new()
	level.set("_look", look)
	level.build(BoxUnion.new(boxes))
	var mine: Array = _glow(level.bevels_of(0))
	var baked: PackedFloat32Array = LevelViewMeshes.baked(level.walls_of(0).mesh)
	mine.append(Vector3(baked[0], baked[1], baked[2]))
	tunnel.free()
	level.free()
	return [ours, mine]


## The vertices of `node` that glow as strips, their colours and their energy.
func _glow(node: MeshInstance3D) -> Array:
	var arrays: Array = node.mesh.surface_get_arrays(0)
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var vertices: PackedVector3Array = PackedVector3Array()
	var lit: PackedColorArray = PackedColorArray()
	for i: int in colors.size():
		if colors[i] != Color.BLACK:
			vertices.append((arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array)[i])
			lit.append(colors[i])
	var material: ShaderMaterial = node.mesh.surface_get_material(0) as ShaderMaterial
	return [vertices, lit, material.get_shader_parameter(GuideLights.ENERGY_PARAMETER)]


func _differ(pair: Array[Array]) -> String:
	if (pair[0][0] as PackedVector3Array).is_empty():
		return "the tunnel has no strips"
	for i: int in 3:
		if pair[0][i] != pair[1][i]:
			return "the tunnel's %s differ from the mine's" % ["strips", "strip colours", "strip energy"][i]
	if not (pair[0][3] as Vector3).is_equal_approx(pair[1][3]):
		return "the tunnel's ambient is %s, the mine's %s" % [pair[0][3], pair[1][3]]
	return ""


func test_the_tunnel_is_lit_as_a_mine_tunnel() -> String:
	return _differ(_lit(LevelLook.load_file()))


func test_changing_the_mines_data_changes_both() -> String:
	var shipped: Array[Array] = _lit(LevelLook.load_file())
	var look: Dictionary = LevelLook.load_file().duplicate(true)
	var guides: Dictionary = look[GuideLightRules.KEY]
	guides["spacing_m"] = 6.0
	guides["energy"] = 0.5
	guides["colors"][GuideLightRules.KIND_TUNNEL] = [0.9, 0.1, 0.2]
	for size: Dictionary in look[LevelLook.RULES_KEY]["sizes"]:
		size["energy"] = float(size["energy"]) * 0.5
	var changed: Array[Array] = _lit(look)
	for i: int in 4:
		if changed[0][i] == shipped[0][i]:
			return "changing the mine's data left the tunnel's light %d as it was" % i
	return _differ(changed)


func test_the_strips_can_be_switched_off() -> String:
	var tunnel: TestTunnel = TestTunnel.new()
	tunnel.build()
	tunnel.guide_lights.set_on(false)
	var off: Array = _glow(tunnel.get_node(TestTunnel.STRIPS_NAME) as MeshInstance3D)
	tunnel.free()
	return "" if is_zero_approx(float(off[2])) else "the strips still glow at %s" % off[2]


func test_the_tunnel_has_no_lamps_of_its_own() -> String:
	var tunnel: TestTunnel = TestTunnel.new()
	tunnel.build()
	var lamps: int = tunnel.find_children("*", "Light3D", true, false).size()
	tunnel.free()
	return "" if lamps == 0 else "the tunnel adds %d lights to the view" % lamps
