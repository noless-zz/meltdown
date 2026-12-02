class_name HubPointHold
extends RefCounted

## Keeps the aim's pick on a station's picture steady (#1710, CRW-2, PLT-5).
## The owner, at the Workbench: "the selection with the ray, it's too jittery,
## it's sliding left and right". Two things hold it, both from the station
## template (`xr/hub_station_template.json`, ARC-4), the same on every station:
##
## - The direction used for picking is smoothed over `point_smooth_s` (`look`),
##   so hand tremor is damped; the drawn ray keeps the raw hand. A move wider
##   than `point_follow_deg` is a deliberate one and is followed at once, so
##   smoothing never lags a jump from one slot to another.
## - The slot or node held stays held until another is nearer the aim by
##   `point_margin_deg`, or has stayed the nearest for `point_dwell_s` (`keep`).
##
## Presentation only: it reads no comfort setting (ARC-3) and writes nothing
## but its own state (MP-2). Time reaches it through `advance`.

var smooth_s: float = 0.0
var margin_deg: float = 0.0
var dwell_s: float = 0.0
var follow_deg: float = 0.0
## The slot or node the aim holds, or "" before it has been on one.
var held: String = ""

var _direction: Vector3 = Vector3.ZERO
var _since: float = 0.0
var _step: float = 0.0
## The nearest slot that is not held, and how long it has been the nearest.
var _rival: String = ""
var _rival_s: float = 0.0


func _init(template: Dictionary) -> void:
	smooth_s = float(template.get("point_smooth_s", 0.0))
	margin_deg = float(template.get("point_margin_deg", 0.0))
	dwell_s = float(template.get("point_dwell_s", 0.0))
	follow_deg = float(template.get("point_follow_deg", 0.0))


## Forgets the held slot and the smoothed aim, as on entering a station.
func reset() -> void:
	held = ""
	_direction = Vector3.ZERO
	_since = 0.0
	_step = 0.0
	_rival = ""
	_rival_s = 0.0


func advance(seconds: float) -> void:
	_since += maxf(seconds, 0.0)


## The aim's direction for picking, given the hand's `direction` this frame.
## A look with no time since the last one (a scripted aim, one look in a test)
## has no movement to smooth, so it is taken as it is, as is a look further
## than `follow_deg` from the smoothed aim.
func look(direction: Vector3) -> Vector3:
	_step = _since
	_since = 0.0
	if direction.length() < 0.000001:
		return _direction
	var along: Vector3 = direction.normalized()
	if _direction == Vector3.ZERO or _step <= 0.0 or smooth_s <= 0.0 \
			or rad_to_deg(_direction.angle_to(along)) > follow_deg:
		_direction = along
		return _direction
	var blended: Vector3 = _direction.lerp(along, 1.0 - exp(-_step / smooth_s))
	_direction = blended.normalized() if blended.length() > 0.001 else along
	return _direction


## The slot the aim is on this frame when `nearest` is the nearest one ("" for
## none), keeping the held one as `choice` says, and remembering it.
## `miss_deg` gives a slot's angle off the aim (INF for one not drawn).
func keep(nearest: String, miss_deg: Callable) -> String:
	if nearest == "" or nearest == held:
		_rival = ""
		_rival_s = 0.0
	elif nearest == _rival:
		_rival_s += _step
	else:
		_rival = nearest
		_rival_s = 0.0
	var kept: String = choice(nearest, miss_deg)
	if kept != "" and kept != held:
		held = kept
		_rival = ""
		_rival_s = 0.0
	return kept


## What `keep` would give for `nearest`, without remembering anything: ""
## while the aim is on no slot; else `nearest`, unless the held slot is still
## drawn and `nearest` is neither nearer by the margin nor past the dwell.
func choice(nearest: String, miss_deg: Callable) -> String:
	if nearest == "" or held == "" or nearest == held:
		return nearest
	var held_deg: float = miss_deg.call(held)
	if is_inf(held_deg) or float(miss_deg.call(nearest)) + margin_deg <= held_deg:
		return nearest
	if nearest == _rival and _rival_s >= dwell_s:
		return nearest
	return held
