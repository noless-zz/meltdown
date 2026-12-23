class_name HubBoardView
extends Node3D

## The Crew Quarters' board on its station screen (#1368, CRW-1, CRW-2): crew
## figures (`HubCrewFigure`, #1557) and attribute bars (a fill for the current value,
## a tick at stock, the number beside them); the Logbook's gauges left its
## console for the wall billboard (#1827); on the Fitting Bay, a
## mount's before and after as two bars on one scale (#1385). The selected item gets a
## frame in the selected colour, so the choice is a shape, not only a colour.
##
## It draws the hub text's `drawing()` data and nothing else: it reads no
## profile, writes no simulation state (MP-2) and reads no comfort setting
## (ARC-3). Words use the screen's row size, so they read as the rows do.
## Hung on the station's `HubStationScreen`, so it comes forward with the words.
##
## Each item is made once for what it shows and kept (`HubKept`, #1537): a
## stick step shows the kept card, bar or tile for the new selection and
## hides the old, so it costs no frame. What goes inside an item, a bar strip,
## a pair or a tile, is drawn by `HubBoardStrips` (#2192).

const NODE_NAME: String = "BoardView"
## The item types the drawing names (the hub text's; `xr/` names no meta class).
## A crew role's figure (#1557).
const FIGURE: String = "figure"
const BAR: String = "bar"
## A mount's before and after on the Fitting Bay (#1385).
const PAIR: String = "pair"
## A Parts Locker component: its icon and count (#1413).
const PART: String = "part"
## A tile of words, a colour or both: the Co-op station's player slots and
## room code colours (#2702).
const TILE: String = "tile"
## The strips' depths, gaps and sizes, kept here by name for callers (#2192);
## `HubBoardStrips` draws with them.
const BACK_Z_M: float = HubBoardStrips.BACK_Z_M
const BAR_Z_M: float = HubBoardStrips.BAR_Z_M
const ICON_Z_M: float = HubBoardStrips.ICON_Z_M
const TEXT_Z_M: float = HubBoardStrips.TEXT_Z_M
const GAP_M: float = HubBoardStrips.GAP_M
const FRAME_M: float = HubBoardStrips.FRAME_M
const BACK_FILL: float = HubBoardStrips.BACK_FILL
const TICK_HEIGHT: float = HubBoardStrips.TICK_HEIGHT

## Item id to the node drawn for it.
var items: Dictionary[String, Node3D] = {}
## The item framed as selected, or "".
var selected_item: String = ""
## Bar item id to its drawn fill and stock mark, as fractions of its length;
## a pair's fill is its after bar's.
var fills: Dictionary[String, float] = {}
var marks: Dictionary[String, float] = {}
## Pair item id to its before bar's fill.
var befores: Dictionary[String, float] = {}
## A Parts Locker tile's size in metres, for the aim (#1771); zero without tiles.
var tile_size_m: Vector2 = Vector2.ZERO

var _icons: HubIcons
var _screen: Dictionary
var _layers: int
var _kept: HubKept = HubKept.new()
var _strips: HubBoardStrips


func _init(icons: HubIcons, screen: Dictionary, layers: int = 1) -> void:
	name = NODE_NAME
	_icons = icons
	_screen = screen
	_layers = layers
	_strips = HubBoardStrips.new(icons, screen, layers)


## Draws `drawing` (the hub text's `drawing()`) on a face of `face` metres.
## The station's row lines are not needed: the board sits under them.
func show_drawing(drawing: Dictionary, _shown: Array[Dictionary], _first: int, face: Vector2) -> void:
	visible = true
	_begin()
	var width: float = face.x - HubStationScreen.MARGIN_M * 2.0
	var layout: Dictionary = drawing.duplicate()
	layout.erase("items")
	layout.erase("caption")  # The card changes with the selection; the figures do not.
	var laid: String = "%s|%s" % [layout, width]
	for item: Dictionary in drawing["items"]:
		var at: Vector2 = item["at"]
		if str(item["type"]) == PART:
			tile_size_m = Vector2(width / float(item["columns"]), float(drawing["tile_height_m"]))
		if str(item["type"]) == PART or str(item["type"]) == TILE:
			at.x = -width * 0.5 + width / float(item["columns"]) * (float(item["column"]) + 0.5)
		var content: Dictionary = item.duplicate()
		content.erase("at")  # A kept item is placed again; everything else it was built from.
		var key: String = "%s|%s" % [content, laid]
		var spot: Node3D = _kept.take(key)
		if spot == null:
			spot = _kept.keep(key, _make_item(item, drawing, width))
			add_child(spot)
		spot.position = Vector3(at.x, at.y, 0.0)
		_note(item)
		items[str(item["id"])] = spot
		if item["selected"]:
			selected_item = str(item["id"])
	_kept.end()


func _make_item(item: Dictionary, drawing: Dictionary, width: float) -> Node3D:
	var spot: Node3D = Node3D.new()
	spot.name = "Item_%s" % str(item["id"]).replace(":", "_")
	match str(item["type"]):
		FIGURE:
			HubCrewFigure.fill(spot, HubCrewFigure.sized(item, drawing, width, HubCrewLook.FALLBACK), _icons, _screen,
				_layers)
		BAR:
			_strips.bar(spot, item, drawing, width)
		PAIR:
			_strips.pair(spot, item, drawing, width)
		PART:
			_strips.part(spot, item, drawing, width / float(item["columns"]))
		TILE:
			_strips.tile(spot, item, drawing, width / float(item["columns"]))
	return spot


## What the drawing says of `item`'s bars, for the checks: its fill, stock mark and before.
func _note(item: Dictionary) -> void:
	var id: String = str(item["id"])
	match str(item["type"]):
		BAR:
			fills[id] = float(item["fill"])
			marks[id] = float(item["mark"])
		PAIR:
			befores[id] = float(item["before"])
			fills[id] = float(item["after"])
			if float(item["mark"]) >= 0.0:
				marks[id] = float(item["mark"])


## Pointing picks nothing on a board; the stick chooses.
func can_point() -> bool:
	return false


func point_on(_origin: Vector3, _direction: Vector3, _ancestor: Node) -> Variant:
	return null


## The texts drawn for item `id`, left to right, top down.
func item_texts(id: String) -> Array[String]:
	var out: Array[String] = []
	if items.has(id):
		for label: Node in items[id].find_children("*", "Label3D", true, false):
			out.append((label as Label3D).text)
	return out


## Frees the items no drawing used since the last call (`HubKept.forget_unseen`).
func forget_unseen() -> int:
	return _kept.forget_unseen()


func kept_count() -> int:
	return _kept.count()


## Starts a drawing: nothing is shown yet, every kept item may be taken again.
func _begin() -> void:
	_kept.begin()
	items.clear()
	fills.clear()
	marks.clear()
	befores.clear()
	tile_size_m = Vector2.ZERO
	selected_item = ""
