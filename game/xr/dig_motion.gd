class_name DigMotion
extends RefCounted

## When and how the carrier's dig between levels moves (#1959, RUN-1, RUN-3,
## CRW-2, CMF-3, CMF-8). It answers numbers only, so the timing is tested
## without a view; `DigScene` shows them.
##
## The scene plays for at least `min_seconds` and otherwise until the next
## level's load is done (`done`). The rock beyond the hangar's open port
## streams upward at `rock_speed_mps` while the carrier bores down. The depth
## readout counts from the level just escaped to the next one over
## `arrive_seconds`, and the gauge fills with it. Once it is full the dig is
## over, so the rock eases to a stop over `stop_seconds` and stays stopped
## (#2542: the owner saw the gauge fill and the rock stream on, which did not
## read as a dig that finishes). A load still running then holds the scene
## still with an "Arriving" sign (`arriving`) rather than streaming rock.
## On presets 2 to 4 the hangar also judders gently as the drill bites
## (`judder_m` at `judder_hz`), fading with the rock's speed; on a still preset
## (CMF-3, preset 1) the hangar holds still around the pilot and only the rock
## moves. Nothing here turns: the judder is a small vertical offset of the
## scene, never of the camera.

var min_seconds: float = 2.5
var arrive_seconds: float = 2.0
## How long the rock takes to ease from full speed to a stop once the gauge is full.
var stop_seconds: float = 0.5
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
	stop_seconds = float(look.get("stop_seconds", stop_seconds))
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


## True once the scene may end: it has played `min_seconds`, the rock has
## stopped, and the next level is no longer `loading`. Not playing counts as done.
func done(loading: bool) -> bool:
	return not playing or (elapsed >= maxf(min_seconds, stop_end()) and not loading)


## Seconds from the start at which the rock has stopped: the gauge fills, then it eases.
func stop_end() -> float:
	return arrive_seconds + maxf(stop_seconds, 0.0)


## The share of full speed the rock moves at this frame: 1 until the gauge is
## full, then easing out to 0 over `stop_seconds`, and 0 from then on.
func speed_share() -> float:
	var past: float = elapsed - arrive_seconds
	if past <= 0.0:
		return 1.0
	if stop_seconds <= 0.0 or past >= stop_seconds:
		return 0.0
	var left: float = 1.0 - past / stop_seconds
	return left * left


## The rock's speed in metres a second this frame.
func speed() -> float:
	return rock_speed_mps * speed_share()


## True when the rock has stopped but the next level is still `loading`: the
## scene holds still and shows its "Arriving" sign.
func arriving(loading: bool) -> bool:
	return playing and loading and elapsed >= stop_end()


## How far the rock has risen in all, in metres: full speed up to the gauge
## filling, then the integral of the easing (the share is (1 - u)^2, so the
## distance over the stop is stop_seconds * (1 - (1 - u)^3) / 3), then no more.
func rock_travel() -> float:
	var full: float = minf(elapsed, arrive_seconds)
	var eased: float = 0.0
	if stop_seconds > 0.0 and elapsed > arrive_seconds:
		var u: float = minf((elapsed - arrive_seconds) / stop_seconds, 1.0)
		eased = stop_seconds * (1.0 - pow(1.0 - u, 3.0)) / 3.0
	return rock_speed_mps * (full + eased)


## How far the rock has risen past the port this frame, 0 up to `rock_spacing_m`:
## the strips repeat every spacing, so it wraps without a jump.
func rock_offset() -> float:
	if rock_spacing_m <= 0.0:
		return 0.0
	return fposmod(rock_travel(), rock_spacing_m)


## The hangar's vertical judder in metres this frame; always 0 on a still
## preset, and fading with the rock so the drill falls quiet as it stops.
func judder() -> float:
	if still or judder_hz <= 0.0:
		return 0.0
	return judder_m * speed_share() * sin(TAU * judder_hz * elapsed)


## How far the dig has come, 0 at the start to 1 on arrival.
func progress() -> float:
	if arrive_seconds <= 0.0:
		return 1.0
	return clampf(elapsed / arrive_seconds, 0.0, 1.0)


## The depth the readout shows: the level escaped until the dig arrives, then the next.
func depth_shown() -> int:
	return to_depth if progress() >= 1.0 else from_depth
