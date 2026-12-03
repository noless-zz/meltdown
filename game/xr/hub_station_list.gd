class_name HubStationList
extends RefCounted

## A list of rows on the home base's one station template (#1669, part 2 of
## playtest #1641, CRW-2, CRF-4, ARC-4, decision record 0012): the Fitting
## Bay's item list and the Workbench's Parts Locker read like the Workbench's
## tree. The rows, their icons and the drawing under them (a mount's bars, the
## Locker's tiles) keep to the template's picture side, and the highlighted
## item's card (`HubItemCardView`) stands in the template's card box, as on
## every other station.
##
## Which station does this is data: a hub text's drawing that holds
## `"on_template": true` and its `"card"`. Nothing here names a station
## (`test_hub_template_stations.gd` holds it to that). Presentation only: it
## places what the views draw, writes no simulation state (MP-2) and reads no
## comfort setting (ARC-3).

## The list's card, hung on the station's view so it hides with it.
const CARD_NAME: String = "ListCard"


## Whether `drawing` (a hub text's) is a list on the template.
static func on_template(drawing: Dictionary) -> bool:
	return bool(drawing.get("on_template", false))


## Has `screen`'s rows keep to the template's picture side for `drawing`, or
## to the whole face; returns the face the station's view draws on, the
## picture side's size for a list on the template.
static func lay_rows(screen: HubStationScreen, drawing: Dictionary, template: Dictionary) -> Vector2:
	if not on_template(drawing):
		screen.keep_rows_to_face()
		return screen.face_size()
	screen.keep_rows_to(float(template["picture_left_m"]), float(template["picture_right_m"]))
	return HubStationTemplate.picture_size(template, screen.face_size())


## Stands `view` (the station's drawing, hung on its screen) at the picture
## side's middle for a list on the template, else at the face's, and shows
## `drawing`'s card in the template's card box. The view draws on the face
## `lay_rows` gave, so its rows' icons and board keep to the picture side.
static func place(view: Node3D, drawing: Dictionary, template: Dictionary, icons: HubIcons, screen: Dictionary,
		layers: int) -> void:
	var listed: bool = on_template(drawing)
	view.position.x = HubStationTemplate.picture_middle(template) if listed else 0.0
	var card: HubItemCardView = card_of(view)
	if card == null and not listed:
		return
	if card == null:
		card = HubItemCardView.new(icons, screen, layers, template)
		card.name = CARD_NAME
		view.add_child(card)
	card.position.x = -view.position.x  # The card's box is in the face's metres.
	card.show_card(drawing.get("card", {}) if listed else {})


## The list card hung on `view`, or null before its first list.
static func card_of(view: Node3D) -> HubItemCardView:
	return view.get_node_or_null(CARD_NAME) as HubItemCardView if view != null else null


## The selected row's note unless the card already says it, so a thing is said
## once: the Locker's "From ..." stands in the card's needs row.
static func note_for(drawing: Dictionary, note: String) -> String:
	if note == "" or not on_template(drawing):
		return note
	var card: Dictionary = drawing.get("card", {})
	return "" if note in [str(card.get("needs_text", "")), str(card.get("have_text", ""))] else note

