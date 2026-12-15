class_name HubItemCardView
extends Node3D

## The selected item's card on a home base station screen (#1647, playtest
## #1641, CRW-2, CRF-3; the owner: "not very clear what it does what it
## requires and what i have... need better template to be simular for each
## item"). It stands in the station template's card box (`HubStationTemplate`),
## the same place on every station, and always has the same rows in the same
## order, top first (`ROWS`):
##
## 1. **does**: the item's name and up to `max_numbers` of its numbers;
## 2. **compare**: for an upgrade, what it changes against what is fitted now
##    and against the default ship, in numbers (#1744, `HubCardCompare`);
## 3. **needs**: the word "Need", then each component as its icon with the
##    amount ("×3");
## 4. **have**: the word "Have", then under each need the amount held. Short
##    of a component, it says how many more in the screens' refusal colour and
##    a ring stands round the component's icon, so short and enough differ by
##    a shape and words, not colour alone (#1709, `HubCardCosts`);
## 5. **from**: where each short component comes from (#1559, `HubCardSources`);
## 6. **status**: "Can craft now", "Built", or the one fact that stops it.
##
## A station whose item costs nothing gives its needs and have rows as words
## instead (`needs_text`, `have_text`): the Fitting Bay's slot and what is
## fitted (#1649). Rows, order and box stay the template's: one design.
##
## Short of room, the card gives up what the template's `give_up` names, in
## its order (sources, then numbers, then comparison lines).
##
## Text is a caption, not the big thing (#1539): no line is taller than a card
## icon, and each word stands on a plate of the screen's colour (#1556). It
## draws the hub text's `caption` only: no profile, no simulation state (MP-2),
## no comfort setting (ARC-3). Labels and icons are made once and kept (#1537).

const NODE_NAME: String = "Card"
const ROWS: Array[String] = ["does", "compare", "needs", "have", "from", "status"]
const ICON_Z_M: float = 0.009
const MOST_COSTS: int = HubCardCosts.MOST_COSTS

## The need icons shown now, in the card's order (the crafting moment flies them in).
var cost_icons: Array[HubIcon]:
	get:
		return _cost_row.icons
## How many of the item's numbers the first row gives, and how many sources
## each short component gets on the from row.
var numbers_shown: int = 0
var sources_shown: int = 0
## How many of the card's comparison lines are shown (#1744).
var compare_shown: int = 0
## How many times a card was laid, for the tests (#2405): once per new card.
var lays: int = 0
## The from row's lines (#1559).
var sources: HubCardSources

var _icons: HubIcons
var _screen: Dictionary
var _template: Dictionary
var _layers: int
var _name: Label3D
var _numbers: Label3D
var _status: Label3D
var _compare: Label3D
var _needs_text: Label3D
var _have_text: Label3D
var _cost_row: HubCardCosts
var _rows: Array[Dictionary] = []
var _shown: Dictionary = {}
var _shown_once: bool = false


func _init(icons: HubIcons, screen: Dictionary, layers: int, template: Dictionary = HubStationTemplate.load_file()) -> void:
	name = NODE_NAME
	_icons = icons
	_screen = screen
	_template = template
	_layers = layers
	visible = false
	_name = _label("Name", screen["title_color"], true)
	_numbers = _label("Numbers", screen["text_color"], true)
	_status = _label("Status", screen["text_color"], true)
	_compare = _label("Compare", screen["text_color"], true)
	_needs_text = _label("NeedsText", screen["text_color"], true)
	_have_text = _label("HaveText", screen["text_color"], true)
	_cost_row = HubCardCosts.new(self, icons, screen, layers, template)
	sources = HubCardSources.new(icons, screen, layers, template)
	add_child(sources)


## Shows `card` (`HubTreeCaption.of`: "name", "numbers", "costs" of {"icon",
## "have", "need", "short"}, "status", "can_craft", "compare"; or `HubFitCaption.card`,
## with "needs_text" and "have_text" in place of costs) in the template's box;
## an empty card hides it. The card shown already is left as it is, and a
## new one is laid once: what it gives up is measured first (#2405, PRF-2).
func show_card(card: Dictionary) -> void:
	if card == _shown and _shown_once:
		return
	_shown = card.duplicate(true)  # A caller's dictionary changed in place still counts as new.
	_shown_once = true
	_rows.clear()
	visible = not card.is_empty()
	_cost_row.reset(card.get("costs", []) if visible else [])
	for label: Label3D in _all_labels():
		label.visible = false
	sources.clear()
	if not visible:
		return
	numbers_shown = mini((card.get("numbers", []) as Array).size(), int(_template["max_numbers"]))
	sources_shown = int(_template["most_sources"])
	compare_shown = (card.get("compare", []) as Array).size()
	var floor_m: float = HubStationTemplate.card_rect(_template).position.y
	while measure(card) < floor_m - 0.0001 and _give_up():
		pass
	_lay(card)
	lays += 1


## Gives up one line in the template's `give_up` order; false when nothing is left to give.
func _give_up() -> bool:
	for part: String in _template["give_up"]:
		if part == "sources" and sources_shown > 1:
			sources_shown -= 1
			return true
		if part == "numbers" and numbers_shown > 0:
			numbers_shown -= 1
			return true
		if part == "compare" and compare_shown > 0:
			compare_shown -= 1
			return true
	return false


## Where `_lay` would end `card`'s last row with what is shown now, touching
## no label or icon (`HubCardMeasure`).
func measure(card: Dictionary) -> float:
	return HubCardMeasure.bottom(card, _template, _screen, sources, Vector3i(numbers_shown, compare_shown, sources_shown))


## Lays `card`'s rows with `numbers_shown` numbers; where the last row ends.
func _lay(card: Dictionary) -> float:
	_rows.clear()
	_cost_row.reset(_cost_row.costs())
	_numbers.visible = false
	_compare.visible = false
	_needs_text.visible = false
	_have_text.visible = false
	var box: Rect2 = HubStationTemplate.card_rect(_template)
	var gap: float = _template["row_gap_m"]
	var top: float = box.end.y
	var numbers: Array = card.get("numbers", [])
	var height: float = _wrapped(_name, str(card["name"]), box.position.x, top, box.size.x)
	if numbers_shown > 0:
		var joined: String = str(_template["number_join"]).join(PackedStringArray(numbers.slice(0, numbers_shown)))
		height += _wrapped(_numbers, joined, box.position.x, top - height, box.size.x)
	top = _row("does", top, height, gap)
	var compared: Array = card.get("compare", [])
	var lines: String = "\n".join(PackedStringArray(compared.slice(0, compare_shown)))
	top = _row("compare", top, _text_row(_compare, lines, box, top), gap)
	var needs: float = _cost_row.lay_needs(box.position.x, top, box.size.x) if not _cost_row.is_empty() \
		else _text_row(_needs_text, str(card.get("needs_text", "")), box, top)
	top = _row("needs", top, needs, gap)
	var have: float = _cost_row.lay_have(box.position.x, top) if not _cost_row.is_empty() \
		else _text_row(_have_text, str(card.get("have_text", "")), box, top)
	top = _row("have", top, have, gap)
	top = _row("from", top, sources.lay(_cost_row.costs(), box, top, sources_shown), gap)
	var status: String = str(card.get("status", ""))
	var color: Color = _screen["selected_color"] if card.get("can_craft", false) else \
		(_screen["reason_color"] if str(card.get("state", "")) == HubTreeView.LOCKED else _screen["text_color"])
	_status.modulate = color
	var last: float = _wrapped(_status, status, box.position.x, top, box.size.x) if status != "" else 0.0
	_row("status", top, last, gap)
	return top - last


## The card's rows as drawn, in order: {"kind" (`ROWS`), "top", "bottom"} in
## face metres; a row with nothing in it has no height.
func rows() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	out.assign(_rows if visible else [])
	return out


## The words shown, top first: the name, the numbers, the comparison, the need row's word and
## each need (or the needs row's words), the have row's word and each have (or
## the have row's words), the status.
func words() -> Array[String]:
	var shown: Array[String] = []
	for label: Label3D in _all_labels():
		if visible and label.visible:
			shown.append(label.text)
	return shown


## Each shown cost as "have/need", in the order of `cost_icons`.
func counts() -> Array[String]:
	return _cost_row.counts()


## How each held amount is marked, in the order of `cost_icons`: {"short",
## "color" (its words'), "ringed" (a ring round its icon), "text"}.
func have_marks() -> Array[Dictionary]:
	return _cost_row.have_marks()


## The comparison lines shown (#1744).
func compared() -> Array[String]:
	var out: Array[String] = []
	if visible and _compare.visible:
		out.assign(_compare.text.split("\n"))
	return out


func status() -> String:
	return _status.text if visible and _status.visible else ""


## Each short ring shown: x, y its middle on the face, z its outer radius.
func short_rings() -> Array[Vector3]:
	var out: Array[Vector3] = []
	if visible:
		out = _cost_row.short_rings()
	return out


## How many need icons are ringed as short.
func short_marks() -> int:
	return short_rings().size()


## One line of the card's font, in metres.
func line_m() -> float:
	return HubCardWords.line_m(_screen, font_size())


func font_size() -> int:
	return int(_template["card_font_size"])


func icon_m() -> float:
	return _template["card_icon_m"]


## The labels in the card's reading order.
func _all_labels() -> Array[Label3D]:
	var out: Array[Label3D] = [_name, _numbers, _compare]
	var costs: Array[Label3D] = _cost_row.labels()
	var half: int = costs.size() / 2
	out.append_array(costs.slice(0, half))
	out.append(_needs_text)
	out.append_array(costs.slice(half))
	out.append_array([_have_text, _status])
	return out


## Writes `text` across the card's `box` from `top`, its height; none for no text.
func _text_row(label: Label3D, text: String, box: Rect2, top: float) -> float:
	return _wrapped(label, text, box.position.x, top, box.size.x) if text != "" else 0.0


func _row(kind: String, top: float, height: float, gap: float) -> float:
	_rows.append({"kind": kind, "top": top, "bottom": top - height})
	return top - height - (gap if height > 0.0 else 0.0)


func _wrapped(label: Label3D, text: String, left: float, top: float, width: float) -> float:
	return HubCardWords.wrapped(label, text, left, top, width, _screen)


func _put(label: Label3D, text: String, left: float, y: float) -> void:
	HubCardWords.put(label, text, left, y, _screen)


func _width(text: String) -> float:
	return HubCardWords.width(text, _screen, font_size())


func _label(part: String, color: Color, wraps: bool) -> Label3D:
	var made: Label3D = HubCardWords.label(part, color, wraps, _screen, font_size(), _layers)
	add_child(made)
	return made
