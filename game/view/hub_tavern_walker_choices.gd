class_name HubTavernWalkerChoices
extends RefCounted

## Which of the tavern's standing miners walk, and which place each goes to next
## (#2789; CRW-2, CMF-8, ARC-4). `HubTavernWalkers` does the walking.
##
## A walker goes to a place the standing plan has and nobody uses, in a group
## that has someone in it, so he arrives turned into the talk and clear of all.
## He leaves his own group at least two miners while there are larger ones.
##
## Every choice is a hash of the miner's number and how many choices he has made,
## so the same crew chooses the same. Presentation only (ARC-3).

const SALT: String = "tavern_walker"

var _places: Array[Dictionary] = []
var _standing: Dictionary = {}
## The places a walker may go to.
var _open: PackedInt32Array = PackedInt32Array()
## Each group's miners who stay.
var _hosts: Dictionary[int, int] = {}


func _init(places: Array[Dictionary], standing: Dictionary) -> void:
	_places = places
	_standing = standing


## Who of a crew of `shown` walks, from the largest groups first; the places open
## to them are kept for `pick`.
func choose(shown: int) -> Array[HubTavernWalker]:
	var list: Array[HubTavernWalker] = []
	var taken: PackedByteArray = PackedByteArray()
	taken.resize(_places.size())
	_hosts.clear()
	_open.clear()
	var keys: PackedInt64Array = PackedInt64Array()
	for i: int in shown:
		if float(_places[i]["seat"]) == 0.0:
			var group: int = _places[i]["group"]
			_hosts[group] = _hosts.get(group, 0) + 1
			keys.append((hash([SALT, i]) << 16) | i)
	keys.sort()
	var count: int = mini(int(_standing["walkers"]), int(float(keys.size()) / _standing["walker_one_in"]))
	for needed: int in [3, 2, 1]:
		for key: int in keys:
			var i: int = key & 0xFFFF
			if list.size() < count and taken[i] == 0 and _hosts[int(_places[i]["group"])] >= needed:
				_hosts[int(_places[i]["group"])] -= 1
				taken[i] = 1
				var walker: HubTavernWalker = HubTavernWalker.new()
				walker.home = i
				walker.put(i, _places)
				walker.due = int(roll(walker, 0.0, _standing["stay"].y) / HubTavernWalkers.TICK_S)
				list.append(walker)
	for walker: HubTavernWalker in list:
		_open.append(walker.home)
	for i: int in range(shown, _places.size()):
		_open.append(i)
	return list


## A place for `walker`, one of `list`, in another group that has someone in it,
## or -1. One who has lost his way takes the nearest of those he looks at, his
## last goal's group too.
func pick(walker: HubTavernWalker, list: Array[HubTavernWalker], pilot: Vector2) -> int:
	var best: int = -1
	for attempt: int in 8 if not _open.is_empty() else 0:
		var spot: int = _open[int(roll(walker, 0.0, float(_open.size())))]
		if _hosts.get(int(_places[spot]["group"]), 0) > 0 \
				and (walker.walking or _places[spot]["group"] != _places[walker.spot]["group"]) \
				and plan(spot).distance_to(pilot) > _standing["walk_pilot_clear_m"] \
				and not list.any(func(other: HubTavernWalker) -> bool: return other.spot == spot):
			if not walker.walking:
				return spot
			if best < 0 or plan(spot).distance_to(walker.at) < plan(best).distance_to(walker.at):
				best = spot
	return best


## Where `place` is on the floor.
func plan(place: int) -> Vector2:
	var at: Vector3 = _places[place]["position"]
	return Vector2(at.x, at.z)


## The walker's next number from `low` up to, not including, `high`.
func roll(walker: HubTavernWalker, low: float, high: float) -> float:
	walker.picks += 1
	return lerpf(low, high, float(hash([SALT, walker.home, walker.picks]) & 0xFFFF) / 65536.0)
