class_name AccelVignette
extends RefCounted

## The comfort table's "Acceleration feel: Softened" row on presets 1 and 2
## (CMF-1, #1607, the owner's choice A): when the ship's speed changes fast (a
## boost, a hard stop, a hit that shoves it), the edge of view closes in, more
## for a sharper change, and opens again as the speed settles. It adds to the
## rotation and motion vignette (`ComfortVignette`); `VignetteWiring` shows the
## two together.
##
## It runs only where the preset's `acceleration_softening` is true, so presets
## 3 and 4 never show it (CMF-2), and only while the menu's switch is on. The
## menu's slider sets `strongest`. View only: it reads two copies of the ship's
## velocity and writes nothing but its own numbers, so the ship flies the same
## and a replay ends on the same hash at any setting (CMF-6, ARC-3). The
## thresholds and times are data in `vignette_feel.json` (ARC-4).

## The slider's steps: its lowest and highest strongest closing and the step
## between them. The lowest is above 0, as switching off is the switch's job.
const LOWEST: float = 0.1
const HIGHEST: float = 1.0
const STEP: float = 0.1
## The share of `strongest` at or above which the vignette counts as closed,
## and the strength below which it counts as open again, for `closings`.
const CLOSED_SHARE: float = 0.5
const OPEN_FLOOR: float = 0.01

## The menu's switch: off shows nothing whatever the preset says.
var enabled: bool = true
## The menu's slider: the strongest closing, `LOWEST`..`HIGHEST`.
var strongest: float = snap_strength(VignetteFeel.load_file().accel_strongest)
## The strength this effect asked for this frame, and the strength it shows, 0..1.
var target: float = 0.0
var shown: float = 0.0
## Each time the vignette closed in the session flown now: the tick it closed
## and the tick it opened again, -1 while it is still closed. For the
## `accel_vignette` acceptance check; a new session starts the list again.
var closings: Array[Vector2i] = []
## The strongest it showed in the session flown now, and on which tick.
var peak: float = 0.0
var peak_tick: int = -1
var _session_id: int = 0


## Whether `preset` offers the speed-change vignette: presets 1 and 2, and a
## custom preset whose acceleration feel is softened.
static func allowed(preset: ComfortPreset) -> bool:
	return preset != null and preset.acceleration_softening


## `value` on the slider's nearest step, within its range.
static func snap_strength(value: float) -> float:
	return clampf(snappedf(value, STEP), LOWEST, HIGHEST)


## How fast the ship's velocity changed over the tick between `previous` and
## `current`, metres per second squared: a change of direction counts as well
## as a change of speed, as a shove sideways is felt like a stop.
static func change_rate(previous: ShipState, current: ShipState) -> float:
	if previous == null or current == null:
		return 0.0
	return (current.velocity - previous.velocity).length() / ShipState.TICK_DT


## The strength asked for at a velocity change of `rate` with the slider at
## `p_strongest`: 0 below `feel`'s start, `p_strongest` at its full, linear between.
static func ask(feel: VignetteFeel, rate: float, p_strongest: float) -> float:
	return ComfortVignette.ramp(rate, feel.accel_start_m_per_s2, feel.accel_full_m_per_s2) \
		* clampf(p_strongest, 0.0, 1.0)


## Moves the shown strength on by `delta` seconds and returns it. Off (not
## allowed by `preset`, or switched off) drops it to 0 at once; paused it
## opens again.
func advance(preset: ComfortPreset, feel: VignetteFeel, rate: float, paused: bool, delta: float) -> float:
	if not enabled or not allowed(preset) or feel == null:
		target = 0.0
		shown = 0.0
		return shown
	target = 0.0 if paused else ask(feel, rate, strongest)
	if delta > 0.0:
		var seconds: float = feel.accel_close_seconds if target > shown else feel.accel_open_seconds
		shown = clampf(lerpf(shown, target, 1.0 - exp(-delta / seconds)), 0.0, 1.0)
	return shown


## Notes what was shown on `tick` of the session `session_id` (an instance
## id), for `closings` and `peak`.
func note(session_id: int, tick: int) -> void:
	if session_id != _session_id:
		_session_id = session_id
		closings.clear()
		peak = 0.0
		peak_tick = -1
	if shown > peak:
		peak = shown
		peak_tick = tick
	var open: bool = closings.is_empty() or closings[-1].y != -1
	if open and shown >= strongest * CLOSED_SHARE and shown > OPEN_FLOOR:
		closings.append(Vector2i(tick, -1))
	elif not open and shown < OPEN_FLOOR:
		closings[-1] = Vector2i(closings[-1].x, tick)
