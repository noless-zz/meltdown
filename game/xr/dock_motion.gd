class_name DockMotion
extends RefCounted

## When and how the docking scene moves while the home base is made ready on
## arrival (#1826, CMF-3, CMF-8, CRW-2, PRF-7). It answers numbers only, so
## the timing is tested without a view; `DockScene` shows them.
##
## The scene plays for at least `min_seconds` and otherwise until the
## stations' opening walk is done (`done`). On presets 2 to 4 the dock comes
## `flight_m` closer over `flight_seconds`, which the pilot sees as a flight
## into it; on a still preset (CMF-3, preset 1) it stays where it docks, so
## nothing glides or turns. Either way the clamps close over the flight's
## last `clamp_seconds`, then everything holds its last pose. The guide lights
## keep running ahead for as long as it plays, so a long wait never shows a
## frozen picture.

var min_seconds: float = 2.0
var flight_seconds: float = 4.0
var flight_m: float = 12.0
var clamp_seconds: float = 0.8
var light_count: int = 8
var light_runs_per_second: float = 1.2
## True on a still preset: no flight.
var still: bool = true
## Seconds since `start`.
var elapsed: float = 0.0
var playing: bool = false


## Reads the times from the dock scene's look (`DockScene.load_file`).
func _init(look: Dictionary = {}) -> void:
	min_seconds = float(look.get("min_seconds", min_seconds))
	flight_seconds = float(look.get("flight_seconds", flight_seconds))
	flight_m = float(look.get("flight_m", flight_m))
	clamp_seconds = float(look.get("clamp_seconds", clamp_seconds))
	light_count = int(look.get("light_count", light_count))
	light_runs_per_second = float(look.get("light_runs_per_second", light_runs_per_second))


func start(p_still: bool) -> void:
	still = p_still
	elapsed = 0.0
	playing = true


func advance(seconds: float) -> void:
	if playing:
		elapsed += maxf(seconds, 0.0)


func stop() -> void:
	playing = false


## True once the scene may end: it has played `min_seconds` and the base is
## no longer `walking` (its pictures are built). Not playing counts as done.
func done(walking: bool) -> bool:
	return not playing or (elapsed >= min_seconds and not walking)


## How far, in metres, the dock still lies beyond where it docks: `flight_m`
## at the start, 0 once the flight is over, and always 0 on a still preset.
func travel() -> float:
	if still or flight_seconds <= 0.0:
		return 0.0
	return flight_m * (1.0 - smoothstep(0.0, 1.0, clampf(elapsed / flight_seconds, 0.0, 1.0)))


## How far the clamps have closed, 0 open to 1 shut, over the flight's last `clamp_seconds`.
func clamps() -> float:
	var from: float = maxf(flight_seconds - clamp_seconds, 0.0)
	if elapsed >= flight_seconds:
		return 1.0
	return smoothstep(from, flight_seconds, elapsed)


## How far the ship has settled on the cradle, 0 to 1 (#2545): with the
## clamps on presets 2 to 4; a still preset (CMF-3) shows it settled from the
## start, so nothing under the pilot rises.
func settle() -> float:
	return 1.0 if still else clamps()


## How far the bay doors ahead have opened, 0 to 1, for the room's `cover`
## (1 full, 0 clear): they open as the room fades in, so the base appears
## through them (#2545).
static func door(cover: float) -> float:
	return 1.0 - clampf(cover, 0.0, 1.0)


## Guide light `index`'s brightness, 0..1: a pulse runs from the nearest light
## to the dock, again and again.
func light(index: int) -> float:
	if light_count <= 0:
		return 0.0
	var head: float = fposmod(elapsed * light_runs_per_second, 1.0)
	var behind: float = fposmod(head - float(index) / float(light_count), 1.0)
	return pow(1.0 - behind, 3.0)


## Every light's brightness this frame, nearest first.
func lights() -> PackedFloat32Array:
	var shown: PackedFloat32Array = PackedFloat32Array()
	for i: int in light_count:
		shown.append(light(i))
	return shown
