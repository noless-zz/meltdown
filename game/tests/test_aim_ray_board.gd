extends RefCounted

## The aim ray on the open checklist board (#2260, DEV-6, PLT-5, CRW-2, ARC-3,
## MP-2): it ends with its dot on the face of the button the board's pick
## (`ChecklistBoard.button_at`) chooses, at the base and in flight; fades at
## its length when no button is picked; and behaves as before once the board
## is pinned to one line or closed. Finding the ray writes nothing.

const Places: GDScript = preload("res://tests/test_aim_ray_places.gd")
const EPSILON: float = 0.0005
## The head the board opens in front of, and where a right hand rests below it.
const HEAD: Transform3D = Transform3D(Basis.IDENTITY, Vector3(0.0, 1.6, 0.0))
const HAND: Vector3 = Vector3(0.2, 1.3, -0.3)
const VIEW: Dictionary = {
	"text": "Fly through the first door.",
	"rows": [{"text": "Fly through the first door.", "state": "open", "current": true}],
	"buttons": [
		{"name": "pass", "text": "Pass"},
		{"name": "fail", "text": "Fail"},
		{"name": "close", "text": "Close"},
	],
}


static func _aim_at(origin: Vector3, target: Vector3) -> Transform3D:
	var along: Vector3 = (target - origin).normalized()
	var up: Vector3 = Vector3.UP if absf(along.dot(Vector3.UP)) < 0.99 else Vector3.BACK
	return Transform3D(Basis.looking_at(along, up), origin)


## A rig as `Places._rig` hangs it, with an aim ray and the checklist page open on its board.
static func _rig_with_board() -> Array:
	var rig: Node3D = Places._rig()
	var ray: AimRay = AimRay.new()
	rig.add_child(ray)
	var page: ChecklistPage = ChecklistPage.new()
	rig.add_child(page)
	page.show_board(VIEW, HEAD)
	return [rig, ray, page]


## A point on button `name`'s face, shifted by `shift` from its centre, in the rig's space.
static func _on_button(page: ChecklistPage, name: String, shift: Vector2 = Vector2.ZERO) -> Vector3:
	var board: ChecklistBoard = page.board
	var at: Vector2 = board.spec.button_centre(board.button_names.find(name), board.button_names.size()) + shift
	return page.transform * board.transform * Vector3(at.x, at.y, 0.0)


## "" when every button is picked and the ray ends with its dot on its face, and the place is `where`.
static func _ends_on_each_button(rig: Node3D, ray: AimRay, page: ChecklistPage, where: String) -> String:
	for name: String in page.board.button_names:
		var target: Vector3 = _on_button(page, name, page.board.spec.button_size_m * 0.2)
		var aim: Transform3D = _aim_at(HAND, target)
		if page.button_at(aim) != name:
			return "aiming at %s the board picked \"%s\"" % [name, page.button_at(aim)]
		var found: Dictionary = ray.targets.find(rig, aim)
		if str(found["where"]) != where:
			return "aiming at %s the place was '%s', not '%s'" % [name, found["where"], where]
		ray.follow(rig, aim, true)
		if not ray.visible or not ray.shows_dot():
			return "aiming at %s the ray showed no dot" % name
		if ray.end_point().distance_to(target) > EPSILON:
			return "aiming at %s the ray ends at %s, not on the button at %s" % [name, ray.end_point(), target]
	return ""


func test_in_flight_the_ray_ends_on_the_pointed_button() -> String:
	var parts: Array = _rig_with_board()
	var problem: String = _ends_on_each_button(parts[0], parts[1], parts[2], AimTargets.WHERE_BOARD)
	(parts[0] as Node3D).free()
	return problem


func test_at_the_base_the_ray_ends_on_the_button_not_the_station_behind() -> String:
	var parts: Array = _rig_with_board()
	Places._open_base(parts[0])
	var problem: String = _ends_on_each_button(parts[0], parts[1], parts[2], AimTargets.WHERE_BASE)
	(parts[0] as Node3D).free()
	return problem


func test_no_button_picked_the_ray_fades_at_its_length() -> String:
	var parts: Array = _rig_with_board()
	var rig: Node3D = parts[0]
	var ray: AimRay = parts[1]
	var page: ChecklistPage = parts[2]
	var problem: String = ""
	var misses: Dictionary[String, Transform3D] = {
		"far past the board's side": _aim_at(HAND, page.transform * Vector3(page.board.spec.width_m * 3.0, 0.0, 0.0)),
		"away from the board": _aim_at(HAND, HAND + Vector3.BACK),
	}
	for base: bool in [false, true]:
		if base:
			Places._open_base(rig)
		for what: String in misses:
			var aim: Transform3D = misses[what]
			ray.follow(rig, aim, true)
			if page.button_at(aim) != "":
				problem = "aiming %s the board picked %s" % [what, page.button_at(aim)]
			elif ray.targets.find(rig, aim)["hit"] != null:
				problem = "aiming %s the ray landed on something behind the board" % what
			elif not ray.visible or ray.shows_dot():
				problem = "aiming %s the ray did not show and fade at its length" % what
			if problem != "":
				return _done(rig, ("at the base, " if base else "in flight, ") + problem)
	return _done(rig, "")


func test_pinned_or_closed_the_ray_behaves_as_before() -> String:
	var parts: Array = _rig_with_board()
	var rig: Node3D = parts[0]
	var ray: AimRay = parts[1]
	var page: ChecklistPage = parts[2]
	var aim: Transform3D = _aim_at(HAND, _on_button(page, "pass"))
	page.show_pinned("Fly through the first door.", HEAD)
	ray.follow(rig, aim, true)
	if ray.visible:
		return _done(rig, "in flight the ray shows with the board pinned to one line")
	page.hide_page()
	ray.follow(rig, aim, true)
	if ray.visible:
		return _done(rig, "in flight the ray shows with the board closed")
	Places._open_base(rig)
	var bare: Node3D = Places._rig()
	Places._open_base(bare)
	var expected: Variant = AimTargets.new().find(bare, aim)["hit"]
	bare.free()
	var found: Dictionary = ray.targets.find(rig, aim)
	if str(found["where"]) != AimTargets.WHERE_BASE or found["hit"] != expected:
		return _done(rig, "at the base with the board closed the ray lands at %s, not %s as without a board" % [
			found["hit"], expected])
	return _done(rig, "")


func test_finding_the_ray_on_the_board_writes_nothing() -> String:
	var parts: Array = _rig_with_board()
	var rig: Node3D = parts[0]
	var page: ChecklistPage = parts[2]
	var before_page: Transform3D = page.transform
	var before_view: Dictionary = page.board.shown_view().duplicate(true)
	var aim: Transform3D = _aim_at(HAND, _on_button(page, "fail"))
	(parts[1] as AimRay).targets.find(rig, aim)
	(parts[1] as AimRay).follow(rig, aim, true)
	var problem: String = ""
	if not page.transform.is_equal_approx(before_page) or page.board.shown_view() != before_view:
		problem = "finding the ray moved or redrew the board"
	elif rig.transform != Transform3D.IDENTITY or page.pinned or not page.visible:
		problem = "finding the ray moved the rig or pinned or closed the page"
	return _done(rig, problem)


static func _done(rig: Node3D, problem: String) -> String:
	rig.free()
	return problem
