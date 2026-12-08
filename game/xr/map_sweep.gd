class_name MapSweep
extends RefCounted

## The held map's open sweep (#1996, MAP-1, GFX-6): when the map opens, one
## band of light crosses the hologram from bottom to top over `sweep_seconds`,
## brightening the lines it passes, which settle back behind it. The band only
## adds light (`boost` is never below 0) and is gone at the end, so the map is
## then exactly as it was. It plays again only on the next open: zooming,
## turning or a redraw while open never restart it. Times, strengths and the
## per-preset switch are `MapEffects` data. It moves, scales and turns nothing
## and reads no simulation state (ARC-3, MP-2); the preset is a plain number.

const SHADER_PATH: String = "res://view/map_sweep.gdshader"
## Elapsed time while no sweep plays.
const IDLE: float = -1.0

var effects: MapEffects = null

## The comfort preset whose strength applies, as `MapEffects.key_for` reads it.
var _preset: int = ComfortPresetFiles.START_NUMBER
## Seconds since the open, or `IDLE`.
var _elapsed: float = IDLE
var _was_open: bool = false
var _material: ShaderMaterial = null
## What the band crosses, set by `fit`: the lines' lowest and highest point
## and the band's half width, metres in the lines' own space.
var _low: float = 0.0
var _high: float = 0.0
var _half_m: float = 0.0
## How many sweeps have started; tests and the acceptance step read it.
var started: int = 0


func _init(p_effects: MapEffects = null) -> void:
	effects = p_effects if p_effects != null else MapEffects.load_file()


func set_preset(number: int) -> void:
	_preset = number


func preset() -> int:
	return _preset


## The peak brightness the band adds on the current preset; 0 when it is off there.
func strength() -> float:
	return effects.sweep_strength_for(_preset)


func sweeping() -> bool:
	return _elapsed >= 0.0


## Seconds since the sweep began, or `IDLE` while none plays.
func elapsed() -> float:
	return _elapsed


## One frame of `delta` seconds with the map `open` or not. An open after a
## closed frame starts the sweep at 0; a close stops it at once.
func advance(open: bool, delta: float) -> void:
	if open and not _was_open:
		_elapsed = 0.0 if strength() > 0.0 else IDLE
		if sweeping():
			started += 1
	elif not open:
		_elapsed = IDLE
	elif sweeping():
		_elapsed += maxf(delta, 0.0)
		if _elapsed >= effects.sweep_seconds:
			_elapsed = IDLE
	_was_open = open


## Sets what the band crosses: the drawn lines from height `low` to `high`
## (metres up the lines' own Y axis) on a map of edge `size_m`, whose
## `sweep_band` fraction is the band's width. A redraw only refits it.
func fit(low: float, high: float, size_m: float) -> void:
	_low = minf(low, high)
	_high = maxf(low, high)
	_half_m = effects.sweep_band * size_m * 0.5


## The band's centre now, in metres up the lines' Y axis.
func centre() -> float:
	return centre_at(maxf(_elapsed, 0.0), effects.sweep_seconds, _low, _high, _half_m)


## The brightness the band adds now at `height` metres up the lines.
func boost_at(height: float) -> float:
	if not sweeping():
		return 0.0
	return boost(height, centre(), _half_m, strength())


## The band starts wholly below `low` and ends wholly above `high`, so its
## first and last frames add nothing to any line between them.
static func centre_at(elapsed_s: float, seconds: float, low: float, high: float, half: float) -> float:
	return lerpf(low - half, high + half, clampf(elapsed_s / maxf(seconds, 0.001), 0.0, 1.0))


## What the shader adds at `height` with the band at `at`: a smooth bump of
## peak `peak` and half width `half`, 0 outside it and never below 0.
static func boost(height: float, at: float, half: float, peak: float) -> float:
	var distance: float = absf(height - at) / maxf(half, 0.0001)
	if distance >= 1.0:
		return 0.0
	return maxf(peak, 0.0) * (0.5 + 0.5 * cos(PI * distance))


## One frame on the map's `lines` with the map `open` or not: fits the band to
## the drawn lines, runs it by `delta` and lays it over them, or takes it off.
func apply(lines: MeshInstance3D, open: bool, delta: float, look: Dictionary) -> void:
	var bounds: AABB = lines.mesh.get_aabb() if lines.mesh != null else AABB()
	fit(bounds.position.y, bounds.end.y, float(look["size_m"]))
	advance(open, delta)
	lines.material_overlay = overlay(look)


## The lines' overlay material for this frame in `look`'s line colour, or
## null while no sweep plays, which leaves today's map.
func overlay(look: Dictionary) -> ShaderMaterial:
	if not sweeping():
		return null
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = load(SHADER_PATH) as Shader
	_material.set_shader_parameter("tint", look["line_color"])
	_material.set_shader_parameter("strength", strength())
	_material.set_shader_parameter("centre", centre())
	_material.set_shader_parameter("half_band", _half_m)
	return _material
