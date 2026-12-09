class_name LevelLipsMemo
extends RefCounted

## The solid lips of a level's walls (`LevelLips.build`), built once per set of
## walls and shared (#1952). The generator, the validator and the sweeps build
## an `OpeningGraph` and run the validator several times per level, and the
## lips are dearer to build than the rest of either. They depend on the boxes'
## corners alone, so a remembered set is exactly the one a fresh build gives,
## on every device (ARC-2). Nothing may change a set handed out.

## Remembered sets, by the walls' box corners in order. Emptied when it grows
## past `LIMIT`, so a long sweep keeps only the levels it is on.
static var _memo: Dictionary = {}
const LIMIT: int = 64


## `LevelLips.build(union)`, remembered by the union's box corners.
static func of(union: BoxUnion) -> LevelLips:
	var key: PackedVector3Array = []
	for box: BoxBounds in union.boxes:
		key.append_array([box.min_corner, box.max_corner])
	if _memo.has(key):
		return _memo[key]
	if _memo.size() >= LIMIT:
		_memo.clear()
	var built: LevelLips = LevelLips.build(union)
	_memo[key] = built
	return built
