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
## Over the readout a `ShaftPanelProgress` shows which level the carrier digs
## down to, of how many (#2371); `progress` in the file places and words it.
## The file, its checks and the pieces' material are `DigSceneLook`'s (#2453).
##
## Once the gauge is full the rock eases to a stop (#2542); if the next level
## is still `loading` then, the hangar holds still with a small "Arriving"
## sign in the port instead of streaming rock.

const NODE_NAME: String = "DigScene"
const DEFAULT_FILE: String = "res://xr/dig_scene.json"

var look: Dictionary = {}
var motion: DigMotion = null
## Why the shipped file was not used, or "".
var error: String = ""
## True while the next level still loads; set by whoever starts the load.
var loading: bool = false

var _content: Node3D = null
var _strips: Array[MeshInstance3D] = []
var _readout: Label3D = null
var _arriving: Label3D = null
var _fill: MeshInstance3D = null
var _progress: ShaftPanelProgress = null


func _init(p_look: Dictionary = {}) -> void:
	name = NODE_NAME
	look = p_look if not p_look.is_empty() else load_file()
	error = str(look.get("error", ""))
	motion = DigMotion.new(look)
	_build()
	visible = false


## The look in `path` (`DigSceneLook.load_file`).
static func load_file(path: String = DEFAULT_FILE) -> Dictionary:
	return DigSceneLook.load_file(path)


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
	_arriving.visible = motion.arriving(loading)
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


## True while the "Arriving" sign shows: the rock has stopped and the load runs on.
func arriving_shown() -> bool:
	return _arriving.visible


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
	var wall: StandardMaterial3D = DigSceneLook.piece_material(look["wall_color"])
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
	var frame: StandardMaterial3D = DigSceneLook.piece_material(look["frame_color"])
	for sign_x: float in [-1.0, 1.0]:
		_piece("Frame", Vector3(0.08, port_h * 2.0 + 0.16, 0.12), Vector3(sign_x * (port_w + 0.04), 0.0, port_z + 0.05), frame)
	for sign_y: float in [-1.0, 1.0]:
		_piece("Frame", Vector3(port_w * 2.0 + 0.16, 0.08, 0.12), Vector3(0.0, sign_y * (port_h + 0.04), port_z + 0.05), frame)
	var rock_z: float = port_z - float(look["rock_behind_m"])
	_piece("Seam", Vector3(port_w * 4.0, port_h * 4.0, 0.05), Vector3(0.0, 0.0, rock_z - 0.3), DigSceneLook.piece_material(look["seam_color"]))
	var rock: StandardMaterial3D = DigSceneLook.piece_material(look["rock_color"])
	var spacing: float = float(look["rock_spacing_m"])
	for i: int in int(look["rock_strip_count"]):
		_strips.append(_piece("Rock", Vector3(port_w * 3.0, spacing * 0.6, 0.1), Vector3(0.0, 0.0, rock_z), rock))
	var readout_y: float = float(look["readout_y_m"])
	var gauge_w: float = float(look["gauge_width_m"])
	_piece("GaugeTrack", Vector3(gauge_w, 0.05, 0.02), Vector3(0.0, readout_y - 0.2, port_z + 0.3), frame)
	_fill = _piece("GaugeFill", Vector3(gauge_w, 0.05, 0.02), Vector3(0.0, readout_y - 0.2, port_z + 0.35),
		DigSceneLook.piece_material(look["gauge_color"]))
	_readout = _label("Readout", int(look["readout_font_size"]), Vector3(0.0, readout_y, port_z + 0.4))
	_arriving = _label("Arriving", int(look["arriving_font_size"]), Vector3(0.0, float(look["arriving_y_m"]), port_z + 0.4))
	_arriving.text = str(look["arriving_text"])
	_arriving.visible = false
	_progress = ShaftPanelProgress.new(look["progress"])
	_content.add_child(_progress)


func _label(label_name: String, font_size: int, at: Vector3) -> Label3D:
	var label: Label3D = Label3D.new()
	label.name = label_name
	label.font_size = font_size
	label.pixel_size = float(look["readout_pixel_size"])
	label.modulate = look["readout_color"]
	label.outline_size = 0
	label.shaded = false
	label.no_depth_test = true
	label.render_priority = DigSceneLook.RENDER_PRIORITY
	label.position = at
	_content.add_child(label)
	return label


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
