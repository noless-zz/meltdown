class_name HubHop
extends RefCounted

## The pilot's hops between the home base's stations (#1772, part 5 of #1757;
## CMF-3, CMF-8, ARC-3, MP-2). The station the stick chooses is the place the
## pilot goes to: the room fades out to the launch fade's colour over its
## `fade_out_seconds`, the view is put at the new place's spot only on the
## frame the cover is full, and the room fades in over `fade_in_seconds`. The
## view never moves smoothly and never turns smoothly: each place is a fixed
## eye (`HubPlaces.eye`), so the change is one cut under a full cover.
##
##     STILL -> OUT -> (put at the place) IN -> STILL
##
## A choice made during a hop is where the next hop goes once this one is in.
## The hop moves the room around the rig; it writes no simulation, profile or
## fitting state and changes nothing the stations do.
##
## On presets 2 to 4 the pilot also walks (#1774, `walk`): while he does, the
## eye is the walk's, a hop's cut stands the walk at the new place, and
## walking up to a station's spot chooses it with no hop (`settle`).

enum Phase { STILL, OUT, IN }

var places: HubPlaces
var phase: Phase = Phase.STILL
## The place the view is at, and the one it is going to; indices into `places.places`.
var at: int = 0
var target: int = 0
## The free walk (#1774); null when its file was rejected. `walking` says
## whether the eye follows it this frame.
var walk: BaseWalk = null
var walking: bool = false

var _out_seconds: float
var _in_seconds: float
var _elapsed: float = 0.0


func _init(p_places: HubPlaces, fade: LaunchFade = LaunchFade.load_file()) -> void:
	places = p_places
	_out_seconds = fade.fade_out_seconds
	_in_seconds = fade.fade_in_seconds


## Stands `room`'s stations at their places and returns their hops; null,
## with a logged line and the stations left at the seat, when the places file
## is rejected.
static func for_room(room: HubRoom) -> HubHop:
	var read: HubPlaces = HubPlaces.load_for(room.spec)
	if read.error != "":
		print("[meltdown xr] the stations stay at the seat: %s" % read.error)
		return null
	read.place_stations(room)
	var hops: HubHop = HubHop.new(read)
	hops.walk = BaseWalk.for_room(room.spec, read)
	return hops


## Stands the view at station `id`'s place at once, for use only under
## another full cover (the arrival fade): nothing is hopping afterwards.
func open_at(id: String) -> void:
	at = maxi(places.index_of(id), 0)
	target = at
	phase = Phase.STILL
	_elapsed = 0.0
	if walk != null:
		walk.stand_at(places.eye(at))


## Chooses station `id`'s place without a hop: the pilot walked up to it, so
## the view stays where the walk has it. Unknown ids are ignored.
func settle(id: String) -> void:
	var index: int = places.index_of(id)
	if index >= 0 and phase == Phase.STILL:
		at = index
		target = index


## Puts the stations in hop order, then the view at the highlighted one's place.
func open(stations: HubStations) -> void:
	var ordered: Array[String] = []
	for id: String in places.order():
		if stations.ids.has(id):
			ordered.append(id)
	if ordered.size() == stations.ids.size():
		stations.ids = ordered
	open_at(stations.highlighted_id())


## Asks for the place of station `id`; unknown ids are ignored.
func go_to(id: String) -> void:
	var index: int = places.index_of(id)
	if index >= 0:
		target = index


## Runs the hop `seconds` on and returns the cover over the room, 0..1.
func advance(seconds: float) -> float:
	if phase == Phase.STILL:
		if target == at:
			return 0.0
		phase = Phase.OUT
		_elapsed = 0.0
	_elapsed += seconds
	if phase == Phase.OUT and _elapsed >= _out_seconds:
		at = target  # The cut, under the full cover.
		if walk != null:
			walk.stand_at(places.eye(at))
		phase = Phase.IN
		_elapsed = 0.0
	elif phase == Phase.IN and _elapsed >= _in_seconds:
		phase = Phase.STILL
		_elapsed = 0.0
	return cover()


## Follows the station `stations` would use, and runs the hop `seconds` on;
## returns the cover over the room.
func follow(stations: HubStations, seconds: float) -> float:
	go_to(stations.highlighted_id())
	return advance(seconds)


## The cover over the room this frame, 0..1: full on the frame the view moves.
func cover() -> float:
	match phase:
		Phase.OUT:
			return clampf(_elapsed / _out_seconds, 0.0, 1.0)
		Phase.IN:
			return 1.0 - clampf(_elapsed / _in_seconds, 0.0, 1.0)
	return 0.0


func hopping() -> bool:
	return phase != Phase.STILL or target != at


## The pilot's eye in room space now: the walk's while walking, else the place's.
func eye() -> Transform3D:
	return walk.eye() if walking and walk != null else places.eye(at)


## The room's transform under the rig that puts the pilot's eye, at `head_point`, at the place.
func room_at(head_point: Transform3D) -> Transform3D:
	return head_point * eye().affine_inverse()


## Hangs `room` so the pilot's eye, at `head_point`, is at `hops`' place and
## tells the room where that is; without hops, the seat is at `head_point`.
static func hang(hops: HubHop, room: HubRoom, head_point: Transform3D) -> void:
	room.pilot_eye = hops.eye() if hops != null else Transform3D.IDENTITY
	room.transform = head_point * room.pilot_eye.affine_inverse()
