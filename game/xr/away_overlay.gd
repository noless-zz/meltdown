class_name AwayOverlay
extends Node3D

## The safe overlay of a co-op player whose headset lost focus (PLT-7, #2308):
## a dark shell close around the eyes with a short line saying the game goes on
## without them, so whoever puts the headset back on sees where they are before
## the cockpit does. It hangs under the camera, never moves it (CMF-8), and is
## hidden the rest of the time, so it costs nothing (PRF-2). It shows what it
## is told; whether to show is `HeadsetAway.shows_overlay`, read by the caller.

const NODE_NAME: String = "AwayOverlay"
const RADIUS: float = 0.3
const TEXT: String = "Headset off. The co-op game goes on;\nyour ship has no input until you are back."
## The shell draws over the cockpit and the hit flash. A few things already
## draw at the highest priority (the aim ray, dock scene, destroyed screen and
## control labels) and still show through it.
const SHELL_PRIORITY: int = Material.RENDER_PRIORITY_MAX - 1
## Both skip the depth test, so at one priority Godot sorts them by distance and
## the shell, centred on the camera, would cover the line. The line goes last.
const LABEL_PRIORITY: int = Material.RENDER_PRIORITY_MAX

var _label: Label3D


func _init() -> void:
	name = NODE_NAME
	var shell: MeshInstance3D = MeshInstance3D.new()
	var sphere: SphereMesh = SphereMesh.new()
	sphere.radius = RADIUS
	sphere.height = RADIUS * 2.0
	shell.mesh = sphere
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.no_depth_test = true
	material.render_priority = SHELL_PRIORITY
	material.albedo_color = Color(0.02, 0.03, 0.05, 0.92)
	shell.material_override = material
	shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(shell)
	_label = Label3D.new()
	_label.text = TEXT
	_label.position = Vector3(0.0, 0.0, -RADIUS * 0.8)
	_label.pixel_size = 0.0004
	_label.no_depth_test = true
	_label.render_priority = LABEL_PRIORITY
	_label.shaded = false
	add_child(_label)
	show_away(false)


func show_away(shown: bool) -> void:
	visible = shown


## The line the overlay shows, for tests.
func text() -> String:
	return _label.text
