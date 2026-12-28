class_name WatchRoomPanel
extends RefCounted

## The panel under the control room's screen (#3197, MP-1, ARC-4): the pilot
## watched, the view, the ships still in the mine; hull and shield as bars with
## their names, and the meltdown's time while one runs; and a line on what the
## stick does, which speaks of the next pilot only when there is one. It shows a
## `WatchRoomState` and decides nothing. A bar changes length with its value and
## nothing else moves.

## The words stand this far in front of the board.
const RAISED_M: float = 0.02
const LEFT: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT
const CENTER: HorizontalAlignment = HORIZONTAL_ALIGNMENT_CENTER
const RIGHT: HorizontalAlignment = HORIZONTAL_ALIGNMENT_RIGHT

var look: Dictionary
var pilot: Label3D
var view: Label3D
var ships: Label3D
var time: Label3D
var stick: Label3D

var _parts: WatchRoomParts
var _hull: MeshInstance3D
var _shield: MeshInstance3D


func _init(parts: WatchRoomParts, p_look: Dictionary) -> void:
	_parts = parts
	look = p_look
	var size: Vector2 = look["panel_size_m"]
	parts.box("Panel", Vector3(size.x, size.y, RAISED_M), look["panel_center_m"], look["panel_color"],
		WatchRoomParts.Layer.BOARDS)
	pilot = _label("Pilot", "pilot_at_m", LEFT, "pilot_font_size")
	view = _label("View", "view_at_m", CENTER)
	ships = _label("Ships", "ships_at_m", RIGHT)
	time = _label("Time", "time_at_m", RIGHT, "font_size", "time_color")
	stick = _label("Stick", "stick_at_m", CENTER)
	_label("HullName", "hull_at_m", LEFT).text = look["hull_text"]
	_label("ShieldName", "shield_at_m", LEFT).text = look["shield_text"]
	_hull = _bar("Hull", "hull_bar_at_m", look["hull_color"])
	_shield = _bar("Shield", "shield_bar_at_m", look["shield_color"])


func show_state(state: WatchRoomState) -> void:
	WatchRoomParts.write(pilot, str(look["pilot_text"]).replace(WatchRoomLook.NUMBER, str(state.pilot_number)))
	WatchRoomParts.write(view, look["view_%s_text" % state.view] if WatchRoomLook.VIEWS.has(state.view) else "")
	WatchRoomParts.write(ships, str(look["ships_one_text"] if state.ships_left == 1 else look["ships_many_text"]) \
		.replace(WatchRoomLook.COUNT, str(state.ships_left)))
	WatchRoomParts.write(time, "" if state.seconds_left < 0.0 else str(look["time_text"]).replace(WatchRoomLook.TIME,
		EscapeScreenLook.clock_text(state.seconds_left)))
	WatchRoomParts.write(stick, look["stick_both_text"] if state.ships_left >= 2 else look["stick_view_text"])
	_fill(_hull, "hull_bar_at_m", state.hull)
	_fill(_shield, "shield_bar_at_m", state.shield)


## How much of the hull's and the shield's bar is filled, 0..1.
func hull_shown() -> float:
	return _hull.scale.x if _hull.visible else 0.0


func shield_shown() -> float:
	return _shield.scale.x if _shield.visible else 0.0


## `at_key`'s place on the board, from the eye point.
func _at(at_key: String) -> Vector3:
	var at: Vector2 = look[at_key]
	return (look["panel_center_m"] as Vector3) + Vector3(at.x, at.y, RAISED_M)


func _label(label_name: String, at_key: String, align: HorizontalAlignment, size_key: String = "font_size",
		color_key: String = "text_color") -> Label3D:
	return _parts.label(label_name, _at(at_key), look[size_key], look["pixel_size"], look[color_key], align)


## A dark track and the fill over it, which is returned; both start at `at_key`.
func _bar(bar_name: String, at_key: String, color: Color) -> MeshInstance3D:
	var size: Vector2 = look["bar_size_m"]
	var middle: Vector3 = _at(at_key) + Vector3(size.x * 0.5, 0.0, 0.0)
	_parts.face(bar_name + "Track", size, middle, look["track_color"], WatchRoomParts.Layer.FACES)
	return _parts.face(bar_name + "Fill", size, middle, color, WatchRoomParts.Layer.FILLS)


## Fills `bar` from its left end, `at_key`; an empty one, or a value that is no
## number, is hidden.
func _fill(bar: MeshInstance3D, at_key: String, value: float) -> void:
	var share: float = clampf(value, 0.0, 1.0) if is_finite(value) else 0.0
	bar.visible = share > 0.0
	if bar.visible and share != bar.scale.x:
		bar.position.x = _at(at_key).x + (look["bar_size_m"] as Vector2).x * share * 0.5
		bar.scale.x = share
