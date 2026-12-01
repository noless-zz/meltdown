class_name HubLogPicture
extends Node3D

## The Logbook on the home base's one station template (#1558, part of
## playtest #1539, CRW-2, ARC-4; built on #1647 and #1649 as the Planner
## asked, the same way as the Crew Quarters' `HubCrewPicture`). The counters'
## gauges (`HubLogFigure`) fill the template's picture side in `columns`
## columns, a short last line's gauges sharing its width, and the selected
## counter's words stand in the template's card box (`HubItemCardView`), the
## same place as on every other station. The screen's own rows give way to the
## picture, so a counter is said once.
##
## It hangs on the Logbook's `HubBoardView` and only places what the view
## draws: it reads `HubText.drawing()`'s data, writes no simulation state
## (MP-2) and reads no comfort setting (ARC-3). The stick goes through the same
## hub text as before.

const NODE_NAME: String = "LogPicture"
const GAUGE: String = "gauge"

## Whether the gauges fill the picture side now.
var filled: bool = false
## The part of the picture side the gauges' plates cover, 0 while not filled.
var picture_share: float = 0.0
## The counters' icon size on the filled picture, metres.
var icon_m: float = 0.0
## The selected counter's card in the template's card box.
var card: HubItemCardView

var _look: Dictionary
var _template: Dictionary
var _screen: Dictionary


func _init(icons: HubIcons, screen: Dictionary, layers: int, look: Dictionary = HubLogLook.load_file(),
		template: Dictionary = HubStationTemplate.load_file()) -> void:
	name = NODE_NAME
	_look = look
	_template = template
	_screen = screen
	card = HubItemCardView.new(icons, screen, layers, template)
	add_child(card)


## Whether `drawing` (a hub text's) is the Logbook's gauges.
static func fills(drawing: Dictionary) -> bool:
	var items: Array = drawing.get("items", [])
	return drawing.has("caption") and not items.is_empty() and str((items[0] as Dictionary)["type"]) == GAUGE


## Has board `view` draw `drawing` with its gauges laid on the template's
## picture side; `HubFittingPicture.draw` calls it for the Logbook.
static func draw(view: HubBoardView, drawing: Dictionary, shown: Array[Dictionary], first: int, face: Vector2,
		screen: Dictionary, icons: HubIcons) -> void:
	var picture: HubLogPicture = of(view)
	if picture == null:
		picture = HubLogPicture.new(icons, screen, HubRoom.LAYER_BIT)
		view.add_child(picture)
	view.show_drawing(picture.plan(drawing, face) if fills(drawing) else drawing, shown, first, face)
	picture.fit(view, drawing, face)


## The picture hung on `view`, or null before its first drawing.
static func of(view: HubBoardView) -> HubLogPicture:
	return view.get_node_or_null(NODE_NAME) as HubLogPicture if view != null else null


## `drawing` with each gauge placed on the picture side of a face of `face`
## metres and given the sizes `HubLogFigure` draws it at.
func plan(drawing: Dictionary, face: Vector2) -> Dictionary:
	var items: Array = drawing["items"]
	var gap: float = _look["gap_m"]
	var left: float = float(_template["picture_left_m"]) + float(_look["side_margin_m"])
	var right: float = float(_template["picture_right_m"]) - float(_look["side_margin_m"])
	var top: float = face.y * 0.5 - float(_look["top_margin_m"])
	var bottom: float = -face.y * 0.5 + float(_look["bottom_margin_m"])
	var columns: int = clampi(int(_look["columns"]), 1, items.size())
	var lines: int = ceili(float(items.size()) / float(columns))
	var height: float = (top - bottom) / float(lines)
	icon_m = (height - gap * 3.0) * float(_look["icon_share"])
	var out: Dictionary = drawing.duplicate()
	var placed: Array[Dictionary] = []
	for i: int in items.size():
		var line: int = i / columns
		var across: int = mini(columns, items.size() - line * columns)  # A short last line shares its width.
		var width: float = (right - left) / float(across)
		var item: Dictionary = (items[i] as Dictionary).duplicate()
		item["at"] = Vector2(left + width * (float(i % columns) + 0.5), top - height * (float(line) + 0.5))
		item["tile_m"] = Vector2(width, height)
		item["gap_m"] = gap
		item["icon_m"] = minf(icon_m, width * 0.4)
		item["figure_font_size"] = int(_look["figure_font_size"])
		item["caption_font_size"] = int(_look["caption_font_size"])
		item["bar_m"] = _look["bar_height_m"]
		placed.append(item)
	out["items"] = placed
	return out


## Shows the selected counter's card beside the gauges `view` drew for
## `drawing`, and measures their share of the picture side.
func fit(view: HubBoardView, drawing: Dictionary, face: Vector2) -> void:
	filled = fills(drawing)
	card.show_card(drawing["caption"] if filled else {})
	picture_share = 0.0
	if not filled:
		icon_m = 0.0
		return
	var covered: float = 0.0
	for id: String in view.items:
		var plate: Vector2 = HubLogFigure.plate_size(view.items[id])
		covered += plate.x * plate.y
	var side: Vector2 = HubStationTemplate.picture_size(_template, face)
	picture_share = covered / (side.x * side.y)


## The least the look file asks of the picture's share.
func min_picture_share() -> float:
	return _look["min_picture_share"]


## The least angle the look file asks of a counter's icon from the seat.
func min_icon_deg() -> float:
	return _look["min_icon_deg"]


## What is wrong with the filled picture on `view`, or "": the share of the
## picture side against the look file's least, a gauge's number or caption
## taller than its icon, or a card line taller than a card icon. Shared by the
## unit tests and the `logbook_look` check.
func problem(view: HubBoardView) -> String:
	if not filled:
		return "the Logbook's gauges do not fill the picture side"
	if picture_share < min_picture_share():
		return "the gauges cover %.2f of the picture side, the look file asks %.2f" % [picture_share, min_picture_share()]
	for id: String in view.items:
		var wrong: String = HubLogFigure.problem(view.items[id], _screen)
		if wrong != "":
			return wrong
	if card.visible and card.line_m() > card.icon_m():
		return "a card line of %.4f m is taller than the %.4f m card icon" % [card.line_m(), card.icon_m()]
	return ""
