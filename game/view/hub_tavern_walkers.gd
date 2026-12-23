class_name HubTavernWalkers
extends RefCounted

## Some of the tavern's standing miners walk from their group to another, stay
## there a while and walk on (#2789; CRW-2, CMF-8, PRF-1, ARC-4, DEV-7). How
## many, how fast and how long is the crowd file's `standing` block.
##
## Who walks and where each goes next is `HubTavernWalkerChoices`' to say. The
## way is found on `HubTavernWalkFloor`; a hall too full to pass between its
## groups keeps its miners where they are.
##
## It runs on ticks of its own clock, drawn in between: the same crew, times and
## pilot give the same walk. A walker never steps nearer to another than
## `apart_m` or to the pilot than `walk_pilot_clear_m`: he waits, then looks for a
## way round, then for another group. One way is looked for in a tick at most.
## Presentation only: the miners' places and looks are read, and
## nothing is written but the crowd's transforms (ARC-3, MP-2).

const TICK_S: float = 1.0 / 30.0
## A long frame moves nobody farther than this many ticks; the clock loses the rest.
const MAX_TICKS: int = 8
## Standing miners put on the walking floor in a tick.
const STAND_PER_TICK: int = 64
## How long a walker stands for someone in his way before he looks for a way round.
const WAIT_TICKS: int = 24
## Places he looks at before he stays another while.
const MAX_TRIES: int = 5
## Who is within this of a walker who looks for a way round is gone round.
const ROUND_M: float = 4.0
## He turns on the spot while he faces farther than this from where he goes.
const FACING_DEG: float = 40.0
## How many points of the way he looks ahead for a straight line, far first.
const AHEAD: Array[int] = [14, 9, 5, 2]

var list: Array[HubTavernWalker] = []
## 1 for each place whose miner has left it since the crew was seated.
var left: PackedByteArray = PackedByteArray()

var _places: Array[Dictionary] = []
var _standing: Dictionary = {}
var _floor: HubTavernWalkFloor = null
var _choices: HubTavernWalkerChoices = null
var _motion: HubTavernMotionSpec = null
var _shown: int = 0
var _chosen: bool = false
var _tick: int = 0
var _since: float = 0.0
## The next miner to put on the floor.
var _to_stand: int = 0
var _pilot: Vector2 = Vector2.INF
## Whether a way was looked for in this tick.
var _looked: bool = false


func _init(places: Array[Dictionary], standing: Dictionary, walk_floor: HubTavernWalkFloor, motion: HubTavernMotionSpec) -> void:
	_places = places
	_standing = standing
	_floor = walk_floor
	_motion = motion
	_choices = HubTavernWalkerChoices.new(places, standing)
	left.resize(places.size())


## The walkers of `crowd`'s `places` in `room`.
static func build(crowd: HubTavernCrowdSpec, room: HubRoomSpec, places: Array[Dictionary]) -> HubTavernWalkers:
	var seats: Array[Vector2] = []
	for place: Dictionary in places:
		if float(place["seat"]) > 0.0:
			seats.append(Vector2(place["position"].x, place["position"].z))
	return HubTavernWalkers.new(places, crowd.standing, HubTavernWalkFloor.new(HubTavernPlaces.standing_rect(crowd, room),
		crowd.standing, HubTavernPlaces.kept_off(crowd, room), seats, HubTavernKeepClear.areas(crowd, room)), crowd.motion)


## A crew of `shown` miners is in the tavern, each at his own place. The same
## number as before walks on from where it was; returns whether it did not.
func start(shown: int) -> bool:
	if shown == _shown:
		return false
	_shown = shown
	_chosen = false
	_tick = 0
	_since = 0.0
	_to_stand = 0
	list.clear()
	left.fill(0)
	return true


## Runs the clock on by `delta` seconds with the pilot at `pilot` in plan.
## Returns whether a miner left his own place for the first time.
func advance(delta: float, pilot: Vector2) -> bool:
	if int(_standing["walkers"]) == 0 or _shown == 0:
		return false
	_pilot = pilot
	_since = minf(_since + delta, TICK_S * float(MAX_TICKS))
	var before: int = left.count(1)
	while _since >= TICK_S:
		_since -= TICK_S
		_step()
	return left.count(1) > before


## How far the drawn moment is from the tick before to the last one, 0 to 1.
func share() -> float:
	return _since / TICK_S


func _step() -> void:
	if not _chosen:
		_chosen = true
		list = _choices.choose(_shown)
		return
	_tick += 1
	_looked = false
	if _to_stand < _shown:
		_stand_some()
	for walker: HubTavernWalker in list:
		walker.was_at = walker.at
		walker.was_yaw = walker.yaw
		if walker.walking:
			_walk(walker)
		else:
			walker.yaw = _turned(walker.yaw, float(_places[walker.spot]["yaw"]))
			if _tick >= walker.due and _to_stand >= _shown and not _looked:
				_set_off(walker)
		walker.step_on(_motion.stride * float(_places[walker.home]["scale"]), TICK_S / _motion.stride_ease)


func _stand_some() -> void:
	if _to_stand == 0:
		_floor.clear()
	var upto: int = mini(_to_stand + STAND_PER_TICK, _shown)
	for i: int in range(_to_stand, upto):
		if float(_places[i]["seat"]) == 0.0 and not list.any(func(walker: HubTavernWalker) -> bool: return walker.home == i):
			_floor.stand(_choices.plan(i))
	_to_stand = upto


## Looks for a group to go to and the way there; he goes when there is one.
func _set_off(walker: HubTavernWalker) -> void:
	_looked = true
	walker.tries += 1
	var spot: int = _choices.pick(walker, list, _pilot)
	var way: PackedVector2Array = PackedVector2Array()
	if spot >= 0:
		way = _floor.way(walker.at, _choices.plan(spot), _in_the_way(walker))
	if not way.is_empty():
		walker.spot = spot
		walker.walking = true
		walker.way = way
		walker.next = 0
		walker.waited = 0
		walker.tries = 0
		left[walker.home] = 1
	elif walker.walking:
		walker.due = _tick + WAIT_TICKS
	elif walker.tries >= MAX_TRIES:
		_stay(walker)


func _stay(walker: HubTavernWalker) -> void:
	walker.walking = false
	walker.way.clear()
	walker.tries = 0
	walker.due = _tick + int(_choices.roll(walker, _standing["stay"].x, _standing["stay"].y) / TICK_S)


func _walk(walker: HubTavernWalker) -> void:
	if walker.way.is_empty():
		if _tick >= walker.due and not _looked:
			_set_off(walker)
		return
	var goal: Vector2 = walker.way[walker.next]
	if walker.at.is_equal_approx(goal):
		if walker.next == walker.way.size() - 1:
			_stay(walker)
			return
		_look_ahead(walker)
		goal = walker.way[walker.next]
	var facing: float = HubTavernPlaces.yaw_towards(walker.at, goal) if not walker.at.is_equal_approx(goal) else walker.yaw
	walker.yaw = _turned(walker.yaw, facing)
	if absf(angle_difference(walker.yaw, facing)) > deg_to_rad(FACING_DEG):
		return
	var to: Vector2 = walker.at.move_toward(goal, float(_standing["walk_speed_m_s"]) * TICK_S)
	if _may_step(walker, to):
		walker.at = to
		walker.waited = 0
		return
	walker.waited += 1
	# Two who meet do not turn aside in the same tick: each has his own patience.
	if walker.waited > WAIT_TICKS + walker.home % WAIT_TICKS and not _looked:
		_looked = true
		walker.waited = 0
		walker.next = 0
		walker.way = _floor.way(walker.at, _choices.plan(walker.spot), _in_the_way(walker))
		walker.due = _tick + 1  # With no way round he looks for another group.


## Goes on to the farthest of the next points he can walk straight to.
func _look_ahead(walker: HubTavernWalker) -> void:
	var past: Array[Vector3] = _in_the_way(walker)
	for other: HubTavernWalker in list:
		if other.walking and other != walker:
			var taken: Vector2 = _choices.plan(other.spot)
			past.append(Vector3(taken.x, taken.y, _floor.apart))  # He may stand there by then.
	for ahead: int in AHEAD:
		var index: int = mini(walker.next + ahead, walker.way.size() - 1)
		if index > walker.next + 1 and _floor.straight(walker.at, walker.way[index], past):
			walker.next = index
			return
	walker.next += 1


## Whether a step to `to` keeps clear of the other walkers and the pilot. One
## who came too near himself (the pilot walks as he likes) may be walked away from.
func _may_step(walker: HubTavernWalker, to: Vector2) -> bool:
	if _too_near(walker.at, to, _pilot, float(_standing["walk_pilot_clear_m"])):
		return false
	for other: HubTavernWalker in list:
		if other != walker and _too_near(walker.at, to, other.at, _floor.apart - HubTavernWalkFloor.ROUNDING_M):
			return false
	return true


static func _too_near(from: Vector2, to: Vector2, other: Vector2, least: float) -> bool:
	var gap: float = to.distance_squared_to(other)
	return gap < least * least and gap < from.distance_squared_to(other)


## Who to go round from where `walker` is: the other walkers near him and the pilot.
func _in_the_way(walker: HubTavernWalker) -> Array[Vector3]:
	var found: Array[Vector3] = []
	for other: HubTavernWalker in list:
		if other != walker and other.at.distance_to(walker.at) < ROUND_M:
			found.append(Vector3(other.at.x, other.at.y, _floor.apart))
	if _pilot.distance_to(walker.at) < ROUND_M:
		found.append(Vector3(_pilot.x, _pilot.y, float(_standing["walk_pilot_clear_m"])))
	return found


func _turned(from: float, to: float) -> float:
	return rotate_toward(from, to, deg_to_rad(float(_standing["walk_turn_deg_s"])) * TICK_S)
