extends RefCounted

## How the Workbench's painted share is counted (#1556, CRW-2, GFX-2, PRF-2):
## each spot once, words left out, shapes by their own area, and only where
## the share is read, never on a redraw. Split from `test_hub_tree_picture.gd`
## in #1647.

const Stations: GDScript = preload("res://tests/test_hub_stations.gd")
const TreeView: GDScript = preload("res://tests/test_hub_tree_view.gd")


func test_a_painted_share_counts_each_spot_once_and_leaves_out_words() -> String:
	var face: Vector2 = Vector2(0.2, 0.1)
	var halves: Array[Rect2] = [Rect2(-0.1, -0.05, 0.1, 0.1), Rect2(-0.05, -0.05, 0.1, 0.1)]
	var none: Array[Rect2] = []
	var word: Array[Rect2] = [Rect2(-0.1, -0.05, 0.02, 0.1)]
	var icon: Array[Rect2] = [Rect2(-0.1, -0.05, 0.01, 0.1)]
	var overlap: float = _share({"rects": halves}, face)
	var worded: float = _share({"rects": halves, "words": word}, face)
	var iconed: float = _share({"rects": halves, "words": word, "icons": icon}, face)
	if not is_equal_approx(overlap, 0.75) or not is_equal_approx(worded, 0.65) or not is_equal_approx(iconed, 0.7):
		return "shares %s, %s, %s; expected 0.75, 0.65, 0.7" % [overlap, worded, iconed]
	# A disc, a ring and a line paint about their own area, not their box's.
	var disc: float = _share({"discs": [Vector3(0.0, 0.0, 0.03)]}, face)
	var ring: float = _share({"hoops": [Vector4(0.0, 0.0, 0.02, 0.03)]}, face)
	var line: float = _share({"lines": [Vector4(-0.08, -0.04, 0.08, 0.04)], "half_width": 0.002}, face)
	var area: float = face.x * face.y
	for each: Array in [[disc, PI * 0.0009], [ring, PI * 0.0005], [line, Vector2(0.16, 0.08).length() * 0.004]]:
		if absf(float(each[0]) * area - float(each[1])) > float(each[1]) * 0.12:
			return "a shape painted %.6f m², expected about %.6f m²" % [float(each[0]) * area, each[1]]
	return ""


func test_redrawing_the_tree_counts_no_cells() -> String:
	var opened: Array = TreeView._on_the_bench()
	var stations: HubStations = opened[1]
	var picture: HubTreePicture = stations.tree_view(HubCraftTree.STATION).picture
	var before: int = HubTreePaint.counts
	for i: int in 8:
		Stations._tap(stations, DevMenuModel.DOWN)
	if HubTreePaint.counts != before:
		return _done(stations, "eight stick steps counted the painted share %d times" % (HubTreePaint.counts - before))
	var first: float = picture.picture_share
	var again: float = picture.picture_share
	if HubTreePaint.counts != before + 1 or first != again:
		return _done(stations, "two reads counted %d times and gave %s, %s" % [HubTreePaint.counts - before, first, again])
	Stations._tap(stations, DevMenuModel.DOWN)
	var _read: float = picture.picture_share
	if HubTreePaint.counts != before + 2:
		return _done(stations, "a read after a stick step did not count afresh")
	return _done(stations, "")


static func _share(shapes: Dictionary, face: Vector2) -> float:
	var planned: Dictionary = {"face": face, "rects": [] as Array[Rect2], "discs": [] as Array[Vector3],
		"hoops": [] as Array[Vector4], "lines": [] as Array[Vector4], "half_width": 0.0,
		"icons": [] as Array[Rect2], "marks": [] as Array[Vector4], "words": [] as Array[Rect2]}
	planned.merge(shapes, true)
	return HubTreePaint.share_of(planned)



static func _done(stations: HubStations, problem: String) -> String:
	Stations._free(stations)
	return problem
