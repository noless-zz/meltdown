class_name HubCardMeasure
extends RefCounted

## Measures the item card (`HubItemCardView`) without laying it (#2405,
## PRF-2, CRW-2): where its last row would end with so many numbers,
## comparison lines and sources shown. The card gives up lines until it fits
## by measuring, then lays its labels once; laying it again for every line it
## gave up set each label's text and moved its plate several times a step.
## Must give what `HubItemCardView._lay` gives (`test_hub_card_lays_once.gd`
## holds them together). Presentation only (ARC-3, MP-2).


## Where `card`'s last row ends, in face metres, on a card of `template` and
## `screen` with `sources` its from row; `shown` is how many numbers (x),
## comparison lines (y) and sources per short component (z) are shown.
static func bottom(card: Dictionary, template: Dictionary, screen: Dictionary, sources: HubCardSources,
		shown: Vector3i) -> float:
	var box: Rect2 = HubStationTemplate.card_rect(template)
	var gap: float = template["row_gap_m"]
	var size: int = int(template["card_font_size"])
	var line: float = HubCardWords.line_m(screen, size)
	var does: float = HubCardWords.height_of(str(card["name"]), box.size.x, screen, size)
	if shown.x > 0:
		var joined: String = str(template["number_join"]).join(PackedStringArray((card.get("numbers", []) as Array).slice(0, shown.x)))
		does += HubCardWords.height_of(joined, box.size.x, screen, size)
	var compared: String = "\n".join(PackedStringArray((card.get("compare", []) as Array).slice(0, shown.y)))
	var costs: Array = (card.get("costs", []) as Array).slice(0, HubCardCosts.MOST_COSTS)
	var rows: Array[float] = [does, _text(compared, box, screen, size),
		maxf(float(template["card_icon_m"]), line) if not costs.is_empty() else _text(str(card.get("needs_text", "")), box, screen, size),
		line if not costs.is_empty() else _text(str(card.get("have_text", "")), box, screen, size),
		sources.height(costs, box, shown.z)]
	var top: float = box.end.y
	for row: float in rows:
		top -= row + (gap if row > 0.0 else 0.0)
	return top - _text(str(card.get("status", "")), box, screen, size)


## A wrapped row of `text` across `box`; none for no text.
static func _text(text: String, box: Rect2, screen: Dictionary, size: int) -> float:
	return HubCardWords.height_of(text, box.size.x, screen, size) if text != "" else 0.0
