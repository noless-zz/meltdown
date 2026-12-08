class_name DigMotion
extends RefCounted

## When and how the carrier's dig between levels moves (#1959, RUN-1, RUN-3,
## CRW-2, CMF-3, CMF-8). It answers numbers only, so the timing is tested
## without a view; `DigScene` shows them.
##
## The scene plays for at least `min_seconds` and otherwise until the next
## level's load is done (`done`). The rock beyond the hangar's open port
## streams upward at `rock_speed_mps` the whole time, so the carrier reads as
## boring down and a long wait never shows a frozen picture. The depth readout
## counts from the level just escaped to the next one over `arrive_seconds`.
## On presets 2 to 4 the hangar also judders gently as the drill bites
## (`judder_m` at `judder_hz`); on a still preset (CMF-3, preset 1) the hangar
## holds still around the pilot and only the rock moves. Nothing here turns:
## the judder is a small vertical offset of the scene, never of the camera.

var min_seconds: float = 2.5
var arrive_seconds: float = 2.0
var rock_speed_mps: float = 1.5
var rock_spacing_m: float = 1.2
var judder_m: float = 0.01
var judder_hz: float = 3.0
## True on a still preset: the hangar does not judder.
var still: bool = true
## Seconds since `start`.
var elapsed: float = 0.0
var playing: bool = false
## The depth of the level escaped, and of the level the dig goes down to.
var from_depth: int = 1
var to_depth: int = 2


## Reads the times from the dig scene's look (`DigScene.load_file`).
func _init(look: Dictionary = {}) -> void:
	min_seconds = float(look.get("min_seconds", min_seconds))
	arrive_seconds = float(look.get("arrive_seconds", arrive_seconds))
	rock_speed_mps = float(look.get("rock_speed_mps", rock_speed_mps))
	rock_spacing_m = float(look.get("rock_spacing_m", rock_spacing_m))
	judder_m = float(look.get("judder_m", judder_m))
	judder_hz = float(look.get("judder_hz", judder_hz))


func start(p_still: bool, p_from_depth: int, p_to_depth: int) -> void:
	still = p_still
	from_depth = p_from_depth
	to_depth = p_to_depth
	elapsed = 0.0
	playing = true


func advance(seconds: float) -> void:
	if playing:
		elapsed += maxf(seconds, 0.0)


func stop() -> void:
	playing = false


## True once the scene may end: it has played `min_seconds` and the next
## level is no longer `loading`. Not playing counts as done.
func done(loading: bool) -> bool:
	return not playing or (elapsed >= min_seconds and not loading)


## How far the rock has risen past the port this frame, 0 up to `rock_spacing_m`:
## the strips repeat every spacing, so it wraps without a jump.
func rock_offset() -> float:
	if rock_spacing_m <= 0.0:
		return 0.0
	return fposmod(elapsed * rock_speed_mps, rock_spacing_m)


## The hangar's vertical judder in metres this frame; always 0 on a still preset.
func judder() -> float:
	if still or judder_hz <= 0.0:
		return 0.0
	return judder_m * sin(TAU * judder_hz * elapsed)


## How far the dig has come, 0 at the start to 1 on arrival.
func progress() -> float:
	if arrive_seconds <= 0.0:
		return 1.0
	return clampf(elapsed / arrive_seconds, 0.0, 1.0)


## The depth the readout shows: the level escaped until the dig arrives, then the next.
func depth_shown() -> int:
	return to_depth if progress() >= 1.0 else from_depth
