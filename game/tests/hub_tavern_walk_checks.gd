extends "res://tests/hub_tavern_crowd_checks.gd"

## A tavern hall whose miners walk, flown for ten minutes with every frame
## checked: nobody comes too near to anyone or anything, jumps, gets lost or is
## drawn twice (#2789; CRW-2, CMF-8, PRF-1). A base script, so the walkers' tests
## keep under the 300-line limit (#2835).

const ROLES: Array[String] = ["surveyor", "shield_tech", "cargo_rigger", "reactor_hand"]
const TEN_MINUTES_S: float = 600.0
## Frames of uneven length, as the headset's are.
const FRAMES: Array[float] = [1.0 / 72.0, 1.0 / 90.0, 1.0 / 36.0, 1.0 / 20.0, 0.1]
## Nobody stands here: the pilot's seat, far from the hall.
const SEAT: Vector3 = Vector3.ZERO
const ROUNDING_M: float = 0.003


func _roles(count: int) -> Array[String]:
	var roles: Array[String] = []
	for i: int in count:
		roles.append(ROLES[i % ROLES.size()])
	return roles


func _crowd(count: int, changed: Dictionary = {}) -> HubTavernCrowd:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(HubTavernCrowdSpec.DEFAULT_FILE))
	(data["standing"] as Dictionary).merge(changed, true)
	var crowd: HubTavernCrowd = HubTavernCrowd.build(HubRoomSpec.load_shipped(), HubRoom.LAYER_BIT,
		HubTavernCrowdSpec.parse(JSON.stringify(data)))
	crowd.seat(_roles(count))
	crowd.settle()
	return crowd


## Who is not a walker, as they are drawn, by 1 m squares.
func _still(crowd: HubTavernCrowd) -> Dictionary[Vector2i, PackedInt32Array]:
	var still: Dictionary[Vector2i, PackedInt32Array] = {}
	for i: int in crowd.shown():
		if not crowd.walkers.list.any(func(walker: HubTavernWalker) -> bool: return walker.home == i):
			var square: Vector2i = Vector2i(crowd.spots[i].floor())
			var held: PackedInt32Array = still.get(square, PackedInt32Array())
			held.append(i)
			still[square] = held
	return still


## "" when walker `home` is clear of everybody and everything.
func _clear(crowd: HubTavernCrowd, floor_there: HubTavernWalkFloor, home: int, still: Dictionary[Vector2i, PackedInt32Array]) -> String:
	var at: Vector2 = crowd.spots[home]
	var apart: float = float(crowd.spec.standing["apart_m"]) - ROUNDING_M
	var square: Vector2i = Vector2i(at.floor())
	for x: int in [-1, 0, 1]:
		for y: int in [-1, 0, 1]:
			for other: int in still.get(square + Vector2i(x, y), PackedInt32Array()):
				if float(crowd.places[other]["seat"]) == 0.0 and crowd.spots[other].distance_to(at) < apart:
					return "%.3f m from miner %d" % [crowd.spots[other].distance_to(at), other]
	for other: HubTavernWalker in crowd.walkers.list:
		if other.home != home and crowd.spots[other.home].distance_to(at) < apart:
			return "%.3f m from walker %d" % [crowd.spots[other.home].distance_to(at), other.home]
	return "" if floor_there.room_allows(at) else "in a prop, a seat's clearance, a kept area or the wall"


func _floor(crowd: HubTavernCrowd) -> HubTavernWalkFloor:
	var room: HubRoomSpec = HubRoomSpec.load_shipped()
	var seats: Array[Vector2] = []
	for place: Dictionary in crowd.places:
		if float(place["seat"]) > 0.0:
			seats.append(Vector2(place["position"].x, place["position"].z))
	return HubTavernWalkFloor.new(HubTavernPlaces.standing_rect(crowd.spec, room), crowd.spec.standing,
		HubTavernPlaces.kept_off(crowd.spec, room), seats, HubTavernKeepClear.areas(crowd.spec, room))


## Walks `count` miners for ten minutes; what went wrong, or "". `seen` gets
## how often a walker reached another group and the most written in a frame.
func _ten_minutes(count: int, seen: Dictionary[String, int]) -> String:
	var crowd: HubTavernCrowd = _crowd(count)
	var floor_there: HubTavernWalkFloor = _floor(crowd)
	var still: Dictionary[Vector2i, PackedInt32Array] = {}
	var speed: float = crowd.spec.standing["walk_speed_m_s"]
	var limit: int = int(crowd.spec.standing["walk_writes_per_frame"])
	var problem: String = ""
	var passed: float = 0.0
	var frame: int = 0
	var spots: Dictionary[int, int] = {}
	# How long each has been under way to a group.
	var walked_s: Dictionary[int, float] = {}
	while passed < TEN_MINUTES_S and problem == "":
		var delta: float = FRAMES[frame % FRAMES.size()]
		var before: PackedVector2Array = crowd.spots.duplicate()
		var written: int = crowd.advance(delta, SEAT)
		crowd.work()
		seen["written"] = maxi(seen.get("written", 0), written)
		if written > limit:
			problem = "%d instances written for walkers, over the file's %d" % [written, limit]
		if frame == 10:  # The walkers are chosen by the clock's first tick.
			still = _still(crowd)
		for walker: HubTavernWalker in crowd.walkers.list:
			var gone: float = crowd.spots[walker.home].distance_to(before[walker.home])
			if gone > speed * delta + 0.0005:
				problem = "walker %d went %.3f m in %.3f s" % [walker.home, gone, delta]
			var bad: String = _clear(crowd, floor_there, walker.home, still) if frame >= 10 else ""
			if bad != "":
				problem = "walker %d at %s is %s" % [walker.home, crowd.spots[walker.home], bad]
			walked_s[walker.home] = walked_s.get(walker.home, 0.0) + delta if walker.walking else 0.0
			if walked_s[walker.home] > 120.0:
				problem = "walker %d has been under way for two minutes" % walker.home
			if not walker.walking and spots.get(walker.home, walker.home) != walker.spot:
				seen["arrived"] = seen.get("arrived", 0) + 1
				spots[walker.home] = walker.spot
				if crowd.spots[walker.home].distance_to(Vector2(crowd.places[walker.spot]["position"].x,
						crowd.places[walker.spot]["position"].z)) > speed * 0.1:
					problem = "walker %d stopped short of his place" % walker.home
		if problem == "":
			problem = _each_once(crowd, count)
		passed += delta
		frame += 1
	seen["walkers"] = crowd.walkers.list.size()
	if problem != "":
		problem = "a crew of %d after %.1f s: %s" % [count, passed, problem]
	elif crowd.draw_calls() > 2:
		problem = "the crowd takes %d draw calls" % crowd.draw_calls()
	crowd.free()
	return problem
