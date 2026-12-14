extends RefCounted

## The dev menu and the base's "Update available" sign follow the pilot's
## view (owner's request, DEV-8, CMF-8): they stay still while the head looks
## around them, ease back in front once it turns more than
## `ViewFollow.FOLLOW_DEG` away, and at the base keep their height whichever
## way the head turns.


static func _turned(yaw_deg: float, pitch_deg: float = 0.0) -> Transform3D:
	return Transform3D(Basis.from_euler(Vector3(deg_to_rad(pitch_deg), deg_to_rad(yaw_deg), 0.0)), Vector3(0.0, 1.2, 0.0))


## Steps `follow` toward `target` from `start` for `frames` frames.
static func _run(follow: ViewFollow, start: Transform3D, target: Transform3D, head: Transform3D,
		frames: int) -> Transform3D:
	var at: Transform3D = start
	for frame: int in frames:
		at = follow.step(at, target, head)
	return at


func test_a_small_turn_leaves_the_panel_still() -> String:
	var spec: DevMenuSpec = DevMenuSpec.load_file()
	var start: Transform3D = DevMenu.placement(_turned(0.0), spec.distance_m, spec.offset_m)
	var head: Transform3D = _turned(20.0)
	var target: Transform3D = DevMenu.placement(head, spec.distance_m, spec.offset_m)
	var follow: ViewFollow = ViewFollow.new()
	var at: Transform3D = _run(follow, start, target, head, 30)
	return "" if at == start and not follow.moving else "a 20 degree turn moved the panel"


func test_a_wide_turn_brings_the_panel_back_in_front_and_it_settles() -> String:
	var spec: DevMenuSpec = DevMenuSpec.load_file()
	var start: Transform3D = DevMenu.placement(_turned(0.0), spec.distance_m, spec.offset_m)
	var head: Transform3D = _turned(70.0)
	var target: Transform3D = DevMenu.placement(head, spec.distance_m, spec.offset_m)
	var follow: ViewFollow = ViewFollow.new()
	var first: Transform3D = follow.step(start, target, head)
	if first.origin.distance_to(target.origin) >= start.origin.distance_to(target.origin) or first == target:
		return "the first frame did not ease toward the view: it jumped or stayed"
	var at: Transform3D = _run(follow, first, target, head, 120)
	if not at.is_equal_approx(target) or follow.moving:
		return "after two seconds the panel is %s off its place, moving %s" % [
			at.origin.distance_to(target.origin), follow.moving]
	return ""


func test_level_keeps_the_heading_and_drops_pitch_and_roll() -> String:
	var head: Transform3D = Transform3D(Basis.from_euler(Vector3(deg_to_rad(-50.0), deg_to_rad(30.0),
		deg_to_rad(15.0))), Vector3(1.0, 1.0, 1.0))
	var level: Transform3D = ViewFollow.level(head)
	var want: Basis = Basis(Vector3.UP, deg_to_rad(30.0))
	if not level.basis.is_equal_approx(want) or level.origin != head.origin:
		return "level gave %s" % level
	var down: Transform3D = ViewFollow.level(_turned(0.0, -90.0))
	return "" if down.basis.is_equal_approx(Basis.IDENTITY) else "looking straight down gave %s" % down.basis


func test_the_open_menu_follows_the_rig_camera_when_the_head_turns_away() -> String:
	var rig: Node3D = Node3D.new()
	var camera: Node3D = Node3D.new()
	camera.name = "Camera"
	rig.add_child(camera)
	camera.transform = _turned(0.0)
	var menu: DevMenu = DevMenu.new()
	rig.add_child(menu)
	menu.place(camera.transform)
	menu.open("")
	var opened: Transform3D = menu.transform
	camera.transform = _turned(-80.0)
	for frame: int in 120:
		menu.update({})
	var want: Transform3D = menu.target(camera.transform)
	var got: Transform3D = menu.transform
	rig.free()
	if opened.is_equal_approx(want):
		return "the test turn did not change where the menu belongs"
	return "" if got.is_equal_approx(want) else "the menu stayed %.2f m from the view" % got.origin.distance_to(want.origin)


func test_the_sign_waits_on_the_heads_heading_and_follows_it_while_shown() -> String:
	var sign: UpdateSign = UpdateSign.new()
	var ahead: Transform3D = sign.transform
	sign.follow_head(Transform3D.IDENTITY)
	if not sign.transform.is_equal_approx(ahead):
		return "looking ahead, the sign moved from its place in the file"
	var turned: Transform3D = Transform3D(Basis(Vector3.UP, deg_to_rad(90.0)), Vector3.ZERO)
	sign.follow_head(turned)
	var hidden_at: Transform3D = sign.transform
	sign.show_version("abc1234")
	sign.follow_head(Transform3D.IDENTITY)  # Back ahead: the shown sign is 90 degrees off.
	for frame: int in 120:
		sign.follow_head(Transform3D.IDENTITY)
	var shown_at: Transform3D = sign.transform
	var height: float = sign.look.position_m.y
	sign.free()
	if not hidden_at.is_equal_approx(UpdateSign.facing(Basis(Vector3.UP, deg_to_rad(90.0)) * sign_position())):
		return "hidden, the sign did not wait on the head's heading"
	if not shown_at.is_equal_approx(ahead) or not is_equal_approx(shown_at.origin.y, height):
		return "shown, the sign did not come back in front: %s" % shown_at.origin
	return ""


static func sign_position() -> Vector3:
	return UpdateSignLook.load_file().position_m
