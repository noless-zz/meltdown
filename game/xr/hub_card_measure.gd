class_name HubCardMeasure
extends RefCounted

## Measures the item card (`HubItemCardView`) without laying it (#2405,
## PRF-2, CRW-2): where its last row would end with so many numbers,
## comparison lines and sources shown. The card gives up lines until it fits
## by measuring, then lays its labels once; laying it again for every line it
## gave up set each label's text and moved its plate several times a step.
## Must give what `HubCardLay.lay` gives (`test_hub_card_lays_once.gd`
## holds them together). Presentation only (ARC-3, MP-2).

## How far past the box's foot the last row may end, so rounding gives no line up.
const SLACK_M: float = 0.0001


## What of `card` fits the card's box: how many numbers (x), comparison lines
## (y) and sources per short component (z). It starts with all of them and
## gives up one at a time in the template's order (`given_up`) until `bottom`
## stays in the box or nothing is left to give.
##
## Each row is measured once, not once for every line given up, and the
## numbers and the comparison, whose words change with every line given up,
## only when the fewest lines they can take would fit
## (`HubCardWords.least_height_of`): shaping words the card then gives up was
## most of what a new card cost (#2509). `test_hub_card_fitted.gd` holds it to `bottom`.
static func fitted(card: Dictionary, template: Dictionary, screen: Dictionary, sources: HubCardSources) -> Vector3i:
	var shown: Vector3i = Vector3i(mini((card.get("numbers", []) as Array).size(), int(template["max_numbers"])),
		(card.get("compare", []) as Array).size(), int(template["most_sources"]))
	var box: Rect2 = HubStationTemplate.card_rect(template)
	var gap: float = template["row_gap_m"]
	var size: int = int(template["card_font_size"])
	var line: float = HubCardWords.line_m(screen, size)
	var costs: Array = (card.get("costs", []) as Array).slice(0, HubCardCosts.MOST_COSTS)
	var fixed: float = HubCardWords.height_of(str(card["name"]), box.size.x, screen, size) + gap \
		+ _text(str(card.get("status", "")), box, screen, size)
	if costs.is_empty():
		fixed += _row(_text(str(card.get("needs_text", "")), box, screen, size), gap) \
			+ _row(_text(str(card.get("have_text", "")), box, screen, size), gap)
	else:
		fixed += maxf(float(template["card_icon_m"]), line) + line + gap * 2.0
	var room: float = box.size.y + SLACK_M - fixed
	var from: float = _row(sources.height(costs, box, shown.z), gap)
	while true:
		var numbers: String = numbers_text(card, template, shown.x)
		var compared: String = compare_text(card, shown.y)
		var least: float = from
		if shown.x > 0:
			least += HubCardWords.least_height_of(numbers, box.size.x, screen, size)
		if shown.y > 0:
			least += HubCardWords.least_height_of(compared, box.size.x, screen, size) + gap
		if least <= room + SLACK_M and from + _text(numbers, box, screen, size) \
				+ _row(_text(compared, box, screen, size), gap) <= room:
			break
		var next: Vector3i = given_up(shown, template["give_up"])
		if next == shown:
			break
		if next.z != shown.z:
			from = _row(sources.height(costs, box, next.z), gap)
		shown = next
	return shown


## `shown` (`fitted`) less one line, the first that `order` (the template's
## `give_up`) has left to give; `shown` itself when nothing is left.
static func given_up(shown: Vector3i, order: Array) -> Vector3i:
	for part: String in order:
		if part == "sources" and shown.z > 1:
			return shown - Vector3i(0, 0, 1)
		if part == "numbers" and shown.x > 0:
			return shown - Vector3i(1, 0, 0)
		if part == "compare" and shown.y > 0:
			return shown - Vector3i(0, 1, 0)
	return shown


## `card`'s first `count` numbers as the card writes them.
static func numbers_text(card: Dictionary, template: Dictionary, count: int) -> String:
	return str(template["number_join"]).join(PackedStringArray((card.get("numbers", []) as Array).slice(0, count)))


## `card`'s first `count` comparison lines as the card writes them.
static func compare_text(card: Dictionary, count: int) -> String:
	return "\n".join(PackedStringArray((card.get("compare", []) as Array).slice(0, count)))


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
		does += HubCardWords.height_of(numbers_text(card, template, shown.x), box.size.x, screen, size)
	var costs: Array = (card.get("costs", []) as Array).slice(0, HubCardCosts.MOST_COSTS)
	var rows: Array[float] = [does, _text(compare_text(card, shown.y), box, screen, size),
		maxf(float(template["card_icon_m"]), line) if not costs.is_empty() else _text(str(card.get("needs_text", "")), box, screen, size),
		line if not costs.is_empty() else _text(str(card.get("have_text", "")), box, screen, size),
		sources.height(costs, box, shown.z)]
	var top: float = box.end.y
	for row: float in rows:
		top -= row + (gap if row > 0.0 else 0.0)
	return top - _text(str(card.get("status", "")), box, screen, size)


## What a row `height` tall takes with the gap under it; nothing when empty.
static func _row(height: float, gap: float) -> float:
	return height + gap if height > 0.0 else 0.0


## A wrapped row of `text` across `box`; none for no text.
static func _text(text: String, box: Rect2, screen: Dictionary, size: int) -> float:
	return HubCardWords.height_of(text, box.size.x, screen, size) if text != "" else 0.0
