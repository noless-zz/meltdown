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
## instead (`needs_text`, `have_text`): where the Parts Locker's component comes
## from and what spends it (#1649, #1669). Rows, order and box stay the template's: one design.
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
## "have", "need", "short"}, "status", "can_craft", "compare"; or `HubLocker.card`,
## with "needs_text" and "have_text" in place of costs) in the template's box;
## an empty card hides it. The card shown already is left as it is, and a
## new one is laid once: what it gives up is measured first (#2405, PRF-2).
func show_card(card: Dictionary) -> void:
	HubCardLay.show_card(self, card)


## Where `HubCardLay.lay` would end `card`'s last row with what is shown now, touching
## no label or icon (`HubCardMeasure`).
func measure(card: Dictionary) -> float:
	return HubCardMeasure.bottom(card, _template, _screen, sources, Vector3i(numbers_shown, compare_shown, sources_shown))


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


func _put(label: Label3D, text: String, left: float, y: float) -> void:
	HubCardWords.put(label, text, left, y, _screen)


func _width(text: String) -> float:
	return HubCardWords.width(text, _screen, font_size())


func _label(part: String, color: Color, wraps: bool) -> Label3D:
	var made: Label3D = HubCardWords.label(part, color, wraps, _screen, font_size(), _layers)
	add_child(made)
	return made
