class_name HubFittingPicture
extends Node3D

## The Fitting Bay's picture filling its screen (#1555, CRW-2, GFX-2; the
## owner's "icon and graphics should be bigger design than text"). While the
## pilot picks a slot, the ship `HubFittingView` drew is scaled to the face
## (`HubFittingFill`), every slot's icon is drawn large and an empty slot is an
## empty socket. On a row that is no slot (strip, the summary) and while
## choosing an item, the bay is as #1366 and #1385 drew it.
##
## Since #1649 the bay follows the home base's one station template
## (`HubStationTemplate`, #1647) as the Workbench does: the ship fills the
## template's picture side, its share of paint measured over that side, and
## the selected slot's card (`HubItemCardView`) stands in the template's card
## box with the same rows: what the part does, what slot it takes and what is
## fitted now (`HubFitCaption.card`). The screen's own rows give way to the
## card, so the slot is said once.
##
## It hangs on the view and only moves and scales what the view drew: it reads
## `HubText.drawing()`'s data, writes no simulation state (MP-2) and reads no
## comfort setting (ARC-3). The stick, the press and the aim go through the
## same hub text as before.

const NODE_NAME: String = "Picture"
## The view's ring round the selected slot, and where the picture puts it: in
## front of the hull (the view left it behind, so it showed only where a slot
## hangs over the hull's edge) and behind the slot's icon.
const RING_NAME: String = "Selected"
const RING_Z_M: float = -0.0005

## Whether the picture fills the template's picture side now.
var filled: bool = false
## The part of the face the drawing paints (`HubFittingFill.share_of`), 0
## while not filled. Counted the first time it is read after a `fit` and kept
## until the next, so the redraws on every stick step and aim change count
## nothing (PRF-2); only the tests and the `fitting_look` check read it.
var picture_share: float:
	get:
		if _share < 0.0:
			_share = HubFittingFill.share_of(planned) if filled else 0.0
		return _share
var hull_share: float = 0.0
## A slot icon's size on the face, metres, and the last plan made.
var icon_m: float = 0.0
var planned: Dictionary = {}
## The selected slot's card in the template's card box.
var card: HubItemCardView
## How far right of the face's middle the ship's picture side is centred.
var offset_x: float = 0.0

var _look: Dictionary
var _template: Dictionary
var _share: float = -1.0


func _init(icons: HubIcons, screen: Dictionary, layers: int, look: Dictionary = HubFittingLook.load_file(),
		template: Dictionary = HubStationTemplate.load_file()) -> void:
	name = NODE_NAME
	_look = look
	_template = template
	card = HubItemCardView.new(icons, screen, layers, template)
	add_child(card)


## Whether `drawing` (a hub text's) is the bay's ship with a slot selected:
## the state the picture fills the face in.
static func fills(drawing: Dictionary) -> bool:
	return drawing.has("slots") and not drawing.get("choosing", true) \
		and (drawing.get("board", {}) as Dictionary).is_empty() \
		and not (drawing.get("caption", {}) as Dictionary).is_empty()


## The rows the station's screen shows with `drawing`: none while the bay's
## picture, the crew's figures (`HubCrewPicture`, #1557) or the Logbook's
## gauges (`HubLogPicture`, #1558) fill the face (their card says the item),
## else `rows` as they are.
static func rows_for(drawing: Dictionary, rows: Array[String]) -> Array[String]:
	var none: Array[String] = []
	return none if fills(drawing) or HubCrewPicture.fills(drawing) or HubLogPicture.fills(drawing) else rows


## Has `view` (any station's drawing) draw `drawing`, then fills the face with
## it when it is the bay's ship. `HubStations._draw` calls this in place of
## the view's `show_drawing`, so the view's own file stays as it is.
static func draw(view: Node3D, drawing: Dictionary, shown: Array[Dictionary], first: int, face: Vector2,
		screen: Dictionary, icons: HubIcons) -> void:
	if view is HubBoardView and HubLogPicture.fills(drawing):
		HubLogPicture.draw(view as HubBoardView, drawing, shown, first, face, screen, icons)
		return
	if view is HubBoardView:
		HubCrewPicture.draw(view as HubBoardView, drawing, shown, first, face, screen, icons)
		return
	view.call("show_drawing", drawing, shown, first, face)
	var bay: HubFittingView = view as HubFittingView
	if bay == null:
		return
	var picture: HubFittingPicture = of(bay)
	if picture == null:
		picture = HubFittingPicture.new(icons, screen, HubRoom.LAYER_BIT)
		bay.add_child(picture)
	picture.fit(bay, drawing, face)


## The picture hung on `view`, or null before its first drawing.
static func of(view: HubFittingView) -> HubFittingPicture:
	return view.get_node_or_null(NODE_NAME) as HubFittingPicture if view != null else null


## Scales and places what `view` drew for `drawing` on the template's picture
## side of a face of `face` metres, with the selected slot's card beside it,
## or puts it back as the view left it when the picture does not fill.
func fit(view: HubFittingView, drawing: Dictionary, face: Vector2) -> void:
	filled = fills(drawing)
	_share = -1.0
	card.show_card({})
	offset_x = HubStationTemplate.picture_middle(_template)
	var spot_scale: Vector3 = Vector3.ONE
	if filled:
		planned = HubFittingFill.plan(drawing, HubStationTemplate.picture_size(_template, face), _look)
		var scale_by: Vector2 = planned["scale"]
		var origin: Vector2 = planned["origin"]
		icon_m = planned["icon_m"]
		hull_share = planned["hull_share"]
		view.ship.scale = Vector3(scale_by.x, scale_by.y, 1.0)
		view.ship.position = Vector3(origin.x + offset_x, origin.y, 0.0)
		# The icons stay round and take the look's size whatever the ship's stretch.
		var grown: float = icon_m / float(drawing["slot_size_m"])
		spot_scale = Vector3(grown / scale_by.x, grown / scale_by.y, 1.0)
		if planned["selected"] != "":
			card.show_card(drawing["caption"])
	else:
		planned = {}
		hull_share = 0.0
		icon_m = float(drawing.get("slot_size_m", 0.0))
		view.ship.scale = Vector3.ONE
	for slot: String in view.slot_nodes:
		view.slot_nodes[slot].scale = spot_scale
		var ring: Node3D = view.slot_nodes[slot].get_node_or_null(RING_NAME) as Node3D
		if ring != null:
			ring.position.z = RING_Z_M


## The least the look file asks of the picture's share.
func min_picture_share() -> float:
	return _look["min_picture_share"]


## The least angle the look file asks of a slot's icon from the seat.
func min_icon_deg() -> float:
	return _look["min_icon_deg"]


## What is wrong with the filled picture, or "": the share of the picture
## side against the look file's least, and a card line taller than the slot
## icon or the card icon it describes. Shared by the unit tests and the
## `fitting_look` check.
func problem() -> String:
	if not filled:
		return "the picture does not fill the face"
	if picture_share < min_picture_share():
		return "the drawing covers %.2f of the picture side, the look file asks %.2f" % [picture_share, min_picture_share()]
	if card.visible and card.line_m() > minf(icon_m, card.icon_m()):
		return "a card line of %.4f m is taller than the %.4f m slot icon or the %.4f m card icon" % [
			card.line_m(), icon_m, card.icon_m()]
	return ""
