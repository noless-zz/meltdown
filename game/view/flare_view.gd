class_name FlareView
extends Node3D

## Draws the burning flares (#1603, CMB-5, LGT-1): a small glowing bead where
## each one stuck and a light around it. Mines are dark by default, and a
## flare is one of the pilot's own light sources in them.
##
## Every flare light goes through the `LightBudget` (#1592, GFX-4): the view
## only says the energy it wants, and the budget lights at most its slots,
## nearest the camera first, so flares can never make a ninth light. The lights
## cast no shadows: only the headlight does (GFX-4).
##
## Pure view: it is handed positions and seconds left read from the
## simulation and never writes back (MP-2). Beads and lights are pooled, so a
## run of flares adds nodes only up to the most ever burning at once.

const NODE_NAME: String = "FlareView"
const LIGHT_PREFIX: String = "FlareLight"
const BEAD_PREFIX: String = "FlareBead"

## Set when the last look file was rejected; empty otherwise.
var look_error: String = ""
var look: Dictionary = FlareLook.FALLBACK.duplicate()

var _lights: Array[OmniLight3D] = []
var _beads: Array[MeshInstance3D] = []
var _bead_mesh: SphereMesh = SphereMesh.new()
var _bead_material: StandardMaterial3D = StandardMaterial3D.new()


func _init() -> void:
	name = NODE_NAME
	_bead_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_bead_mesh.material = _bead_material
	load_look()


## Applies the look file at `path`. A missing or rejected file keeps the
## built-in look, sets `look_error` and pushes a warning naming the field.
func load_look(path: String = FlareLook.DEFAULT_FILE) -> String:
	var values: Dictionary = FlareLook.parse(FileAccess.get_file_as_string(path)) \
		if FileAccess.file_exists(path) else {"error": "file not found"}
	look_error = ""
	if values.has("error"):
		look_error = "%s: %s" % [path, values["error"]]
		push_warning("FlareView uses the built-in look; %s" % look_error)
		values = FlareLook.FALLBACK.duplicate()
	look = values
	var radius: float = float(look["glow_radius_m"])
	_bead_mesh.radius = radius
	_bead_mesh.height = radius * 2.0
	_bead_material.albedo_color = look["color"]
	for lamp: OmniLight3D in _lights:
		lamp.light_color = look["color"]
		lamp.omni_range = float(look["range_m"])
	return look_error


## Shows one flare at each of `positions`, in the simulation's space, with
## `seconds_left[i]` of burn, and hides the pooled rest.
func show_flares(positions: Array[Vector3], seconds_left: Array[float]) -> void:
	while _lights.size() < positions.size():
		_add_flare()
	for index: int in _lights.size():
		var lamp: OmniLight3D = _lights[index]
		var bead: MeshInstance3D = _beads[index]
		var burning: bool = index < positions.size()
		lamp.visible = burning
		bead.visible = burning
		if not burning:
			LightBudget.want(lamp, 0.0)
			continue
		lamp.position = positions[index]
		bead.position = positions[index]
		LightBudget.want(lamp, FlareLook.energy_at(look, seconds_left[index]))


## Flares shown now.
func shown_count() -> int:
	var count: int = 0
	for lamp: OmniLight3D in _lights:
		if lamp.visible:
			count += 1
	return count


## The pooled light at `index`.
func light(index: int) -> OmniLight3D:
	return _lights[index]


## Number of lights in the pool, shown or hidden.
func pool_size() -> int:
	return _lights.size()


func _add_flare() -> void:
	var lamp: OmniLight3D = OmniLight3D.new()
	lamp.name = "%s%d" % [LIGHT_PREFIX, _lights.size()]
	lamp.shadow_enabled = false
	lamp.light_color = look["color"]
	lamp.omni_range = float(look["range_m"])
	lamp.visible = false
	LightBudget.want(lamp, 0.0)
	add_child(lamp)
	_lights.append(lamp)
	var bead: MeshInstance3D = MeshInstance3D.new()
	bead.name = "%s%d" % [BEAD_PREFIX, _beads.size()]
	bead.mesh = _bead_mesh
	bead.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bead.visible = false
	add_child(bead)
	_beads.append(bead)
