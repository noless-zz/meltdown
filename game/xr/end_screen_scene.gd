class_name EndScreenScene
extends Node3D

## The small lit room an end screen stands in (#2370, RUN-7, CMF-3, CMF-8; the
## owner's first priority on #2240, "better and more complete screens between
## flights"): once the fade is dark the pilot looks into a still bay lit by
## two hanging lamp strips over a pool of light on the floor, with the
## screen's words and icon rows on a framed board in front of it, and at the
## end of a run a banner of its own over the board: green when the run is won,
## red when it is lost. Simple original shapes made here (NAM-3).
##
## Hung under an end screen, it moves with the screen and nothing in it
## animates; only its opacity follows the fade, so the room comes up with the
## dark instead of cutting in over the mine (CMF-3, CMF-8). No full-screen
## pass (GFX-6): a dozen unshaded boxes on alpha materials, drawn over the fade
## quad without the depth test at the screens' priority. Farther pieces are
## drawn first, so the room lies behind the board and the board behind the
## words, and no two room pieces overlap in view. It shows only what its
## screen hands it and reads nothing of the session (ARC-3, MP-2). Its walls and
## floor wear the skin pack's home base pictures (`DigSceneSkin`, #2659); the pool
## of light stays the brightest part of the floor. Colours,
## sizes and words come from `EndScreenSceneLook` (ARC-4).

const NODE_NAME: String = "SummaryScene"
const BOARD_NAME: String = "Board"
const BANNER_NAME: String = "Banner"
const BANNER_LABEL_NAME: String = "BannerText"
## Which banner shows: none between levels, or the run's end.
const BANNER_NONE: String = ""
const BANNER_WON: String = "won"
const BANNER_LOST: String = "lost"
## The screens' priority, one step above the fade quad (`DestroyedScreen`).
const RENDER_PRIORITY: int = Material.RENDER_PRIORITY_MAX
const WALL_M: float = 0.05
const FRAME_M: float = 0.025
## The lamp strips hang this share of the room's half width out from the middle.
const LAMP_SPREAD: float = 0.55
const LAMP_SIZE_M: float = 0.06
## The pool of light under the lamps is this share of the room's width.
const POOL_SHARE: float = 0.5
## The banner's words stand this far in front of its strip, so they draw after it.
const BANNER_TEXT_Z_M: float = 0.01

var look: Dictionary

var _materials: Dictionary[Color, StandardMaterial3D] = {}
var _pieces: Array[MeshInstance3D] = []
var _skin: DigSceneSkin = DigSceneSkin.new()
var _banner: MeshInstance3D = null
var _banner_text: Label3D = null
var _banner_kind: String = BANNER_NONE
var _opacity: float = 1.0


func _init(p_look: Dictionary = EndScreenSceneLook.FALLBACK) -> void:
	name = NODE_NAME
	look = p_look
	_build_room()
	_build_board()
	_build_banner()
	show_scene(BANNER_NONE, 1.0)


## Shows the room at `fade` opacity (the end screen's fade, 0..1) with the
## banner `banner` (`BANNER_NONE`, `BANNER_WON` or `BANNER_LOST`). Called every
## frame; it changes the materials only when the opacity or the skin pack changes.
func show_scene(banner: String, fade: float) -> void:
	_banner_kind = banner if banner == BANNER_WON or banner == BANNER_LOST else BANNER_NONE
	_banner.visible = _banner_kind != BANNER_NONE
	_banner_text.visible = _banner.visible
	if _banner.visible:
		var key: String = "won" if _banner_kind == BANNER_WON else "lost"
		var wanted: String = look["%s_text" % key]
		# Label3D rebuilds its glyphs on every assignment.
		if _banner_text.text != wanted:
			_banner_text.text = wanted
		_banner.material_override = _material(look["%s_color" % key])
	var opacity: float = clampf(fade, 0.0, 1.0)
	_skin.show(opacity)
	if opacity == _opacity:
		return
	_opacity = opacity
	for color: Color in _materials:
		_materials[color].albedo_color.a = opacity
	var text_color: Color = look["banner_text_color"]
	_banner_text.modulate = Color(text_color, opacity)


func banner_kind() -> String:
	return _banner_kind


func banner_visible() -> bool:
	return is_visible_in_tree() and _banner.visible


func banner_text() -> String:
	return _banner_text.text if _banner.visible else ""


func banner_color() -> Color:
	return (_banner.material_override as StandardMaterial3D).albedo_color


func opacity() -> float:
	return _opacity


## Every box drawn, the banner's strip included.
func pieces() -> Array[MeshInstance3D]:
	return _pieces.duplicate()


## The distance from the eye point of the first box whose name starts with
## `piece_name`, or -1 when there is none.
func distance_of(piece_name: String) -> float:
	for piece: MeshInstance3D in _pieces:
		if piece.name.begins_with(piece_name):
			return piece.position.length()
	return -1.0


## The board as the pilot sees it at the depth of `z_m` (metres, below 0), where a
## screen's words stand in front of it: the part of that plane its front covers.
func board_at(z_m: float) -> Rect2:
	var at: Vector3 = look["board_center_m"]
	var size: Vector2 = look["board_size_m"]
	var nearer: float = z_m / (at.z + FRAME_M * 0.5)
	return Rect2((Vector2(at.x, at.y) - size * 0.5) * nearer, size * nearer)


## Side walls and a back wall, a floor in three strips (the middle one lit as a
## pool under the lamps) and two lamp strips hanging under an open dark roof.
func _build_room() -> void:
	var half: float = float(look["room_half_width_m"])
	var floor_y: float = float(look["floor_y_m"])
	var roof_y: float = float(look["roof_y_m"])
	var near: float = float(look["room_near_m"])
	var depth: float = float(look["room_depth_m"])
	var mid_z: float = -(near + depth * 0.5)
	var mid_y: float = (floor_y + roof_y) * 0.5
	var height: float = roof_y - floor_y
	var wall: Color = look["wall_color"]
	var middle: Vector3 = Vector3(0.0, mid_y, mid_z)
	var light: float = float(look["skin_light"])
	_skin.add(_piece("Back", Vector3(half * 2.0, height, WALL_M), Vector3(0.0, mid_y, -(near + depth)), wall),
		Skins.BASE_WALLS_TARGET, middle, light)
	for side: float in [-1.0, 1.0]:
		_skin.add(_piece("Side", Vector3(WALL_M, height, depth), Vector3(side * half, mid_y, mid_z), wall),
			Skins.BASE_WALLS_TARGET, middle, light)
	var pool_half: float = half * POOL_SHARE
	_skin.add(_piece("Pool", Vector3(pool_half * 2.0, WALL_M, depth), Vector3(0.0, floor_y, mid_z), look["pool_color"]),
		Skins.BASE_FLOOR_TARGET, middle, float(look["skin_pool_light"]))
	var strip: float = half - pool_half
	for side: float in [-1.0, 1.0]:
		_skin.add(_piece("Floor", Vector3(strip, WALL_M, depth), Vector3(side * (pool_half + strip * 0.5), floor_y, mid_z),
			look["floor_color"]), Skins.BASE_FLOOR_TARGET, middle, light)
	for side: float in [-1.0, 1.0]:
		_piece("Lamp", Vector3(LAMP_SIZE_M, LAMP_SIZE_M, depth * 0.8), Vector3(side * half * LAMP_SPREAD,
			roof_y - LAMP_SIZE_M, mid_z), look["lamp_color"])


## The board the words sit on, with a thin frame round its edge.
func _build_board() -> void:
	var at: Vector3 = look["board_center_m"]
	var size: Vector2 = look["board_size_m"]
	_piece(BOARD_NAME, Vector3(size.x, size.y, FRAME_M), at, look["board_color"])
	var frame: Color = look["board_frame_color"]
	var front: float = at.z + FRAME_M
	for side: float in [-1.0, 1.0]:
		_piece("Frame", Vector3(FRAME_M, size.y + FRAME_M * 2.0, FRAME_M),
			Vector3(at.x + side * (size.x + FRAME_M) * 0.5, at.y, front), frame)
		_piece("Frame", Vector3(size.x, FRAME_M, FRAME_M),
			Vector3(at.x, at.y + side * (size.y + FRAME_M) * 0.5, front), frame)


## The run-end banner's strip and words, hidden until a run ends.
func _build_banner() -> void:
	var at: Vector3 = look["banner_center_m"]
	var size: Vector2 = look["banner_size_m"]
	_banner = _piece(BANNER_NAME, Vector3(size.x, size.y, FRAME_M), at, look["won_color"])
	_material(look["lost_color"])  # Made now so the fade reaches it before it first shows.
	_banner_text = Label3D.new()
	_banner_text.name = BANNER_LABEL_NAME
	_banner_text.position = at + Vector3(0.0, 0.0, BANNER_TEXT_Z_M + FRAME_M)
	_banner_text.pixel_size = float(look["pixel_size"])
	_banner_text.font_size = roundi(float(look["banner_font_size"]))
	_banner_text.outline_size = 0
	_banner_text.shaded = false
	_banner_text.double_sided = false
	_banner_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_banner_text.modulate = look["banner_text_color"]
	_banner_text.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_banner_text.no_depth_test = true
	_banner_text.render_priority = RENDER_PRIORITY
	add_child(_banner_text)


func _piece(piece_name: String, size: Vector3, at: Vector3, color: Color) -> MeshInstance3D:
	var box: BoxMesh = BoxMesh.new()
	box.size = size
	var piece: MeshInstance3D = MeshInstance3D.new()
	piece.name = "%s%d" % [piece_name, _pieces.size()]
	piece.mesh = box
	piece.material_override = _material(color)
	piece.position = at
	piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(piece)
	_pieces.append(piece)
	return piece


## One material per colour, the scene's own, so the opacity follows this
## screen's fade alone. Unshaded and over the depth already drawn, so the fade
## cannot hide it; alpha, so it sorts with the fade quad and the words.
func _material(color: Color) -> StandardMaterial3D:
	var key: Color = Color(color, 1.0)
	if _materials.has(key):
		return _materials[key]
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.no_depth_test = true
	material.render_priority = RENDER_PRIORITY
	material.albedo_color = Color(key, _opacity)
	_materials[key] = material
	return material
