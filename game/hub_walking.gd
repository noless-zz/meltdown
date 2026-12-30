class_name HubWalking
extends RefCounted

## Joins the controls and the active comfort preset to the free walk at the
## home base (#1774, part 7 of #1757; CMF-8, PLT-5, ARC-3, MP-2). Beside
## `hub_wiring.gd` because it reads `ComfortWiring`, which sits beside
## `main.gd`; the walk itself is `BaseWalk` in `xr/`.
##
## On presets 2 to 4, while no station is in use and no hop or launch is under
## way, the frame's stick values go through the player's own layout
## (`ThumbstickMapping`: remaps and left-handed mode included, PLT-5): the
## layout's `strafe` and `forward` walk, its `yaw` turns. So the left stick
## walks and the right stick turns, as they fly the ship. The turn stick is
## also the aiming hand's, which steps between stations left and right on
## preset 1; while walking its left and right turn instead and never step
## (`mask`), so a turn cannot hop. Pointing the aim at a station chooses it
## without a hop; only taking it into use brings the pilot to its place
## (`HubHop.follow`, #1862). Walking up to a station's spot chooses it, as a hop does.
## While a station is in use the walk stick steps him towards and away from
## its screens and nothing else (`HubHop.step_in_use`, #2232); the station
## stays in use. Preset 1 keeps the hops alone. Nothing here writes simulation, profile or
## fitting state; only the pilot's eye in the room moves.

var comfort: ComfortWiring = null
var mapping: ThumbstickMapping = null
var _values: Dictionary = {}
## The station whose spot the pilot stood by last frame: only stepping up to a
## new one chooses it, so a station chosen by pointing is not undone by
## standing still by another.
var _near: String = ""


func _init(p_comfort: ComfortWiring = null, p_mapping: ThumbstickMapping = null) -> void:
	comfort = p_comfort
	mapping = p_mapping


## Keeps the frame's sampled `values` for `step`.
func take(values: Dictionary) -> void:
	_values = values


## True while the active preset walks freely at a base whose walk was read.
func free_for(hop: HubHop) -> bool:
	return comfort != null and mapping != null and hop != null and hop.walk != null \
			and BaseWalk.allowed(comfort.number)


## The active comfort preset's number, 1 (the still one) without comfort;
## the docking scene on arrival flies only on presets 2 to 4 (#1826, CMF-3).
func preset() -> int:
	return comfort.number if comfort != null else 1


## The stations' `actions` with the turn stick's left and right taken away
## while the pilot may walk and chooses a station, so a turn never steps one.
func mask(actions: Dictionary, hop: HubHop, stations: HubStations) -> Dictionary:
	if stations == null or stations.in_use != "" or not free_for(hop):
		return actions
	actions[DevMenuModel.LEFT] = false
	actions[DevMenuModel.RIGHT] = false
	var stick: Vector2 = actions.get(HubStickRepeat.STICK_KEY, Vector2.ZERO)
	actions[HubStickRepeat.STICK_KEY] = Vector2(0.0, stick.y)
	return actions


## One frame of `seconds`, before the hop follows the stations: walks and
## turns the pilot when he may, and chooses the station he walks up to.
## `still` holds him (paused, or leaving the base).
func step(hop: HubHop, stations: HubStations, seconds: float, still: bool) -> void:
	if hop == null:
		return
	hop.walking = free_for(hop)
	if stations != null and stations.offer_stand(null if hop.walking else hop.places.stand):  # The walk goes there by itself (#3004).
		stations.redraw()
	if not hop.walking:
		return
	if still or stations == null or hop.hopping():
		hop.walk.rest()
		return
	var input: ShipInput = mapping.map_controls(_values.get("left_stick", Vector2.ZERO),
		_values.get("right_stick", Vector2.ZERO), 0.0, 0.0, 0.0, 0.0)
	var move: Vector2 = Vector2(input.thrust().x, -input.thrust().z)
	if stations.in_use != "":
		# Only the walk's ahead and back: the turn stick steps the station's rows (#2232).
		if hop.places.index_of(stations.in_use) == hop.at and hop.stands_by(hop.at):
			hop.step_in_use(comfort.preset, move.y, seconds)
		else:
			hop.walk.rest()
		_near = hop.walk.near_station()
		return
	var turn: float = -input.turn().y / ThumbstickMapping.MAX_YAW_RATE
	hop.walk.step(comfort.preset, move, turn, seconds)
	var near: String = hop.walk.near_station()
	if near != _near and stations.ids.has(near) and near != stations.highlighted_id():
		stations.highlighted = stations.ids.find(near)
		hop.settle(near)
		stations.redraw()
	_near = near


## The walk's motion for the vignette: x the turn in rad/s, y the speed in
## m/s; zero while not walking.
func motion(hop: HubHop) -> Vector2:
	if hop == null or not hop.walking or hop.walk == null:
		return Vector2.ZERO
	return Vector2(hop.walk.turn_rate, hop.walk.speed)
