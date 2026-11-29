class_name HubFittingPicture
extends Node3D

## The Fitting Bay's picture filling its screen (#1555, CRW-2, GFX-2; the
## owner's "icon and graphics should be bigger design than text"). While the
## pilot picks a slot, the ship `HubFittingView` drew is scaled to the face
## (`HubFittingFill`), every slot's icon is drawn large, an empty slot is an
## empty socket and the selected slot alone gets words: its part's name and one
## line of numbers beside it (`HubFittingCaption`). The screen's own rows give
## way to that caption, so the slot is said once. On a row that is no slot
## (strip, the summary) and while choosing an item, the bay is as #1366 and
## #1385 drew it.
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

## Whether the picture fills the face now.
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
var caption: HubFittingCaption
## How many other slots the caption lies over (a long name may leave no free place).
var caption_covers: int = 0

var _look: Dictionary
var _share: float = -1.0


func _init(screen: Dictionary, layers: int, look: Dictionary = HubFittingLook.load_file()) -> void:
	name = NODE_NAME
	_look = look
	caption = HubFittingCaption.new(screen, layers)
	add_child(caption)


## Whether `drawing` (a hub text's) is the bay's ship with a slot selected:
## the state the picture fills the face in.
static func fills(drawing: Dictionary) -> bool:
	return drawing.has("slots") and not drawing.get("choosing", true) \
		and (drawing.get("board", {}) as Dictionary).is_empty() \
		and not (drawing.get("caption", {}) as Dictionary).is_empty()


## The rows the station's screen shows with `drawing`: none while the picture
## fills the face (its caption says the slot), else `rows` as they are.
static func rows_for(drawing: Dictionary, rows: Array[String]) -> Array[String]:
	var none: Array[String] = []
	return none if fills(drawing) else rows


## Has `view` (any station's drawing) draw `drawing`, then fills the face with
## it when it is the bay's ship. `HubStations._draw` calls this in place of
## the view's `show_drawing`, so the view's own file stays as it is.
static func draw(view: Node3D, drawing: Dictionary, shown: Array[Dictionary], first: int, face: Vector2,
		screen: Dictionary) -> void:
	view.call("show_drawing", drawing, shown, first, face)
	var bay: HubFittingView = view as HubFittingView
	if bay == null:
		return
	var picture: HubFittingPicture = of(bay)
	if picture == null:
		picture = HubFittingPicture.new(screen, HubRoom.LAYER_BIT)
		bay.add_child(picture)
	picture.fit(bay, drawing, face)


## The picture hung on `view`, or null before its first drawing.
static func of(view: HubFittingView) -> HubFittingPicture:
	return view.get_node_or_null(NODE_NAME) as HubFittingPicture if view != null else null


## Scales and places what `view` drew for `drawing` on a face of `face` metres,
## or puts it back as the view left it when the picture does not fill.
func fit(view: HubFittingView, drawing: Dictionary, face: Vector2) -> void:
	filled = fills(drawing)
	_share = -1.0
	caption.visible = false
	caption_covers = 0
	var spot_scale: Vector3 = Vector3.ONE
	if filled:
		planned = HubFittingFill.plan(drawing, face, _look)
		var scale_by: Vector2 = planned["scale"]
		var origin: Vector2 = planned["origin"]
		icon_m = planned["icon_m"]
		hull_share = planned["hull_share"]
		view.ship.scale = Vector3(scale_by.x, scale_by.y, 1.0)
		view.ship.position = Vector3(origin.x, origin.y, 0.0)
		# The icons stay round and take the look's size whatever the ship's stretch.
		var grown: float = icon_m / float(drawing["slot_size_m"])
		spot_scale = Vector3(grown / scale_by.x, grown / scale_by.y, 1.0)
		if planned["selected"] != "":
			_caption(drawing["caption"])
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


## Shows the caption for `words` with as many numbers, up to `max_numbers`, as
## still leave it a place over no other slot; one number at least, when the
## part has any.
func _caption(words: Dictionary) -> void:
	var count: int = mini((words["numbers"] as Array).size(), int(_look["max_numbers"]))
	while true:
		var lines: Array[String] = caption_lines(words, count, str(_look["number_join"]))
		var size: Vector2 = caption.size_of(lines, float(_look["caption_pad_m"]))
		var place: Dictionary = HubFittingFill.caption_place(planned, size, _look)
		if int(place["covered"]) == 0 or count <= 1:
			caption.show_lines(lines, place["middle"], size)
			caption_covers = place["covered"]
			return
		count -= 1


## The caption's lines for `words` (`HubFitCaption.of`): the part's name, or
## the slot's when it holds none, then its first `count` numbers on one line.
static func caption_lines(words: Dictionary, count: int, join: String) -> Array[String]:
	var lines: Array[String] = [str(words["name"]) if str(words["name"]) != "" else str(words["slot_name"])]
	var numbers: Array = (words["numbers"] as Array).slice(0, count)
	if not numbers.is_empty():
		lines.append(join.join(PackedStringArray(numbers)))
	return lines


## The least the look file asks of the picture's share.
func min_picture_share() -> float:
	return _look["min_picture_share"]


## The least angle the look file asks of a slot's icon from the seat.
func min_icon_deg() -> float:
	return _look["min_icon_deg"]


## What is wrong with the filled picture, or "": the share against the look
## file's least, a caption line against the icon it describes and the whole
## caption against that icon's ring. Shared by the unit tests and the `fitting_look` check.
func problem() -> String:
	if not filled:
		return "the picture does not fill the face"
	if picture_share < min_picture_share():
		return "the drawing covers %.2f of the face, the look file asks %.2f" % [picture_share, min_picture_share()]
	if caption.visible and (caption.line_m() > icon_m or caption.plate().size.y > icon_m * HubFittingView.SELECTED_RING):
		return "the caption (a line %.4f m, the block %.4f m) is taller than the %.4f m icon or its ring" % [
			caption.line_m(), caption.plate().size.y, icon_m]
	return ""
