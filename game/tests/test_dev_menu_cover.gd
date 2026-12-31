extends RefCounted

## What the dev menu hides behind its plate (#1548, CRW-2, CMF-8): outside the
## mine, a node drawn over everything that falls behind the plate seen from the
## eye is hidden while the menu shows and comes back, with its own layers, when
## it closes or no longer falls behind; nodes in front of the plate, beside it,
## drawn the usual way or the menu's own stay; in flight nothing is hidden.

const LAYERS: int = 1 | 4 | HubRoom.LAYER_BIT


## A rig with a camera at its origin, a menu and a panel to put nodes on.
static func _rig() -> Node3D:
	var rig: Node3D = Node3D.new()
	var camera: Node3D = Node3D.new()
	camera.name = "Camera"
	rig.add_child(camera)
	var menu: DevMenu = DevMenu.new()
	rig.add_child(menu)
	var panel: Node3D = Node3D.new()
	panel.name = "Panel"
	rig.add_child(panel)
	return rig


static func _label(rig: Node3D, at: Vector3, over: bool) -> Label3D:
	var label: Label3D = Label3D.new()
	label.text = "Crew"
	label.no_depth_test = over
	label.layers = LAYERS
	label.position = at
	rig.get_node("Panel").add_child(label)
	return label


## Opens the menu at `place` straight ahead of the rig's origin and runs a frame.
static func _open(rig: Node3D, place: String) -> DevMenu:
	var menu: DevMenu = rig.get_node(DevMenu.NODE_NAME) as DevMenu
	menu.model.place = place
	menu.place(Transform3D.IDENTITY)
	menu.open("")
	_frame(menu)
	return menu


## A frame of the open menu: its controls first, what it covers last.
static func _frame(menu: DevMenu) -> void:
	menu.update({})
	menu.cover_behind()


func test_nodes_drawn_without_a_depth_test_are_the_ones_that_draw_over_the_plate() -> String:
	var over: Label3D = Label3D.new()
	over.no_depth_test = true
	var usual: Label3D = Label3D.new()
	var mesh: MeshInstance3D = MeshInstance3D.new()
	mesh.mesh = QuadMesh.new()
	var plain: MeshInstance3D = MeshInstance3D.new()
	plain.mesh = QuadMesh.new()
	var top: StandardMaterial3D = StandardMaterial3D.new()
	top.no_depth_test = true
	mesh.material_override = top
	var shaded: MeshInstance3D = MeshInstance3D.new()
	var shader: Shader = Shader.new()
	shader.code = "shader_type spatial;\nrender_mode unshaded, depth_test_disabled;\nvoid fragment() { ALBEDO = vec3(1.0); }\n"
	var shader_material: ShaderMaterial = ShaderMaterial.new()
	shader_material.shader = shader
	shaded.material_override = shader_material
	var got: Array[bool] = [DevMenuCover.draws_over(over), DevMenuCover.draws_over(usual),
		DevMenuCover.draws_over(mesh), DevMenuCover.draws_over(plain), DevMenuCover.draws_over(shaded)]
	for node: Node in [over, usual, mesh, plain, shaded]:
		node.free()
	if got != [true, false, true, false, true]:
		return "draws over (label, usual label, top mesh, plain mesh, shader): %s" % [got]
	return ""


func test_a_point_falls_on_the_plate_only_beyond_it_and_inside_its_face() -> String:
	var plate: Transform3D = Transform3D(Basis.IDENTITY.scaled(Vector3(0.6, 0.4, 1.0)), Vector3(0.0, 0.0, -1.0))
	var eye: Vector3 = Vector3.ZERO
	var behind: Array[Vector3] = [Vector3(0.0, 0.0, -2.0)]
	var near: Array[Vector3] = [Vector3(0.0, 0.0, -0.5)]
	var beside: Array[Vector3] = [Vector3(1.0, 0.0, -2.0)]
	var edge: Array[Vector3] = [Vector3(0.5, 0.1, -2.0), Vector3(0.9, 0.1, -2.0)]  # Its left end is on the face.
	var got: Array[bool] = [DevMenuCover.falls_behind(eye, plate, behind), DevMenuCover.falls_behind(eye, plate, near),
		DevMenuCover.falls_behind(eye, plate, beside), DevMenuCover.falls_behind(eye, plate, edge)]
	if got != [true, false, false, true]:
		return "falls behind (behind, in front, beside, across the edge): %s" % [got]
	var at: Variant = DevMenuCover.on_plate(eye, plate, Vector3(0.6, 0.4, -2.0))
	if not at is Vector2 or not (at as Vector2).is_equal_approx(Vector2(0.5, 0.5)):
		return "a point seen at the plate's corner landed at %s" % [at]
	if DevMenuCover.on_plate(eye, plate, Vector3(0.0, 0.0, 1.0)) != null:
		return "a point behind the eye landed on the plate"
	return ""


func test_outside_the_mine_what_falls_behind_is_hidden_and_comes_back_with_its_layers() -> String:
	for place: String in [DevMenuPlaces.BASE, DevMenuPlaces.SHAFT, DevMenuPlaces.END]:
		var rig: Node3D = _rig()
		var behind: Label3D = _label(rig, Vector3(0.0, 0.0, -2.0), true)
		var near: Label3D = _label(rig, Vector3(0.05, -0.05, -0.4), true)
		var beside: Label3D = _label(rig, Vector3(3.0, 0.0, -2.0), true)
		var usual: Label3D = _label(rig, Vector3(0.0, 0.05, -2.0), false)
		var menu: DevMenu = _open(rig, place)
		var hidden: Array[int] = [behind.layers, near.layers, beside.layers, usual.layers]
		var reported: bool = menu.cover.is_hidden(behind) and menu.cover.hidden().size() == 1
		menu.close()
		var back: Array[int] = [behind.layers, near.layers, beside.layers, usual.layers]
		var gone: int = menu.cover.hidden().size()
		rig.free()
		if hidden != [0, LAYERS, LAYERS, LAYERS] or not reported:
			return "at %s the layers while open were %s (hidden reported: %s)" % [place, hidden, reported]
		if back != [LAYERS, LAYERS, LAYERS, LAYERS] or gone != 0:
			return "at %s closing left the layers %s, %d still hidden" % [place, back, gone]
	return ""


func test_in_the_mine_nothing_is_hidden() -> String:
	var rig: Node3D = _rig()
	var behind: Label3D = _label(rig, Vector3(0.0, 0.0, -2.0), true)
	var menu: DevMenu = _open(rig, DevMenuPlaces.MINE)
	var layers: int = behind.layers
	var count: int = menu.cover.hidden().size()
	rig.free()
	if layers != LAYERS or count != 0:
		return "in the mine a label behind the menu had layers %d, %d hidden" % [layers, count]
	return ""


func test_a_node_comes_back_when_the_head_moves_so_it_no_longer_falls_behind() -> String:
	var rig: Node3D = _rig()
	var behind: Label3D = _label(rig, Vector3(0.0, 0.0, -2.0), true)
	var menu: DevMenu = _open(rig, DevMenuPlaces.SHAFT)
	var first: int = behind.layers
	(rig.get_node("Camera") as Node3D).position = Vector3(1.5, 0.0, 0.0)  # The menu stays where it opened.
	_frame(menu)
	var moved: int = behind.layers
	rig.free()
	if first != 0 or moved != LAYERS:
		return "the label's layers were %d behind the plate and %d once the head moved aside" % [first, moved]
	return ""


func test_the_menu_never_hides_its_own_parts() -> String:
	var rig: Node3D = _rig()
	var menu: DevMenu = rig.get_node(DevMenu.NODE_NAME) as DevMenu
	menu.add_child(DevMenuInfo.new())
	_open(rig, DevMenuPlaces.BASE)
	var own: int = 0
	for node: GeometryInstance3D in menu.cover.hidden():
		if menu.is_ancestor_of(node):
			own += 1
	var plate_layers: int = menu.plate().layers
	rig.free()
	if own != 0 or plate_layers != DevMenu.LAYERS:
		return "%d of the menu's own nodes were hidden; plate layers %d" % [own, plate_layers]
	return ""
