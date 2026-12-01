class_name HubLogFigure
extends RefCounted

## One Logbook gauge on the Logbook's screen (#1558, part of playtest #1539,
## CRW-2): a plate with the counter's icon large on its left and, beside it,
## the number over one short caption ("2" over "Won"). A counter that is a part
## of another (a won run of all runs) has a bar of that whole beside its
## number, so the share is seen as a length. The selected gauge is framed in
## the selected colour, so the choice is a shape, not only a colour; its words
## are on the template card, not here.
##
## Drawn into a `HubBoardView` item from `HubLogFigures`' data with the sizes
## `HubLogPicture.plan` set on it; presentation only (ARC-3, MP-2).

const ICON: String = "Icon"
const FIGURE: String = "Figure"
const CAPTION: String = "Caption"
const SELECTED: String = "Selected"
const BACK_Z_M: float = 0.0008
const BAR_Z_M: float = 0.0014
const ICON_Z_M: float = 0.0025
## A bar shorter than this is left out rather than drawn as a sliver.
const LEAST_BAR_M: float = 0.008


## `item` with the sizes it is drawn at: `tile_m`, `icon_m`, `gap_m`,
## `figure_font_size`, `caption_font_size`, `bar_m`. A gauge the picture did
## not plan (the board drawn on its own) takes a tile of the board's columns at
## the board's sizes.
static func sized(item: Dictionary, drawing: Dictionary, width: float, look: Dictionary) -> Dictionary:
	if item.has("tile_m"):
		return item
	var out: Dictionary = item.duplicate()
	var tile: Vector2 = Vector2(width / float(item["columns"]), float(drawing["tile_height_m"]))
	var gap: float = look["gap_m"]
	out["tile_m"] = tile
	out["gap_m"] = gap
	out["icon_m"] = minf((tile.y - gap * 3.0) * float(look["icon_share"]), tile.x * 0.4)
	out["figure_font_size"] = int(look["figure_font_size"])
	out["caption_font_size"] = int(look["caption_font_size"])
	out["bar_m"] = look["bar_height_m"]
	return out


## Draws gauge `item` (as `sized` gives it) into `spot`.
static func fill(spot: Node3D, item: Dictionary, icons: HubIcons, screen: Dictionary, layers: int) -> void:
	var tile: Vector2 = item["tile_m"]
	var gap: float = item["gap_m"]
	var plate: Vector2 = tile - Vector2(gap, gap)
	spot.add_child(HubFlat.box(Vector3(0.0, 0.0, BACK_Z_M), Vector3(plate.x, plate.y, HubIcon.THICK_M),
		(screen["screen_color"] as Color).lightened(0.08), layers, "Back"))
	if item["selected"]:
		HubCrewFigure.frame(spot, SELECTED, plate, screen["selected_color"], layers)
	var icon_m: float = item["icon_m"]
	var figure_font: int = item["figure_font_size"]
	var caption_font: int = item["caption_font_size"]
	var fill_part: float = float(item["fill"])
	var left: float = -plate.x * 0.5 + gap
	if fill_part < 0.0:  # With no bar to stretch, the icon and its words stand in the plate's middle.
		var words_w: float = maxf(HubCardWords.width(str(item["figure"]), screen, figure_font),
			HubCardWords.width(str(item["caption"]), screen, caption_font))
		left = maxf(left, -(icon_m + gap * 2.0 + words_w) * 0.5)
	var icon: Dictionary = item["icon"]
	var drawn: HubIcon = HubIcon.new(icons.icon(str(icon["group"]), str(icon["id"])), icon_m, layers)
	drawn.name = ICON
	drawn.position = Vector3(left + icon_m * 0.5, 0.0, ICON_Z_M)
	spot.add_child(drawn)
	var words_left: float = left + icon_m + gap * 2.0
	var figure_line: float = HubCardWords.line_m(screen, figure_font)
	var caption_line: float = HubCardWords.line_m(screen, caption_font)
	var figure_y: float = caption_line * 0.5
	var caption_y: float = -figure_line * 0.5
	var color: Color = screen["selected_color"] if item["selected"] else screen["text_color"]
	var figure: Label3D = HubCardWords.label(FIGURE, color, false, screen, figure_font, layers)
	spot.add_child(figure)
	HubCardWords.put(figure, str(item["figure"]), words_left, figure_y, screen)
	var caption: Label3D = HubCardWords.label(CAPTION, screen["text_color"], false, screen, caption_font, layers)
	spot.add_child(caption)
	HubCardWords.put(caption, str(item["caption"]), words_left, caption_y, screen)
	var start: float = words_left + HubCardWords.width(str(item["figure"]), screen, figure_font) + gap * 2.0
	var length: float = plate.x * 0.5 - gap - start
	if fill_part >= 0.0 and length >= LEAST_BAR_M:
		_bar(spot, start, figure_y, length, float(item["bar_m"]), fill_part, screen, layers)


## What is wrong with drawn gauge `spot`, or "": its number or caption taller
## than the icon they describe.
static func problem(spot: Node3D, screen: Dictionary) -> String:
	var icon: HubIcon = spot.get_node_or_null(ICON) as HubIcon
	if icon == null:
		return "%s has no icon" % spot.name
	for part: String in [FIGURE, CAPTION]:
		var label: Label3D = spot.get_node_or_null(part) as Label3D
		if label == null:
			continue
		var line: float = HubCardWords.line_m(screen, label.font_size)
		if line > icon.size_m + 0.00001:
			return "\"%s\" on %s is %.4f m tall, over its %.4f m icon" % [label.text, spot.name, line, icon.size_m]
	return ""


## The plate's size as drawn, metres.
static func plate_size(spot: Node3D) -> Vector2:
	var back: Node3D = spot.get_node_or_null("Back") as Node3D
	return Vector2(back.scale.x, back.scale.y) if back != null else Vector2.ZERO


## A track from `start` of `length` at `y`, filled to `fill` in the text's colour.
static func _bar(spot: Node3D, start: float, y: float, length: float, thick: float, fill_part: float,
		screen: Dictionary, layers: int) -> void:
	spot.add_child(HubFlat.box(Vector3(start + length * 0.5, y, BAR_Z_M), Vector3(length, thick, HubIcon.THICK_M),
		(screen["text_color"] as Color).darkened(0.7), layers, "Track"))
	if fill_part > 0.0:
		spot.add_child(HubFlat.box(Vector3(start + length * fill_part * 0.5, y, BAR_Z_M + 0.0002),
			Vector3(length * fill_part, thick, HubIcon.THICK_M), screen["text_color"], layers, "Fill"))
