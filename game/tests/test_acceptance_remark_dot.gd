extends RefCounted

## The red recording dot looked for in a picture (`AcceptanceRemarkDot`, #2901,
## DEV-7, DEV-6, decision record 0005), on pictures painted here, and what the
## `remark_at_base` and `remark_at_shaft_choice` steps make of it.

const CHECK: GDScript = preload("res://acceptance/checks/remark_check.gd")
const MARK_CHECKS: GDScript = preload("res://tests/remark_mark_checks.gd")
const SIZE: Vector2i = Vector2i(960, 540)
const WALL: Color = Color(0.2, 0.18, 0.16)
const KEPT: Array = [AcceptanceReport.RESULT_PASS, "kept"]


static func _view() -> Dictionary:
	return {"projection": Projection.create_perspective(75.0, float(SIZE.x) / float(SIZE.y), 0.05, 100.0),
		"pose": Transform3D(Basis(Vector3.UP, 0.4), Vector3(3.0, 1.0, -2.0))}


static func _at() -> Vector3:
	return (_view()["pose"] as Transform3D) * RemarkMark.OFFSET


## The dot's middle in the picture, worked out by hand from the 75 degree view.
static func _middle() -> Vector2:
	var pixels_per_tan: float = SIZE.y * 0.5 / tan(deg_to_rad(37.5))
	return Vector2(SIZE) * 0.5 + Vector2(RemarkMark.OFFSET.x, -RemarkMark.OFFSET.y) / -RemarkMark.OFFSET.z * pixels_per_tan


## A picture of a dark wall with a disc of `colour` in it, `radius` pixels wide from `centre`.
static func _picture(centre: Vector2, radius: float, colour: Color) -> Image:
	var image: Image = Image.create(SIZE.x, SIZE.y, false, Image.FORMAT_RGB8)
	image.fill(WALL)
	for y: int in range(maxi(0, floori(centre.y - radius)), mini(SIZE.y, ceili(centre.y + radius) + 1)):
		for x: int in range(maxi(0, floori(centre.x - radius)), mini(SIZE.x, ceili(centre.x + radius) + 1)):
			if (Vector2(x, y) + Vector2(0.5, 0.5)).distance_to(centre) <= radius:
				image.set_pixel(x, y, colour)
	return image


static func _problem(image: Image) -> String:
	return AcceptanceRemarkDot.problem(AcceptanceRemarkDot.red_share(image, _view(), _at()))


func test_the_dot_is_found_where_it_hangs_and_nowhere_else() -> String:
	var radius: float = SIZE.y * 0.5 / tan(deg_to_rad(37.5)) * RemarkMark.RADIUS_M / -RemarkMark.OFFSET.z
	var found: String = _problem(_picture(_middle(), radius, RemarkMark.COLOUR))
	if found != "":
		return "the dot in its place: %s" % found
	if not _problem(_picture(_middle(), radius, WALL)).contains("not drawn"):
		return "a picture without the dot passes"
	if not _problem(_picture(_middle() + Vector2(40.0, 0.0), radius, RemarkMark.COLOUR)).contains("not drawn"):
		return "a dot elsewhere passes"
	if not _problem(_picture(_middle(), radius, Color(0.95, 0.6, 0.1))).contains("not drawn"):
		return "an orange lamp passes for the dot"
	if not _problem(_picture(_middle(), radius * 6.0, RemarkMark.COLOUR)).contains("told from"):
		return "a red wall passes for the dot"
	return ""


func test_a_dot_outside_the_picture_is_a_problem() -> String:
	var picture: Image = _picture(_middle(), 4.0, RemarkMark.COLOUR)
	for at: Vector3 in [Vector3(0.0, 0.0, 1.0), Vector3(-5.0, 0.0, -0.6)]:
		var share: float = AcceptanceRemarkDot.red_share(picture, _view(), (_view()["pose"] as Transform3D) * at)
		if not AcceptanceRemarkDot.problem(share).contains("outside"):
			return "a dot at %s gives a share of %.2f" % [at, share]
	return ""


func test_the_step_fails_without_the_dot_and_skips_without_a_picture() -> String:
	var measured: Dictionary = {}
	var seen: Dictionary = {AcceptanceRemarkDot.SHOT: "a.png", AcceptanceRemarkDot.PROBLEM: "",
		AcceptanceRemarkDot.UNJUDGED: "", AcceptanceRemarkDot.SHARE: 0.9}
	if CHECK._dot_verdict(seen, KEPT, measured)[0] != AcceptanceReport.RESULT_PASS or measured.get("dot_red_share") != 0.9:
		return "a dot seen does not pass: %s" % measured
	var missing: Dictionary = seen.duplicate()
	missing[AcceptanceRemarkDot.PROBLEM] = AcceptanceRemarkDot.problem(0.0)
	if CHECK._dot_verdict(missing, KEPT, measured)[0] != AcceptanceReport.RESULT_FAIL:
		return "a picture without the dot does not fail the step"
	if CHECK._dot_verdict({}, KEPT, measured)[0] != AcceptanceReport.RESULT_FAIL:
		return "a dot that never showed does not fail the step"
	var unread: Dictionary = AcceptanceRemarkDot._unread("nothing is drawn")
	if CHECK._dot_verdict(unread, KEPT, measured)[0] != AcceptanceReport.RESULT_SKIPPED:
		return "without a picture the step is not skipped"
	return ""


## `remark_mark_checks.gd` itself: what draws over the dot, or a camera that leaves it out, is noticed.
func test_a_screen_over_the_dot_is_noticed() -> String:
	var main: Node3D = Node3D.new()
	var rig: Node3D = Node3D.new()
	rig.name = "XRRig"
	main.add_child(rig)
	var camera: Camera3D = Camera3D.new()
	camera.name = "Camera"
	rig.add_child(camera)
	var mark: RemarkMark = RemarkMark.hang_under(camera)
	var screen: Label3D = Label3D.new()
	screen.render_priority = Material.RENDER_PRIORITY_MAX
	screen.position = Vector3(0.0, 0.0, -0.3)
	main.add_child(screen)
	var problem: String = "" if MARK_CHECKS.shown_problem(main, mark).contains("hidden") else "a hidden mark is not noticed"
	mark.visible = true
	if problem == "":
		problem = MARK_CHECKS.shown_problem(main, mark)
	screen.sorting_offset = RemarkMark.SORTING_OFFSET + 1.0
	if problem == "" and not MARK_CHECKS.shown_problem(main, mark).contains("draws over"):
		problem = "a screen that draws after the mark is not noticed"
	screen.visible = false
	camera.cull_mask = HubRoom.SHOWN_MASK
	if problem == "":
		problem = MARK_CHECKS.shown_problem(main, mark)
	mark.layers = 1
	if problem == "" and not MARK_CHECKS.shown_problem(main, mark).contains("layers"):
		problem = "a mark the base's camera leaves out is not noticed"
	main.free()
	return problem
