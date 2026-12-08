class_name MapShimmer
extends RefCounted

## The held map's shimmer (#1998, part 3 of #614; MAP-1, GFX-6): while the map
## is open its lines' brightness drifts slightly and slowly below today's, so
## the hologram reads as projected light rather than printed wire. It only ever
## dims, by at most `shimmer_depth` of the lines' brightness, and its fastest
## part is `shimmer_hz` (2 Hz at most), never the 3 to 30 Hz band that
## flashing-light guidance warns about (CMF-1, CMF-8). It starts at today's
## brightness on every open, so opening is never a jump.
##
## Only the outline mesh (explored, drawing-in and revealed lines) shimmers. The
## route and blocked-passage marks are `MapOverlays`, never touched here, so
## they stay steady (MAP-2). Off for the preset in `MapEffects` (presets 1 and
## 2 by default) writes today's values back every frame. It moves nothing and
## reads no simulation state (ARC-3, MP-2); the preset is a plain number.

## Weight of the main wave at `shimmer_hz`; the rest is a slower wave at
## `SLOW_RATIO` of it, so the drift never repeats in a beat the eye can follow.
## Both waves sit at or below `shimmer_hz`.
const MAIN_WEIGHT: float = 0.6
const SLOW_RATIO: float = 0.618

var effects: MapEffects = null

var _preset: int = ComfortPresetFiles.START_NUMBER
## Seconds since the map opened; 0 while it is closed.
var _elapsed: float = 0.0
var _was_open: bool = false


func _init(p_effects: MapEffects = null) -> void:
	effects = p_effects if p_effects != null else MapEffects.load_file()


func set_preset(number: int) -> void:
	_preset = number


func preset() -> int:
	return _preset


## How far the lines may dip on the current preset; 0 when the shimmer is off there.
func depth() -> float:
	return effects.shimmer_depth_for(_preset)


func elapsed() -> float:
	return _elapsed


## One frame of `delta` seconds with the map `open` or not. An open after a
## closed frame starts again from today's brightness.
func advance(open: bool, delta: float) -> void:
	if open and _was_open:
		_elapsed += maxf(delta, 0.0)
	else:
		_elapsed = 0.0
	_was_open = open


## The lines' brightness now as a fraction of today's: 1 when off or closed.
func factor() -> float:
	if not _was_open:
		return 1.0
	return factor_at(_elapsed, depth(), effects.shimmer_hz)


## Brightness at `t` seconds after the open, as a fraction of today's, for a
## shimmer of `depth_fraction` at `hz`: within 1 - depth_fraction..1, and 1 at t = 0.
static func factor_at(t: float, depth_fraction: float, hz: float) -> float:
	var wave: float = MAIN_WEIGHT * cos(TAU * hz * t) + (1.0 - MAIN_WEIGHT) * cos(TAU * hz * SLOW_RATIO * t)
	return 1.0 - maxf(depth_fraction, 0.0) * 0.5 * (1.0 - wave)


## The bound on how fast `factor_at` can change, per second: a single wave of
## `depth_fraction` from peak to trough at `hz`. The shimmer stays below it.
static func max_rate(depth_fraction: float, hz: float) -> float:
	return maxf(depth_fraction, 0.0) * PI * hz


## One frame on the map's `lines` with the map `open` or not: runs the shimmer
## by `delta` and sets each line surface's brightness to today's in `look`
## times `factor`.
func apply(lines: MeshInstance3D, open: bool, delta: float, look: Dictionary) -> void:
	advance(open, delta)
	var mesh: ArrayMesh = lines.mesh as ArrayMesh
	if mesh == null:
		return
	var now: float = factor()
	for index: int in mesh.get_surface_count():
		var material: StandardMaterial3D = mesh.surface_get_material(index) as StandardMaterial3D
		if material == null:
			continue
		if mesh.surface_get_name(index) == MapShapes.REVEALED_SURFACE:
			material.albedo_color.a = float(look["unexplored_alpha"]) * now
		else:
			material.emission_energy_multiplier = float(look["line_energy"]) * now
