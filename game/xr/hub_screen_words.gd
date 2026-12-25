class_name HubScreenWords
extends RefCounted

## The words on a station's screen (#1992): making its labels and measuring how
## many lines a text takes on the face, so `HubStationScreen` can decide which
## rows fit (#1359: fewer rows, not smaller words). Split from that file to keep
## it short. `screen` is `HubScreenLook`'s look file. Reads no simulation state
## and writes none (MP-2).


## A label of `font_size` on `layers`, hidden until a text is put on it; the
## caller adds it to its screen.
static func label(label_name: String, font_size: int, layers: int, screen: Dictionary) -> Label3D:
	var made: Label3D = Label3D.new()
	made.name = label_name
	made.pixel_size = float(screen["pixel_size"])
	made.font_size = font_size
	made.outline_size = 0
	made.shaded = false
	made.double_sided = false
	made.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	made.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	made.layers = layers
	made.visible = false
	return made


## Shows `text` on `label` in `color`.
static func put(label: Label3D, text: String, color: Color) -> void:
	label.visible = true
	if label.text != text:
		label.text = text  # Label3D rebuilds its glyphs on every assignment.
	label.modulate = color


## One line of a row's font, in metres.
static func line_m(screen: Dictionary) -> float:
	return font().get_height(int(screen["row_font_size"])) * float(screen["pixel_size"])


## The top of the first row: `first_row_y_m` is its first line's middle.
static func first_top(screen: Dictionary) -> float:
	return float(screen["first_row_y_m"]) + line_m(screen) * 0.5


## The lines `text` takes in `label`'s wrap width.
static func lines(text: String, label: Label3D) -> int:
	var size: Vector2 = font().get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, label.width,
		label.font_size, -1, TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND)
	return maxi(1, roundi(size.y / font().get_height(label.font_size)))


## How many of `texts` from `start` (up to `end`) fit on the face above
## `bottom`, each wrapped as `row` wraps.
static func fits(screen: Dictionary, row: Label3D, texts: Array[String], start: int, end: int,
		bottom: float) -> int:
	var top: float = first_top(screen)
	var count: int = 0
	for index: int in range(start, end):
		var height: float = lines(texts[index], row) * line_m(screen)
		if top - height < bottom and count > 0:
			break
		top -= height + float(screen["row_step_m"]) - line_m(screen)
		count += 1
	return count


## Label3D draws with the theme's fallback font when it is given none.
static func font() -> Font:
	return ThemeDB.fallback_font


## How wide `text` is at `font_size` in the look `screen`, metres.
static func width_m(screen: Dictionary, text: String, font_size: int) -> float:
	return font().get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x * float(screen["pixel_size"])


## Stands `after` to the right of `title` on the open title's line, on one
## baseline, the two centred together across the face.
static func share_line(title: Label3D, after: Label3D, screen: Dictionary) -> void:
	var title_w: float = width_m(screen, title.text, title.font_size)
	var after_w: float = width_m(screen, after.text, after.font_size)
	var whole: float = title_w + line_m(screen) + after_w
	title.position.x = -whole * 0.5 + title_w * 0.5
	var title_base: float = font().get_descent(title.font_size) - font().get_ascent(title.font_size)
	var after_base: float = font().get_descent(after.font_size) - font().get_ascent(after.font_size)
	after.position = Vector3(whole * 0.5 - after_w * 0.5,
		float(screen["title_y_m"]) + (title_base - after_base) * 0.5 * float(screen["pixel_size"]), title.position.z)
