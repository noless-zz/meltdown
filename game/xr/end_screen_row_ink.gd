class_name EndScreenRowInk
extends RefCounted

## Draws the letters and icon colours of the end screens' rows over the fade
## quad (#1810, CMF-8). Split from `EndScreenIconRows`, which places them.
##
## Like the screen's words they draw over the fade quad: no depth test and the
## screen's render priority, on alpha materials so they sort with the fade
## instead of drawing before it as opaque meshes would.

static var _materials: Dictionary[Color, StandardMaterial3D] = {}

var _pixel_size: float = 0.0
var _color: Color = Color.WHITE


func _init(pixel_size: float, color: Color) -> void:
	_pixel_size = pixel_size
	_color = color


## The width of `text` as a Label3D without a font of its own draws it.
func text_width(text: String, font_size: int) -> float:
	return ThemeDB.fallback_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x * _pixel_size


## Gives the icon's parts copies of their colours that draw over the fade.
static func over_fade(icon: HubIcon) -> void:
	for child: Node in icon.get_children():
		var mesh: MeshInstance3D = child as MeshInstance3D
		if mesh != null:
			mesh.material_override = over_fade_material((mesh.material_override as StandardMaterial3D).albedo_color)


## The one unshaded material of `color` that draws over the fade.
static func over_fade_material(color: Color) -> StandardMaterial3D:
	if _materials.has(color):
		return _materials[color]
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.no_depth_test = true
	material.render_priority = DestroyedScreen.RENDER_PRIORITY
	_materials[color] = material
	return material


## A label of the rows under `parent`; `at` is where its aligned edge or middle stands.
func add_label(parent: Node3D, label_name: String, text: String, at: Vector3, font_size: int,
		h_align: HorizontalAlignment, v_align: VerticalAlignment) -> Label3D:
	var label: Label3D = Label3D.new()
	label.name = label_name
	label.text = text
	label.position = at
	label.pixel_size = _pixel_size
	label.font_size = font_size
	label.outline_size = 0
	label.shaded = false
	label.double_sided = false
	label.horizontal_alignment = h_align
	label.vertical_alignment = v_align
	label.modulate = _color
	label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	label.no_depth_test = true
	label.render_priority = DestroyedScreen.RENDER_PRIORITY
	parent.add_child(label)
	return label
