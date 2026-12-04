class_name BaseWalk
extends RefCounted

## Free movement at the home base on presets 2 to 4 (#1774, part 7 of #1757;
## CMF-8, CMF-1, CMF-6, ARC-3, MP-2). The owner asked to move "with simular
## movement like in mine simulation just not 6 degrees": the walk stick moves
## the pilot across the floor relative to the way he faces, as the left stick
## strafes and thrusts the ship, and the turn stick turns him as the preset
## turns the ship (snap by its angle, or smooth under its cap). He stays
## upright and at the seat's eye height: nothing here pitches, rolls, rises or
## sinks. `BaseWalkFloor` keeps him on the floor and out of walls and props.
##
## Preset 1 never walks (`allowed`): it hops from station to station under a
## fade (`HubHop`, CMF-3). The pilot's eye in room space is all this changes;
## the hop hangs the room around the rig by it. No simulation, profile or
## fitting state is read or written, and the speeds are the same on every
## preset (CMF-6): only the turn and the vignette are the preset's.

## The comfort preset that hops instead of walking (CMF-8).
const HOP_ONLY_PRESET: int = 1

var settings: BaseWalkSettings
var floor_: BaseWalkFloor
var places: HubPlaces
## The pilot's place in plan (x, z) and the way he faces (0 is the seat's
## straight ahead, -z; positive turns left, as `HubPlaces.facing_deg`).
var position: Vector2 = Vector2.ZERO
var facing_deg: float = 0.0
## The view's motion over the last `step`, for the vignette: turn in radians
## per second (none for a snap, which is shown at once) and speed in m/s.
var turn_rate: float = 0.0
var speed: float = 0.0
var _snap_armed: bool = true


func _init(spec: HubRoomSpec, p_places: HubPlaces, p_settings: BaseWalkSettings) -> void:
	settings = p_settings
	places = p_places
	floor_ = BaseWalkFloor.new(spec, places, settings)


## The walk for `spec` and `p_places` with the settings at `path`; null, with
## a logged line, when the file is rejected, and the base keeps to hops.
static func for_room(spec: HubRoomSpec, p_places: HubPlaces, path: String = BaseWalkSettings.DEFAULT_FILE) -> BaseWalk:
	var read: BaseWalkSettings = BaseWalkSettings.load_file(path)
	if read.error != "":
		print("[meltdown xr] the base keeps to hops: %s" % read.error)
		return null
	return BaseWalk.new(spec, p_places, read)


## True when comfort preset `number` moves freely at the base (CMF-8).
static func allowed(number: int) -> bool:
	return number != HOP_ONLY_PRESET


## Stands the pilot at `eye` (a place's eye, or the seat) at once; used only
## under a full cover or where the view already is.
func stand_at(eye: Transform3D) -> void:
	position = Vector2(eye.origin.x, eye.origin.z)
	facing_deg = rad_to_deg(eye.basis.get_euler().y)
	rest()


## No motion this frame: the vignette sees none, and the snap re-arms.
func rest() -> void:
	turn_rate = 0.0
	speed = 0.0
	_snap_armed = true


## The pilot's eye in room space: on the floor plan at the seat's eye height, upright.
func eye() -> Transform3D:
	return Transform3D(Basis(Vector3.UP, deg_to_rad(facing_deg)), Vector3(position.x, 0.0, position.y))


## One frame of `seconds`: `move` is the walk stick (x right, y ahead, each
## -1..1) and `turn` the turn stick (+ turns right), both as the layout maps
## them; `preset` turns. Moves as far as the floor allows.
func step(preset: ComfortPreset, move: Vector2, turn: float, seconds: float) -> void:
	_turn(preset, turn, seconds)
	var push: Vector2 = move.limit_length(1.0) * settings.walk_speed * maxf(seconds, 0.0)
	# Ahead is -z when facing 0; a positive facing turns ahead towards -x.
	var ahead: Vector2 = Vector2(-sin(deg_to_rad(facing_deg)), -cos(deg_to_rad(facing_deg)))
	var right: Vector2 = Vector2(-ahead.y, ahead.x)
	var from: Vector2 = position
	position = floor_.slide(position, position + right * push.x + ahead * push.y)
	speed = from.distance_to(position) / seconds if seconds > 0.0 else 0.0


## The station whose spot is nearest the pilot within `settings.near_station`, or "".
func near_station() -> String:
	var best: String = ""
	var best_m: float = settings.near_station
	for place: Dictionary in places.places:
		var distance: float = position.distance_to(place["spot"])
		if distance <= best_m:
			best = place["station"]
			best_m = distance
	return best


func _turn(preset: ComfortPreset, turn: float, seconds: float) -> void:
	turn_rate = 0.0
	if preset == null:
		return
	if preset.yaw_mode == ComfortPreset.YawMode.SNAP:
		if absf(turn) <= settings.snap_release:
			_snap_armed = true
		elif _snap_armed and absf(turn) >= settings.snap_press:
			_snap_armed = false
			_face(facing_deg - signf(turn) * preset.snap_angle_deg)
		return
	var rate: float = preset.yaw_rate_cap_deg_per_s
	if rate <= ComfortPreset.NO_LIMIT:
		rate = settings.smooth_turn_deg_per_s
	var turned: float = clampf(turn, -1.0, 1.0) * rate
	_face(facing_deg - turned * maxf(seconds, 0.0))
	turn_rate = deg_to_rad(absf(turned))


func _face(degrees: float) -> void:
	facing_deg = wrapf(degrees, -180.0, 180.0)
