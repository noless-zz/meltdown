class_name DevMenuText
extends Node3D

## How the development menu's words look and what each row says: the font,
## colours, render priority and layers its lines share, the line maker, and
## `row_text` / `row_parts`. Split out of `DevMenu` as its base class (#2078)
## so the menu stays short while every dev feature adds to it; being a base
## class, all of it is still reached as `DevMenu.<name>`, so no caller changed.

const LINE_PITCH: float = 0.07
const PIXEL_SIZE: float = 0.0008
const FONT: int = 56
const TEXT_COLOR: Color = Color(0.7, 0.78, 0.85)
const SELECTED_COLOR: Color = Color(1.0, 0.85, 0.3)
const RENDER_PRIORITY: int = Material.RENDER_PRIORITY_MAX - 2
## The default layer and the home base room's, which its camera draws alone (#1450).
const LAYERS: int = 1 | HubRoom.LAYER_BIT


## A left-aligned line of the menu's words, drawn over everything at the base too (#1450).
static func make_label(label_name: String) -> Label3D:
	var line: Label3D = Label3D.new()
	line.name = label_name
	line.pixel_size = PIXEL_SIZE
	line.font_size = FONT
	line.outline_size = 0
	line.shaded = false
	line.double_sided = false
	line.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	line.no_depth_test = true
	line.render_priority = RENDER_PRIORITY
	line.layers = LAYERS
	return line


## The words `row` shows: its label, then its value's words after the drawing
## only when `chosen`, between `<` and `>` with any note after it (#1301), or
## beside a bar, whose number is the value (#1458).
static func row_text(model: DevMenuModel, row: int, chosen: bool) -> String:
	var parts: Array[String] = row_parts(model, row, chosen)
	return "%s: %s" % parts if parts[1] != "" else parts[0]


## `row_text` as [label, words after the drawing]; the words are "" for none.
static func row_parts(model: DevMenuModel, row: int, chosen: bool) -> Array[String]:
	var spec: DevMenuSpec = model.spec
	if row == DevMenuRows.BACK:
		return [spec.back_text, ""]
	if DevMenuRows.section_of(row) != -1:
		return [str(spec.sections[DevMenuRows.section_of(row)]["label"]), ""]
	var text: String = str(spec.entries[row]["label"])
	var pilot: int = DevMenuSpecTeam.ship_of(str(spec.entries[row]["kind"]))
	if pilot >= 0:
		return [model.mute_text(text, pilot), ""]
	match str(spec.entries[row]["kind"]):
		DevMenuSpec.KIND_UPDATE: return [model.update_text(text), DevMenuValueUpdate.words(model)]
		DevMenuSpec.KIND_RETURN: return [model.return_text(text), ""]
		DevMenuSpec.KIND_CHECK_UPDATE: return [text, model.check_words]
	var helper: DevMenuValue = model.value(str(spec.entries[row]["kind"]))
	if helper == null:
		return [text, ""]
	if chosen:
		return [text, "< %s >" % helper.value_text()]
	return [text, helper.plain_text() if helper.drawing() == DevMenuValue.DRAW_BAR else ""]
