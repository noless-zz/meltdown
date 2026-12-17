class_name DockScene
extends Node3D

## The docking scene shown while the home base is made ready on arrival
## (#1826, CRW-2, CMF-3, CMF-8, PRF-7): the room stays fully covered until
## every station's pictures are built, and meanwhile the pilot sees the
## base's bay: guide lights running ahead to the cradle, the clamps closing,
## the cradle settling under the ship, and the bay doors ahead opening as the
## room fades in, with a small still "Docking..." sign. The bay's boxes are
## data (`DockScenePieces`, #2545) in the room's own materials; original
## shapes, no art from anywhere (NAM-3). `DockMotion` times it; `HubLaunch` starts it and
## hands it the arrival cover's opacity, so the scene fades out as the room
## fades in.
##
## It is drawn on the room's layer, over the room's fade quad: unshaded,
## without the depth test, one step above that quad's priority. It stands
## under the rig at the pilot's head as he arrives, turned only about the
## vertical, and only its channel moves (the flight, presets 2 to 4); the
## camera is never touched (ARC-3). It reads and writes no simulation state.
##
## `res://xr/dock_scene.json` holds the times (`DockMotion`), the pieces,
## the guide lights, the sign and their colours; `still_presets` are the comfort presets
## shown from a still camera.

const NODE_NAME: String = "DockScene"
const DEFAULT_FILE: String = "res://xr/dock_scene.json"
## Above the fade quad (`FadeOverlay.RENDER_PRIORITY`), so it shows over the covered room.
const RENDER_PRIORITY: int = Material.RENDER_PRIORITY_MAX
const COLOR_KEYS: Array[String] = ["light_color", "sign_color"]
const RANGES: Dictionary[String, Array] = {
	"min_seconds": [0.0, 8.0],
	"flight_seconds": [0.5, 10.0],
	"flight_m": [0.0, 40.0],
	"clamp_seconds": [0.1, 3.0],
	"dock_distance_m": [1.0, 10.0],
	"floor_y_m": [-5.0, 0.0],
	"light_count": [1.0, 24.0],
	## Faster than about three runs a second the lights read as flicker.
	"light_runs_per_second": [0.1, 3.0],
	"sign_distance_m": [0.75, 6.0],
	"sign_y_m": [-1.0, 1.5],
	"sign_font_size": [16.0, 256.0],
	"sign_pixel_size": [0.0002, 0.005],
}

var look: Dictionary = {}
var motion: DockMotion = null
## Why the shipped file was not used, or "".
var error: String = ""

var _content: Node3D = null
var _lights: Array[MeshInstance3D] = []
## Each moving piece's node with its piece (`DockScenePieces`): [node, piece].
var _moving: Array[Array] = []
var _materials: Array[StandardMaterial3D] = []
var _sign: Label3D = null
var _layers: int = 0


func _init(p_look: Dictionary = {}, layers: int = HubRoom.LAYER_BIT) -> void:
	name = NODE_NAME
	look = p_look if not p_look.is_empty() else load_file()
	error = str(look.get("error", ""))
	_layers = layers
	motion = DockMotion.new(look)
	_build()
	visible = false


## The look in `path`, colours as Colors and pieces read against the room's
## materials in `room_path`; a rejected or missing file gives the shipped
## values' fallback with `"error"` naming why.
static func load_file(path: String = DEFAULT_FILE, room_path: String = HubRoomSpecFields.DEFAULT_FILE) -> Dictionary:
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
	if not values.get("sign_text") is String:
		return _fallback("%s: sign_text is missing" % path)
	var room: HubRoomSpec = HubRoomSpec.load_shipped(room_path)
	if room.error != "":
		return _fallback("%s: the room's materials are unreadable: %s" % [room_path, room.error])
	var pieces: Variant = DockScenePieces.parse(values.get("pieces"), room.materials)
	if pieces is String:
		return _fallback("%s: %s" % [path, pieces])
	values["pieces"] = pieces
	return values


static func _fallback(why: String) -> Dictionary:
	return {"error": why, "still_presets": [1.0], "sign_text": "Docking...", "min_seconds": 2.0,
		"flight_seconds": 4.0, "flight_m": 12.0, "clamp_seconds": 0.8, "dock_distance_m": 3.0,
		"floor_y_m": -1.1,
		"light_count": 8, "light_runs_per_second": 1.2, "sign_distance_m": 2.2, "sign_y_m": 0.45,
		"sign_font_size": 48, "sign_pixel_size": 0.001, "pieces": [],
		"light_color": Color(0.35, 0.85, 1.0), "sign_color": Color(0.85, 0.92, 1.0)}


## Whether comfort preset `preset` sees the scene from a still camera.
func still_for(preset: int) -> bool:
	return (look["still_presets"] as Array).has(float(preset)) or (look["still_presets"] as Array).has(preset)


## Starts the scene in front of `eye` (the head in the rig), level and turned
## only about the vertical, still or flying for `preset`.
func start(preset: int, eye: Transform3D) -> void:
	var forward: Vector3 = -eye.basis.z
	var yaw: float = atan2(-forward.x, -forward.z) if Vector2(forward.x, forward.z).length() > 0.001 else 0.0
	transform = Transform3D(Basis(Vector3.UP, yaw), eye.origin)
	motion.start(still_for(preset))
	show_at(1.0)


## Moves the time on by `seconds`.
func advance(seconds: float) -> void:
	motion.advance(seconds)


## Shows the motion's pose at `alpha` opacity; hidden at 0.
func show_at(alpha: float) -> void:
	_content.position = Vector3(0.0, 0.0, -motion.travel())
	var done: Dictionary[String, float] = {"clamps": motion.clamps(), "settle": motion.settle(),
		"door": DockMotion.door(alpha)}
	for each: Array in _moving:
		var piece: Dictionary = each[1]
		(each[0] as Node3D).position = DockScenePieces.position(piece, done[piece["moves"]])
	var shown: PackedFloat32Array = motion.lights()
	var base: Color = look["light_color"]
	for i: int in _lights.size():
		var bright: float = 0.25 + 0.75 * shown[i]
		(_lights[i].material_override as StandardMaterial3D).albedo_color = Color(base.r * bright, base.g * bright,
			base.b * bright, 1.0)
	var opacity: float = clampf(alpha, 0.0, 1.0)
	for material: StandardMaterial3D in _materials:
		material.albedo_color.a = opacity
	for light: MeshInstance3D in _lights:
		(light.material_override as StandardMaterial3D).albedo_color.a = opacity
	_sign.modulate.a = opacity
	visible = opacity > 0.0


## Ends the scene and hides it.
func finish() -> void:
	motion.stop()
	visible = false


func playing() -> bool:
	return motion.playing


## The bay's pieces from the data, one material per room material named;
## the guide lights on the floor; and the sign, which stays still.
func _build() -> void:
	_content = Node3D.new()
	_content.name = "Channel"
	add_child(_content)
	var dock: float = float(look["dock_distance_m"])
	var floor_y: float = float(look["floor_y_m"])
	var by_material: Dictionary[String, StandardMaterial3D] = {}
	for piece: Dictionary in look.get("pieces", []):
		var material_name: String = piece["material"]
		if not by_material.has(material_name):
			by_material[material_name] = _material(piece["color"])
		var node: MeshInstance3D = _piece(piece["name"], piece["size_m"], DockScenePieces.position(piece, 0.0),
			by_material[material_name])
		node.set_meta("role", piece["role"])
		node.set_meta("material", material_name)
		if piece["moves"] != "":
			_moving.append([node, piece])
	var count: int = int(look["light_count"])
	for i: int in count:
		var z: float = -0.8 - (dock - 0.8) * float(i) / float(maxi(count - 1, 1))
		_lights.append(_piece("Guide", Vector3(0.14, 0.04, 0.22), Vector3(0.0, floor_y, z),
			_material(look["light_color"], false)))
	_sign = Label3D.new()
	_sign.name = "Sign"
	_sign.text = str(look["sign_text"])
	_sign.font_size = int(look["sign_font_size"])
	_sign.pixel_size = float(look["sign_pixel_size"])
	_sign.modulate = look["sign_color"]
	_sign.outline_size = 0
	_sign.shaded = false
	_sign.no_depth_test = true
	_sign.render_priority = RENDER_PRIORITY
	_sign.layers = _layers
	_sign.position = Vector3(0.0, float(look["sign_y_m"]), -float(look["sign_distance_m"]))
	add_child(_sign)


func _piece(piece_name: String, size: Vector3, at: Vector3, material: StandardMaterial3D) -> MeshInstance3D:
	var box: BoxMesh = BoxMesh.new()
	box.size = size
	var piece: MeshInstance3D = MeshInstance3D.new()
	piece.name = piece_name
	piece.mesh = box
	piece.material_override = material
	piece.position = at
	piece.layers = _layers
	piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_content.add_child(piece)
	return piece


## Unshaded and over the depth already drawn, so the covered room cannot hide it.
## A shared material goes on `_materials`; a guide light's own is set per frame.
func _material(color: Color, shared: bool = true) -> StandardMaterial3D:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.no_depth_test = true
	material.render_priority = RENDER_PRIORITY
	material.albedo_color = color
	if shared:
		_materials.append(material)
	return material
