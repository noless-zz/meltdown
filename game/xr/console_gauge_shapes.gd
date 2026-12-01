class_name ConsoleGaugeShapes
extends RefCounted

## The pieces each instrument shape is drawn from (#1685, GFX-2, ARC-4): plain
## rectangles in the instrument's face, so one multimesh draws them all and a
## test can read what is drawn without a renderer. A state shows by the
## pieces themselves changing, never by a line of text and never by blinking:
##
## - `segments` (hull): a row of blocks; lit blocks count the fill. Low, the
##   lit blocks turn the warning colour and the empty ones glow it dimly.
## - `arc` (shield): blocks round a shallow arc. Low as above; down (empty),
##   every block shrinks to a thin warning-coloured rim, so the arc goes hollow.
## - `cells` (energy): a battery, its case and tip round a row of cells. Low,
##   the case and the lit cells turn the warning colour; empty, no cell is lit.
##
## Each piece is {"at": centre Vector2, "size": Vector2, "turn": radians
## anticlockwise, "color": Color, "lit": bool}, in metres in the face's plane
## (x right, y up). `lit` marks a block or cell that counts the fill; the
## battery's case never does. Every shape keeps its piece count in every state.

## The share of the colour an unlit piece keeps in the normal state.
const TRACK_SHARE: float = 0.15
## The share of the warning colour an unlit piece keeps when low or empty.
const WARN_SHARE: float = 0.45
## Gap between pieces as a share of the shape's width.
const GAP_SHARE: float = 0.03
## The arc's thickness as a share of the area's height, and the rim it
## shrinks to when the shield is down, as a share of that thickness.
const ARC_THICK_SHARE: float = 0.5
const RIM_SHARE: float = 0.3
## The battery's case thickness and its tip's width and height, as shares.
const CASE_SHARE: float = 0.12
const TIP_WIDTH_SHARE: float = 0.07
const TIP_HEIGHT_SHARE: float = 0.45
## Pieces the battery draws besides its cells: four case sides and the tip.
const CASE_PIECES: int = 5


## How many pieces `style` draws, in every state.
static func count(style: ConsoleGaugeStyle) -> int:
	return style.pieces + (CASE_PIECES if style.shape == ConsoleGaugeStyle.CELLS else 0)


## How many of `style`'s pieces are lit at `fill`: any fill over empty lights
## at least one, so a sliver of hull still shows.
static func lit_count(style: ConsoleGaugeStyle, fill: float) -> int:
	if style.state_of(fill) == ConsoleGaugeStyle.EMPTY:
		return 0
	return clampi(ceili(fill * style.pieces - 0.0001), 1, style.pieces)


## The pieces of `style` at `fill` (0..1) inside `area` (face metres,
## `position` its lower left corner).
static func pieces(style: ConsoleGaugeStyle, area: Rect2, fill: float) -> Array[Dictionary]:
	var state: String = style.state_of(fill)
	var lit: int = lit_count(style, fill)
	match style.shape:
		ConsoleGaugeStyle.ARC:
			return _arc(style, area, state, lit)
		ConsoleGaugeStyle.CELLS:
			return _cells(style, area, state, lit)
	return _segments(style, area, state, lit)


## The colour of a cell or block: lit or not, in `state`.
static func block_color(style: ConsoleGaugeStyle, state: String, lit: bool) -> Color:
	var normal: bool = state == ConsoleGaugeStyle.NORMAL
	if lit:
		return style.color if normal else style.low_color
	return _share(style.color, TRACK_SHARE) if normal else _share(style.low_color, WARN_SHARE)


static func _segments(style: ConsoleGaugeStyle, area: Rect2, state: String, lit: int) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	for index: int in style.pieces:
		found.append(_row_piece(area, style.pieces, index, block_color(style, state, index < lit), index < lit))
	return found


static func _arc(style: ConsoleGaugeStyle, area: Rect2, state: String, lit: int) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	var thick: float = area.size.y * ARC_THICK_SHARE
	var sag: float = area.size.y - thick
	var half_width: float = area.size.x * 0.5
	var outer: float = (half_width * half_width + sag * sag) / (2.0 * sag)
	var span: float = asin(clampf(half_width / outer, 0.0, 1.0))
	var centre: Vector2 = Vector2(area.get_center().x, area.end.y - outer)
	var down: bool = state == ConsoleGaugeStyle.EMPTY
	var band: float = thick * RIM_SHARE if down else thick
	var radius: float = outer - band * 0.5
	var step: float = 2.0 * span / style.pieces
	for index: int in style.pieces:
		var angle: float = -span + step * (index + 0.5)
		var length: float = 2.0 * (outer - thick) * sin(step * 0.5) * (1.0 - GAP_SHARE * 4.0)
		var at: Vector2 = centre + Vector2(sin(angle), cos(angle)) * radius
		var on: bool = index < lit
		var color: Color = style.low_color if down else block_color(style, state, on)
		found.append(_piece(at, Vector2(length, band), -angle, color, on))
	return found


static func _cells(style: ConsoleGaugeStyle, area: Rect2, state: String, lit: int) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	var case_color: Color = style.color if state == ConsoleGaugeStyle.NORMAL else style.low_color
	var wall: float = area.size.y * CASE_SHARE
	var tip: Vector2 = Vector2(area.size.x * TIP_WIDTH_SHARE, area.size.y * TIP_HEIGHT_SHARE)
	var body: Rect2 = Rect2(area.position, Vector2(area.size.x - tip.x, area.size.y))
	var middle: float = body.get_center().y
	found.append(_piece(Vector2(body.get_center().x, body.end.y - wall * 0.5), Vector2(body.size.x, wall), 0.0, case_color, false))
	found.append(_piece(Vector2(body.get_center().x, body.position.y + wall * 0.5), Vector2(body.size.x, wall), 0.0, case_color, false))
	found.append(_piece(Vector2(body.position.x + wall * 0.5, middle), Vector2(wall, body.size.y), 0.0, case_color, false))
	found.append(_piece(Vector2(body.end.x - wall * 0.5, middle), Vector2(wall, body.size.y), 0.0, case_color, false))
	found.append(_piece(Vector2(body.end.x + tip.x * 0.5, middle), tip, 0.0, case_color, false))
	var inner: Rect2 = body.grow(-wall * 1.8)
	for index: int in style.pieces:
		found.append(_row_piece(inner, style.pieces, index, block_color(style, state, index < lit), index < lit))
	return found


## Block `index` of `pieces` side by side across `row`, with gaps between.
static func _row_piece(row: Rect2, pieces: int, index: int, color: Color, lit: bool) -> Dictionary:
	var gap: float = row.size.x * GAP_SHARE
	var width: float = (row.size.x - gap * (pieces - 1)) / pieces
	var x: float = row.position.x + width * 0.5 + index * (width + gap)
	return _piece(Vector2(x, row.get_center().y), Vector2(width, row.size.y), 0.0, color, lit)


static func _piece(at: Vector2, size: Vector2, turn: float, color: Color, lit: bool) -> Dictionary:
	return {"at": at, "size": size, "turn": turn, "color": color, "lit": lit}


static func _share(color: Color, share: float) -> Color:
	return Color(color.r * share, color.g * share, color.b * share)
