extends RefCounted

## The Fitting Bay's `picture_share` is the part of the face actually painted
## (#1555 criterion 3, CRW-2, GFX-2): hull, icons and the selected ring, each
## spot once. A ship whose rectangle fills the face but whose drawing does not
## must not pass for one that covers it (the Reviewer's case on PR #1577).

const FACE: Vector2 = Vector2(0.344, 0.224)


## An X of two narrow bars reaches every margin, so its rectangle fills the box.
func test_a_thin_shape_spanning_the_face_is_not_counted_as_covering_it() -> String:
	var look: Dictionary = HubFittingLook.load_file().duplicate()
	var drawing: Dictionary = {"outline": [Vector2(-0.15, 0.05), Vector2(-0.13, 0.05), Vector2(0.0, 0.006),
		Vector2(0.13, 0.05), Vector2(0.15, 0.05), Vector2(0.01, 0.0), Vector2(0.15, -0.05), Vector2(0.13, -0.05),
		Vector2(0.0, -0.006), Vector2(-0.13, -0.05), Vector2(-0.15, -0.05), Vector2(-0.01, 0.0)],
		"slots": [{"slot": "a", "at": Vector2.ZERO, "selected": true}]}
	var planned: Dictionary = HubFittingFill.plan(drawing, FACE, look)
	var rectangle: float = (planned["picture"] as Rect2).get_area() / (FACE.x * FACE.y)
	if rectangle < float(look["min_picture_share"]):
		return "the X's rectangle covers only %.2f of the face, so the test proves nothing" % rectangle
	if float(planned["picture_share"]) >= float(look["min_picture_share"]):
		return "an X of thin bars is reported to cover %.2f of the face" % planned["picture_share"]
	if float(planned["picture_share"]) < float(planned["hull_share"]) - 0.01:
		return "the painted share %.3f is below the X's own area %.3f" % [planned["picture_share"], planned["hull_share"]]
	return ""


func test_overlapping_shapes_are_painted_once() -> String:
	var face: Vector2 = Vector2(0.2, 0.1)
	var square: PackedVector2Array = PackedVector2Array([Vector2(-0.05, -0.05), Vector2(0.05, -0.05),
		Vector2(0.05, 0.05), Vector2(-0.05, 0.05)])
	var inside: Array[Vector3] = [Vector3(0.0, 0.0, 0.02), Vector3(0.01, 0.0, 0.02)]
	var share: float = HubFittingFill.painted_share(square, inside, face)
	if absf(share - 0.5) > 0.005:
		return "a square of half the face with discs inside it paints %.3f, not 0.5" % share
	var on_the_edge: Array[Vector3] = [Vector3(0.05, 0.0, 0.02)]
	share = HubFittingFill.painted_share(square, on_the_edge, face)
	var expected: float = 0.5 + PI * 0.02 * 0.02 * 0.5 / (face.x * face.y)
	if absf(share - expected) > 0.01:
		return "a disc half outside the square paints %.3f, expected about %.3f" % [share, expected]
	return ""


func test_the_same_drawing_gives_the_same_share() -> String:
	var square: PackedVector2Array = PackedVector2Array([Vector2(-0.03, -0.02), Vector2(0.04, -0.02), Vector2(0.0, 0.03)])
	var discs: Array[Vector3] = [Vector3(0.05, 0.01, 0.015)]
	var first: float = HubFittingFill.painted_share(square, discs, FACE)
	for i: int in 3:
		if HubFittingFill.painted_share(square, discs, FACE) != first:
			return "the share of one drawing changed between counts"
	return ""
