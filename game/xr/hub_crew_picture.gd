class_name HubCrewPicture
extends Node3D

## The Crew Quarters on the home base's one station template (#1557, part of
## playtest #1539, CRW-2, ARC-4; built on #1647 and #1649 as the Planner asked).
## The crew's figures (`HubCrewFigure`) fill the template's picture side in
## `columns` columns, and the selected role's name and benefit stand in the
## template's card box (`HubItemCardView`), the same place as on the Workbench
## and the Fitting Bay, with the role's ranks under its rows (`HubCrewRanks`,
## #2715). The screen's own rows give way to the picture, so a
## role is said once. On a ship number's row the board's bars come back as
## #1357 drew them.
##
## It hangs on the station's `HubBoardView` and only places what the view
## draws: it reads `HubText.drawing()`'s data, writes no simulation state
## (MP-2) and reads no comfort setting (ARC-3). The stick and A go through the
## same hub text as before.

const NODE_NAME: String = "CrewPicture"

## Whether the figures fill the picture side now.
var filled: bool = false
## The part of the picture side the figures' plates and outlines cover, 0
## while not filled.
var picture_share: float = 0.0
## The role icon's size on the filled picture, metres.
var icon_m: float = 0.0
## The selected role's card in the template's card box.
var card: HubItemCardView
## The selected role's ranks under the card's rows (#2715).
var ranks: HubCrewRanks

var _look: Dictionary
var _template: Dictionary
var _screen: Dictionary


func _init(icons: HubIcons, screen: Dictionary, layers: int, look: Dictionary = HubCrewLook.load_file(),
		template: Dictionary = HubStationTemplate.load_file()) -> void:
	name = NODE_NAME
	_look = look
	_template = template
	_screen = screen
	card = HubItemCardView.new(icons, screen, layers, template)
	add_child(card)
	ranks = HubCrewRanks.new(screen, layers, template)
	card.add_child(ranks)  # Shown and hidden with the card.


## Whether `drawing` (a hub text's) is the Crew Quarters' figures.
static func fills(drawing: Dictionary) -> bool:
	var items: Array = drawing.get("items", [])
	return drawing.has("caption") and not items.is_empty() and str((items[0] as Dictionary)["type"]) == HubBoardView.FIGURE


## Has board `view` draw `drawing`, its figures laid on the template's
## picture side first when it is the crew's; `HubStationDraw.draw` calls it.
static func draw(view: HubBoardView, drawing: Dictionary, shown: Array[Dictionary], first: int, face: Vector2,
		screen: Dictionary, icons: HubIcons) -> void:
	var picture: HubCrewPicture = of(view)
	if picture == null:
		picture = HubCrewPicture.new(icons, screen, HubRoom.LAYER_BIT)
		view.add_child(picture)
	view.show_drawing(picture.plan(drawing, face) if fills(drawing) else drawing, shown, first, face)
	picture.fit(view, drawing, face)


## The picture hung on `view`, or null before its first drawing.
static func of(view: HubBoardView) -> HubCrewPicture:
	return view.get_node_or_null(NODE_NAME) as HubCrewPicture if view != null else null


## `drawing` with each figure placed on the picture side of a face of `face`
## metres and given the sizes `HubCrewFigure` draws it at.
func plan(drawing: Dictionary, face: Vector2) -> Dictionary:
	var items: Array = drawing["items"]
	var gap: float = _look["gap_m"]
	var whole: bool = bool(drawing.get("whole_face", false))  # No card to leave room for (#3065).
	var left: float = (-face.x * 0.5 if whole else float(_template["picture_left_m"])) + float(_look["side_margin_m"])
	var right: float = (face.x * 0.5 if whole else float(_template["picture_right_m"])) - float(_look["side_margin_m"])
	var top: float = face.y * 0.5 - float(_look["top_margin_m"])
	var bottom: float = -face.y * 0.5 + float(_look["bottom_margin_m"])
	var columns: int = clampi(int(_look["columns"]), 1, items.size())
	var lines: int = ceili(float(items.size()) / float(columns))
	var tile: Vector2 = Vector2((right - left) / float(columns), (top - bottom) / float(lines))
	var font: int = int(_look["caption_font_size"])
	var small: float = minf(float(_look["figure_icon_m"]), tile.y * 0.3)
	icon_m = minf(tile.y * float(_look["role_icon_share"]), minf(tile.x - gap * 2.0, tile.y - gap * 4.0 - small))
	var out: Dictionary = drawing.duplicate()
	var placed: Array[Dictionary] = []
	for i: int in items.size():
		var item: Dictionary = (items[i] as Dictionary).duplicate()
		item["at"] = Vector2(left + tile.x * (float(i % columns) + 0.5), top - tile.y * (float(i / columns) + 0.5))
		item["tile_m"] = tile
		item["gap_m"] = gap
		item["icon_m"] = icon_m
		item["figure_icon_m"] = small
		item["font_size"] = font
		placed.append(item)
	out["items"] = placed
	return out


## Shows the selected role's card beside the figures `view` drew for
## `drawing`, or hides it when the board is not the crew's.
func fit(view: HubBoardView, drawing: Dictionary, face: Vector2) -> void:
	filled = fills(drawing)
	card.show_card(drawing["caption"] if filled else {})
	ranks.show_ranks((drawing["caption"] as Dictionary).get("ranks", []) if filled else [], ranks_top())
	picture_share = 0.0
	if not filled:
		icon_m = 0.0
		return
	var covered: float = 0.0
	for id: String in view.items:
		var plate: Vector2 = HubCrewFigure.plate_size(view.items[id])
		covered += plate.x * plate.y
	var side: Vector2 = HubStationTemplate.picture_size(_template, face)
	picture_share = covered / (side.x * side.y)


## Where the ranks start: a row gap under the card's last row that holds anything.
func ranks_top() -> float:
	var bottom: float = HubStationTemplate.card_rect(_template).end.y
	for row: Dictionary in card.rows():
		if float(row["top"]) > float(row["bottom"]):
			bottom = minf(bottom, float(row["bottom"]))
	return bottom - float(_template["row_gap_m"])


## The least the look file asks of the picture's share.
func min_picture_share() -> float:
	return _look["min_picture_share"]


## The least angle the look file asks of a role icon from the seat.
func min_icon_deg() -> float:
	return _look["min_icon_deg"]


## What is wrong with the filled picture on `view`, or "": the share of the
## picture side against the look file's least, a figure's caption taller than
## the icon it describes, or a card line taller than a card icon. Shared by
## the unit tests and the `crew_look` check.
func problem(view: HubBoardView) -> String:
	if not filled:
		return "the crew's figures do not fill the picture side"
	if picture_share < min_picture_share():
		return "the figures cover %.2f of the picture side, the look file asks %.2f" % [picture_share, min_picture_share()]
	for id: String in view.items:
		var wrong: String = HubCrewFigure.problem(view.items[id], _screen)
		if wrong != "":
			return wrong
	if card.visible and card.line_m() > card.icon_m():
		return "a card line of %.4f m is taller than the %.4f m card icon" % [card.line_m(), card.icon_m()]
	return ranks.problem()
