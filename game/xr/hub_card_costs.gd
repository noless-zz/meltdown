class_name HubCardCosts
extends RefCounted

## The item card's needs and have rows (`HubItemCardView`, #1647, #1709,
## CRW-2, CRF-3, ARC-4): each needed component as its icon and "×amount", and
## under it the amount held. Since #1709 each row starts with its word from
## the template (`need_word`, `have_word`), so the two numbers are no longer
## bare: the owner could see what he had but not which number was which. A
## component the pilot is short of says how many more in the screens' refusal
## colour (`short_text`) and keeps the ring round its icon, so short and
## enough differ by a shape and words, not colour alone.
##
## Kept apart from the card so the card's file holds its rows' order. Its
## labels and icons hang on the card itself, named as before ("Need0",
## "Have0", "Short0"). Presentation only (ARC-3, MP-2).

const MOST_COSTS: int = 4
## Where the template's `short_text` puts the amount held and the amount still needed.
const HAVE_TAG: String = "{have}"
const MORE_TAG: String = "{more}"

## The need icons shown now, in the card's order (the crafting moment flies them in).
var icons: Array[HubIcon] = []
## The row words' labels, "Need" and "Have" by default.
var need_word: Label3D
var have_word: Label3D

var _card: Node3D
var _hub_icons: HubIcons
var _screen: Dictionary
var _template: Dictionary
var _layers: int
var _needs: Array[Label3D] = []
var _haves: Array[Label3D] = []
var _made_icons: Dictionary[String, HubIcon] = {}
var _rings: Array[HubIcon] = []
var _costs: Array = []
## Whether the have row gives only the amounts held: the long words would not fit the card.
var _compact: bool = false


func _init(card: Node3D, hub_icons: HubIcons, screen: Dictionary, layers: int, template: Dictionary) -> void:
	_card = card
	_hub_icons = hub_icons
	_screen = screen
	_template = template
	_layers = layers
	need_word = _label("NeedWord", screen["text_color"])
	have_word = _label("HaveWord", screen["text_color"])
	for i: int in MOST_COSTS:
		_needs.append(_label("Need%d" % i, screen["text_color"]))
		_haves.append(_label("Have%d" % i, screen["text_color"]))


## Hides everything and keeps `costs` (the card's, at most `MOST_COSTS`) for the next lay.
func reset(costs: Array) -> void:
	_costs = costs.slice(0, MOST_COSTS)
	icons.clear()
	for each: HubIcon in _made_icons.values():
		each.visible = false
	for ring: HubIcon in _rings:
		ring.visible = false
	for label: Label3D in labels():
		label.visible = false


func is_empty() -> bool:
	return _costs.is_empty()


## The costs' labels in reading order: the need row's, then the have row's.
func labels() -> Array[Label3D]:
	var out: Array[Label3D] = [need_word]
	out.append_array(_needs)
	out.append(have_word)
	out.append_array(_haves)
	return out


## What the have row says of `cost`: the amount held, and when short how many
## more, unless the row is `compact`.
func have_text(cost: Dictionary, compact: bool = _compact) -> String:
	var have: int = int(cost["have"])
	if not cost["short"] or compact:
		return str(have)
	var more: int = maxi(int(cost["need"]) - have, 0)
	return str(_template["short_text"]).replace(HAVE_TAG, str(have)).replace(MORE_TAG, str(more))


## Lays the needs row from `left` across `width`, its top at `top`: the row's
## word, then each component's icon and "×amount", each in a column as wide as
## its need or its have, whichever is wider, so the have row under it never
## runs into the next. Should the short lines not fit `width`, the have row
## gives only the amounts held (`compact`); the ring, the colour and the
## card's status still say what is short. The row's height.
func lay_needs(left: float, top: float, width: float) -> float:
	if _costs.is_empty():
		return 0.0
	var size: float = icon_m()
	var gap: float = float(_template["item_gap_m"])
	var height: float = maxf(size, line_m())
	var middle: float = top - height * 0.5
	var start: float = _heading() + gap * 2.0 + size * float(_template["short_ring"] - 1.0) * 0.5
	_compact = start + _columns(false) > width
	HubCardWords.put(need_word, str(_template["need_word"]), left, middle, _screen)
	var at: float = left + start
	for i: int in _costs.size():
		var cost: Dictionary = _costs[i]
		var icon: HubIcon = _cost_icon(cost["icon"], size)
		icon.position = Vector3(at + size * 0.5, middle, HubItemCardView.ICON_Z_M)
		icons.append(icon)
		if cost["short"]:
			_short_ring(i, icon.position, size * float(_template["short_ring"]))
		HubCardWords.put(_needs[i], _need_text(cost), at + size + gap * 0.5, middle, _screen)
		at += _column(cost, _compact) + gap * 3.0
	return height


## Whether the have row gives only the amounts held, as last laid.
func compact() -> bool:
	return _compact


## How wide the row words' column is: the wider of the two words.
func _heading() -> float:
	return maxf(_width(str(_template["need_word"])), _width(str(_template["have_word"])))


func _need_text(cost: Dictionary) -> String:
	return "×%d" % int(cost["need"])


## One component's column: its icon and need, or its have under them, whichever is wider.
func _column(cost: Dictionary, compact_have: bool) -> float:
	var size: float = icon_m()
	var gap: float = float(_template["item_gap_m"])
	return maxf(size + gap * 0.5 + _width(_need_text(cost)), _width(have_text(cost, compact_have)))


## How wide every component's column is together, with the gaps but the last.
func _columns(compact_have: bool) -> float:
	var gap: float = float(_template["item_gap_m"])
	var across: float = 0.0
	for cost: Dictionary in _costs:
		across += _column(cost, compact_have) + gap * 3.0
	return across - gap * 3.0


## Writes the have row's word and each held amount under its need's icon; the row's height.
func lay_have(left: float, top: float) -> float:
	if _costs.is_empty():
		return 0.0
	var middle: float = top - line_m() * 0.5
	HubCardWords.put(have_word, str(_template["have_word"]), left, middle, _screen)
	for i: int in icons.size():
		var cost: Dictionary = _costs[i]
		_haves[i].modulate = _screen["reason_color"] if cost["short"] else _screen["text_color"]
		HubCardWords.put(_haves[i], have_text(cost), icons[i].position.x - icon_m() * 0.5, middle, _screen)
	return line_m()


## Each shown cost as "have/need", in the order of `icons`.
func counts() -> Array[String]:
	var shown: Array[String] = []
	for i: int in icons.size():
		shown.append("%d/%d" % [int(_costs[i]["have"]), int(_costs[i]["need"])])
	return shown


## How each held amount is marked, in the order of `icons`: {"short", "color"
## (its words'), "ringed" (a ring round its icon), "text" (its words)}.
func have_marks() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i: int in icons.size():
		out.append({"short": bool(_costs[i]["short"]), "color": _haves[i].modulate,
			"ringed": i < _rings.size() and _rings[i].visible, "text": _haves[i].text})
	return out


## Each short ring shown: x, y its middle on the face, z its outer radius.
func short_rings() -> Array[Vector3]:
	var out: Array[Vector3] = []
	for ring: HubIcon in _rings:
		if ring.visible:
			out.append(Vector3(ring.position.x, ring.position.y, ring.scale.x * 0.5))
	return out


## The costs, as the card was given them (at most `MOST_COSTS`).
func costs() -> Array:
	return _costs


func icon_m() -> float:
	return _template["card_icon_m"]


func line_m() -> float:
	return HubCardWords.line_m(_screen, int(_template["card_font_size"]))


func _width(text: String) -> float:
	return HubCardWords.width(text, _screen, int(_template["card_font_size"]))


func _cost_icon(icon: Dictionary, size: float) -> HubIcon:
	var key: String = "%s|%s|%s" % [icon["group"], icon["id"], size]
	if not _made_icons.has(key):
		var made: HubIcon = HubIcon.new(_hub_icons.icon(str(icon["group"]), str(icon["id"])), size, _layers)
		made.name = "Need_%s" % icon["id"]
		made.set_meta(&"icon", icon)
		_card.add_child(made)
		_made_icons[key] = made
	_made_icons[key].visible = true
	return _made_icons[key]


func _short_ring(index: int, at: Vector3, across: float) -> void:
	while _rings.size() <= index:
		var made: HubIcon = HubIcon.new(HubTreeView._ring(_screen["reason_color"], 1.0), 1.0, _layers)
		made.name = "Short%d" % _rings.size()
		_card.add_child(made)
		_rings.append(made)
	_rings[index].visible = true
	_rings[index].scale = Vector3(across, across, 1.0)
	_rings[index].position = Vector3(at.x, at.y, HubItemCardView.ICON_Z_M - 0.001)


func _label(part: String, color: Color) -> Label3D:
	var made: Label3D = HubCardWords.label(part, color, false, _screen, int(_template["card_font_size"]), _layers)
	_card.add_child(made)
	return made
