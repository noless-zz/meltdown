class_name HubStoryPlace
extends RefCounted

## Where a miner's story sign hangs (#2939; CRW-5, CMF-8): beside him, turned
## to the pilot and as large as its letters need at that distance. When the
## sign would leave the tavern or hide behind the doorway's frame there, it
## moves over in front of him, and then nearer to the pilot. The way it took
## last is tried first, so the sign does not jump as the miner walks or the
## pilot's head sways. Room space. Presentation only (ARC-3).

## Shares of the way to the miner, and of the way out to his side, in the order tried.
const NEARER: Array[float] = [1.0, 0.85, 0.7, 0.55, 0.4, 0.25]
const ASIDE: Array[float] = [1.0, 0.75, 0.5, 0.25, 0.0]
## In front of the miner by this much, so a sign over him is not in his chest.
const FRONT_M: float = 0.35
## The nearest a sign comes to the eye.
const LEAST_M: float = 0.6

var _sight: HubTavernSight = null
## The way taken last: {"side", "aside", "nearer"}.
var _last: Dictionary = {}


func _init(sight: HubTavernSight) -> void:
	_sight = sight


## Forgets the last way: another miner's sign starts afresh.
func start() -> void:
	_last = {}


## The sign's place for the miner at `at` in plan as seen from `eye`, its
## middle at height `y` and `gap` beside him, or null when there is none.
## `half` is half its size in metres at one metre; its basis is not scaled.
func find(eye: Vector3, at: Vector2, y: float, gap: float, half: Vector2) -> Variant:
	if not _last.is_empty():
		var again: Transform3D = _placed(eye, at, y, gap, half, _last)
		if _fits(eye, again, half):
			return again
	for aside: float in ASIDE:
		for nearer: float in NEARER:
			for side: float in [1.0, -1.0]:
				var way: Dictionary = {"side": side, "aside": aside, "nearer": nearer}
				var placed: Transform3D = _placed(eye, at, y, gap, half, way)
				if _fits(eye, placed, half):
					_last = way
					return placed
	return null


func _fits(eye: Vector3, placed: Transform3D, half: Vector2) -> bool:
	return _sight.shows(eye, placed, half * eye.distance_to(placed.origin))


static func _placed(eye: Vector3, at: Vector2, y: float, gap: float, half: Vector2, way: Dictionary) -> Transform3D:
	var from: Vector2 = Vector2(eye.x, eye.z)
	var to: Vector2 = at - from
	var ahead: Vector2 = to.normalized() if to.length_squared() > 0.0001 else Vector2(0.0, -1.0)
	var out: float = maxf((to.length() - FRONT_M) * float(way["nearer"]), LEAST_M)
	# The sign grows with its distance, which grows with how far aside it hangs.
	var aside: float = gap + half.x * out
	aside = (gap + half.x * Vector2(out, aside).length()) * float(way["aside"]) * float(way["side"])
	var middle: Vector2 = from + ahead * out + Vector2(-ahead.y, ahead.x) * aside
	var origin: Vector3 = Vector3(middle.x, y, middle.y)
	return Transform3D(Basis.looking_at(origin - eye, Vector3.UP), origin)
