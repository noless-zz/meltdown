class_name HubCrewFigure
extends RefCounted

## One crew figure on the Crew Quarters' screen (#1557, CRW-2): a plate with
## the role's icon large and, under it, one line: how many hold the role
## ("×2"), then what it gives as an attribute icon and a number ("+10"). An empty place (a role
## nobody holds yet) is an outline and nothing else. The selected figure is
## framed in the selected colour, so the choice is a shape, not only a colour.
## Its name and benefit in words are on the template card, not here (#1539).
##
## Drawn into a `HubBoardView` item from `HubCrewFigures`' data with the sizes
## `HubCrewPicture.plan` set on it; presentation only (ARC-3, MP-2).

const ROLE_ICON: String = "RoleIcon"
const BENEFIT_ICON: String = "BenefitIcon"
const COUNT: String = "Count"
const FIGURE: String = "Figure"
const OUTLINE: String = "Outline"
const SELECTED: String = "Selected"
const BACK_Z_M: float = 0.0008
const BAR_Z_M: float = 0.0014
const ICON_Z_M: float = 0.0025
const FRAME_M: float = 0.0015
## An empty place's outline is the text colour darkened this much: there, but quiet.
const OUTLINE_DARKEN: float = 0.45


## `item` with the sizes it is drawn at: `tile_m`, `icon_m`, `figure_icon_m`,
## `font_size`, `gap_m`. A figure the picture did not plan (the board drawn
## on its own) takes a tile of the board's columns at the board's sizes.
static func sized(item: Dictionary, drawing: Dictionary, width: float, look: Dictionary) -> Dictionary:
	if item.has("tile_m"):
		return item
	var out: Dictionary = item.duplicate()
	var tile: Vector2 = Vector2(width / float(item["columns"]), float(drawing["tile_height_m"]))
	out["tile_m"] = tile
	out["gap_m"] = look["gap_m"]
	out["figure_icon_m"] = minf(float(look["figure_icon_m"]), tile.y * (1.0 - float(look["role_icon_share"])) * 0.8)
	out["icon_m"] = minf(tile.y * float(look["role_icon_share"]), tile.x * 0.5)
	out["font_size"] = int(look["caption_font_size"])
	return out


## Draws figure `item` (as `sized` gives it) into `spot`.
static func fill(spot: Node3D, item: Dictionary, icons: HubIcons, screen: Dictionary, layers: int) -> void:
	var tile: Vector2 = item["tile_m"]
	var gap: float = item["gap_m"]
	var plate: Vector2 = tile - Vector2(gap, gap)
	if item["empty"]:
		_frame(spot, OUTLINE, plate, (screen["text_color"] as Color).darkened(OUTLINE_DARKEN), layers)
		return
	spot.add_child(HubFlat.box(Vector3(0.0, 0.0, BACK_Z_M), Vector3(plate.x, plate.y, HubIcon.THICK_M),
		(screen["screen_color"] as Color).lightened(0.08), layers, "Back"))
	if item["selected"]:
		_frame(spot, SELECTED, plate, screen["selected_color"], layers)
	var role: float = item["icon_m"]
	var small: float = item["figure_icon_m"]
	var top: float = (role + gap + small) * 0.5
	var role_y: float = top - role * 0.5
	_icon(spot, ROLE_ICON, icons, item["icon"], role, Vector2(0.0, role_y), layers)
	var color: Color = screen["selected_color"] if item["selected"] else screen["text_color"]
	var font: int = item["font_size"]
	var counted: String = str(item["count"])
	var said: String = str(item["figure"])
	var count_w: float = HubCardWords.width(counted, screen, font)
	var across: float = count_w + gap * 2.0 + small + gap + HubCardWords.width(said, screen, font)
	var row_y: float = top - role - gap - small * 0.5
	var left: float = -across * 0.5
	var count: Label3D = HubCardWords.label(COUNT, color, false, screen, font, layers)
	spot.add_child(count)
	HubCardWords.put(count, counted, left, row_y, screen)
	left += count_w + gap * 2.0
	_icon(spot, BENEFIT_ICON, icons, item["figure_icon"], small, Vector2(left + small * 0.5, row_y), layers)
	var figure: Label3D = HubCardWords.label(FIGURE, color, false, screen, font, layers)
	spot.add_child(figure)
	HubCardWords.put(figure, said, left + small + gap, row_y, screen)


## What is wrong with drawn figure `spot`, or "": a caption taller than the
## icon it describes (the count its role icon, the number its benefit icon).
static func problem(spot: Node3D, screen: Dictionary) -> String:
	for pair: Array in [[COUNT, ROLE_ICON], [FIGURE, BENEFIT_ICON]]:
		var label: Label3D = spot.get_node_or_null(str(pair[0])) as Label3D
		var icon: HubIcon = spot.get_node_or_null(str(pair[1])) as HubIcon
		if label == null or icon == null:
			continue
		var line: float = HubCardWords.line_m(screen, label.font_size)
		if line > icon.size_m + 0.00001:
			return "\"%s\" on %s is %.4f m tall, over its %.4f m icon" % [label.text, spot.name, line, icon.size_m]
	return ""


## The plate's size as drawn, metres; an empty place's outline counts as its plate.
static func plate_size(spot: Node3D) -> Vector2:
	var back: Node3D = spot.get_node_or_null("Back") as Node3D
	if back != null:
		return Vector2(back.scale.x, back.scale.y)
	var outline: Node3D = spot.get_node_or_null(OUTLINE) as Node3D
	return outline.get_meta("size", Vector2.ZERO) if outline != null else Vector2.ZERO


static func _icon(spot: Node3D, part: String, icons: HubIcons, icon: Dictionary, size: float, at: Vector2,
		layers: int) -> void:
	var drawn: HubIcon = HubIcon.new(icons.fallback if icon.is_empty() else icons.icon(str(icon["group"]), str(icon["id"])),
		size, layers)
	drawn.name = part
	drawn.position = Vector3(at.x, at.y, ICON_Z_M)
	spot.add_child(drawn)


## Four bars round a box of `size`, named `part`.
static func _frame(spot: Node3D, part: String, size: Vector2, color: Color, layers: int) -> void:
	var frame: Node3D = Node3D.new()
	frame.name = part
	frame.set_meta("size", size)
	var half: Vector2 = size * 0.5
	for side: Array in [[Vector2(0.0, half.y), Vector2(size.x, FRAME_M)], [Vector2(0.0, -half.y), Vector2(size.x, FRAME_M)],
			[Vector2(half.x, 0.0), Vector2(FRAME_M, size.y)], [Vector2(-half.x, 0.0), Vector2(FRAME_M, size.y)]]:
		var at: Vector2 = side[0]
		var long: Vector2 = side[1]
		frame.add_child(HubFlat.box(Vector3(at.x, at.y, BAR_Z_M), Vector3(long.x, long.y, HubIcon.THICK_M), color, layers, "Bar"))
	spot.add_child(frame)
