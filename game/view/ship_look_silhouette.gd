class_name ShipLookSilhouette
extends RefCounted

## The agreed outline of `ShipLook` (#2372, GFX-2, NAM-3, ARC-4, PRF-5): the
## optional `silhouette` object of `view/ship_look.json`,
##
##     "silhouette": {"span_per_length": r, "height_per_span": f,
##                    "pod_at": p, "max_triangles": n}
##
## The ship is compact, wide and low with side gun pods (`docs/art-direction.md`,
## "the ship"). These numbers hold the pieces to that shape, so a later edit of
## the data cannot drift back to a long, narrow hull unnoticed. The outline is
## the hull's own pieces; the canopy is left out of it, since its size is the
## cockpit window's (`ShipLookCanopy`) and the glass style's bubble stands
## well above any low hull:
## - the span (across X) is at least `span_per_length` times the length (Z);
## - the height (Y) is at most `height_per_span` of the span;
## - each side has a pod: a piece longer than it is wide whose centre lies at
##   least `pod_at` of the half span out from the centre line;
## - the whole drawn ship, canopy included, is at most `max_triangles`.
## It is kept apart from `ShipLook` because it measures a built `ShipModel`
## (meshes and their bounds) rather than reading fields.

const KEYS: Array[String] = ["span_per_length", "height_per_span", "pod_at", "max_triangles"]
const RATIO_RANGE: Array[float] = [0.1, 4.0]
const POD_RANGE: Array[float] = [0.0, 1.0]
const TRIANGLE_RANGE: Array[float] = [12.0, 5000.0]


## The silhouette in `raw` as {"span_per_length", "height_per_span", "pod_at":
## floats, "max_triangles": int}, or a String naming the bad field.
static func parse(raw: Variant) -> Variant:
	if typeof(raw) != TYPE_DICTIONARY:
		return "\"silhouette\" must be an object"
	var data: Dictionary = raw
	var problem: String = PickupModel._keys("silhouette", data, KEYS, [])
	var ranges: Dictionary = {"span_per_length": RATIO_RANGE, "height_per_span": RATIO_RANGE,
		"pod_at": POD_RANGE, "max_triangles": TRIANGLE_RANGE}
	for key: String in KEYS:
		if problem == "":
			problem = MinerLook.check_number("silhouette.%s" % key, data[key], ranges[key])
	if problem != "":
		return problem
	return {"span_per_length": float(data["span_per_length"]), "height_per_span": float(data["height_per_span"]),
		"pod_at": float(data["pod_at"]), "max_triangles": int(data["max_triangles"])}


## The hull's pieces of `model`: every piece but the canopy's.
static func hull_pieces(model: ShipModel) -> Array[MeshInstance3D]:
	var hull: Array[MeshInstance3D] = []
	for piece: MeshInstance3D in model.pieces():
		if not model.canopy_pieces().has(piece):
			hull.append(piece)
	return hull


## The ship space bounds of the hull's pieces of `model`.
static func bounds(model: ShipModel) -> AABB:
	var box: AABB = AABB()
	var first: bool = true
	for piece: MeshInstance3D in hull_pieces(model):
		var piece_box: AABB = piece.transform * piece.mesh.get_aabb()
		box = piece_box if first else box.merge(piece_box)
		first = false
	return box


## Span, length and height of `model`'s hull in metres, and how many pods sit out
## on its left and right.
static func measure(model: ShipModel, pod_at: float) -> Dictionary:
	var box: AABB = bounds(model)
	var centre_x: float = box.get_center().x
	var reach: float = box.size.x * 0.5 * pod_at
	var left: int = 0
	var right: int = 0
	for piece: MeshInstance3D in hull_pieces(model):
		var piece_box: AABB = piece.transform * piece.mesh.get_aabb()
		if piece_box.size.z <= piece_box.size.x:
			continue
		var out: float = piece_box.get_center().x - centre_x
		left += 1 if out <= -reach else 0
		right += 1 if out >= reach else 0
	return {"span": box.size.x, "length": box.size.z, "height": box.size.y, "left_pods": left, "right_pods": right}


## Why `model` breaks `silhouette` (`parse`'s), or "" when it keeps to it.
static func check(model: ShipModel, silhouette: Dictionary) -> String:
	var size: Dictionary = measure(model, silhouette["pod_at"])
	if size["span"] < size["length"] * silhouette["span_per_length"]:
		return "span %.2f m is under %.2f of the length %.2f m" % [size["span"], silhouette["span_per_length"], size["length"]]
	if size["height"] > size["span"] * silhouette["height_per_span"]:
		return "height %.2f m is over %.2f of the span %.2f m" % [size["height"], silhouette["height_per_span"], size["span"]]
	if size["left_pods"] == 0 or size["right_pods"] == 0:
		return "a side has no pod (%d left, %d right)" % [size["left_pods"], size["right_pods"]]
	var triangles: int = int(model.cost()["triangles"])
	if triangles > silhouette["max_triangles"]:
		return "%d triangles, over the %d allowed (PRF-5)" % [triangles, silhouette["max_triangles"]]
	return ""
