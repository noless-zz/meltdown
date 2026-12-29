extends RefCounted

## Sound follows the head (AUD-1, #1623): the rig's head camera carries an
## explicit `AudioListener3D`, made current, in flight and at the home base, and
## turning or moving the head moves the listener.
##
## The test runner works before the scene tree starts, so these tests read the
## listener's own `current` flag and its place under the camera. The viewport's
## answer in the running game is the m6 `head_listener` acceptance step
## (`acceptance/checks/head_listener_check.gd`).

const RIG_SCENE: String = "res://xr/xr_rig.tscn"


func _rig() -> Node3D:
	var rig: Node3D = (load(RIG_SCENE) as PackedScene).instantiate() as Node3D
	rig.call("build")
	return rig


func _camera(rig: Node3D) -> Camera3D:
	return rig.get_node_or_null("Camera") as Camera3D


func _listeners_under(node: Node) -> Array[AudioListener3D]:
	var found: Array[AudioListener3D] = []
	for child: Node in node.get_children():
		if child is AudioListener3D:
			found.append(child as AudioListener3D)
		found.append_array(_listeners_under(child))
	return found


## `node`'s transform in `top`'s space, without a scene tree.
func _in(node: Node3D, top: Node3D) -> Transform3D:
	var result: Transform3D = node.transform
	var parent: Node3D = node.get_parent() as Node3D
	while parent != null and parent != top:
		result = parent.transform * result
		parent = parent.get_parent() as Node3D
	return top.transform * result


func test_the_main_scene_flies_the_rig_that_carries_the_listener() -> String:
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	var rig: Node = main.get_node_or_null("XRRig")
	var problem: String = ""
	if rig == null or rig.scene_file_path != RIG_SCENE:
		problem = "the main scene's XRRig is not %s" % RIG_SCENE
	main.free()
	return problem


func test_in_flight_the_head_camera_holds_a_current_listener() -> String:
	var rig: Node3D = _rig()
	var listener: HeadListener = HeadListener.on(_camera(rig))
	var problem: String = ""
	if listener == null:
		problem = "the head camera carries no listener"
	elif listener.get_parent() != _camera(rig):
		problem = "the listener does not hang under the head camera"
	elif not listener.is_current():
		problem = "the head listener is not made current"
	elif not listener.transform.is_equal_approx(Transform3D.IDENTITY):
		problem = "the listener is offset from the eyes by %s" % listener.transform
	rig.free()
	return problem


func test_the_rig_holds_exactly_one_listener_even_after_two_builds() -> String:
	var rig: Node3D = _rig()
	rig.call("build")
	var count: int = _listeners_under(rig).size()
	rig.free()
	return "" if count == 1 else "the rig carries %d listeners after two builds" % count


func test_turning_and_moving_the_head_moves_the_listener() -> String:
	var rig: Node3D = _rig()
	var camera: Camera3D = _camera(rig)
	var listener: HeadListener = HeadListener.on(camera)
	var problem: String = ""
	if listener == null:
		problem = "the head camera carries no listener"
	else:
		rig.transform = Transform3D(Basis(Vector3.UP, 0.4), Vector3(3.0, -2.0, 5.0))  # The ship moved the rig.
		var before: Transform3D = _in(listener, rig)
		camera.transform = Transform3D(Basis(Vector3.UP, deg_to_rad(90.0)), Vector3(0.2, 1.4, -0.1))  # Turned left, leaned.
		var heard_from: Transform3D = _in(listener, rig)
		var head: Transform3D = _in(camera, rig)
		if heard_from.is_equal_approx(before):
			problem = "the listener did not move when the head turned"
		elif not heard_from.is_equal_approx(head):
			problem = "after the head turned the listener sits at %s, the head at %s" % [heard_from, head]
	rig.free()
	return problem


func test_at_the_base_the_head_listener_stays_current_and_alone() -> String:
	var rig: Node3D = _rig()
	var hub: HubWiring = HubWiring.new()
	hub.attach(rig)  # The panel, room, stations and their sounds, as `main.gd` attaches them.
	var problem: String = ""
	if hub.room == null or not hub.room.show_for(_camera(rig)):
		problem = "the home base room did not show"
	else:
		var listeners: Array[AudioListener3D] = _listeners_under(rig)
		var listener: HeadListener = HeadListener.on(_camera(rig))
		if listeners.size() != 1 or listener == null or listeners[0] != listener:
			problem = "at the base the rig carries %d listeners, not the head camera's alone" % listeners.size()
		elif not listener.is_current():
			problem = "at the base the head listener is not current"
		hub.room.hide_room()
	rig.free()
	return problem


func test_no_camera_means_no_listener() -> String:
	return "" if HeadListener.attach_to(null) == null else "a listener was made without a camera"


func test_attaching_again_reuses_the_listener() -> String:
	var camera: Camera3D = Camera3D.new()
	var first: HeadListener = HeadListener.attach_to(camera)
	var second: HeadListener = HeadListener.attach_to(camera)
	var count: int = _listeners_under(camera).size()
	var same: bool = first != null and first == second
	camera.free()  # Frees the listener too, so compare first.
	if not same:
		return "a second attach made a new listener"
	return "" if count == 1 else "the camera carries %d listeners" % count


func test_the_acceptance_check_names_a_missing_listener() -> String:
	var check: GDScript = load("res://acceptance/checks/head_listener_check.gd") as GDScript
	var camera: Camera3D = Camera3D.new()
	var main: Node = Node.new()
	var problem: String = str(check.call("current_problem", main, camera, "in flight"))
	camera.free()
	main.free()
	return "" if problem.contains("no listener") else "the check said '%s' for a camera without a listener" % problem


func test_the_ears_leave_the_head_and_come_back() -> String:
	var rig: Node3D = _rig()
	var listener: HeadListener = HeadListener.on(_camera(rig))
	var away: Transform3D = Transform3D(Basis(Vector3.UP, 1.0), Vector3(40.0, -3.0, 9.0))
	var problem: String = ""
	listener.hear_from(away)
	_camera(rig).transform = Transform3D(Basis(Vector3.UP, 2.0), Vector3.ONE)
	if not listener.top_level or listener.transform != away or not listener.is_current():
		problem = "away from the head the ears are at %s, top level %s" % [listener.transform, listener.top_level]
	listener.hear_from_head()
	if problem == "" and (listener.top_level or listener.transform != Transform3D.IDENTITY or not listener.is_current()):
		problem = "back on the head the ears are at %s, top level %s" % [listener.transform, listener.top_level]
	rig.free()
	return problem
