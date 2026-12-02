class_name HubListMeasure
extends RefCounted

## Measures a list on the home base's station template (`HubStationList`,
## #1669): whether its words and icons keep to the template's picture side
## with the card in the card box, and how large its selectable things are
## from the seat. Shared by the unit tests and the `fitting_look` and
## `locker_look` checks, as `HubFittingPicture.problem` is. It reads the drawn
## nodes only and changes nothing.

## Room for rounding at a box's edge, metres.
const EDGE_M: float = 0.0005


## What is wrong with the list `screen` and `view` (its station's drawing)
## show on `template`, or "": the rows' span not the picture side, a row,
## a word or an icon of the view reaching past the picture side, or the card
## not showing the template's rows inside its box.
static func problem(screen: HubStationScreen, view: Node3D, template: Dictionary) -> String:
	var side: Vector2 = Vector2(float(template["picture_left_m"]), float(template["picture_right_m"]))
	var span: Vector2 = screen.row_span()
	if span.x < side.x - EDGE_M or span.y > side.y + EDGE_M:
		return "the rows span %.3f..%.3f, the picture side %.3f..%.3f" % [span.x, span.y, side.x, side.y]
	for label: Label3D in rows(screen):
		var reach: Vector2 = _reach(label, screen)
		if reach.x < side.x - EDGE_M or reach.y > side.y + EDGE_M:
			return "the row \"%s\" reaches %.3f..%.3f, past the picture side" % [label.text, reach.x, reach.y]
	var card: HubItemCardView = HubStationList.card_of(view)
	for found: Node in view.find_children("*", "", true, false):
		if card != null and (found == card or card.is_ancestor_of(found)):
			continue
		var reach: Vector2 = Vector2.ZERO
		if found is Label3D and HubScreenMeasure.shown_under(found, screen) and (found as Label3D).text.strip_edges() != "":
			reach = _reach(found as Label3D, screen)
		elif found is HubIcon and HubScreenMeasure.shown_under(found, screen):
			var at: Transform3D = HubScreenMeasure.in_space_of(found as Node3D, screen)
			var half: float = (found as HubIcon).size_m * at.basis.get_scale().x * 0.5
			reach = Vector2(at.origin.x - half, at.origin.x + half)
		else:
			continue
		if reach.x < side.x - EDGE_M or reach.y > side.y + EDGE_M:
			return "%s on the list reaches %.3f..%.3f, past the picture side" % [found.name, reach.x, reach.y]
	return card_problem(card, template)


## What is wrong with the list's card, or "": hidden, its rows not the
## template's, or a row out of the card box.
static func card_problem(card: HubItemCardView, template: Dictionary) -> String:
	if card == null or not card.visible:
		return "the list shows no card"
	var kinds: Array[String] = []
	for row: Dictionary in card.rows():
		kinds.append(row["kind"])
	if kinds != HubItemCardView.ROWS:
		return "the card's rows are %s, not %s" % [kinds, HubItemCardView.ROWS]
	var box: Rect2 = HubStationTemplate.card_rect(template).grow(0.0001)
	for row: Dictionary in card.rows():
		if float(row["top"]) > box.end.y or float(row["bottom"]) < box.position.y:
			return "the card's %s row leaves the template's card box" % row["kind"]
	var at: float = HubScreenMeasure.in_space_of(card, card.get_parent().get_parent()).origin.x
	if absf(at) > EDGE_M:
		return "the card stands %.4f m off the template's card box" % at
	return ""


## What word on `card` reaches past the template's card box across, or "":
## each shown line, measured as its label draws it (#1713), named with the
## card's item. A hidden card has nothing to measure.
static func card_text_problem(card: HubItemCardView, template: Dictionary) -> String:
	if card == null or not card.is_visible_in_tree():
		return ""
	var box: Rect2 = HubStationTemplate.card_rect(template)
	var words: Array[String] = card.words()
	var item: String = words[0] if not words.is_empty() else "?"
	for found: Node in card.find_children("*", "Label3D", true, false):
		var label: Label3D = found as Label3D
		if not label.is_visible_in_tree() or label.text.strip_edges() == "":
			continue
		var reach: Vector2 = _reach(label, card)
		if reach.x < box.position.x - EDGE_M or reach.y > box.end.x + EDGE_M:
			return "on the card of \"%s\", \"%s\" reaches %.3f..%.3f, the card box %.3f..%.3f" % [item,
				label.text, reach.x, reach.y, box.position.x, box.end.x]
	return ""


## The least angle, from `seat`'s origin, of anything the pilot selects on
## the list: a row's band (the screen's row step, from one row to the next,
## or its line where that is taller) and each tile or strip of the drawing
## under it (its back, the box the selection frame goes round).
static func least_target_deg(screen: HubStationScreen, view: Node3D, seat: Node) -> float:
	var least: float = INF
	for label: Label3D in rows(screen):
		var at: Transform3D = HubScreenMeasure.in_space_of(label, seat)
		var band: float = maxf(ThemeDB.fallback_font.get_height(label.font_size) * label.pixel_size, screen.row_step_m())
		least = minf(least, HubScreenMeasure.angle_deg(band * at.basis.get_scale().y, at.origin.length()))
	for found: Node in view.find_children("Back", "MeshInstance3D", true, false):
		if HubScreenMeasure.shown_under(found, seat):
			var at: Transform3D = HubScreenMeasure.in_space_of(found as Node3D, seat)
			var size: Vector3 = at.basis.get_scale()
			least = minf(least, HubScreenMeasure.angle_deg(minf(size.x, size.y), at.origin.length()))
	return least


## The screen's row lines shown now (title and reason left out).
static func rows(screen: HubStationScreen) -> Array[Label3D]:
	var out: Array[Label3D] = []
	for found: Node in screen.get_children():
		if found is Label3D and str(found.name).begins_with("Row") and (found as Label3D).visible:
			out.append(found as Label3D)
	return out


## Where `label`'s widest line starts and ends across `space` (the screen,
## or a card), as the label draws it: wrapped by its autowrap's rules at its
## width, and hung from its origin by its alignment.
static func _reach(label: Label3D, space: Node) -> Vector2:
	var font: Font = ThemeDB.fallback_font
	var wrap: float = label.width if label.autowrap_mode != TextServer.AUTOWRAP_OFF else -1.0
	var flags: int = HubCardWords.WRAP_FLAGS if label.autowrap_mode == TextServer.AUTOWRAP_WORD_SMART \
		else TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND
	var width: float = font.get_multiline_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, wrap, label.font_size, -1,
		flags).x * label.pixel_size
	var at: Transform3D = HubScreenMeasure.in_space_of(label, space)
	width *= at.basis.get_scale().x
	match label.horizontal_alignment:
		HORIZONTAL_ALIGNMENT_LEFT:
			return Vector2(at.origin.x, at.origin.x + width)
		HORIZONTAL_ALIGNMENT_RIGHT:
			return Vector2(at.origin.x - width, at.origin.x)
	return Vector2(at.origin.x - width * 0.5, at.origin.x + width * 0.5)
