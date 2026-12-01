class_name UpdateProgressBar
extends Node3D

## The update download's progress drawn under the "Update available" sign at
## the home base (#1652, DEV-8): a track, its lit share from the left, a short
## block sweeping along it while the size is unknown, and one line under it
## (the megabytes, "No data for 15 s, still trying", or the failure). It draws
## what `UpdateProgress` says and keeps no logic of its own; the menu's update
## entry draws the same model (`DevMenuValueUpdate`). Unshaded and depth
## tested like the sign's words; the sweep is a small block on a bar, not a
## moving view (CMF-3). It reads no simulation state and writes none (MP-2, ARC-3).

const NODE_NAME: String = "Progress"
const WIDTH_M: float = 0.2
const HEIGHT_M: float = 0.012
## The sweeping block's share of the track.
const PULSE_SHARE: float = 0.25
const TRACK_COLOR: Color = Color(0.36, 0.4, 0.45)
const FILL_COLOR: Color = Color(1.0, 0.85, 0.3)
const STALLED_COLOR: Color = Color(1.0, 0.55, 0.2)
const FAILED_COLOR: Color = Color(1.0, 0.35, 0.3)

var track: MeshInstance3D
var fill: MeshInstance3D
var block: MeshInstance3D
var line: Label3D
## The model state last drawn, for tests.
var shown_state: String = UpdateProgress.STATE_IDLE


## A hidden bar whose words share the sign's `pixel_size` and `font_size`.
func _init(pixel_size: float = 0.0007, font_size: int = 40, line_gap_m: float = 0.03) -> void:
	name = NODE_NAME
	track = _quad("Track", TRACK_COLOR, 0.0)
	fill = _quad("Fill", FILL_COLOR, 0.001)
	block = _quad("Pulse", FILL_COLOR, 0.001)
	line = Label3D.new()
	line.name = "Line"
	line.position = Vector3(0.0, -line_gap_m, 0.0)
	line.pixel_size = pixel_size
	line.font_size = font_size
	line.outline_size = 0
	line.shaded = false
	line.double_sided = false
	line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	line.layers = DevMenu.LAYERS
	add_child(line)
	track.scale = Vector3(WIDTH_M, HEIGHT_M, 1.0)
	visible = false


## Draws `progress`; null or idle hides the bar.
func show_progress(progress: UpdateProgress) -> void:
	shown_state = progress.state if progress != null else UpdateProgress.STATE_IDLE
	visible = progress != null and progress.is_active()
	if not visible:
		return
	var share: float = maxf(progress.share, 0.0)
	fill.visible = share > 0.0
	fill.scale = Vector3(maxf(WIDTH_M * share, 0.0001), HEIGHT_M, 1.0)
	fill.position.x = -WIDTH_M * 0.5 + WIDTH_M * share * 0.5
	block.visible = progress.pulse >= 0.0
	var block_w: float = WIDTH_M * PULSE_SHARE
	block.scale = Vector3(block_w, HEIGHT_M, 1.0)
	block.position.x = -WIDTH_M * 0.5 + block_w * 0.5 + (WIDTH_M - block_w) * maxf(progress.pulse, 0.0)
	var text: String = progress.line()
	if line.text != text:
		line.text = text  # Label3D rebuilds its glyphs on every assignment.
	line.modulate = color_for(progress.state)


## The line's colour: the sign's for progress, warmer when stalled, red when failed.
static func color_for(state: String) -> Color:
	match state:
		UpdateProgress.STATE_STALLED: return STALLED_COLOR
		UpdateProgress.STATE_FAILED: return FAILED_COLOR
	return FILL_COLOR


## The lit share drawn, 0..1, for tests.
func shown_fill() -> float:
	return fill.scale.x / WIDTH_M if visible and fill.visible else 0.0


## Where the sweeping block stands, 0..1, or -1 when it is not drawn; for tests.
func shown_pulse() -> float:
	if not visible or not block.visible:
		return -1.0
	var block_w: float = WIDTH_M * PULSE_SHARE
	return (block.position.x + WIDTH_M * 0.5 - block_w * 0.5) / (WIDTH_M - block_w)


func _quad(part_name: String, color: Color, z: float) -> MeshInstance3D:
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2.ONE
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	var mesh: MeshInstance3D = MeshInstance3D.new()
	mesh.name = part_name
	mesh.mesh = quad
	mesh.material_override = material
	mesh.position = Vector3(0.0, 0.0, z)
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh.layers = DevMenu.LAYERS
	add_child(mesh)
	return mesh
