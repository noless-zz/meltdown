extends RefCounted

## `RobotPartsMesh` (#1855, PRF-4): a robot type's body and parts merged into
## one mesh, one surface per material, so a robot costs one draw per material
## instead of one per part.


func _shipped_looks() -> Dictionary:
	return RobotLook.parse(FileAccess.get_file_as_string(RobotView.DEFAULT_LOOK_FILE))["robots"]


func _def(id: String) -> RobotDef:
	var def: RobotDef = RobotDef.new()
	def.id = id
	def.radius = 0.6
	def.hull = 30.0
	return def


func test_every_shipped_type_is_one_surface_per_material() -> String:
	var looks: Dictionary = _shipped_looks()
	if looks.is_empty():
		return "no shipped robot looks"
	for id: String in looks:
		var look: Dictionary = looks[id]
		var mesh: ArrayMesh = RobotPartsMesh.build(look, RobotView.build_mesh)
		var roles: Array[String] = RobotPartsMesh.roles(look)
		if mesh.get_surface_count() != roles.size() or roles.size() > RobotPartsMesh.ROLES.size():
			return "\"%s\": %d surfaces for roles %s" % [id, mesh.get_surface_count(), roles]
		if roles[0] != RobotPartsMesh.BODY:
			return "\"%s\": the first surface is %s, not the body" % [id, roles[0]]
		var expected_vertices: int = 0
		for piece: Dictionary in RobotPartsMesh.pieces(look):
			expected_vertices += (RobotView.build_mesh(piece["shape"]).surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
		var vertices: int = 0
		for surface: int in mesh.get_surface_count():
			vertices += (mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
		if vertices != expected_vertices:
			return "\"%s\": %d vertices merged, its pieces have %d" % [id, vertices, expected_vertices]
	return ""


func test_a_part_lands_at_its_size_and_offset_with_unit_normals() -> String:
	var look: Dictionary = RobotLook.FALLBACK.duplicate(true)
	look["shape"] = "box"
	look["stretch"] = Vector3(1.0, 0.5, 2.0)
	look["parts"] = [{"shape": "sphere", "size": Vector3(0.2, 0.2, 0.2), "offset": Vector3(0.0, 0.0, -2.0),
		"eye": true, "thruster": false}]
	var mesh: ArrayMesh = RobotPartsMesh.build(look, RobotView.build_mesh)
	var wanted: Array[String] = [RobotPartsMesh.BODY, RobotPartsMesh.EYE]
	if RobotPartsMesh.roles(look) != wanted:
		return "roles %s, expected body and eye" % [RobotPartsMesh.roles(look)]
	var body: AABB = _bounds(mesh, 0)
	if not body.position.is_equal_approx(Vector3(-1.0, -0.5, -2.0)) or not body.size.is_equal_approx(Vector3(2.0, 1.0, 4.0)):
		return "the box body spans %s, not its stretch" % body
	var eye: AABB = _bounds(mesh, 1)
	var unit: AABB = RobotView.build_mesh("sphere").get_aabb()
	if not eye.get_center().is_equal_approx(unit.get_center() * 0.2 + Vector3(0.0, 0.0, -2.0)) \
			or not eye.size.is_equal_approx(unit.size * 0.2):
		return "the eye spans %s, not its size at its offset" % eye
	for surface: int in mesh.get_surface_count():
		for normal: Vector3 in mesh.surface_get_arrays(surface)[Mesh.ARRAY_NORMAL] as PackedVector3Array:
			if not is_equal_approx(normal.length(), 1.0):
				return "a normal of length %f" % normal.length()
	# A box face's normal stays along its axis whatever the stretch.
	var normals: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_NORMAL]
	for normal: Vector3 in normals:
		if absf(normal.x) + absf(normal.y) + absf(normal.z) > 1.0 + 1e-3:
			return "a stretched box face's normal %s is no longer along an axis" % normal
	return ""


func test_robots_of_a_type_share_the_mesh_and_wear_their_own_materials() -> String:
	var view: RobotView = RobotView.new()
	var robots: Array[RobotState] = []
	for index: int in 4:
		robots.append(RobotState.new(_def("drone" if index < 3 else "warden"), Vector3(index * 5.0, 0.0, 0.0)))
	view.show_robots(robots, robots, 1.0)
	var result: String = ""
	if view.node(0).mesh != view.node(1).mesh or view.node(0).mesh == view.node(3).mesh:
		result = "the drones do not share one mesh, or the warden shares theirs"
	for index: int in robots.size():
		var node: MeshInstance3D = view.node(index)
		if result == "" and node.get_child_count() != 0:
			result = "robot %d is drawn with %d part nodes" % [index, node.get_child_count()]
		if result == "" and node.mesh.get_surface_count() > RobotPartsMesh.ROLES.size():
			result = "robot %d costs %d draws" % [index, node.mesh.get_surface_count()]
		var body: int = view.surface_roles(index).find(RobotPartsMesh.BODY)
		if result == "" and node.get_surface_override_material(body) != view.body_material(index):
			result = "robot %d does not wear its own body material" % index
		if result == "" and node.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			result = "robot %d casts a shadow" % index
	view.free()
	return result


func test_a_new_look_file_rebuilds_the_merged_meshes() -> String:
	var view: RobotView = RobotView.new()
	var robots: Array[RobotState] = [RobotState.new(_def("drone"), Vector3.ZERO)]
	view.show_robots(robots, robots, 1.0)
	var before: Mesh = view.node(0).mesh
	view.load_look()
	view.show_robots(robots, robots, 1.0)
	var result: String = "" if view.node(0).mesh != before else "the old merged mesh was kept after a reload"
	view.free()
	return result


func _bounds(mesh: ArrayMesh, surface: int) -> AABB:
	var vertices: PackedVector3Array = mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
	var bounds: AABB = AABB(vertices[0], Vector3.ZERO)
	for vertex: Vector3 in vertices:
		bounds = bounds.expand(vertex)
	return bounds
