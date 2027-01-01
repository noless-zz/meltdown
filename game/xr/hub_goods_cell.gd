class_name HubGoodsCell
extends RefCounted

## One kind of goods on the transfer terminal's screen (#3337, COOP-8, CRW-2): its icon
## with how many of it under it, and for a miner the rank mark of the tavern
## (`HubCrewRanks`) beside the number. The chosen kind is framed, so the choice is a shape
## and not only a colour. It has no back of its own: a side's cells stand on one plate.
## Two full sides are 16 cells and every shape is a draw call, so a cell's picture is one
## mesh (`HubFlatMerge`, PRF-2).
##
## Drawn into a `HubBoardView` item from `HubTransferTiles`' data; presentation only
## (ARC-3, MP-2).

const COUNT: String = "Count"
const PICTURE: String = "Picture"
const SELECTED: String = "Selected"
## The number's middle and the mark's, as shares of the cell's width from its middle.
const SIDE: float = 0.24
## Left free at the cell's edge, metres.
const EDGE_M: float = 0.003

static var _crowd: HubTavernCrowdSpec = null
static var _pictures: Dictionary[String, ArrayMesh] = {}


## Draws `item` into `spot` on a cell `width` metres wide.
static func fill(spot: Node3D, item: Dictionary, width: float, icons: HubIcons, screen: Dictionary, layers: int) -> void:
	var height: float = item["height_m"]
	var icon_m: float = item["icon_m"]
	var line_m: float = height - icon_m  # What is left for the number, its middle below the icon.
	var line_y: float = (line_m - height) * 0.5
	var rank: int = item["rank"]
	var picture: MeshInstance3D = MeshInstance3D.new()
	picture.name = PICTURE
	picture.mesh = _picture(item, width, icons, screen, line_m * 0.5 - EDGE_M, line_y)
	picture.layers = layers
	picture.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	spot.add_child(picture)
	var count: Label3D = HubScreenWords.label(COUNT, item["font_size"], layers, screen)
	count.visible = true
	count.text = str(item["count"])
	var room: float = (width * (0.5 if rank > 0 else 1.0)) - EDGE_M
	var across: float = HubCardWords.width(count.text, screen, count.font_size)
	if across > room:
		count.font_size = maxi(1, int(floorf(float(count.font_size) * room / across)))
	count.modulate = screen["selected_color"] if item["selected"] else screen["text_color"]
	count.position = Vector3(-width * SIDE if rank > 0 else 0.0, line_y, HubBoardStrips.TEXT_Z_M)
	spot.add_child(count)
	if item["selected"]:
		HubCrewFigure.frame(spot, SELECTED, Vector2(width, height) - Vector2.ONE * HubBoardStrips.FRAME_M * 2.0,
			screen["selected_color"], layers)


## The icon at height `icon_y` and the mark at `line_y`, as one mesh, made once for each
## kind and size.
static func _picture(item: Dictionary, width: float, icons: HubIcons, screen: Dictionary, icon_y: float, line_y: float) -> ArrayMesh:
	var icon: Dictionary = item["icon"]
	var rank: int = item["rank"]
	var look: Dictionary = icons.icon(str(icon["group"]), str(icon["id"]))
	var key: String = str([look, rank, width, item["icon_m"], item["rank_m"], icon_y, line_y, screen["text_color"]])
	if _pictures.has(key):
		return _pictures[key]
	var parts: Node3D = Node3D.new()
	var drawn: HubIcon = HubIcon.new(look, item["icon_m"])
	drawn.position = Vector3(0.0, icon_y, HubBoardStrips.ICON_Z_M)
	parts.add_child(drawn)
	if rank > 0:
		if _crowd == null:
			_crowd = HubTavernCrowdSpec.load_shipped()
		if _crowd.error == "":
			var mark: Node3D = HubCrewRanks.mark_of(rank, item["rank_m"], _crowd, screen["text_color"], 1)
			mark.position = Vector3(width * SIDE, line_y, HubBoardStrips.BAR_Z_M)
			parts.add_child(mark)
	_pictures[key] = HubFlatMerge.mesh_of(parts)
	parts.free()
	return _pictures[key]
