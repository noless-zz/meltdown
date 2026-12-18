class_name HubTreePicture
extends Node3D

## The Workbench's tech tree filling its screen (#1556, CRW-2, GFX-2; the
## owner's "icon and graphics should be bigger design than text"). The hub
## file's `craft_tree` section lays the nodes out large; this adds, behind them,
## a band per branch in that branch's colour with a brighter stripe on top, so
## weapons, defence, engines and utility are told apart by place (the gap
## between bands) and by colour. The screen's rows of words give way to it
## (`HubStationScreen.quiet_rows`).
##
## Since #1647 the screen follows the home base's one station template
## (`HubStationTemplate`): the tree fills the template's picture side, which
## its window is as wide as, and the selected node's card (`HubItemCardView`)
## stands in the template's card box beside it. The picture's share of paint
## is measured over the picture side.
##
## Since #1709 the picture has the face's whole width and the card stands on
## an add-on panel under the screen; each band carries its branch's name at
## its foot (`legends`), so the colours have a legend.
##
## It hangs on the tree view and draws the hub text's tree drawing: it
## reads no profile, writes no simulation state (MP-2) and reads no comfort
## setting (ARC-3). The stick, the press and the aim go through the same hub
## text as before; the crafting moment flies the card's need icons.

const NODE_NAME: String = "Picture"
## Behind the tree's edges (`HubTreeView.EDGE_Z_M`), in front of the face.
const BAND_Z_M: float = 0.0005
const STRIPE_Z_M: float = 0.0008

## The part of the template's picture side the picture paints
## (`HubTreePaint.share_of`): node frames and icons, edges, the selected ring,
## stripes, and bands that stand out from the screen. Counted
## on the first read after a `fit` and kept until the next, so a stick step
## counts nothing (PRF-2).
var picture_share: float:
	get:
		if _share < 0.0:
			_share = HubTreePaint.share_of(_plan()) if visible and not _planned.is_empty() else 0.0
		return _share
## The nodes' own part of the picture side, frames and icons only: what the
## bands leave out. Cheap, so it is worked out on every `fit`.
var node_share: float = 0.0
## Branch to its band and stripe, made once.
var bands: Dictionary[String, MeshInstance3D] = {}
var stripes: Dictionary[String, MeshInstance3D] = {}
## Branch to the name written on its band's foot (#1709), made once.
var legends: Dictionary[String, Label3D] = {}
var card: HubItemCardView
## How far right of the face's middle the tree's middle is drawn (the
## template's picture side); the tree view moves its nodes by as much.
var offset_x: float = 0.0

var _look: Dictionary
var _template: Dictionary
var _screen_color: Color
var _screen: Dictionary
var _band_rects: Array[Rect2] = []
var _face: Vector2 = Vector2.ONE
## What `_plan` needs of the last `fit`: {"drawing", "stripes", "colors"}, {} when hidden.
var _planned: Dictionary = {}
var _share: float = -1.0


func _init(icons: HubIcons, screen: Dictionary, layers: int, look: Dictionary = HubTreeLook.load_file(),
		template: Dictionary = HubStationTemplate.load_file()) -> void:
	name = NODE_NAME
	_look = look
	_template = template
	_screen_color = screen["screen_color"]
	for branch: String in UpgradeDef.BRANCHES:
		bands[branch] = HubFlat.box(Vector3.ZERO, Vector3.ONE, (look["band_colors"] as Dictionary)[branch], layers, "Band_%s" % branch)
		stripes[branch] = HubFlat.box(Vector3.ZERO, Vector3.ONE, (look["stripe_colors"] as Dictionary)[branch], layers, "Stripe_%s" % branch)
		add_child(bands[branch])
		add_child(stripes[branch])
		legends[branch] = HubCardWords.label("Legend_%s" % branch, screen["text_color"], false, screen,
			int(look["legend_font_size"]), layers)
		add_child(legends[branch])
	_screen = screen
	card = HubItemCardView.new(icons, screen, layers, template)
	add_child(card)


## Whether `drawing` (a hub text's) is the tree with nodes: the state the
## picture fills the face in. The Parts Locker's face has none.
static func fills(drawing: Dictionary) -> bool:
	return str(drawing.get("kind", "")) == "tree" and not (drawing.get("nodes", []) as Array).is_empty()


## Places the bands and the card for `drawing` on a face of `face` metres.
func fit(drawing: Dictionary, face: Vector2) -> void:
	_face = HubStationTemplate.picture_size(_template, face)
	offset_x = HubStationTemplate.picture_middle(_template)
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
		legends[branch].visible = false
	var colors: Array[Color] = []
	var stripe_rects: Array[Rect2] = []
	for band: Dictionary in drawing.get("bands", []):
		var branch: String = band["branch"]
		var width: float = float(band["right"]) - float(band["left"])
		var middle: float = (float(band["right"]) + float(band["left"])) * 0.5
		bands[branch].visible = true
		bands[branch].position = Vector3(middle + offset_x, (top + bottom) * 0.5, BAND_Z_M)
		bands[branch].scale = Vector3(width, top - bottom, HubIcon.THICK_M)
		stripes[branch].visible = stripe > 0.0
		stripes[branch].position = Vector3(middle + offset_x, top - stripe * 0.5, STRIPE_Z_M)
		stripes[branch].scale = Vector3(width, maxf(stripe, 0.0001), HubIcon.THICK_M)
		_legend(branch, middle + offset_x, width, bottom)
		_band_rects.append(Rect2(Vector2(float(band["left"]), bottom), Vector2(width, top - bottom)))
		colors.append((_look["band_colors"] as Dictionary)[branch])
		if stripe > 0.0:
			stripe_rects.append(Rect2(Vector2(float(band["left"]), top - stripe), Vector2(width, stripe)))
	var size: float = drawing["node_size_m"]
	var node_area: float = 0.0
	for node: Dictionary in drawing["nodes"]:
		node_area += _node_area(str(node["state"]), size)
	card.show_card(drawing.get("caption", {}))
	_planned = {"drawing": drawing, "stripes": stripe_rects, "colors": colors}
	node_share = node_area / (_face.x * _face.y)


## The shapes the last `fit` paints, gathered only when the share is read (#2509).
func _plan() -> Dictionary:
	var none: Array[Rect2] = []
	var no_rings: Array[Vector3] = []
	return HubTreePaint.plan(_planned["drawing"], _face, _band_rects, _planned["stripes"], _planned["colors"], none,
		no_rings, none, _look, _screen_color)


## Writes `branch`'s name centred at `middle` across its band, `width` wide
## with its foot at `bottom`; a band scrolled narrower than the name shows none,
## as its neighbour's would be overwritten.
func _legend(branch: String, middle: float, width: float, bottom: float) -> void:
	var label: Label3D = legends[branch]
	var words: String = (_look["legend_names"] as Dictionary)[branch]
	var line: float = HubCardWords.line_m(_screen, label.font_size)
	var across: float = HubCardWords.width(words, _screen, label.font_size)
	if across + HubCardWords.PLATE_PAD_M * 2.0 > width:
		return
	HubCardWords.put(label, words, middle - across * 0.5, bottom + line * 0.5 + HubCardWords.PLATE_PAD_M * 2.0, _screen)


## The legend shown now: branch to {"text", "rect" (its box on the face, the
## picture's middle at `offset_x`)}.
func legend() -> Dictionary[String, Dictionary]:
	var out: Dictionary[String, Dictionary] = {}
	for branch: String in legends:
		var label: Label3D = legends[branch]
		if visible and label.visible:
			var across: float = HubCardWords.width(label.text, _screen, label.font_size)
			var line: float = HubCardWords.line_m(_screen, label.font_size)
			out[branch] = {"text": label.text, "rect": Rect2(Vector2(label.position.x - across * 0.5,
				label.position.y - line * 0.5), Vector2(across, line))}
	return out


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
## carry a tree of tiny nodes), and a card line taller than the icon it
## describes (a card icon, or the node, `size` across). Shared by the unit
## tests and the `workbench_look` check.
func problem(size: float) -> String:
	if not visible:
		return "the tree does not fill the face"
	if picture_share < min_picture_share():
		return "the picture paints %.3f of the face, the look file asks %.2f" % [picture_share, min_picture_share()]
	if node_share < min_node_share():
		return "the nodes paint %.3f of the face, the look file asks %.2f" % [node_share, min_node_share()]
	if card.visible and card.line_m() > minf(size, card.icon_m()):
		return "a card line is %.4f m tall, over the %.4f m node or the %.4f m card icon" % [
			card.line_m(), size, card.icon_m()]
	return ""
