class_name VoiceTalkersSign
extends Node3D

## The names of the pilots who are talking, each with a small loudspeaker, over the
## pilot's own microphone sign near the edge of the view (#3272, MP-9). It hangs under
## the camera and is drawn as `VoiceSign` is: over the cockpit and every screen, in the
## mine, the control room and the base's room, the same on every preset (CMF-8). A pilot
## too far away to be heard is grey, has no waves before the loudspeaker, and the words
## say so. Who talks is `VoiceTalkers`' to tell, how it looks `VoiceTalkersLook`'s. View only (ARC-3).

const NODE_NAME: String = "VoiceTalkersSign"

var look: VoiceTalkersLook
## One of each for every row, the lowest row first. Rows are made when first needed.
var icons: Array[MeshInstance3D] = []
var names: Array[Label3D] = []

## The loudspeaker of a pilot who is heard, and of one who is not.
var _heard_mesh: Mesh
var _far_mesh: Mesh


func _init(p_look: VoiceTalkersLook) -> void:
	look = p_look
	name = NODE_NAME
	position = look.position
	visible = false
	_heard_mesh = SpeakerIcon.mesh(look.number("icon_height_m"), true)
	_far_mesh = SpeakerIcon.mesh(look.number("icon_height_m"), false)


## A hidden list under `camera`, or null without one.
static func hang_under(camera: Node3D, p_look: VoiceTalkersLook) -> VoiceTalkersSign:
	if camera == null:
		return null
	var sign: VoiceTalkersSign = VoiceTalkersSign.new(p_look)
	camera.add_child(sign)
	return sign


## Lists `ships`, lowest number at the top; `far` are those too far away to be heard.
func show_talking(ships: Array[int], far: Array[int]) -> void:
	visible = not ships.is_empty()
	while icons.size() < ships.size():
		_add_row()
	for row: int in icons.size():
		var shown: bool = row < ships.size()
		icons[row].visible = shown
		names[row].visible = shown
		if not shown:
			continue
		var ship: int = ships[ships.size() - 1 - row]
		var heard: bool = not far.has(ship)
		icons[row].mesh = _heard_mesh if heard else _far_mesh
		(icons[row].material_override as StandardMaterial3D).albedo_color = look.color(heard)
		names[row].modulate = look.color(heard)
		names[row].text = look.text(ship, heard)


## The names shown, from the top down.
func texts() -> Array[String]:
	var found: Array[String] = []
	for row: int in range(names.size() - 1, -1, -1):
		if visible and names[row].visible:
			found.append(names[row].text)
	return found


func _add_row() -> void:
	var up: Vector3 = Vector3.UP * look.number("row_step_m") * icons.size()
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.no_depth_test = true  # Never hidden behind the cockpit.
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.render_priority = VoiceSign.RENDER_PRIORITY
	var icon: MeshInstance3D = MeshInstance3D.new()
	icon.material_override = material
	icon.position = up
	icons.append(icon)
	_draw_last(icon)
	var label: Label3D = Label3D.new()
	label.font_size = int(look.number("font_size"))
	label.pixel_size = look.number("pixel_size")
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	label.outline_modulate = Color(0.0, 0.0, 0.0, 0.85)
	label.outline_size = 8
	label.outline_render_priority = VoiceSign.RENDER_PRIORITY - 1
	label.render_priority = VoiceSign.RENDER_PRIORITY
	label.no_depth_test = true
	label.shaded = false
	label.position = up + Vector3.RIGHT * look.number("name_offset_m")
	names.append(label)
	_draw_last(label)


func _draw_last(part: GeometryInstance3D) -> void:
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	part.layers = VoiceSign.LAYERS
	part.sorting_offset = VoiceSign.SORTING_OFFSET
	add_child(part)
