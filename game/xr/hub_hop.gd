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
## eye is the walk's, a hop's cut stands the walk at the new place, walking up
## to a station's spot chooses it with no hop (`settle`), and pointing at a
## station chooses it with no hop either: only taking it into use hops (#1862).
##
## While a station is in use on those presets the pilot steps towards and away
## from its screens (`step_in_use`, #2232) within the walk's `use_reach` of its
## spot, and the station stays in use. Where he stood is kept for that place:
## taking a station into use from within its reach needs no hop, and a hop to
## it stands him where he last chose, not back at the spot.

##
## Coming from another base he stands at the hatch with his back to it (`arrive`,
## #3294). Taking the hatch into use from there turns him to it under a hop's
## full cover, on every preset.

enum Phase { STILL, OUT, IN }

var places: HubPlaces
var phase: Phase = Phase.STILL
## The place the view is at, and the one it is going to: indices into
## `places.places`, or the one after them for the stand (#3004).
var at: int = 0
var target: int = 0
## The free walk (#1774); null when its file was rejected. `walking` says
## whether the eye follows it this frame.
var walk: BaseWalk = null
var walking: bool = false

var _out_seconds: float
var _in_seconds: float
var _elapsed: float = 0.0
## A hop back to the place the view is already at: the pilot walked away from
## it and then took its station into use (`follow`).
var _rejoin: bool = false
## Whether he still stands as he came from another base, his back to the hatch.
var arrived: bool = false
## Where the pilot last stood while using each place's station, from its spot
## in plan (x, z), by place index (#2232).
var kept: Dictionary[int, Vector2] = {}
## The station in use as `follow` last saw it while walking, so only taking a
## station into use can bring the pilot to it, not stepping while he uses it.
var _using: String = ""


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
	if read.stand != null:
		read.stand.hang(room)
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
	_rejoin = false
	_using = ""
	arrived = false
	if walk != null:
		walk.stand_at(places.eye(at))


## Stands the view at the hatch, facing into the base, as `open_at` does.
func arrive() -> void:
	open_at(places.places[places.arrival]["station"])
	arrived = true
	if walk != null:
		walk.stand_at(places.arrival_eye())


## Chooses station `id`'s place without a hop: the pilot walked up to it, so
## the view stays where the walk has it. Unknown ids are ignored.
func settle(id: String) -> void:
	var index: int = places.index_of(id)
	if index >= 0 and phase == Phase.STILL:
		arrived = arrived and index == at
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
		if target == at and not _rejoin:
			return 0.0
		_rejoin = false
		phase = Phase.OUT
		_elapsed = 0.0
	_elapsed += seconds
	if phase == Phase.OUT and _elapsed >= _out_seconds:
		at = target  # The cut, under the full cover.
		arrived = false
		if walk != null:
			walk.stand_at(kept_eye(at))
		phase = Phase.IN
		_elapsed = 0.0
	elif phase == Phase.IN and _elapsed >= _in_seconds:
		phase = Phase.STILL
		_elapsed = 0.0
	return cover()


## Follows the station `stations` would use, or its stand (#3004), and runs the hop `seconds` on;
## returns the cover over the room. While the pilot walks (presets 2 to 4),
## pointing at a station only chooses it and never hops: the walk is the only
## thing that moves his view there (CMF-8; on the headset the resting hand's
## aim swept over the stations and hopped him mid-walk, #1862). Taking a
## station into use still brings him to its place under a full cover, unless
## he already stands within its reach; stepping while he uses it never hops
## (#2232).
##
## The stations' opening walk (`HubStations.opening`) also takes each station
## into use, to draw its pictures under the arrival's cover; that is not the
## pilot, so it never hops him (#2544). Followed, it queued a second-long hop
## per station that was still playing as the room faded in: the pilot saw the
## room and its ship from a station's place, then was hopped away, the "blip"
## between the dock and the seat. Its stations are only noted as seen.
func follow(stations: HubStations, seconds: float) -> float:
	if stations.opening():
		_using = stations.in_use
	elif not walking or walk == null:
		go_to(stations.chosen_id())
		_rejoin = _rejoin or (arrived and stations.in_use != "" and phase == Phase.STILL and target == at)
		_using = ""
	else:
		if stations.in_use != "" and stations.in_use != _using:
			_take_into_use(stations.in_use)
		_using = stations.in_use
	return advance(seconds)


## Brings the walking pilot to station `id` as he takes it into use: no hop
## when he stands within its reach (the place becomes his), else a hop.
func _take_into_use(id: String) -> void:
	var index: int = places.index_of(id)
	if index < 0:
		return
	if phase == Phase.STILL and stands_by(index) and not (arrived and _back_to(index)):
		at = index
		target = index
		return
	go_to(id)
	_rejoin = phase == Phase.STILL and target == at


## Whether the walking pilot has his back to what stands at place `index`.
func _back_to(index: int) -> bool:
	return absf(wrapf(walk.facing_deg - float(places.places[index]["facing_deg"]), -180.0, 180.0)) > 90.0


## True when the walk stands within its `use_reach` of place `index`'s spot.
func stands_by(index: int) -> bool:
	if walk == null or index < 0 or index >= places.places.size():
		return false
	return walk.position.distance_to(places.places[index]["spot"]) <= walk.settings.use_reach + 0.0001


## Where a hop to place `index` stands the walking pilot: its eye, moved to
## where he last stood while using its station.
func kept_eye(index: int) -> Transform3D:
	var eye_at: Transform3D = places.eye(index)
	if kept.has(index):
		eye_at.origin += Vector3(kept[index].x, 0.0, kept[index].y)
	return eye_at


## One frame of `seconds` while the station at the view's place is in use:
## the walk stick's `forward` (-1..1, + ahead) steps the pilot towards or away
## from its screens, never sideways and never turning, as far as the floor
## and the walk's `use_reach` of the spot allow; where he ends is kept.
func step_in_use(preset: ComfortPreset, forward: float, seconds: float) -> void:
	if walk == null:
		return
	var spot: Vector2 = places.places[at]["spot"]
	var from: Vector2 = walk.position
	walk.step(preset, Vector2(0.0, forward), 0.0, seconds)
	var reach: float = walk.settings.use_reach
	if walk.position.distance_to(spot) > reach and walk.position.distance_to(spot) > from.distance_to(spot):
		walk.position = from  # No further out than the reach.
		walk.speed = 0.0
	kept[at] = walk.position - spot


## The cover over the room this frame, 0..1: full on the frame the view moves.
func cover() -> float:
	match phase:
		Phase.OUT:
			return clampf(_elapsed / _out_seconds, 0.0, 1.0)
		Phase.IN:
			return 1.0 - clampf(_elapsed / _in_seconds, 0.0, 1.0)
	return 0.0


func hopping() -> bool:
	return phase != Phase.STILL or target != at or _rejoin


## The pilot's eye in room space now: the walk's while walking, else the place's.
func eye() -> Transform3D:
	if walking and walk != null:
		return walk.eye()
	return places.arrival_eye() if arrived else places.eye(at)


## The room's transform under the rig that puts the pilot's eye, at `head_point`, at the place.
func room_at(head_point: Transform3D) -> Transform3D:
	return head_point * eye().affine_inverse()


## Hangs `room` so the pilot's eye, at `head_point`, is at `hops`' place and
## tells the room where that is; without hops, the seat is at `head_point`.
static func hang(hops: HubHop, room: HubRoom, head_point: Transform3D) -> void:
	room.pilot_eye = hops.eye() if hops != null else Transform3D.IDENTITY
	room.transform = head_point * room.pilot_eye.affine_inverse()
