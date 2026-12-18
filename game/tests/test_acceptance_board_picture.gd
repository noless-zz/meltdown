extends RefCounted

## The judgement that a board shows in its picture (#2652, DEV-6, CRW-2): a
## flat picture fails, a lettered one passes, what lies around a board seen at
## an angle does not count, and a part outside the picture is not judged.

const SIZE: Vector2i = Vector2i(320, 240)
const FACE: Rect2 = Rect2(-1.3, -1.3, 2.6, 2.6)
const BLACK: Color = Color(0.0, 0.01, 0.03)
const WALL: Color = Color(0.5, 0.45, 0.4)


## A camera at the origin looking along -z.
static func _view() -> Dictionary:
	return {"projection": Projection.create_perspective(90.0, float(SIZE.x) / float(SIZE.y), 0.05, 100.0),
		"pose": Transform3D.IDENTITY}


## A picture of a board's face at `face` on a bright wall: each pixel's ray is
## met with the face's plane, and inside the face `paint` gives the colour.
static func _picture(face: Transform3D, paint: Callable) -> Image:
	var image: Image = Image.create(SIZE.x, SIZE.y, false, Image.FORMAT_RGB8)
	var plane: Plane = Plane(face.basis.z, face.origin)
	for y: int in SIZE.y:
		for x: int in SIZE.x:
			var ray: Vector3 = Vector3(((x + 0.5) / SIZE.x * 2.0 - 1.0) * SIZE.x / SIZE.y, 1.0 - (y + 0.5) / SIZE.y * 2.0, -1.0)
			var hit: Variant = plane.intersects_ray(Vector3.ZERO, ray)
			var colour: Color = WALL
			if hit != null:
				var on_face: Vector3 = face.affine_inverse() * (hit as Vector3)
				if FACE.has_point(Vector2(on_face.x, on_face.y)):
					colour = paint.call(Vector2(on_face.x, on_face.y))
			image.set_pixel(x, y, colour)
	return image


static func _black(_at: Vector2) -> Color:
	return BLACK


## Light strokes a few centimetres wide on the dark face, as letters are.
static func _lettered(at: Vector2) -> Color:
	var in_line: bool = fposmod(at.y, 0.5) < 0.16
	return Color(0.85, 0.9, 1.0) if in_line and fposmod(at.x, 0.12) < 0.04 else BLACK


static func _judge(face: Transform3D, paint: Callable, part: Rect2 = FACE) -> Dictionary:
	return AcceptanceBoardPicture.measure(AcceptanceBoardPicture.colours(_picture(face, paint), _view(), face, part),
		AcceptanceViewFlatCheck.from_file())


static func _straight() -> Transform3D:
	return Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, -2.0))


## Turned half away, so the wall shows inside the rectangle around the board.
static func _turned() -> Transform3D:
	return Transform3D(Basis(Vector3.UP, deg_to_rad(50.0)), Vector3(-0.3, 0.1, -2.6))


func test_a_flat_board_fails_and_a_lettered_one_passes() -> String:
	for face: Transform3D in [_straight(), _turned()]:
		var flat: String = AcceptanceBoardPicture.problem("the board", _judge(face, _black))
		if not flat.contains("the board is one flat colour"):
			return "a black board at %s gave '%s'" % [face.origin, flat]
		var measured: Dictionary = _judge(face, _lettered)
		if AcceptanceBoardPicture.problem("the board", measured) != "":
			return "a lettered board at %s gave %s" % [face.origin, measured]
	return ""


func test_only_the_part_asked_for_is_judged() -> String:
	var lower_half: Callable = func(at: Vector2) -> Color: return _lettered(at) if at.y < 0.0 else BLACK
	var upper: Dictionary = _judge(_straight(), lower_half, Rect2(-1.3, 0.1, 2.6, 1.1))
	var lower: Dictionary = _judge(_straight(), lower_half, Rect2(-1.3, -1.2, 2.6, 1.1))
	if not bool(upper.get("flat", false)) or bool(lower.get("flat", true)):
		return "letters on the lower half only gave upper %s, lower %s" % [upper, lower]
	return ""


func test_a_board_out_of_the_picture_is_not_called_flat() -> String:
	for at: Vector3 in [Vector3(9.0, 0.0, -2.0), Vector3(0.0, 0.0, 2.0)]:  # To the side, and behind the eye.
		var measured: Dictionary = _judge(Transform3D(Basis.IDENTITY, at), _black)
		if measured.has("flat") or not AcceptanceBoardPicture.problem("the board", measured).contains("only 0%"):
			return "a board at %s gave %s" % [at, measured]
	return ""
