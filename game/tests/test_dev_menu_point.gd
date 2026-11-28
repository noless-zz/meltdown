extends RefCounted

## The aim ray on the open dev menu (#1519, CRW-2, RUN-1, PLT-5, ARC-3, MP-2):
## it ends with its dot on the row the menu's pick (`DevMenuPoint`) chooses,
## in flight and at the base, fades at its length when no row is picked, hides
## when the menu closes, and hangs from the left controller in left-handed mode.

const Places: GDScript = preload("res://tests/test_aim_ray_places.gd")
const RIG_SCENE: String = "res://xr/xr_rig.tscn"
const EPSILON: float = 0.0005
## The head the menu is placed for, and where a right hand rests below it.
const HEAD: Transform3D = Transform3D(Basis.IDENTITY, Vector3(0.0, 1.6, 0.0))
const HAND: Vector3 = Vector3(0.2, 1.3, -0.3)


## An aim pose at `origin` looking at `target`.
static func _aim_at(origin: Vector3, target: Vector3) -> Transform3D:
	var along: Vector3 = (target - origin).normalized()
	var up: Vector3 = Vector3.UP if absf(along.dot(Vector3.UP)) < 0.99 else Vector3.BACK
	return Transform3D(Basis.looking_at(along, up), origin)


## The open menu placed in front of `HEAD`.
static func _open(menu: DevMenu) -> void:
	menu.open(PanelCorner.DEFAULT_CORNER, "")
	menu.place(HEAD)


## A point on shown line `index`'s band, `x` across the menu, in the rig's space.
static func _on_line(menu: DevMenu, index: int, x: float = 0.0, dy: float = 0.0) -> Vector3:
	return menu.transform * Vector3(x, menu.shown_rows()[index].position.y + dy, 0.0)


## The plate's right edge in the menu's space.
static func _plate_right(menu: DevMenu) -> float:
	var plate: MeshInstance3D = menu.get_node(DevMenu.PLATE_NAME) as MeshInstance3D
	return plate.position.x + plate.scale.x * 0.5


## "" when the ray drawn for `aim` ends with its dot at `target`.
static func _ray_ends_at(rig: Node, ray: AimRay, aim: Transform3D, target: Vector3) -> String:
	ray.follow(rig, aim, true)
	if not ray.shows_dot():
		return "the ray shows no dot aiming at %s" % target
	if ray.end_point().distance_to(target) > EPSILON:
		return "the ray ends at %s, not on the row at %s" % [ray.end_point(), target]
	return ""


func test_each_shown_row_is_picked_and_the_ray_ends_on_it() -> String:
	var rig: Node3D = Places._rig()
	var ray: AimRay = AimRay.new()
	rig.add_child(ray)
	var menu: DevMenu = Places._menu(rig)
	_open(menu)
	var rows: Array[int] = menu.model.rows.visible_rows()
	var problem: String = "the open menu shows no rows" if rows.is_empty() else ""
	for index: int in rows.size():
		if problem != "":
			break
		# Off the line's centre, as a hand would point, but inside its band.
		var target: Vector3 = _on_line(menu, index, -0.05, DevMenu.LINE_PITCH * 0.3)
		var aim: Transform3D = _aim_at(HAND, target)
		if DevMenuPoint.line_at(menu, aim) != index:
			problem = "aiming at line %d the menu picked line %d" % [index, DevMenuPoint.line_at(menu, aim)]
		elif DevMenuPoint.row_at(menu, aim) != rows[index]:
			problem = "aiming at line %d the menu picked row %s, not %d" % [index, DevMenuPoint.row_at(menu, aim), rows[index]]
		elif str(ray.targets.find(rig, aim)["where"]) != AimTargets.WHERE_MENU:
			problem = "in flight the open menu's ray is not the menu's"
		else:
			problem = _ray_ends_at(rig, ray, aim, target)
	rig.free()
	return problem


func test_no_row_picked_the_ray_fades_at_its_length() -> String:
	var rig: Node3D = Places._rig()
	var ray: AimRay = AimRay.new()
	rig.add_child(ray)
	var menu: DevMenu = Places._menu(rig)
	_open(menu)
	var last: int = menu.shown_rows().size() - 1
	var misses: Dictionary[String, Vector3] = {
		"past the plate's side": _on_line(menu, 0, _plate_right(menu) + 0.05),
		"above the top row": _on_line(menu, 0, 0.0, DevMenu.LINE_PITCH * 1.5),
		"below the last row": _on_line(menu, last, 0.0, -DevMenu.LINE_PITCH * 0.6),
	}
	var problem: String = ""
	for what: String in misses:
		var aim: Transform3D = _aim_at(HAND, misses[what])
		ray.follow(rig, aim, true)
		if DevMenuPoint.row_at(menu, aim) != null:
			problem = "aiming %s the menu picked row %s" % [what, DevMenuPoint.row_at(menu, aim)]
		elif not ray.visible or ray.shows_dot():
			problem = "aiming %s the ray did not show and fade at its length" % what
		if problem != "":
			break
	# Pointing away from the menu: its face is behind the aim.
	var away: Transform3D = _aim_at(HAND, HAND + Vector3.BACK)
	if problem == "" and DevMenuPoint.line_at(menu, away) != DevMenuPoint.NONE:
		problem = "aiming away from the menu picked a row behind the hand"
	menu.close()
	ray.follow(rig, _aim_at(HAND, _on_line(menu, 0)), true)
	if problem == "" and ray.visible:
		problem = "the ray still shows after the menu closed in flight"
	rig.free()
	return problem


func test_at_the_base_the_open_menu_decides_where_the_ray_lands() -> String:
	var rig: Node3D = Places._rig()
	var ray: AimRay = AimRay.new()
	rig.add_child(ray)
	Places._open_base(rig)
	var menu: DevMenu = Places._menu(rig)
	_open(menu)
	var target: Vector3 = _on_line(menu, 0)
	var aim: Transform3D = _aim_at(HAND, target)
	var found: Dictionary = ray.targets.find(rig, aim)
	var problem: String = ""
	if str(found["where"]) != AimTargets.WHERE_BASE:
		problem = "the menu opened at the base changed the place to '%s', so the labels would change" % found["where"]
	if problem == "":
		problem = _ray_ends_at(rig, ray, aim, target)
	var off: Transform3D = _aim_at(HAND, _on_line(menu, 0, _plate_right(menu) + 0.3))
	if problem == "" and ray.targets.find(rig, off)["hit"] != null:
		problem = "at the base with the menu open the ray landed off the menu"
	rig.free()
	return problem


func test_left_handed_the_ray_hangs_from_the_left_hand_onto_the_row() -> String:
	var rig: Node = (load(RIG_SCENE) as PackedScene).instantiate()
	rig.call("build")
	var mapping: ThumbstickMapping = ThumbstickMapping.new()
	mapping.left_handed = true
	rig.set("mapping", mapping)
	var menu: DevMenu = DevMenu.new()
	rig.add_child(menu)
	_open(menu)
	var target: Vector3 = _on_line(menu, 1 if menu.shown_rows().size() > 1 else 0)
	var left: Transform3D = _aim_at(Vector3(-0.2, 1.3, -0.3), target)
	AimHand.script_pose(rig, AimHand.LEFT, left)
	# The right hand points well off the menu, so only the left hand can hit the row.
	AimHand.script_pose(rig, AimHand.RIGHT, _aim_at(HAND, HAND + Vector3.RIGHT))
	rig.call("point_ray")
	var ray: AimRay = rig.call("aim_ray") as AimRay
	var problem: String = ""
	if ray == null:
		problem = "the rig has no aim ray"
	elif ray.transform.origin.distance_to(left.origin) > EPSILON:
		problem = "left-handed, the ray starts at %s, not the left hand" % ray.transform.origin
	elif not ray.shows_dot() or ray.end_point().distance_to(target) > EPSILON:
		problem = "left-handed, the ray ends at %s (dot %s), not on the row at %s" % [ray.end_point(), ray.shows_dot(), target]
	rig.free()
	return problem


func test_pointing_writes_nothing_to_the_menu() -> String:
	var rig: Node3D = Places._rig()
	var menu: DevMenu = Places._menu(rig)
	_open(menu)
	var before: Array[String] = menu.texts()
	var selected: int = menu.model.selected
	for index: int in menu.shown_rows().size():
		DevMenuPoint.hit(menu, _aim_at(HAND, _on_line(menu, index)))
	var problem: String = ""
	if menu.model.selected != selected or menu.texts() != before:
		problem = "pointing at the rows changed the menu"
	rig.free()
	return problem
