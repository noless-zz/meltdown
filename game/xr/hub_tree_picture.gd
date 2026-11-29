class_name HubTreePicture
extends Node3D

## The Workbench's tech tree filling its screen (#1556, CRW-2, GFX-2; the
## owner's "icon and graphics should be bigger design than text"). The hub
## file's `craft_tree` section lays the nodes out large across the face; this
## adds, behind them, a band per branch in that branch's colour with a
## brighter stripe on top, so weapons, defence, engines and utility are told
## apart by place (the gap between bands) and by colour, and, under the tree,
## the selected node's caption (`HubTreeCaptionView`): its name and numbers,
## and its cost as component icons with have / need. The screen's rows of
## words give way to it (`HubStationScreen.quiet_rows`), so nothing but the
## selected node is described in words.
##
## It hangs on the tree view and draws the hub text's tree drawing: it
## reads no profile, writes no simulation state (MP-2) and reads no comfort
## setting (ARC-3). The stick, the press and the aim go through the same hub
## text as before; the crafting moment flies the caption's cost icons.

const NODE_NAME: String = "Picture"
## Behind the tree's edges (`HubTreeView.EDGE_Z_M`), in front of the face.
const BAND_Z_M: float = 0.0005
const STRIPE_Z_M: float = 0.0008

## The part of the face the picture paints (`HubTreePaint.share_of`): node
## frames and icons, edges, the selected ring, cost icons and short rings,
## stripes, and bands that stand out from the screen; words left out. Counted
## on the first read after a `fit` and kept until the next, so a stick step
## counts nothing (PRF-2).
var picture_share: float:
	get:
		if _share < 0.0:
			_share = HubTreePaint.share_of(_planned) if visible and not _planned.is_empty() else 0.0
		return _share
## The nodes' own part of the face, frames and icons only: what the bands leave
## out. Cheap, so it is worked out on every `fit`.
var node_share: float = 0.0
## Branch to its band and stripe, made once.
var bands: Dictionary[String, MeshInstance3D] = {}
var stripes: Dictionary[String, MeshInstance3D] = {}
var caption: HubTreeCaptionView

var _look: Dictionary
var _screen_color: Color
var _band_rects: Array[Rect2] = []
var _face: Vector2 = Vector2.ONE
var _planned: Dictionary = {}
var _share: float = -1.0


func _init(icons: HubIcons, screen: Dictionary, layers: int, look: Dictionary = HubTreeLook.load_file()) -> void:
	name = NODE_NAME
	_look = look
	_screen_color = screen["screen_color"]
	for branch: String in UpgradeDef.BRANCHES:
		bands[branch] = HubFlat.box(Vector3.ZERO, Vector3.ONE, (look["band_colors"] as Dictionary)[branch], layers, "Band_%s" % branch)
		stripes[branch] = HubFlat.box(Vector3.ZERO, Vector3.ONE, (look["stripe_colors"] as Dictionary)[branch], layers, "Stripe_%s" % branch)
		add_child(bands[branch])
		add_child(stripes[branch])
	caption = HubTreeCaptionView.new(icons, screen, layers)
	add_child(caption)


## Whether `drawing` (a hub text's) is the tree with nodes: the state the
## picture fills the face in. The Parts Locker's face has none.
static func fills(drawing: Dictionary) -> bool:
	return str(drawing.get("kind", "")) == "tree" and not (drawing.get("nodes", []) as Array).is_empty()


## Places the bands and the caption for `drawing` on a face of `face` metres.
func fit(drawing: Dictionary, face: Vector2) -> void:
	_face = face
	visible = fills(drawing)
	_band_rects.clear()
	_planned = {}
	_share = -1.0
	if not visible:
		node_share = 0.0
		return
	var top: float = _look["band_top_m"]
	var bottom: float = _look["band_bottom_m"]
	var stripe: float = _look["band_stripe_m"]
	for branch: String in bands:
		bands[branch].visible = false
		stripes[branch].visible = false
	var colors: Array[Color] = []
	var stripe_rects: Array[Rect2] = []
	for band: Dictionary in drawing.get("bands", []):
		var branch: String = band["branch"]
		var width: float = float(band["right"]) - float(band["left"])
		var middle: float = (float(band["right"]) + float(band["left"])) * 0.5
		bands[branch].visible = true
		bands[branch].position = Vector3(middle, (top + bottom) * 0.5, BAND_Z_M)
		bands[branch].scale = Vector3(width, top - bottom, HubIcon.THICK_M)
		stripes[branch].visible = stripe > 0.0
		stripes[branch].position = Vector3(middle, top - stripe * 0.5, STRIPE_Z_M)
		stripes[branch].scale = Vector3(width, maxf(stripe, 0.0001), HubIcon.THICK_M)
		_band_rects.append(Rect2(Vector2(float(band["left"]), bottom), Vector2(width, top - bottom)))
		colors.append((_look["band_colors"] as Dictionary)[branch])
		if stripe > 0.0:
			stripe_rects.append(Rect2(Vector2(float(band["left"]), top - stripe), Vector2(width, stripe)))
	var selected_x: float = 0.0
	var size: float = drawing["node_size_m"]
	var node_area: float = 0.0
	for node: Dictionary in drawing["nodes"]:
		if node["selected"]:
			selected_x = (node["at"] as Vector2).x
		node_area += _node_area(str(node["state"]), size)
	caption.show_caption(drawing.get("caption", {}), selected_x, half_window(drawing), _look)
	var icons: Array[Rect2] = []
	for icon: HubIcon in caption.cost_icons:
		icons.append(Rect2(Vector2(icon.position.x, icon.position.y) - Vector2.ONE * icon.size_m * 0.5, Vector2.ONE * icon.size_m))
	_planned = HubTreePaint.plan(drawing, face, _band_rects, stripe_rects, colors, icons, caption.short_rings(),
		caption.word_boxes(), _look, _screen_color)
	node_share = node_area / (face.x * face.y)


## Half the face's width the tree may use: its bands' outer edges.
static func half_window(drawing: Dictionary) -> float:
	var half: float = 0.0
	for band: Dictionary in drawing.get("bands", []):
		half = maxf(half, maxf(absf(float(band["left"])), absf(float(band["right"]))))
	return half


## A node's frame or icon area: square frame built, round frame ready, the
## smaller unframed icon locked (`HubTreeView`'s shapes).
static func _node_area(state: String, size: float) -> float:
	match state:
		HubTreeView.BUILT:
			return pow(size * HubTreeView.SQUARE, 2.0)
		HubTreeView.READY:
			return PI * pow(size * HubTreeView.ROUND * 0.5, 2.0)
	return pow(size * HubTreeView.LOCKED_SCALE, 2.0)


func min_picture_share() -> float:
	return _look["min_picture_share"]


func min_node_share() -> float:
	return _look["min_node_share"]


## How far each band placed now stands out from the screen, by branch.
func band_contrasts() -> Dictionary[String, float]:
	var out: Dictionary[String, float] = {}
	for branch: String in bands:
		if bands[branch].visible:
			out[branch] = HubScreenMeasure.contrast((_look["band_colors"] as Dictionary)[branch], _screen_color)
	return out


func min_icon_deg() -> float:
	return _look["min_icon_deg"]


## What is wrong with the filled tree, or "": the share against the look
## file's least, the nodes' own share against theirs (so the bands cannot
## carry a tree of tiny nodes), and any caption line taller than the icon it describes (a
## cost icon, or the node, `size` across). Shared by the unit tests and the
## `workbench_look` check.
func problem(size: float) -> String:
	if not visible:
		return "the tree does not fill the face"
	if picture_share < min_picture_share():
		return "the picture paints %.3f of the face, the look file asks %.2f" % [picture_share, min_picture_share()]
	if node_share < min_node_share():
		return "the nodes paint %.3f of the face, the look file asks %.2f" % [node_share, min_node_share()]
	if caption.visible and caption.line_m() > minf(size, float(_look["cost_icon_m"])):
		return "a caption line is %.4f m tall, over the %.4f m node or the %.4f m cost icon" % [
			caption.line_m(), size, _look["cost_icon_m"]]
	return ""
