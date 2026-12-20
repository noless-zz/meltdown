class_name HubTavernWalkers
extends RefCounted

## Some of the tavern's standing miners walk from their group to another, stay
## there a while and walk on (#2789; CRW-2, CMF-8, PRF-1, ARC-4, DEV-7). How
## many, how fast and how long is the crowd file's `standing` block.
##
## A walker goes to a place the standing plan has and nobody uses, in a group
## that has someone in it, so he arrives turned into the talk and clear of all.
## He leaves his own group at least two miners while there are larger ones. The
## way is found on `HubTavernWalkFloor`; a hall too full to pass between its
## groups keeps its miners where they are.
##
## It runs on ticks of its own clock, drawn in between, and every choice is
## a hash of the miner's number and how many choices he has made: the same crew,
## times and pilot give the same walk. A walker never steps nearer to another
## than `apart_m` or to the pilot than `walk_pilot_clear_m`: he waits, then looks
## for a way round, then for another group. One way is looked for in a tick at
## most. Presentation only: the miners' places and looks are read, and
## nothing is written but the crowd's transforms (ARC-3, MP-2).

const TICK_S: float = 1.0 / 30.0
## A long frame moves nobody farther than this many ticks; the clock loses the rest.
const MAX_TICKS: int = 8
const SALT: String = "tavern_walker"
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
var _motion: HubTavernMotionSpec = null
var _shown: int = 0
var _chosen: bool = false
var _tick: int = 0
var _since: float = 0.0
## The next miner to put on the floor.
var _to_stand: int = 0
## The places a walker may go to.
var _open: PackedInt32Array = PackedInt32Array()
## Each group's miners who stay.
var _hosts: Dictionary[int, int] = {}
var _pilot: Vector2 = Vector2.INF
## Whether a way was looked for in this tick.
var _looked: bool = false


func _init(places: Array[Dictionary], standing: Dictionary, walk_floor: HubTavernWalkFloor, motion: HubTavernMotionSpec) -> void:
	_places = places
	_standing = standing
	_floor = walk_floor
	_motion = motion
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
		_choose()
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


## Picks who walks, from the largest groups first, and the places open to them.
func _choose() -> void:
	_chosen = true
	_hosts.clear()
	_open.clear()
	var keys: PackedInt64Array = PackedInt64Array()
	for i: int in _shown:
		if float(_places[i]["seat"]) == 0.0:
			var group: int = _places[i]["group"]
			_hosts[group] = _hosts.get(group, 0) + 1
			keys.append((hash([SALT, i]) << 16) | i)
	keys.sort()
	var count: int = mini(int(_standing["walkers"]), int(float(keys.size()) / _standing["walker_one_in"]))
	for needed: int in [3, 2, 1]:
		for key: int in keys:
			var i: int = key & 0xFFFF
			if list.size() < count and left[i] == 0 and _hosts[int(_places[i]["group"])] >= needed:
				_hosts[int(_places[i]["group"])] -= 1
				left[i] = 1  # Marks him as taken, only until the choice is done.
				var walker: HubTavernWalker = HubTavernWalker.new()
				walker.home = i
				walker.put(i, _places)
				walker.due = int(_roll(walker, 0.0, _standing["stay"].y) / TICK_S)
				list.append(walker)
	left.fill(0)
	for walker: HubTavernWalker in list:
		_open.append(walker.home)
	for i: int in range(_shown, _places.size()):
		_open.append(i)


func _stand_some() -> void:
	if _to_stand == 0:
		_floor.clear()
	var upto: int = mini(_to_stand + STAND_PER_TICK, _shown)
	for i: int in range(_to_stand, upto):
		if float(_places[i]["seat"]) == 0.0 and not list.any(func(walker: HubTavernWalker) -> bool: return walker.home == i):
			_floor.stand(_plan(i))
	_to_stand = upto


## Looks for a group to go to and the way there; he goes when there is one.
func _set_off(walker: HubTavernWalker) -> void:
	_looked = true
	walker.tries += 1
	var spot: int = _pick(walker)
	var way: PackedVector2Array = PackedVector2Array()
	if spot >= 0:
		way = _floor.way(walker.at, _plan(spot), _in_the_way(walker))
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
	walker.due = _tick + int(_roll(walker, _standing["stay"].x, _standing["stay"].y) / TICK_S)


## A place for `walker` in another group that has someone in it, or -1. One who
## has lost his way takes the nearest of those he looks at, his last goal's group too.
func _pick(walker: HubTavernWalker) -> int:
	var best: int = -1
	for attempt: int in 8 if not _open.is_empty() else 0:
		var spot: int = _open[int(_roll(walker, 0.0, float(_open.size())))]
		if _hosts.get(int(_places[spot]["group"]), 0) > 0 \
				and (walker.walking or _places[spot]["group"] != _places[walker.spot]["group"]) \
				and _plan(spot).distance_to(_pilot) > _standing["walk_pilot_clear_m"] \
				and not list.any(func(other: HubTavernWalker) -> bool: return other.spot == spot):
			if not walker.walking:
				return spot
			if best < 0 or _plan(spot).distance_to(walker.at) < _plan(best).distance_to(walker.at):
				best = spot
	return best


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
		walker.way = _floor.way(walker.at, _plan(walker.spot), _in_the_way(walker))
		walker.due = _tick + 1  # With no way round he looks for another group.


## Goes on to the farthest of the next points he can walk straight to.
func _look_ahead(walker: HubTavernWalker) -> void:
	var past: Array[Vector3] = _in_the_way(walker)
	for other: HubTavernWalker in list:
		if other.walking and other != walker:
			var taken: Vector2 = _plan(other.spot)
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


func _plan(place: int) -> Vector2:
	var at: Vector3 = _places[place]["position"]
	return Vector2(at.x, at.z)


## The walker's next number from `low` up to, not including, `high`.
func _roll(walker: HubTavernWalker, low: float, high: float) -> float:
	walker.picks += 1
	return lerpf(low, high, float(hash([SALT, walker.home, walker.picks]) & 0xFFFF) / 65536.0)
