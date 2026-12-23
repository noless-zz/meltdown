extends RefCounted

## Who of the tavern's miners is chosen to walk (#2908; CRW-2, ARC-2). The hall is
## made here: the shipped numbers find every walker in the first pass over the
## miners, so they cannot show one miner chosen again in the second or third.

## The first pass leaves a group two miners, the second one and the third none, so
## these groups give 4 walkers, then 7, then all 11.
const GROUPS: Array[int] = [5, 3, 2, 1]
const MINERS: int = 11
const FIRST_PASS: int = 4
const SECOND_PASS: int = 7
const SEATED: int = 2
## Places of a larger crew, which nobody of this one has.
const EMPTY: int = 3


func test_each_walker_has_a_home_of_his_own() -> String:
	for asked: int in MINERS + 4:
		var homes: Dictionary[int, bool] = {}
		for walker: HubTavernWalker in _chosen(asked):
			if homes.has(walker.home):
				return "asked for %d walkers, miner %d was chosen twice" % [asked, walker.home]
			homes[walker.home] = true
			if walker.home < SEATED or walker.home >= SEATED + MINERS:
				return "asked for %d walkers, place %d has no standing miner" % [asked, walker.home]
	return ""


func test_as_many_walk_as_asked_or_as_there_are_miners() -> String:
	for asked: int in MINERS + 4:
		var found: int = _chosen(asked).size()
		if found != mini(asked, MINERS):
			return "asked for %d walkers of %d miners, %d walk" % [asked, MINERS, found]
	return ""


## Also shows that the hall needs all three passes.
func test_no_group_loses_more_than_it_has_and_the_largest_give_first() -> String:
	for asked: int in MINERS + 4:
		var kept: int = 2 if asked <= FIRST_PASS else 1 if asked <= SECOND_PASS else 0
		var stay: Array[int] = GROUPS.duplicate()
		for walker: HubTavernWalker in _chosen(asked):
			stay[int(_places()[walker.home]["group"])] -= 1
		for group: int in GROUPS.size():
			if stay[group] < mini(GROUPS[group], kept):
				return "asked for %d walkers, group %d of %d miners keeps %d, not %d or more" % [
					asked, group, GROUPS[group], stay[group], mini(GROUPS[group], kept)]
	return ""


func test_the_same_crew_gives_the_same_walkers() -> String:
	for asked: int in MINERS + 4:
		var choices: HubTavernWalkerChoices = _choices(asked)
		var first: Array[Vector2i] = _homes_and_dues(choices.choose(SEATED + MINERS))
		if _homes_and_dues(_chosen(asked)) != first:
			return "asked for %d walkers, a second hall chose others" % asked
		choices.choose(SEATED + 1)
		if _homes_and_dues(choices.choose(SEATED + MINERS)) != first:
			return "asked for %d walkers, the same hall chose others after another crew" % asked
	return ""


func _homes_and_dues(list: Array[HubTavernWalker]) -> Array[Vector2i]:
	var found: Array[Vector2i] = []
	for walker: HubTavernWalker in list:
		found.append(Vector2i(walker.home, walker.due))
	return found


func _chosen(asked: int) -> Array[HubTavernWalker]:
	return _choices(asked).choose(SEATED + MINERS)


func _choices(asked: int) -> HubTavernWalkerChoices:
	return HubTavernWalkerChoices.new(_places(), {"walkers": asked, "walker_one_in": 1, "stay": Vector2(5.0, 30.0)})


## The seated miners, then the groups one after another, then the empty places.
func _places() -> Array[Dictionary]:
	var places: Array[Dictionary] = []
	for i: int in SEATED:
		places.append(_place(places.size(), 0, 0.45))
	for group: int in GROUPS.size():
		for i: int in GROUPS[group]:
			places.append(_place(places.size(), group, 0.0))
	for i: int in EMPTY:
		places.append(_place(places.size(), 0, 0.0))
	return places


func _place(number: int, group: int, seat: float) -> Dictionary:
	return {"position": Vector3(float(number), 0.0, float(group)), "yaw": 0.0, "group": group, "seat": seat}
