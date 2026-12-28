class_name WatchRoom
extends Node3D

## The dark control room a pilot who is out sits in to watch a teammate fly
## (#3197, part of #3163; MP-1, CMF-3, CMF-8): a large screen straight ahead, and
## under it a panel that says who is watched, how they are, what is left and what
## the stick does (`WatchRoomPanel`). The teammate moves on the screen; the room
## and everything in it stand still, on every preset the same, and it never
## touches the camera.
##
## Hung under the rig at the head point like an end screen, it is closed all
## round, so the mine is hidden wherever the pilot looks. Built like the end
## screens' room (`EndScreenScene`) of simple original shapes (NAM-3), with no
## full-screen pass (GFX-6), and its walls and floor wear the skin pack's home
## base pictures (`DigSceneSkin`, SKN-1). It is handed a texture, plain values
## and a fade, and reads nothing of the game (ARC-3, MP-2). Colours, sizes and
## words are `WatchRoomLook`'s (ARC-4).
##
## Without a picture the screen is dark and says so. The room lets go of the
## picture whenever it is away, so the next time it cannot open on the last
## game's frame.

const NODE_NAME: String = "WatchRoom"
const SCREEN_NAME: String = "Screen"
const NO_PICTURE_NAME: String = "NoPicture"
const WALL_M: float = 0.05
const BOARD_M: float = 0.02
const LAMP_M: float = 0.05
## The lamp strips hang this share of the half width out from the middle.
const LAMP_SPREAD: float = 0.8
## A rack's strip light: its share of the rack's width and height.
const RACK_LIGHT: Vector2 = Vector2(0.08, 0.7)

var look: Dictionary
var parts: WatchRoomParts
var panel: WatchRoomPanel

var _skin: DigSceneSkin = DigSceneSkin.new()
var _screen: MeshInstance3D
var _no_picture: Label3D


func _init(p_look: Dictionary = WatchRoomLook.FALLBACK) -> void:
	name = NODE_NAME
	look = p_look
	parts = WatchRoomParts.new(self)
	_build_walls()
	_build_props()
	_build_screen()
	panel = WatchRoomPanel.new(parts, look)
	show_room(null, WatchRoomState.new(), 0.0)


## Shows the room at `fade` opacity, 0..1, with `picture` on the screen and
## `state` under it; at 0 it is hidden. Null is no picture: the owner hands null
## until its picture has been drawn once. Called every frame.
func show_room(picture: Texture2D, state: WatchRoomState, fade: float) -> void:
	var opacity: float = clampf(fade, 0.0, 1.0)
	visible = opacity > 0.0
	_show_picture(picture if visible else null)
	if not visible:
		return
	panel.show_state(state)
	parts.fade(opacity)
	_skin.show(opacity)


## The texture on the screen now, or null with none.
func picture() -> Texture2D:
	return (_screen.material_override as StandardMaterial3D).albedo_texture


## The screen's face, whose width over height is the shape a picture should have.
func screen() -> MeshInstance3D:
	return _screen


func opacity() -> float:
	return parts.opacity() if visible else 0.0


func no_picture_shown() -> bool:
	return _no_picture.visible


func _show_picture(shown: Texture2D) -> void:
	var material: StandardMaterial3D = _screen.material_override as StandardMaterial3D
	_no_picture.visible = shown == null
	if material.albedo_texture == shown:
		return
	material.albedo_texture = shown
	# White under a picture leaves its colours alone.
	material.albedo_color = Color(Color.WHITE if shown != null else look["screen_off_color"], material.albedo_color.a)


## Floor, roof and four walls round the pilot. Each lower layer runs on behind
## the next, and only faces towards the pilot are drawn. The end walls and the
## roof have shades of their own: unlit, the corners would not show in one.
func _build_walls() -> void:
	var half: float = look["room_half_width_m"]
	var ahead: float = look["room_ahead_m"]
	var behind: float = look["room_behind_m"]
	var floor_y: float = look["floor_y_m"]
	var roof_y: float = look["roof_y_m"]
	var middle: Vector3 = Vector3(0.0, (floor_y + roof_y) * 0.5, (behind - ahead) * 0.5)
	var size: Vector3 = Vector3(half * 2.0, roof_y - floor_y, ahead + behind)
	var out: float = WALL_M * 0.5
	var flat: Vector3 = Vector3(size.x + WALL_M * 2.0, WALL_M, size.z + WALL_M * 2.0)
	_wall("Floor", flat, Vector3(0.0, floor_y - out, middle.z), look["floor_color"], WatchRoomParts.Layer.FLOOR, middle)
	_wall("Roof", flat, Vector3(0.0, roof_y + out, middle.z), look["roof_color"], WatchRoomParts.Layer.FLOOR, middle)
	for z: float in [-ahead - out, behind + out]:
		_wall("Back", Vector3(size.x + WALL_M * 2.0, size.y, WALL_M), Vector3(0.0, middle.y, z),
			look["end_wall_color"], WatchRoomParts.Layer.ENDS, middle)
	for x: float in [-half - out, half + out]:
		_wall("Side", Vector3(WALL_M, size.y, size.z), Vector3(x, middle.y, middle.z),
			look["wall_color"], WatchRoomParts.Layer.SIDES, middle)


func _wall(wall_name: String, size: Vector3, at: Vector3, color: Color, layer: WatchRoomParts.Layer,
		middle: Vector3) -> void:
	_skin.add(parts.box(wall_name, size, at, color, layer),
		Skins.BASE_FLOOR_TARGET if wall_name == "Floor" else Skins.BASE_WALLS_TARGET, middle, float(look["skin_light"]))


## Two dim lamp strips under the roof, a desk under the panel and a rack with a
## strip light on either side of the screen.
func _build_props() -> void:
	var length: float = (float(look["room_ahead_m"]) + float(look["room_behind_m"])) * 0.7
	var mid_z: float = (float(look["room_behind_m"]) - float(look["room_ahead_m"])) * 0.5
	var rack: Vector3 = look["rack_center_m"]
	var rack_size: Vector3 = look["rack_size_m"]
	parts.box("Desk", look["desk_size_m"], look["desk_center_m"], look["desk_color"], WatchRoomParts.Layer.PROPS)
	for side: float in [-1.0, 1.0]:
		parts.box("Lamp", Vector3(LAMP_M, LAMP_M, length), Vector3(side * float(look["room_half_width_m"]) * LAMP_SPREAD,
			float(look["roof_y_m"]) - LAMP_M, mid_z), look["lamp_color"], WatchRoomParts.Layer.PROPS)
		var at: Vector3 = Vector3(side * rack.x, rack.y, rack.z)
		parts.box("Rack", rack_size, at, look["rack_color"], WatchRoomParts.Layer.PROPS)
		parts.face("RackLight", Vector2(rack_size.x * RACK_LIGHT.x, rack_size.y * RACK_LIGHT.y),
			at + Vector3(0.0, 0.0, rack_size.z * 0.5), look["rack_light_color"], WatchRoomParts.Layer.BOARDS)


func _build_screen() -> void:
	var at: Vector3 = look["screen_center_m"]
	var size: Vector2 = look["screen_size_m"]
	var bezel: Vector2 = size + Vector2.ONE * float(look["bezel_m"]) * 2.0
	parts.box("Bezel", Vector3(bezel.x, bezel.y, BOARD_M), at + Vector3(0.0, 0.0, -BOARD_M), look["bezel_color"],
		WatchRoomParts.Layer.BOARDS)
	_screen = parts.face(SCREEN_NAME, size, at, look["screen_off_color"], WatchRoomParts.Layer.FACES)
	_no_picture = parts.label(NO_PICTURE_NAME, at, look["no_picture_font_size"], look["pixel_size"],
		look["no_picture_color"], HORIZONTAL_ALIGNMENT_CENTER)
	_no_picture.text = look["no_picture_text"]
