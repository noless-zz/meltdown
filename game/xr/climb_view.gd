class_name ClimbView
extends RefCounted

## When the climb view opens and where it looks (#1777, part 1 of #1717;
## CMF-1, CMF-3, CMF-6, FLT-1, ARC-3).
##
## On preset 1 the nose is limited to 60 degrees, so in a shaft that goes
## straight up or down the pilot rises or sinks with the lift controls while
## the window shows a wall. The owner chose to keep the limit and add sight
## (option A on #1717): while the up or down control is held, a picture on the
## console (`ClimbViewPanel`) shows what is above or below the ship.
##
## The decision reads the lift of the latest tick the ship flew, not the
## controllers, so a replay opens it exactly as live play does. It reads that
## input and the preset and writes nothing: the ship flies the same whether
## the view is open or not (ARC-3, CMF-6), and nothing here moves or turns the
## pilot's own view (CMF-3).

enum Look { CLOSED, UP, DOWN }

## Share of full lift the ship must fly before the view opens. The default
## layout's buttons give full lift; a stick or a gripped hand at rest within
## its dead zone gives none, and a slight lean should not flash the panel open.
const OPEN_LIFT: float = 0.5
## `ShipInput.thrust_q` is in thousandths.
const THRUST_SCALE: float = 1000.0
## How far from the eye point, along the look, the picture is taken, metres:
## past every cockpit's shell (at most 0.65 m plus its depth), so the picture
## shows the mine, not the inside of the roof or floor.
const CAMERA_OFFSET_M: float = 1.0


## True when `preset` offers the climb view at all.
static func allowed(preset: ComfortPreset) -> bool:
	return preset != null and preset.climb_view


## Where the view looks this frame: `lift` is the flown lift, -1..1, `held`
## is true while the ship is held (a menu, a pause, an end screen), when
## nothing flies and nothing opens.
static func look_for(preset: ComfortPreset, lift: float, held: bool) -> Look:
	if held or not allowed(preset) or absf(lift) < OPEN_LIFT:
		return Look.CLOSED
	return Look.UP if lift > 0.0 else Look.DOWN


## The lift of the latest tick `replay` holds for ship 0, -1..1; 0 before the first tick.
static func flown_lift(replay: Replay) -> float:
	if replay == null or replay.frames.is_empty() or replay.frames.back().is_empty():
		return 0.0
	var input: ShipInput = replay.frames.back()[0] as ShipInput
	return 0.0 if input == null else float(input.thrust_q.y) / THRUST_SCALE


## The picture's camera for `look` from `ship`, the cockpit frame's global
## transform (eye point, ship axes, -Z ahead): straight along the ship's up or
## down, with the nose at the top of the picture so ahead stays ahead.
static func camera_transform(ship: Transform3D, look: Look) -> Transform3D:
	var axes: Basis = ship.basis.orthonormalized()
	var along: Vector3 = axes.y if look == Look.UP else -axes.y
	var basis: Basis = Basis.looking_at(along, -axes.z)
	return Transform3D(basis, ship.origin + along * CAMERA_OFFSET_M)


## The word above the picture for `look`; empty while closed.
static func caption(look: Look) -> String:
	match look:
		Look.UP:
			return "UP"
		Look.DOWN:
			return "DOWN"
	return ""
