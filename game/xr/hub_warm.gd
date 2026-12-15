class_name HubWarm
extends Node3D

## One small piece of every kind the station drawings are made of (#1537,
## PRF-1, PRF-7), shown while the home base fades in and hidden after: a flat
## bar, an icon with each shape, a ship's hull, the crafting moment's
## see-through sheets, and words at every size the stations use. The renderer
## readies a kind's shader the first time it meets it, and the font draws a
## letter the first time it is asked for; met here, under the fade, neither
## waits for the first station the pilot opens.
##
## It hangs behind a station screen's face, inside the screen's box, so it is
## in the room and drawn but never seen. Presentation only (ARC-3, MP-2).
##
## The letters are drawn at every size the stations write in and at every size
## the room's own pictures and the station template write in too (`ROOM_LOOKS`:
## the Logbook billboard, the door panel, the crew's figures, the cards and the
## tree's legend, #2441). Before, those sizes were met for the first time in the
## opening walk's first drawing of the Crew Quarters and the Workbench. It is
## built as the scene is (`HubWiring.attach`), so the letters cost no frame of
## the opening.

const NODE_NAME: String = "Warm"
## Marks its words as never read, so the checks of what the pilot reads pass them by.
const UNSEEN: StringName = &"hub_warm_unseen"
## Behind the face, in front of the box's middle.
const BEHIND_FACE_M: float = 0.008
const PIECE_M: float = 0.004
## So a line of every letter stays inside the screen's box.
const PIXEL_M: float = 0.00002
const FIRST_LETTER: int = 32
const LAST_LETTER: int = 126
## The look files of what the room draws beside the stations' rows; every
## `*_font_size` in them is a size its words are written in.
const ROOM_LOOKS: Array[String] = [
	"res://xr/hub_log_billboard.json",
	"res://xr/hub_door_panel.json",
	"res://xr/hub_crew.json",
	"res://xr/hub_station_template.json",
	"res://xr/hub_tree.json",
]
const FONT_SIZE_SUFFIX: String = "_font_size"

## Every font size the letters were drawn at, smallest first.
var warmed_sizes: Array[int] = []

var seconds_left: float = 0.0


## `sizes` are the font sizes the stations write in, `marks` any letters they
## use beyond the plain ones.
func _init(screen: Dictionary, sizes: Array[int], marks: String, layers: int) -> void:
	name = NODE_NAME
	visible = false
	position = Vector3(0.0, 0.0, -BEHIND_FACE_M)
	var color: Color = screen["text_color"]
	add_child(HubFlat.box(Vector3.ZERO, Vector3.ONE * PIECE_M, color, layers, "Bar"))
	var parts: Array[Dictionary] = []
	for shape: String in HubIconParts.SHAPES:
		parts.append({"shape": shape, "size": Vector2(0.5, 0.5), "at": Vector2.ZERO, "turn_deg": 0.0, "color": color})
	add_child(HubIcon.new({"color": color, "parts": parts}, PIECE_M, layers))
	add_child(_sheet("Hull", _triangle(), false, color, layers))
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2.ONE * PIECE_M
	add_child(_sheet("Plate", quad, true, color, layers))
	var disc: CylinderMesh = CylinderMesh.new()
	disc.top_radius = PIECE_M * 0.5
	disc.bottom_radius = PIECE_M * 0.5
	disc.height = HubIcon.THICK_M
	add_child(_sheet("Glow", disc, true, color, layers))
	var letters: String = marks
	for letter: int in range(FIRST_LETTER, LAST_LETTER + 1):
		letters += String.chr(letter)
	warmed_sizes = with_room_sizes(sizes)
	render_letters(warmed_sizes, letters)
	for index: int in warmed_sizes.size():
		add_child(_words(letters, warmed_sizes[index], PIECE_M * (index + 1), layers))


## Shows the pieces for `seconds`.
func start(seconds: float) -> void:
	seconds_left = seconds
	visible = seconds > 0.0


func advance(seconds: float) -> void:
	if not visible:
		return
	seconds_left -= seconds
	visible = seconds_left > 0.0


## `sizes` and every size `ROOM_LOOKS` names, each once, smallest first.
static func with_room_sizes(sizes: Array[int]) -> Array[int]:
	var out: Array[int] = []
	for size: int in sizes + room_sizes():
		if size > 0 and not out.has(size):
			out.append(size)
	out.sort()
	return out


## Every `*_font_size` value in the room's look files (`ROOM_LOOKS`), read as
## the files are written; a file that cannot be read gives none.
static func room_sizes(paths: Array[String] = ROOM_LOOKS) -> Array[int]:
	var out: Array[int] = []
	for path: String in paths:
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
		if not data is Dictionary:
			continue
		for key: Variant in (data as Dictionary).keys():
			var value: Variant = (data as Dictionary)[key]
			if str(key).ends_with(FONT_SIZE_SUFFIX) and (value is float or value is int):
				out.append(int(value))
	return out


## Has the stations' font draw `letters` at each of `sizes` now, so no row
## waits for a letter it shows for the first time.
static func render_letters(sizes: Array[int], letters: String) -> void:
	var server: TextServer = TextServerManager.get_primary_interface()
	for font: RID in ThemeDB.fallback_font.get_rids():
		for size: int in sizes:
			for index: int in letters.length():
				var glyph: int = server.font_get_glyph_index(font, size, letters.unicode_at(index), 0)
				if glyph != 0:
					server.font_render_glyph(font, Vector2i(size, 0), glyph)


## A mesh with corners only, as a hull is built.
static func _triangle() -> ArrayMesh:
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3.ZERO, Vector3(PIECE_M, 0.0, 0.0), Vector3(0.0, PIECE_M, 0.0)])
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## A two-sided unshaded sheet, see-through like the crafting moment's when asked.
static func _sheet(part_name: String, mesh: Mesh, see_through: bool, color: Color, layers: int) -> MeshInstance3D:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.albedo_color = color
	if see_through:
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.albedo_color.a = 0.01
	var made: MeshInstance3D = MeshInstance3D.new()
	made.name = part_name
	made.mesh = mesh
	made.material_override = material
	made.layers = layers
	made.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return made


## Set as the stations set their words, so it is the same kind of piece.
static func _words(letters: String, font_size: int, down_m: float, layers: int) -> Label3D:
	var label: Label3D = Label3D.new()
	label.name = "Words%d" % font_size
	label.pixel_size = PIXEL_M
	label.font_size = font_size
	label.outline_size = 0
	label.shaded = false
	label.double_sided = false
	label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	label.layers = layers
	label.text = letters
	label.set_meta(UNSEEN, true)
	label.position = Vector3(0.0, -down_m, 0.0)
	return label
