class_name LevelView
extends LevelViewParts

## Draws the inside of a box-union level (GEN-5): every box's walls, facing
## into the box, with the openings where boxes overlap left open
## (`LevelFaces`). Floor, ceiling and walls are tinted apart and carry a
## world-space grid; the walls darken with distance (#609). The shader picks
## each face's tint, so a box's walls and frames are one surface (#1383).
## Every opening is framed as deep as the wall is thick (`LevelFrames`) and
## every box edge is bevelled, with a dim glow so the shape reads in the dark
## (`LevelBevels`), so walls have mass rather than reading as paper (#1323). The view adds no
## lights of its own: the ship's headlight, weapons and flares light the mine
## (LGT-1).
##
## Each box (room or tunnel) is its own node holding its walls, frames and
## bevels (`LevelViewBoxes`), and each frame only the boxes that can be seen from the camera are
## shown (`LevelVisibility`, #1364, GFX-3): the camera's own box and the boxes
## seen through openings. `level_visibility.json` can switch that off. What
## lies in a hidden box is hidden with it: the item views ask `shown_boxes`
## (#1382).
##
## Each box's walls carry its own baked ambient (`AmbientBake`, #1400, GFX-5),
## chosen by `ambient_rules` in the look from its size and the reactor; its
## bevels' surface also draws its guide light strips (`GuideLights`, #1463).
## The rings across the tunnels are one mesh for the whole level (`TunnelRings`, #2368).
## All of them take the emergency look after the reactor dies (`MeltdownWalls`, #1454).
##
## It only reads the union it is given and never writes to it (MP-2).
##
## What the last `build` made is read through the base class `LevelViewParts`
## (#2147), so every name there still answers through `LevelView`.
##
## The look lives in `res://view/level_look.json` and is parsed by
## `LevelLook`, so it can be retuned without code (ARC-4).
##
## Rooms are dressed with large props by their module (`RoomProps` in
## `res://view/room_props.json`, #2366), under each box node so they are hidden
## with their room. A generated level names its modules; a level read from a
## file names its rooms with the optional `rooms` key, and without it gets none.

const NODE_NAME: String = "LevelView"
const ENVIRONMENT_NAME: String = "Environment"
## Box nodes are named this followed by the box's index.
const BOX_PREFIX: String = "Box"
## Runs after the rig and the ship have moved the camera this frame.
const PROCESS_PRIORITY: int = 1000
const DEFAULT_LOOK_FILE: String = LevelLook.DEFAULT_FILE

## Look used when the file is missing or rejected.
const FALLBACK_LOOK: Dictionary = LevelLook.FALLBACK

## Set when the last look file was rejected; empty otherwise.
var look_error: String = ""
## Set when the last `build` found the look's ambient rules bad; empty otherwise.
var ambient_error: String = ""
## The room props the next `build` dresses rooms with; `error` set when rejected.
var room_props: RoomProps = RoomProps.new()

var _look: Dictionary = FALLBACK_LOOK
## The guide light strips of the last `build`.
var guide_lights: GuideLights = GuideLights.new()
## The tunnel rings of the last `build`.
var tunnel_rings: TunnelRings = TunnelRings.new()
## The emergency look of the last `build`; `MeltdownWiring` feeds it the time.
var meltdown_walls: MeltdownWalls = MeltdownWalls.new()
var _settings: Dictionary = LevelVisibility.DEFAULTS
## The process frame of the last `cull_camera`, so a frame is culled once.
var _culled_frame: int = -1
## `WatchEye.cuts` at that cull: another eye in the same frame culls again (#3196).
var _culled_cut: int = 0
## Set when the visibility file was rejected; empty otherwise.
var visibility_error: String = ""
## Boxes and draw calls shown in the last culled frame, and totals over frames.
var drawn_boxes: int = 0
var drawn_surfaces: int = 0
var culled_frames: int = 0
var drawn_boxes_total: int = 0
var drawn_surfaces_total: int = 0


func _init() -> void:
	name = NODE_NAME
	process_priority = PROCESS_PRIORITY
	load_look()
	load_visibility()
	load_room_props()


## Reads the room props at `path`; a missing or rejected file dresses no room
## and pushes a warning naming the field. Returns the error, empty when read.
func load_room_props(path: String = RoomProps.DEFAULT_FILE) -> String:
	room_props = RoomProps.load_file(path)
	if room_props.error != "":
		push_warning("LevelView dresses no room; %s" % room_props.error)
	return room_props.error


## Applies the visibility settings at `path`; a missing or rejected file keeps
## culling on with `LevelVisibility.DEFAULTS` and pushes a warning naming the
## field. Returns `visibility_error`.
func load_visibility(path: String = LevelVisibilitySettings.DEFAULT_FILE) -> String:
	var values: Dictionary = LevelVisibilitySettings.load_file(path)
	_settings = LevelVisibility.DEFAULTS
	visibility_error = ""
	if values.has("error"):
		visibility_error = values["error"]
		push_warning("LevelView uses the default visibility; %s" % visibility_error)
	else:
		_settings = values
	return visibility_error


## The visibility settings in use.
func visibility_settings() -> Dictionary:
	return _settings


## Switches culling on or off for this view (the dev switch); off shows every box.
func set_culling(enabled: bool) -> void:
	_settings = _settings.duplicate()
	_settings["enabled"] = enabled
	if not enabled:
		for box: Node3D in _boxes:
			box.visible = true
		_shown.show_all()


## Parses the text of a look file; see `LevelLook.parse`.
static func parse_look(text: String) -> Dictionary:
	return LevelLook.parse(text)


## Applies the look file at `path`. A missing or rejected file leaves the
## fallback look, sets `look_error` and pushes a warning naming the field.
## Takes effect on the next `build`. Returns `look_error`.
func load_look(path: String = DEFAULT_LOOK_FILE) -> String:
	var values: Dictionary = LevelLook.load_file(path)
	_look = FALLBACK_LOOK
	look_error = ""
	if values.has("error"):
		look_error = values["error"]
		push_warning("LevelView uses the fallback look; %s" % look_error)
	else:
		_look = values
	return look_error


## The look the next `build` uses.
func look() -> Dictionary:
	return _look


## Replaces whatever was drawn with the inside of `union`. `reactor` is the
## reactor's position in the union's space, or null for a level without one.
## `box_modules` (`LevelDef.view_box_modules()`) and `module_ids` say which
## room module each box belongs to, for its props and its place's colour
## (`PlaceColors`); left empty, no room gets any.
func build(union: BoxUnion, reactor: Variant = null, box_modules: Array[int] = [],
		module_ids: Array[String] = []) -> void:
	for child: Node in get_children():
		remove_child(child)
		child.free()
	_quads = LevelFaces.quads(union)
	_frames = LevelFrames.quads(union, LevelLips.DEPTH_M, LevelLips.WIDTH_M)
	_bevels = LevelBevels.quads(union, _quads, float(_look["edge_width_m"]))
	_boxes.clear()
	var split: Dictionary = LevelViewBoxes.split(union, _quads, _frames, _bevels)
	var per_box: Array[Array] = split["walls"]
	var bevels_per_box: Array[Array] = split["bevels"]
	var baked: Dictionary = AmbientBake.for_look(union, _look, reactor, box_modules)
	_bake = baked["bake"]
	ambient_error = baked["error"]
	if ambient_error != "":
		push_warning("LevelView uses the global ambient; %s" % ambient_error)
	var wall_material: ShaderMaterial = LevelViewMeshes.kind_material(_look)
	var bevel_material: ShaderMaterial = LevelLookMaterials.bevel_material(_look)
	if _bake != null:
		LevelViewMeshes.use_bake(wall_material)
		LevelViewMeshes.use_bake(bevel_material)
	guide_lights = GuideLights.for_look(union, _look, reactor)
	if guide_lights.error != "":
		push_warning("LevelView draws no guide lights; %s" % guide_lights.error)
	guide_lights.use_in(bevel_material)
	meltdown_walls = MeltdownWalls.for_look(_look, [wall_material, bevel_material])
	tunnel_rings = TunnelRings.for_look(union, _look)
	if tunnel_rings.error != "":
		push_warning("LevelView draws no tunnel rings; %s" % tunnel_rings.error)
	if not tunnel_rings.rings.is_empty():
		meltdown_walls.use_in(tunnel_rings.material)
		add_child(tunnel_rings.node())
	_wall_pieces = 0
	var slots: Array[Dictionary] = RoomProps.box_slots(box_modules, module_ids)
	var prop_materials: Dictionary[String, ShaderMaterial] = RoomPropMeshes.materials(room_props, _look)
	for index: int in union.boxes.size():
		var box: Node3D = Node3D.new()
		box.name = "%s%d" % [BOX_PREFIX, index]
		_wall_pieces += LevelViewMeshes.add_box(box, per_box[index], bevels_per_box[index], wall_material,
				bevel_material, _bake, guide_lights.strips_of(index), guide_lights.color_of(index))
		if index < slots.size() and not slots[index].is_empty():
			RoomPropMeshes.add_to(box, room_props.props_for(slots[index]["module"], slots[index]["part"]),
					union, index, room_props, prop_materials, _bake, AmbientBake.global(_look))
		add_child(box)
		_boxes.append(box)
	add_child(LevelLookMaterials.world_environment(_look, ENVIRONMENT_NAME))
	_visibility = LevelVisibility.new(union)
	_shown = VisibleBoxes.new(union)


## Shows only the boxes that can be seen from an eye at `eye` looking along -Z
## of `basis`, both in this view's space, and counts what is drawn.
func cull(eye: Vector3, basis: Basis) -> void:
	if _visibility == null:
		return
	var flags: Array[bool] = _visibility.visible(eye, basis, _settings)
	drawn_boxes = 0
	drawn_surfaces = 0
	for index: int in _boxes.size():
		_boxes[index].visible = flags[index]
		if flags[index]:
			drawn_boxes += 1
			drawn_surfaces += surfaces_of(index) + prop_surfaces_of(index)
	# The rings are one mesh over every box, drawn whichever boxes show.
	drawn_surfaces += 0 if tunnel_rings.rings.is_empty() else 1
	_shown.set_flags(flags)
	culled_frames += 1
	drawn_boxes_total += drawn_boxes
	drawn_surfaces_total += drawn_surfaces


## Culls from the eye the mine is drawn for (`WatchEye`), once per process
## frame. The combat wiring calls it once the rig is placed, before the item
## views draw, so they ask this frame's boxes; `_process` covers a frame it did not.
func cull_camera() -> void:
	cull_from(WatchEye.of(self))


## `cull_camera` from `camera`; null leaves the boxes as they are.
func cull_from(camera: Camera3D) -> void:
	if camera == null or not bool(_settings["enabled"]) or _boxes.is_empty() \
			or (_culled_frame == Engine.get_process_frames() and _culled_cut == WatchEye.cuts):
		return
	_culled_frame = Engine.get_process_frames()
	_culled_cut = WatchEye.cuts
	var to_level: Transform3D = NodePoints.transform_in(self, camera)
	cull(to_level.origin, to_level.basis)


func _process(delta: float) -> void:
	ViewPartTimes.begin()
	cull_camera()
	# Veins and dots dim with the view's own speed (#1715, ARC-3).
	WallDetailFade.follow_camera(self, delta)
	ViewPartTimes.lap(&"level_view")
