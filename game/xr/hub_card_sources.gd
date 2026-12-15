class_name HubCardSources
extends Node3D

## The item card's "from" row (#1559, CRF-1, CRF-3, CRF-7, CRW-2): under what is
## held, for each component the pilot is short of, in the card's order, where
## it comes from. Each source is a line of its icon and a short caption
## ("Hauler, lv 2+"), shallowest first, at most `most_sources` per component;
## a component no source gives reads "No source" in the screens' refusal
## colour, so a data gap shows at the base. The lines are the hub text's
## (`HubSourceList.of`, read from the data); this only lays them out.
##
## Kept apart from `HubItemCardView` so the card's file keeps its rows and this
## one its lines. Presentation only: no profile, no simulation state (MP-2),
## no comfort setting (ARC-3). Labels and icons are made once and kept (#1537).

const NODE_NAME: String = "Sources"

var _icons: HubIcons
var _screen: Dictionary
var _template: Dictionary
var _layers: int
var _labels: Array[Label3D] = []
var _made_icons: Dictionary[String, HubIcon] = {}
## What each shown line says: {"component", "icon", "caption", "missing"}.
var _shown: Array[Dictionary] = []


func _init(icons: HubIcons, screen: Dictionary, layers: int, template: Dictionary) -> void:
	name = NODE_NAME
	_icons = icons
	_screen = screen
	_template = template
	_layers = layers


## Hides every line.
func clear() -> void:
	_shown.clear()
	for label: Label3D in _labels:
		label.visible = false
	for icon: HubIcon in _made_icons.values():
		icon.visible = false


## Lays the source lines of `costs` (the card's: each short one with its
## "sources") across `box` from `top`, at most `most` per component; the height
## they take, 0 with none short.
func lay(costs: Array, box: Rect2, top: float, most: int) -> float:
	clear()
	var icon_size: float = icon_m()
	var gap: float = _template["item_gap_m"]
	var text_left: float = box.position.x + icon_size + gap
	var at: float = top
	for cost: Dictionary in costs:
		if not cost.get("short", false):
			continue
		var sources: Array = cost.get("sources", [])
		for source: Dictionary in sources.slice(0, maxi(most, 1)):
			var label: Label3D = _label(_shown.size())
			label.modulate = _screen["reason_color"] if source.get("missing", false) else _screen["text_color"]
			var text: float = HubCardWords.wrapped(label, str(source["caption"]), text_left, at,
				box.end.x - text_left, _screen)
			var height: float = maxf(text, icon_size)
			# The caption stands beside its icon's middle, not at the line's top.
			label.position.y = at - (height - text) * 0.5
			var icon: Dictionary = source.get("icon", {})
			if not icon.is_empty():
				var drawn: HubIcon = _icon(_shown.size(), icon, icon_size)
				drawn.position = Vector3(box.position.x + icon_size * 0.5, at - height * 0.5,
					HubItemCardView.ICON_Z_M)
			_shown.append({"component": str((cost["icon"] as Dictionary).get("id", "")), "icon": icon,
				"caption": str(source["caption"]), "missing": bool(source.get("missing", false))})
			at -= height
	return top - at


## The height `lay` would give for the same arguments, touching no label or
## icon: the card measures with it before it lays (#2405).
func height(costs: Array, box: Rect2, most: int) -> float:
	var icon_size: float = icon_m()
	var text_left: float = box.position.x + icon_size + float(_template["item_gap_m"])
	var across: float = 0.0
	for cost: Dictionary in costs:
		if not cost.get("short", false):
			continue
		for source: Dictionary in (cost.get("sources", []) as Array).slice(0, maxi(most, 1)):
			across += maxf(HubCardWords.height_of(str(source["caption"]), box.end.x - text_left, _screen, font_size()),
				icon_size)
	return across


## The lines shown, top first: {"component", "icon", "caption", "missing"}.
func shown() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	out.assign(_shown if visible else [])
	return out


## Each shown caption's label, in the order of `shown`.
func labels() -> Array[Label3D]:
	return _labels.slice(0, _shown.size())


## One line of the sources' font, in metres.
func line_m() -> float:
	return HubCardWords.line_m(_screen, font_size())


func font_size() -> int:
	return int(_template["source_font_size"])


func icon_m() -> float:
	return _template["source_icon_m"]


func _label(index: int) -> Label3D:
	while _labels.size() <= index:
		var made: Label3D = HubCardWords.label("Source%d" % _labels.size(), _screen["text_color"], true, _screen,
			font_size(), _layers)
		add_child(made)
		_labels.append(made)
	return _labels[index]


## Line `line`'s icon: one robot can be the source of two short components.
func _icon(line: int, icon: Dictionary, size: float) -> HubIcon:
	var key: String = "%d|%s|%s" % [line, icon["group"], icon["id"]]
	if not _made_icons.has(key):
		var made: HubIcon = HubIcon.new(_icons.icon(str(icon["group"]), str(icon["id"])), size, _layers)
		made.name = "Source_%s" % icon["id"]
		made.set_meta(&"icon", icon)
		add_child(made)
		_made_icons[key] = made
	_made_icons[key].visible = true
	return _made_icons[key]
