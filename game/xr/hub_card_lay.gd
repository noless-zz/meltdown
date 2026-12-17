class_name HubCardLay
extends RefCounted

## Lays the item card's rows (`HubItemCardView`, #1647, CRW-2), moved out of
## it so that file stays under the size limit (#2489). Laying is its own part:
## the view keeps the labels, icons and what is shown, and answers what is on
## the card; these functions decide what a new card gives up and where each
## row goes. The state stays in the view (`_rows`, `_shown`, the counts shown),
## so these only work on it. Presentation only (ARC-3, MP-2).


## Shows `card` on `view` (see `HubItemCardView.show_card`): the card shown
## already is left as it is, and a new one is laid once, what it gives up
## measured first (#2405, PRF-2).
static func show_card(view: HubItemCardView, card: Dictionary) -> void:
	if card == view._shown and view._shown_once:
		return
	view._shown = card.duplicate(true)  # A caller's dictionary changed in place still counts as new.
	view._shown_once = true
	view._rows.clear()
	view.visible = not card.is_empty()
	view._cost_row.reset(card.get("costs", []) if view.visible else [])
	for label: Label3D in view._all_labels():
		label.visible = false
	view.sources.clear()
	if not view.visible:
		return
	view.numbers_shown = mini((card.get("numbers", []) as Array).size(), int(view._template["max_numbers"]))
	view.sources_shown = int(view._template["most_sources"])
	view.compare_shown = (card.get("compare", []) as Array).size()
	var floor_m: float = HubStationTemplate.card_rect(view._template).position.y
	while view.measure(card) < floor_m - 0.0001 and give_up(view):
		pass
	lay(view, card)
	view.lays += 1


## Gives up one line in the template's `give_up` order; false when nothing is left to give.
static func give_up(view: HubItemCardView) -> bool:
	for part: String in view._template["give_up"]:
		if part == "sources" and view.sources_shown > 1:
			view.sources_shown -= 1
			return true
		if part == "numbers" and view.numbers_shown > 0:
			view.numbers_shown -= 1
			return true
		if part == "compare" and view.compare_shown > 0:
			view.compare_shown -= 1
			return true
	return false


## Lays `card`'s rows with `numbers_shown` numbers; where the last row ends.
static func lay(view: HubItemCardView, card: Dictionary) -> float:
	view._rows.clear()
	view._cost_row.reset(view._cost_row.costs())
	view._numbers.visible = false
	view._compare.visible = false
	view._needs_text.visible = false
	view._have_text.visible = false
	var box: Rect2 = HubStationTemplate.card_rect(view._template)
	var gap: float = view._template["row_gap_m"]
	var top: float = box.end.y
	var numbers: Array = card.get("numbers", [])
	var height: float = wrapped(view, view._name, str(card["name"]), box.position.x, top, box.size.x)
	if view.numbers_shown > 0:
		var joined: String = str(view._template["number_join"]).join(PackedStringArray(numbers.slice(0, view.numbers_shown)))
		height += wrapped(view, view._numbers, joined, box.position.x, top - height, box.size.x)
	top = row(view, "does", top, height, gap)
	var compared: Array = card.get("compare", [])
	var lines: String = "\n".join(PackedStringArray(compared.slice(0, view.compare_shown)))
	top = row(view, "compare", top, text_row(view, view._compare, lines, box, top), gap)
	var needs: float = view._cost_row.lay_needs(box.position.x, top, box.size.x) if not view._cost_row.is_empty() \
		else text_row(view, view._needs_text, str(card.get("needs_text", "")), box, top)
	top = row(view, "needs", top, needs, gap)
	var have: float = view._cost_row.lay_have(box.position.x, top) if not view._cost_row.is_empty() \
		else text_row(view, view._have_text, str(card.get("have_text", "")), box, top)
	top = row(view, "have", top, have, gap)
	top = row(view, "from", top, view.sources.lay(view._cost_row.costs(), box, top, view.sources_shown), gap)
	var status: String = str(card.get("status", ""))
	var color: Color = view._screen["selected_color"] if card.get("can_craft", false) else \
		(view._screen["reason_color"] if str(card.get("state", "")) == HubTreeView.LOCKED else view._screen["text_color"])
	view._status.modulate = color
	var last: float = wrapped(view, view._status, status, box.position.x, top, box.size.x) if status != "" else 0.0
	row(view, "status", top, last, gap)
	return top - last


## Writes `text` across the card's `box` from `top`, its height; none for no text.
static func text_row(view: HubItemCardView, label: Label3D, text: String, box: Rect2, top: float) -> float:
	return wrapped(view, label, text, box.position.x, top, box.size.x) if text != "" else 0.0


static func row(view: HubItemCardView, kind: String, top: float, height: float, gap: float) -> float:
	view._rows.append({"kind": kind, "top": top, "bottom": top - height})
	return top - height - (gap if height > 0.0 else 0.0)


static func wrapped(view: HubItemCardView, label: Label3D, text: String, left: float, top: float, width: float) -> float:
	return HubCardWords.wrapped(label, text, left, top, width, view._screen)
