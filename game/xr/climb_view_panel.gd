class_name ClimbViewPanel
extends Node3D

## The climb view on the console (#1777, part 1 of #1717): a square picture of
## what is above or below the ship, shown while the pilot holds the up or down
## control on a preset that offers it (`ClimbView`).
##
## A panel, not a window in the roof and floor: the pilot sees it without
## tipping the head back or down in a seated cockpit (CMF-11), it shows the
## shaft straight along the ship's up or down rather than at an angle, and it
## changes nothing in the frame the other cockpits and their tests build.
##
## The picture comes from a camera in a small `SubViewport` sharing the mine's
## world. While the panel is closed that viewport draws nothing, so it costs a
## frame only while the control is held; `m6/steep` measures that frame.
##
## It hangs under the `CockpitFrame`, which frees it with every preset change,
## and `update_on` builds it again from the new preset's cockpit file. The
## camera follows the frame, which follows the ship; the pilot's own camera is
## never touched, so nothing here moves or turns the view (CMF-3, CMF-8), and
## nothing reaches the simulation (ARC-3, MP-2).

const NODE_NAME: String = "ClimbViewPanel"
const VIEWPORT_NAME: String = "Picture"
const CAMERA_NAME: String = "Camera"
const SCREEN_NAME: String = "Screen"
const CAPTION_NAME: String = "Caption"
## Wide enough to show a shaft's walls round its far end from its middle.
const FOV_DEG: float = 90.0
const NEAR_M: float = 0.05
## Beyond the far end of any shaft the generator builds in one piece.
const FAR_M: float = 150.0
const BORDER_COLOR: Color = Color(0.62, 0.72, 0.82)
const CAPTION_PIXEL_SIZE: float = 0.0006
const CAPTION_FONT_SIZE: int = 48

var mount: ClimbViewMount = ClimbViewMount.new()
## Where the panel looks now; `Look.CLOSED` while hidden.
var look: ClimbView.Look = ClimbView.Look.CLOSED
var picture: SubViewport = null
var camera: Camera3D = null
var screen: MeshInstance3D = null
var caption: Label3D = null
## Frames shown open on each look since the panel was built, indexed by
## `ClimbView.Look`; the `steep_view` acceptance check reads them.
var frames_open: Array[int] = [0, 0, 0]


func _init(p_mount: ClimbViewMount = null) -> void:
	name = NODE_NAME
	if p_mount != null:
		mount = p_mount
	_build()
	show_look(ClimbView.Look.CLOSED, Transform3D.IDENTITY)


## The frame's hook from `main.gd`, once the rig is placed: the panel under
## `frame` (built on first use from `preset`'s cockpit file) opened or closed
## for the flown `lift` and `held`. Returns the panel, or null without a frame.
static func update_on(frame: CockpitFrame, preset: ComfortPreset, lift: float, held: bool) -> ClimbViewPanel:
	if frame == null:
		return null
	var look_now: ClimbView.Look = ClimbView.look_for(preset, lift, held)
	var panel: ClimbViewPanel = frame.get_node_or_null(NODE_NAME) as ClimbViewPanel
	if panel == null:
		if look_now == ClimbView.Look.CLOSED:
			return null  # Built only once it is first wanted.
		panel = ClimbViewPanel.new(_mount_for(preset))
		frame.add_child(panel)
	var ship: Transform3D = frame.global_transform if frame.is_inside_tree() else frame.transform
	panel.show_look(look_now, ship)
	return panel


## Opens the panel on `p_look` with the camera placed from `ship`, the frame's
## global transform, or closes it; a closed panel is hidden and draws nothing.
func show_look(p_look: ClimbView.Look, ship: Transform3D) -> void:
	look = p_look
	var open: bool = look != ClimbView.Look.CLOSED
	visible = open
	picture.render_target_update_mode = SubViewport.UPDATE_ALWAYS if open else SubViewport.UPDATE_DISABLED
	camera.current = open
	caption.text = ClimbView.caption(look)
	if open:
		frames_open[look] += 1
		# The camera's parent is the viewport, not a 3D node, so its transform is global.
		camera.transform = ClimbView.camera_transform(ship, look)


## True while the picture is being drawn.
func is_drawing() -> bool:
	return picture.render_target_update_mode != SubViewport.UPDATE_DISABLED


static func _mount_for(preset: ComfortPreset) -> ClimbViewMount:
	var found: ClimbViewMount = ClimbViewMount.for_file(preset.cockpit_file if preset != null else "")
	if found.error != "":
		push_warning("Meltdown: climb view placed by default: %s" % found.error)
	return found


func _build() -> void:
	transform = mount.placement()
	picture = new_picture(mount.pixels)
	add_child(picture)
	camera = picture.get_node(CAMERA_NAME) as Camera3D
	screen = MeshInstance3D.new()
	screen.name = SCREEN_NAME
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2(mount.size_m, mount.size_m)
	screen.mesh = quad
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_texture = picture.get_texture()
	screen.material_override = material
	add_child(screen)
	add_child(_border())
	caption = Label3D.new()
	caption.name = CAPTION_NAME
	caption.pixel_size = CAPTION_PIXEL_SIZE
	caption.font_size = CAPTION_FONT_SIZE
	caption.modulate = BORDER_COLOR
	caption.position = Vector3(0.0, mount.size_m * 0.5 + 0.012, 0.001)
	add_child(caption)


## A picture viewport and its camera as the panel draws them. The frame
## warm-up of a step on a preset with the climb view makes one too (#2378):
## the picture draws without MSAA into one view, so every surface it shows
## needs pipelines of its own, which warming the head's view does not build.
static func new_picture(pixels: int) -> SubViewport:
	var viewport: SubViewport = SubViewport.new()
	viewport.name = VIEWPORT_NAME
	viewport.size = Vector2i(pixels, pixels)
	viewport.msaa_3d = Viewport.MSAA_DISABLED
	viewport.positional_shadow_atlas_size = 0  # No shadow pass for a picture this small.
	viewport.render_target_clear_mode = SubViewport.CLEAR_MODE_ALWAYS
	var eye: Camera3D = Camera3D.new()
	eye.name = CAMERA_NAME
	eye.fov = FOV_DEG
	eye.near = NEAR_M
	eye.far = FAR_M
	viewport.add_child(eye)
	return viewport


## A plain frame just behind the picture's edge, so it reads as a screen on the console.
func _border() -> MeshInstance3D:
	var border: MeshInstance3D = MeshInstance3D.new()
	border.name = "Border"
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2(mount.size_m, mount.size_m) * 1.08
	border.mesh = quad
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = BORDER_COLOR * 0.5
	border.material_override = material
	border.position = Vector3(0.0, 0.0, -0.002)
	return border
