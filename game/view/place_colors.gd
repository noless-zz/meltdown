class_name PlaceColors
extends RefCounted

## Which colour of `ambient_rules.places` each place of a mine takes (#2368,
## GFX-5, GEN-2, LGT-1), so the pilot can tell places apart: a red room, a
## green junction, a blue shaft. `AmbientBake` bakes it into the walls.
##
## A place is one room module: all of its boxes share one colour. Boxes of no
## module (doorways, loop bridges, a level file's unnamed tunnels) keep the
## ambient of their size.
##
## The draws are seeded from the level's own boxes in whole millimetres, which
## the level seed fixes (GEN-2), so the same seed colours the same on every
## device, a level file needs no seed of its own, and neither the generator nor
## the simulation knows of colours (ARC-1). Two joined places never share a
## colour while the palette has another to give, and the colours are used evenly.

## Millimetres per metre.
const SCALE: float = 1000.0


## The index into the palette of `count` colours for each box of `union`, or -1.
## `box_modules` gives each box's place or -1 (`LevelDef.view_box_modules()`);
## empty, as for a level that names no places, gives no box a colour.
static func assign(union: BoxUnion, box_modules: Array[int], count: int) -> Array[int]:
	var result: Array[int] = []
	result.resize(union.boxes.size())
	result.fill(-1)
	if count < 1 or box_modules.size() != union.boxes.size():
		return result
	var joined: Dictionary[int, Dictionary] = joined_places(union, box_modules)
	var places: Array[int] = joined.keys()
	places.sort()
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = level_key(union)
	var picked: Dictionary[int, int] = {}
	var used: Array[int] = []
	used.resize(count)
	used.fill(0)
	for place: int in places:
		var best: Array[int] = []
		var best_score: int = 0
		for color: int in count:
			# More than any count of uses, so a neighbour's colour comes last.
			var score: int = used[color]
			for other: int in joined[place]:
				if picked.get(other, -1) == color:
					score += places.size() + 1
			if best.is_empty() or score < best_score:
				best = [color]
				best_score = score
			elif score == best_score:
				best.append(color)
		var chosen: int = best[rng.randi_range(0, best.size() - 1)]
		picked[place] = chosen
		used[chosen] += 1
	for index: int in box_modules.size():
		if box_modules[index] >= 0:
			result[index] = picked[box_modules[index]]
	return result


## A number that differs between levels: their boxes' corners, hashed.
static func level_key(union: BoxUnion) -> int:
	var corners: PackedInt32Array = PackedInt32Array()
	for box: BoxBounds in union.boxes:
		for corner: Vector3 in [box.min_corner, box.max_corner]:
			for axis: int in 3:
				corners.append(roundi(corner[axis] * SCALE))
	return hash(corners)


## For each place, the places it opens into (as keys), straight or through one
## box of no place, such as the doorway between two modules.
static func joined_places(union: BoxUnion, box_modules: Array[int]) -> Dictionary[int, Dictionary]:
	var joined: Dictionary[int, Dictionary] = {}
	for place: int in box_modules:
		if place >= 0 and not joined.has(place):
			joined[place] = {}
	for index: int in union.boxes.size():
		var met: Dictionary = {}
		if box_modules[index] >= 0:
			met[box_modules[index]] = true
		for other: int in union.boxes.size():
			if other != index and box_modules[other] >= 0 \
					and AmbientBake.overlap(union.boxes[index], union.boxes[other]):
				met[box_modules[other]] = true
		for a: int in met:
			# A place's own box only joins that place to the others it meets.
			if box_modules[index] >= 0 and a != box_modules[index]:
				continue
			for b: int in met:
				if a != b:
					joined[a][b] = true
					joined[b][a] = true
	return joined
