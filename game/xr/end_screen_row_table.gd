class_name EndScreenRowTable
extends RefCounted

## Where the end screens' icon rows go when they are too many to stack on the
## board (#3078, COOP-5, CMF-8): a co-op escape lists the team, every pilot and
## what earlier escapes kept, up to six rows, and the board has room for two with
## their headings above. Here each row is one line, its heading on the left and
## its icons in a column beside it, so the eye stays on the board.
##
## The icons and counts keep their stacked size when there is room and shrink
## together, by `scale`, when there is not, but their digits never get smaller
## than the headings, the smallest letters of the end screens. All lengths are in
## metres in the plane the rows are drawn in.

## Free board kept at the left and right, and below the last row.
const SIDE_MARGIN_M: float = 0.03
const BOTTOM_MARGIN_M: float = 0.012
## The free width between the longest heading and the icons.
const COLUMN_GAP_M: float = 0.04
## An icon's share of its line's height; the rest keeps the lines apart.
const ICON_SHARE: float = 0.75

## Icons, counts and the gaps between them, against their stacked size.
var scale: float = 1.0
## One line's height.
var pitch_m: float = 0.0
## Where the headings begin, and where the icons do.
var left_m: float = 0.0
var column_m: float = 0.0


## `rows` lines from the top 0 down to the bottom of `board`. `headings_m` is the
## longest heading's width, `entries_m` the widest row of icons and `icon_m` an
## icon, both at the stacked size; the scale does not go below `least_scale`.
func _init(rows: int, board: Rect2, headings_m: float, entries_m: float, icon_m: float, least_scale: float) -> void:
	pitch_m = (-board.position.y - BOTTOM_MARGIN_M) / rows
	var room_m: float = board.size.x - SIDE_MARGIN_M * 2.0 - headings_m - COLUMN_GAP_M
	scale = maxf(minf(1.0, minf(pitch_m * ICON_SHARE / icon_m, room_m / maxf(entries_m, 0.001))), least_scale)
	left_m = board.get_center().x - (headings_m + COLUMN_GAP_M + entries_m * scale) * 0.5
	column_m = left_m + headings_m + COLUMN_GAP_M


## The middle of line `row`, from the top 0 down.
func middle_m(row: int) -> float:
	return -pitch_m * (row + 0.5)
