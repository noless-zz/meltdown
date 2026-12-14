class_name DigScene
extends Node3D

## The carrier drilling down to the next section between a run's levels
## (#1959, RUN-1, RUN-3, CRW-2, CMF-3, CMF-8): the pilot sits in the hangar,
## seen from inside, looking out of its open port at the rock streaming
## upward as the carrier bores down, with a depth readout over the port that
## counts to the next level and a gauge filling under it. Simple original
## shapes made here, no art from anywhere (NAM-3). `DigMotion` times it;
## `ShaftChoiceWiring` starts it on the escape screen's press, when the run
## moves on, and shows the shaft panel in front of it once it has played its
## least time.
##
## It is drawn over the escape's fade quad as the panel is: unshaded, without
## the depth test, at the panel's priority. Its pieces all lie farther than
## the panel, so the panel is drawn over them, and the rock farther than the
## hangar's front wall, so the wall hides the rock outside the port. It
## stands beside the shaft panel under the rig, at the head point it starts at,
## turned only about the vertical;
## only its own pieces move, and the camera is never touched (ARC-3). It
## reads the run's depths it is handed and writes no simulation state (MP-2).
##
## `res://xr/dig_scene.json` holds the times (`DigMotion`), the sizes in
## metres, the readout's words and the colours; `still_presets` are the
## comfort presets on which the hangar holds still.
##
## Over the readout a `ShaftPanelProgress` shows which level the carrier digs
## down to, of how many (#2371); `progress` in the file places and words it.

const NODE_NAME: String = "DigScene"
const DEFAULT_FILE: String = "res://xr/dig_scene.json"
## The shaft panel's priority (`DestroyedScreen.RENDER_PRIORITY`), above the fade quad.
const RENDER_PRIORITY: int = Material.RENDER_PRIORITY_MAX
const COLOR_KEYS: Array[String] = ["wall_color", "frame_color", "rock_color", "seam_color", "readout_color",
	"gauge_color"]
const RANGES: Dictionary[String, Array] = {
	"min_seconds": [0.5, 8.0],
	"arrive_seconds": [0.2, 8.0],
	## Faster than about 3 m/s the strips read as flicker through the port.
	"rock_speed_mps": [0.1, 3.0],
	"rock_spacing_m": [0.3, 3.0],
	"rock_strip_count": [2.0, 24.0],
	"judder_m": [0.0, 0.03],
	"judder_hz": [0.0, 6.0],
	"hangar_half_width_m": [1.5, 6.0],
	"floor_y_m": [-3.0, -0.5],
	"roof_y_m": [0.5, 4.0],
	## Beyond the shaft panel (1.5 m), so the panel is drawn over the scene.
	"port_distance_m": [2.5, 12.0],
	"port_half_width_m": [0.4, 4.0],
	"port_half_height_m": [0.3, 3.0],
	"rock_behind_m": [0.3, 4.0],
	"readout_y_m": [0.0, 3.0],
	"readout_font_size": [16.0, 256.0],
	"readout_pixel_size": [0.0002, 0.01],
	"gauge_width_m": [0.2, 3.0],
}

var look: Dictionary = {}
var motion: DigMotion = null
## Why the shipped file was not used, or "".
var error: String = ""

var _content: Node3D = null
var _strips: Array[MeshInstance3D] = []
var _readout: Label3D = null
var _fill: MeshInstance3D = null
var _progress: ShaftPanelProgress = null


func _init(p_look: Dictionary = {}) -> void:
	name = NODE_NAME
	look = p_look if not p_look.is_empty() else load_file()
	error = str(look.get("error", ""))
	motion = DigMotion.new(look)
	_build()
	visible = false


## The look in `path`, colours as Colors; a rejected or missing file gives the
## fallback with `"error"` naming why.
static func load_file(path: String = DEFAULT_FILE) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
	if not parsed is Dictionary:
		return _fallback("%s is missing or not JSON" % path)
	var values: Dictionary = parsed
	for key: String in RANGES:
		if not values.has(key) or not (values[key] is float or values[key] is int):
			return _fallback("%s: %s is missing" % [path, key])
		var limits: Array = RANGES[key]
		if float(values[key]) < float(limits[0]) or float(values[key]) > float(limits[1]):
			return _fallback("%s: %s is %s, outside %s..%s" % [path, key, values[key], limits[0], limits[1]])
	for key: String in COLOR_KEYS:
		var channels: Variant = values.get(key)
		if not channels is Array or (channels as Array).size() != 3:
			return _fallback("%s: %s is not three channels" % [path, key])
		values[key] = Color(float(channels[0]), float(channels[1]), float(channels[2]))
	if not values.get("still_presets") is Array or not (values["still_presets"] as Array).has(1.0):
		return _fallback("%s: still_presets must hold preset 1 (CMF-3)" % path)
	if not values.get("readout_format") is String or not str(values["readout_format"]).contains("%d"):
		return _fallback("%s: readout_format must hold %%d for the depth" % path)
	if float(values["port_half_width_m"]) >= float(values["hangar_half_width_m"]):
		return _fallback("%s: the port is wider than the hangar" % path)
	var progress: Dictionary = ShaftPanelProgress.parse(values.get("progress"))
	if progress.has("error"):
		return _fallback("%s: %s" % [path, progress["error"]])
	if (progress["position_m"] as Vector3).length() < float((RANGES["port_distance_m"] as Array)[0]):
		return _fallback("%s: progress.position_m is nearer than the shaft panel" % path)
	values["progress"] = progress
	return values


static func _fallback(why: String) -> Dictionary:
	return {"error": why, "still_presets": [1.0], "readout_format": "DEPTH %d", "min_seconds": 2.5,
		"arrive_seconds": 2.0, "rock_speed_mps": 1.5, "rock_spacing_m": 1.2, "rock_strip_count": 8,
		"judder_m": 0.01, "judder_hz": 3.0, "hangar_half_width_m": 2.5, "floor_y_m": -1.2, "roof_y_m": 2.2,
		"port_distance_m": 4.0, "port_half_width_m": 1.4, "port_half_height_m": 0.8, "rock_behind_m": 0.8,
		"readout_y_m": 1.2, "readout_font_size": 96, "readout_pixel_size": 0.002, "gauge_width_m": 1.2,
		"wall_color": Color(0.1, 0.11, 0.13), "frame_color": Color(0.55, 0.42, 0.18),
		"rock_color": Color(0.32, 0.24, 0.18), "seam_color": Color(0.12, 0.08, 0.06),
		"readout_color": Color(0.95, 0.75, 0.3), "gauge_color": Color(0.95, 0.75, 0.3),
		"progress": ShaftPanelProgress.parse({"text": "LEVEL {level} OF {count}", "position_m": [0.0, 1.55, -3.55],
			"pip_size_m": 0.1, "pip_step_m": 0.22, "row_width_m": 2.2, "next_scale": 1.5, "text_drop_m": 0.15,
			"font_size": 48, "pixel_size": 0.002, "done_color": [0.95, 0.75, 0.3], "next_color": [1.0, 0.95, 0.7],
			"ahead_color": [0.3, 0.26, 0.2], "rail_color": [0.2, 0.17, 0.12], "text_color": [0.95, 0.75, 0.3]})}


## Whether comfort preset `preset` keeps the hangar still.
func still_for(preset: int) -> bool:
	return (look["still_presets"] as Array).has(float(preset)) or (look["still_presets"] as Array).has(preset)


## Starts the dig from depth `from_depth` to `to_depth` in front of `eye` (the
## head in the rig), level and turned only about the vertical. `place` is the
## level dug down to, the run's level count and its depth
## (`ShaftPanelProgress.place_of`); zero shows no level marks.
func start(preset: int, eye: Transform3D, from_depth: int, to_depth: int, place: Vector3i = Vector3i.ZERO) -> void:
	var forward: Vector3 = -eye.basis.z
	var yaw: float = atan2(-forward.x, -forward.z) if Vector2(forward.x, forward.z).length() > 0.001 else 0.0
	transform = Transform3D(Basis(Vector3.UP, yaw), eye.origin)
	motion.start(still_for(preset), from_depth, to_depth)
	_progress.show_place(place)
	show_frame()


func advance(seconds: float) -> void:
	motion.advance(seconds)


## Shows the motion's pose this frame.
func show_frame() -> void:
	_content.position = Vector3(0.0, motion.judder(), 0.0)
	var spacing: float = float(look["rock_spacing_m"])
	var count: int = _strips.size()
	var bottom: float = -spacing * count * 0.5
	for i: int in count:
		_strips[i].position.y = bottom + fposmod(spacing * i + motion.rock_offset(), spacing * count)
	_readout.text = str(look["readout_format"]) % motion.depth_shown()
	var width: float = float(look["gauge_width_m"]) * maxf(motion.progress(), 0.001)
	_fill.scale.x = width / float(look["gauge_width_m"])
	_fill.position.x = (width - float(look["gauge_width_m"])) * 0.5
	visible = motion.playing


## Ends the dig and hides it.
func finish() -> void:
	motion.stop()
	visible = false


func playing() -> bool:
	return motion.playing


## Where each rock strip sits this frame, in the scene's space; for tests.
func strip_heights() -> PackedFloat32Array:
	var heights: PackedFloat32Array = PackedFloat32Array()
	for strip: MeshInstance3D in _strips:
		heights.append(strip.position.y + _content.position.y)
	return heights


func readout_text() -> String:
	return _readout.text


## The run's level marks over the readout.
func progress() -> ShaftPanelProgress:
	return _progress


## Every drawn piece's distance from the head, nearest first; for tests.
func piece_distances() -> PackedFloat32Array:
	var found: Array[float] = []
	for child: Node in _content.get_children():
		# The level marks' node sits at the origin; its pieces are placed in the hangar's space.
		for piece: Node in (child.get_children() if child == _progress else [child]):
			found.append((piece as Node3D).position.length())
	found.sort()
	return PackedFloat32Array(found)


## The hangar (floor, roof, two side walls), the front wall built round the
## open port with its frame, the rock strips and a dark seam plate beyond it,
## and the readout with its gauge over the port.
func _build() -> void:
	_content = Node3D.new()
	_content.name = "Hangar"
	add_child(_content)
	var half: float = float(look["hangar_half_width_m"])
	var floor_y: float = float(look["floor_y_m"])
	var roof_y: float = float(look["roof_y_m"])
	var port_z: float = -float(look["port_distance_m"])
	var port_w: float = float(look["port_half_width_m"])
	var port_h: float = float(look["port_half_height_m"])
	var wall: StandardMaterial3D = _material(look["wall_color"])
	var height: float = roof_y - floor_y
	var mid_y: float = (floor_y + roof_y) * 0.5
	var depth: float = -port_z + 1.0
	var mid_z: float = (port_z + 1.0) * 0.5
	_piece("Floor", Vector3(half * 2.0, 0.1, depth), Vector3(0.0, floor_y, mid_z), wall)
	_piece("Roof", Vector3(half * 2.0, 0.1, depth), Vector3(0.0, roof_y, mid_z), wall)
	for x: float in [-half, half]:
		_piece("Side", Vector3(0.1, height, depth), Vector3(x, mid_y, mid_z), wall)
	var side_w: float = half - port_w
	for sign_x: float in [-1.0, 1.0]:
		_piece("Front", Vector3(side_w, height, 0.1), Vector3(sign_x * (port_w + side_w * 0.5), mid_y, port_z), wall)
	_piece("Front", Vector3(port_w * 2.0, roof_y - port_h, 0.1), Vector3(0.0, (roof_y + port_h) * 0.5, port_z), wall)
	_piece("Front", Vector3(port_w * 2.0, port_h - floor_y, 0.1), Vector3(0.0, (floor_y - port_h) * 0.5, port_z), wall)
	var frame: StandardMaterial3D = _material(look["frame_color"])
	for sign_x: float in [-1.0, 1.0]:
		_piece("Frame", Vector3(0.08, port_h * 2.0 + 0.16, 0.12), Vector3(sign_x * (port_w + 0.04), 0.0, port_z + 0.05), frame)
	for sign_y: float in [-1.0, 1.0]:
		_piece("Frame", Vector3(port_w * 2.0 + 0.16, 0.08, 0.12), Vector3(0.0, sign_y * (port_h + 0.04), port_z + 0.05), frame)
	var rock_z: float = port_z - float(look["rock_behind_m"])
	_piece("Seam", Vector3(port_w * 4.0, port_h * 4.0, 0.05), Vector3(0.0, 0.0, rock_z - 0.3), _material(look["seam_color"]))
	var rock: StandardMaterial3D = _material(look["rock_color"])
	var spacing: float = float(look["rock_spacing_m"])
	for i: int in int(look["rock_strip_count"]):
		_strips.append(_piece("Rock", Vector3(port_w * 3.0, spacing * 0.6, 0.1), Vector3(0.0, 0.0, rock_z), rock))
	var readout_y: float = float(look["readout_y_m"])
	var gauge_w: float = float(look["gauge_width_m"])
	_piece("GaugeTrack", Vector3(gauge_w, 0.05, 0.02), Vector3(0.0, readout_y - 0.2, port_z + 0.3), frame)
	_fill = _piece("GaugeFill", Vector3(gauge_w, 0.05, 0.02), Vector3(0.0, readout_y - 0.2, port_z + 0.35),
		_material(look["gauge_color"]))
	_readout = Label3D.new()
	_readout.name = "Readout"
	_readout.font_size = int(look["readout_font_size"])
	_readout.pixel_size = float(look["readout_pixel_size"])
	_readout.modulate = look["readout_color"]
	_readout.outline_size = 0
	_readout.shaded = false
	_readout.no_depth_test = true
	_readout.render_priority = RENDER_PRIORITY
	_readout.position = Vector3(0.0, readout_y, port_z + 0.4)
	_content.add_child(_readout)
	_progress = ShaftPanelProgress.new(look["progress"])
	_content.add_child(_progress)


func _piece(piece_name: String, size: Vector3, at: Vector3, material: StandardMaterial3D) -> MeshInstance3D:
	var box: BoxMesh = BoxMesh.new()
	box.size = size
	var piece: MeshInstance3D = MeshInstance3D.new()
	piece.name = piece_name
	piece.mesh = box
	piece.material_override = material
	piece.position = at
	piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_content.add_child(piece)
	return piece


## Unshaded and over the depth already drawn, so the escape's fade cannot hide it.
func _material(color: Color) -> StandardMaterial3D:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.no_depth_test = true
	material.render_priority = RENDER_PRIORITY
	material.albedo_color = color
	return material
